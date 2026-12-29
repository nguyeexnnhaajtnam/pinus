from datetime import UTC, datetime, timedelta
from hashlib import sha256
from hmac import compare_digest
from secrets import token_urlsafe
from uuid import UUID, uuid4

from sqlalchemy import func, select
from sqlalchemy.dialects.postgresql import insert

from app.modules.auth.models import Identity, Session
from app.modules.spaces.models import User


class Unauthorized(Exception):
    pass


def token_hash(value: str) -> str:
    return sha256(value.encode()).hexdigest()


def rotate(session: Session, now: datetime) -> dict[str, str]:
    access, refresh = token_urlsafe(32), token_urlsafe(32)
    session.access_hash = token_hash(access)
    session.refresh_hash = token_hash(refresh)
    session.access_expires_at = min(now + timedelta(minutes=15), session.expires_at)
    return {"accessToken": access, "refreshToken": refresh}


def start_session(db, user_id: UUID) -> dict[str, str]:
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
        return start_session(db, user_id)


async def provider_sign_in(db, provider: str, subject: str) -> dict[str, str]:
    async with db.begin():
        # Serializes first sign-ins so one account cannot create two users.
        await db.execute(
            select(
                func.pg_advisory_xact_lock(
                    func.hashtextextended(f"{provider}:{subject}", 0)
                )
            )
        )
        user_id = await db.scalar(
            select(Identity.user_id).where(
                Identity.provider == provider, Identity.subject == subject
            )
        )
        if user_id is None:
            user_id = uuid4()
            await db.execute(insert(User).values(id=user_id))
            db.add(Identity(provider=provider, subject=subject, user_id=user_id))
        return start_session(db, user_id)


async def refresh_session(db, token: str) -> dict[str, str]:
    async with db.begin():
        session = await db.scalar(
            select(Session)
            .where(Session.refresh_hash == token_hash(token))
            .with_for_update()
        )
        now = datetime.now(UTC)
        if (
            session is None
            or session.revoked_at is not None
            or session.expires_at <= now
        ):
            raise Unauthorized
        return rotate(session, now)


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
