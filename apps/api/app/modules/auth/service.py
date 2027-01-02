from dataclasses import dataclass
from datetime import UTC, datetime, timedelta
from hashlib import sha256
from hmac import compare_digest
from secrets import token_urlsafe
from uuid import UUID, uuid4

from sqlalchemy import delete, func, select, update
from sqlalchemy.dialects.postgresql import insert

from app.modules.auth.models import (
    AccountEmail,
    ActionToken,
    ConsumedRefresh,
    GoogleExchange,
    Identity,
    Session,
)
from app.modules.spaces.models import User

# A client can repeat a refresh when the first reply is lost or races another.
REFRESH_RACE = timedelta(seconds=10)


class Unauthorized(Exception):
    pass


class AccountConflict(Exception):
    pass


@dataclass(frozen=True)
class Claims:
    """What a verified provider token says about its owner."""

    subject: str
    digest: str
    expires_at: datetime
    email: str | None = None
    name: str | None = None


def token_hash(value: str) -> str:
    return sha256(value.encode()).hexdigest()


async def lock_key(db, key: str) -> None:
    """Serializes work on a key until the transaction ends."""
    await db.execute(select(func.pg_advisory_xact_lock(func.hashtextextended(key, 0))))


def rotate(session: Session, now: datetime) -> dict[str, str]:
    access, refresh = token_urlsafe(32), token_urlsafe(32)
    session.access_hash = token_hash(access)
    session.refresh_hash = token_hash(refresh)
    session.access_expires_at = min(now + timedelta(minutes=15), session.expires_at)
    return {"accessToken": access, "refreshToken": refresh}


async def start_session(db, user_id: UUID) -> dict[str, str]:
    """Signs a person in, which also cancels a deletion that is still waiting."""
    user = await db.get(
        User, user_id, with_for_update={"key_share": True}, populate_existing=True
    )
    if user is None or user.erased_at is not None:
        raise Unauthorized
    user.erase_after = None
    now = datetime.now(UTC)
    session = Session(id=uuid4(), user_id=user_id, expires_at=now + timedelta(days=7))
    pair = rotate(session, now)
    db.add(session)
    return pair


async def dev_sign_in(db, credentials, credential: str) -> dict[str, str]:
    supplied = token_hash(credential)
    user_id = next(
        (
            key
            for key, secret in credentials.items()
            if compare_digest(token_hash(secret.get_secret_value()), supplied)
        ),
        None,
    )
    if user_id is None:
        raise Unauthorized
    async with db.begin():
        await db.execute(insert(User).values(id=user_id).on_conflict_do_nothing())
        return await start_session(db, user_id)


async def provider_sign_in(db, provider: str, claims: Claims) -> dict[str, str]:
    subject, email = claims.subject, claims.email
    async with db.begin():
        # Serializes first sign-ins so one account cannot create two users.
        await lock_key(db, f"{provider}:{subject}")
        if provider == "google":
            await consume_google_token(db, claims)
        user_id = await db.scalar(
            select(Identity.user_id).where(
                Identity.provider == provider, Identity.subject == subject
            )
        )
        if email is not None:
            await lock_key(db, f"email:{email}")
            holder = await db.scalar(
                select(AccountEmail.user_id).where(AccountEmail.email == email)
            )
            if user_id is None and holder is not None:
                # A matching address never joins an existing account by itself.
                raise AccountConflict
        if user_id is None:
            user_id = uuid4()
            db.add(User(id=user_id, display_name=claims.name))
            await db.flush()
            db.add(Identity(provider=provider, subject=subject, user_id=user_id))
        if email is not None and holder is None:
            await claim_email(db, user_id, email)
        return await start_session(db, user_id)


async def consume_google_token(db, claims: Claims) -> None:
    fresh = await db.scalar(
        insert(GoogleExchange)
        .values(digest=claims.digest, expires_at=claims.expires_at)
        .on_conflict_do_nothing()
        .returning(GoogleExchange.digest)
    )
    if fresh is None:
        raise Unauthorized


async def claim_email(db, user_id: UUID, email: str) -> None:
    """Reserves a provider-verified address that no account holds."""
    current = await db.scalar(
        select(AccountEmail).where(AccountEmail.user_id == user_id)
    )
    if current is None:
        db.add(
            AccountEmail(email=email, user_id=user_id, verified_at=datetime.now(UTC))
        )
    elif current.password_hash is None:
        # The address follows Google until the account has a password.
        current.email, current.verified_at = email, datetime.now(UTC)
    else:
        return
    # An unverified registration cannot outlive a verified owner.
    await db.execute(
        delete(ActionToken).where(
            ActionToken.email == email, ActionToken.purpose == "verify"
        )
    )


async def refresh_session(db, token: str) -> dict[str, str]:
    digest, pair = token_hash(token), None
    async with db.begin():
        session = await db.scalar(
            select(Session).where(Session.refresh_hash == digest).with_for_update()
        )
        now = datetime.now(UTC)
        if session is None:
            await revoke_reused(db, digest, now)
        elif session.revoked_at is None and session.expires_at > now:
            db.add(
                ConsumedRefresh(digest=digest, session_id=session.id, consumed_at=now)
            )
            pair = rotate(session, now)
    # Raised after the commit, so a revocation is kept.
    if pair is None:
        raise Unauthorized
    return pair


async def revoke_reused(db, digest: str, now: datetime) -> None:
    """Ends a session whose old refresh token turns up again."""
    used = await db.get(ConsumedRefresh, digest)
    if used is not None and used.consumed_at <= now - REFRESH_RACE:
        await db.execute(
            update(Session)
            .where(Session.id == used.session_id, Session.revoked_at.is_(None))
            .values(revoked_at=now)
        )


async def current_session(db, token: str, *, lock: bool = False) -> Session:
    query = select(Session).where(Session.access_hash == token_hash(token))
    session = await db.scalar(query.with_for_update() if lock else query)
    now = datetime.now(UTC)
    if (
        session is None
        or session.revoked_at is not None
        or session.access_expires_at <= now
        or session.expires_at <= now
    ):
        raise Unauthorized
    return session


async def sign_out(db, token: str) -> None:
    async with db.begin():
        session = await current_session(db, token, lock=True)
        session.revoked_at = datetime.now(UTC)


async def resolve_user(db, token: str) -> UUID:
    async with db.begin():
        return (await current_session(db, token)).user_id
