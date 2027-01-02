"""Account deletion: a wait during which signing in keeps the account, then erasure."""

from datetime import UTC, datetime, timedelta
from uuid import UUID

from sqlalchemy import delete, select, update

from app.modules.auth.models import AccountEmail, ActionToken, Identity, Session
from app.modules.pairing.models import PairInvitation
from app.modules.pairing.service import current, end, lock_users
from app.modules.spaces.models import User

GRACE = timedelta(days=30)


async def request_deletion(db, actor: UUID) -> tuple[datetime, str | None]:
    """Signs the person out everywhere and returns when the account is erased."""
    now = datetime.now(UTC)
    async with db.begin():
        await lock_users(db, actor)
        user = await db.get(User, actor, populate_existing=True)
        # Asking again does not extend the wait.
        user.erase_after = user.erase_after or now + GRACE
        await db.execute(
            update(Session)
            .where(Session.user_id == actor, Session.revoked_at.is_(None))
            .values(revoked_at=now)
        )
        await db.execute(
            update(PairInvitation)
            .where(
                PairInvitation.inviter_id == actor,
                PairInvitation.pairing_id.is_(None),
                PairInvitation.revoked_at.is_(None),
            )
            .values(revoked_at=now)
        )
        email = await db.scalar(
            select(AccountEmail.email).where(AccountEmail.user_id == actor)
        )
        return user.erase_after, email


async def erase(db, user_id: UUID, now: datetime) -> bool:
    """Erases who the person was. The partner keeps the Space and its memories."""
    # Sign-in locks the address before the user, so this does as well.
    email = await db.scalar(
        select(AccountEmail.email)
        .where(AccountEmail.user_id == user_id)
        .with_for_update()
    )
    pair = await current(db, user_id)
    people = {user_id, *((pair.first_id, pair.second_id) if pair else ())}
    await lock_users(db, *people)
    user = await db.get(User, user_id, populate_existing=True)
    if user.erase_after is None or user.erase_after > now:
        return False
    pair = await current(db, user_id)
    if pair is not None and not {pair.first_id, pair.second_id} <= people:
        # Paired just now, before the partner was locked. The next run erases it.
        return False
    for model in (Identity, AccountEmail, Session):
        await db.execute(delete(model).where(model.user_id == user_id))
    if email is not None:
        await db.execute(delete(ActionToken).where(ActionToken.email == email))
    await db.execute(
        delete(PairInvitation).where(
            PairInvitation.inviter_id == user_id, PairInvitation.pairing_id.is_(None)
        )
    )
    user.display_name = user.erase_after = None
    user.erased_at = now
    await db.flush()
    if pair is not None:
        partner = pair.second_id if user_id == pair.first_id else pair.first_id
        gone = (await db.get(User, partner, populate_existing=True)).erased_at
        # Nobody is left, or the two had not opened a Space yet.
        if gone is not None or pair.space_id is None:
            await end(db, pair)
    return True


async def erase_due(sessions) -> int:
    now, erased = datetime.now(UTC), 0
    async with sessions() as db:
        due = list(await db.scalars(select(User.id).where(User.erase_after <= now)))
    for user_id in due:
        async with sessions.begin() as db:
            erased += await erase(db, user_id, now)
    return erased
