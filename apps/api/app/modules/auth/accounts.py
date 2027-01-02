"""Email registration, verification, sign-in, and password recovery."""

from datetime import UTC, datetime, timedelta
from hmac import compare_digest
from secrets import choice, token_urlsafe
from uuid import uuid4

from email_validator import validate_email
from sqlalchemy import delete, func, select, update

from app.modules.auth.models import AccountEmail, ActionToken, Session
from app.modules.auth.passwords import hash_password, hasher, verify_password
from app.modules.auth.service import Unauthorized, lock_key, start_session, token_hash
from app.modules.spaces.models import User

CODE_LIFETIME = timedelta(minutes=30)
REQUEST_LIFETIME = timedelta(hours=24)
RESEND_DELAY = timedelta(seconds=60)
MAX_ATTEMPTS = MAX_SENDS = MAX_HOURLY = 5
# No 0/O or 1/I/L.
ALPHABET = "23456789ABCDEFGHJKMNPQRSTUVWXYZ"


class InvalidCode(Exception):
    pass


class EmailRateLimited(Exception):
    pass


def normalize_email(value: str) -> str:
    """Trims and lowercases the whole address. Dots and +tags stay significant."""
    return validate_email(
        value.strip(), check_deliverability=False, allow_smtputf8=False
    ).normalized.lower()


def new_code() -> str:
    return "".join(choice(ALPHABET) for _ in range(8))


def code_digest(secret: str, code: str) -> str:
    # The database never holds the secret, so a leaked digest cannot be guessed.
    return token_hash(f"{secret}:{code}")


async def account(db, email: str, *, lock: bool = False) -> AccountEmail | None:
    query = select(AccountEmail).where(AccountEmail.email == email)
    return await db.scalar(query.with_for_update() if lock else query)


def message_for(purpose: str, owner: AccountEmail | None) -> str | None:
    if owner is None:
        return "verify" if purpose == "verify" else None
    if owner.password_hash is None:
        return "google"
    return "exists" if purpose == "verify" else "reset"


def issue_code(row: ActionToken, secret: str, owner, now) -> tuple | None:
    """Replaces the code on a request and describes the message to send."""
    kind = message_for(row.purpose, owner)
    code = new_code() if kind in {"verify", "reset"} else None
    row.code_digest = code_digest(secret, code) if code else None
    row.attempts = 0
    row.sent_at, row.expires_at = now, now + CODE_LIFETIME
    minutes = CODE_LIFETIME.seconds // 60
    return (kind, row.email, {"code": code, "minutes": minutes}) if kind else None


async def begin(db, purpose: str, email: str, **pending):
    """Starts a request. The reply is the same whether or not an account exists."""
    secret, now = token_urlsafe(32), datetime.now(UTC)
    async with db.begin():
        await lock_key(db, f"email:{email}")
        recent = await db.scalar(
            select(func.coalesce(func.sum(ActionToken.sends), 0)).where(
                ActionToken.email == email,
                ActionToken.purpose == purpose,
                ActionToken.created_at > now - timedelta(hours=1),
            )
        )
        if recent >= MAX_HOURLY:
            raise EmailRateLimited
        row = ActionToken(
            id=uuid4(),
            purpose=purpose,
            email=email,
            secret_digest=token_hash(secret),
            created_at=now,
            sends=1,
            **pending,
        )
        message = issue_code(row, secret, await account(db, email), now)
        db.add(row)
    return secret, message


async def register(db, email: str, password: str, display_name: str):
    # Hashed even for existing accounts, so both cases take as long.
    return await begin(
        db,
        "verify",
        email,
        password_hash=await hash_password(password),
        display_name=display_name,
    )


async def locked_request(db, purpose: str, secret: str) -> ActionToken | None:
    """Locks an unfinished request, taking the address lock first."""
    mine = (
        ActionToken.secret_digest == token_hash(secret),
        ActionToken.purpose == purpose,
        ActionToken.consumed_at.is_(None),
        ActionToken.created_at > datetime.now(UTC) - REQUEST_LIFETIME,
    )
    email = await db.scalar(select(ActionToken.email).where(*mine))
    if email is None:
        return None
    await lock_key(db, f"email:{email}")
    return await db.scalar(select(ActionToken).where(*mine).with_for_update())


async def resend(db, purpose: str, secret: str):
    async with db.begin():
        row = await locked_request(db, purpose, secret)
        if row is None:
            raise InvalidCode
        now = datetime.now(UTC)
        if row.sends >= MAX_SENDS or row.sent_at > now - RESEND_DELAY:
            raise EmailRateLimited
        row.sends += 1
        return issue_code(row, secret, await account(db, row.email), now)


async def redeem(db, purpose: str, secret: str, code: str) -> ActionToken | None:
    """Consumes a request, or records a failed attempt and returns None."""
    row = await locked_request(db, purpose, secret)
    now = datetime.now(UTC)
    if row is None or row.expires_at <= now or row.attempts >= MAX_ATTEMPTS:
        return None
    supplied = code_digest(secret, code.strip().upper())
    if row.code_digest is None or not compare_digest(row.code_digest, supplied):
        row.attempts += 1
        return None
    row.consumed_at = now
    return row


async def close_requests(db, email: str, purpose: str) -> None:
    """Ends every request for an address and drops its pending password."""
    await db.execute(
        update(ActionToken)
        .where(ActionToken.email == email, ActionToken.purpose == purpose)
        .values(
            consumed_at=func.coalesce(ActionToken.consumed_at, func.now()),
            password_hash=None,
            code_digest=None,
        )
        .execution_options(synchronize_session=False)
    )


async def verify(db, secret: str, code: str) -> dict[str, str]:
    pair = None
    async with db.begin():
        row = await redeem(db, "verify", secret, code)
        if row is not None and await account(db, row.email) is None:
            now, user_id = datetime.now(UTC), uuid4()
            db.add(User(id=user_id, display_name=row.display_name))
            await db.flush()
            db.add(
                AccountEmail(
                    email=row.email,
                    user_id=user_id,
                    verified_at=now,
                    password_hash=row.password_hash,
                    password_changed_at=now,
                )
            )
            await db.flush()
            await close_requests(db, row.email, "verify")
            pair = await start_session(db, user_id)
    # Raised after the commit, so failed attempts still count.
    if pair is None:
        raise InvalidCode
    return pair


async def login(db, email: str, password: str) -> dict[str, str]:
    async with db.begin():
        found = await account(db, email)
        stored = found.password_hash if found else None
    if not await verify_password(stored, password):
        raise Unauthorized
    renewed = (
        await hash_password(password) if hasher.check_needs_rehash(stored) else None
    )
    async with db.begin():
        # A reset that finished during the check invalidates this attempt.
        found = await db.scalar(
            select(AccountEmail)
            .where(AccountEmail.email == email, AccountEmail.password_hash == stored)
            .with_for_update()
        )
        if found is None:
            raise Unauthorized
        if renewed:
            found.password_hash = renewed
        return await start_session(db, found.user_id)


async def reset_password(db, secret: str, code: str, password: str) -> None:
    hashed = await hash_password(password)
    done = False
    async with db.begin():
        row = await redeem(db, "reset", secret, code)
        owner = await account(db, row.email, lock=True) if row else None
        if owner is not None and owner.password_hash is not None:
            now = datetime.now(UTC)
            owner.password_hash, owner.password_changed_at = hashed, now
            await db.flush()
            await close_requests(db, owner.email, "reset")
            await db.execute(
                update(Session)
                .where(Session.user_id == owner.user_id, Session.revoked_at.is_(None))
                .values(revoked_at=now)
            )
            done = True
    if not done:
        raise InvalidCode


async def purge_requests(db) -> int:
    result = await db.execute(
        delete(ActionToken).where(
            ActionToken.created_at <= datetime.now(UTC) - REQUEST_LIFETIME
        )
    )
    return result.rowcount
