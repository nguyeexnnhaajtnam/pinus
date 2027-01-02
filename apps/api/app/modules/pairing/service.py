from datetime import UTC, datetime, timedelta
from math import ceil
from secrets import token_urlsafe
from uuid import UUID, uuid4

from sqlalchemy import func, or_, select, update

from app.modules.auth.service import token_hash
from app.modules.pairing.models import Pairing, PairInvitation
from app.modules.spaces.models import Membership, Space, User
from app.modules.spaces.service import SpaceUnavailable, lock_member_space

INVITE_LIFETIME = timedelta(minutes=15)
INVITE_LIMIT = 5
# How long a partner has to answer before the requester can leave alone.
LEAVE_AFTER = timedelta(days=14)
# How long the memories of a closed Space are kept before they are deleted.
KEEP_CLOSED = timedelta(days=14)


class InvitationRateLimited(Exception):
    def __init__(self, retry_after: int):
        self.retry_after = retry_after


class PairingConflict(Exception):
    pass


class EntitlementRequired(Exception):
    pass


def user_pairs(actor):
    return or_(Pairing.first_id == actor, Pairing.second_id == actor)


async def current(db, actor):
    return await db.scalar(
        select(Pairing).where(user_pairs(actor), Pairing.ended_at.is_(None))
    )


async def lock_users(db, *users):
    # With key_share, saving a memory, which refers to its author, does not wait
    # for this lock. It would do so while holding the Space that unpairing needs.
    await db.execute(
        select(User.id)
        .where(User.id.in_(users))
        .order_by(User.id)
        .with_for_update(key_share=True)
    )


async def end(db, pair):
    """Ends a pairing whose users are locked, and closes its Space for both."""
    now = datetime.now(UTC)
    if pair.space_id is not None:
        space = await db.get(Space, pair.space_id, with_for_update=True)
        space.deleted_at, space.deletion_request_id = now, None
        await db.execute(
            update(Membership)
            .where(Membership.space_id == space.id, Membership.left_at.is_(None))
            .values(left_at=now, deletion_approved_at=None)
        )
    pair.ended_at = now
    pair.unpair_id = pair.unpair_by = pair.unpair_at = None


async def partner_erased(db, pair, actor) -> bool:
    partner = pair.second_id if actor == pair.first_id else pair.first_id
    return bool(
        await db.scalar(select(User.erased_at.is_not(None)).where(User.id == partner))
    )


async def pending_invite(db, actor):
    return await db.scalar(
        select(PairInvitation)
        .where(
            PairInvitation.inviter_id == actor,
            PairInvitation.revoked_at.is_(None),
            PairInvitation.pairing_id.is_(None),
            PairInvitation.expires_at > datetime.now(UTC),
        )
        .limit(1)
    )


async def issue(db, actor):
    async with db.begin():
        await lock_users(db, actor)
        if await current(db, actor) or await pending_invite(db, actor):
            raise PairingConflict
        now = datetime.now(UTC)
        # An invitation expires one lifetime after it was made, so the unexpired
        # ones, revoked or not, are those made within the last lifetime.
        recent, oldest = (
            await db.execute(
                select(func.count(), func.min(PairInvitation.expires_at)).where(
                    PairInvitation.inviter_id == actor,
                    PairInvitation.expires_at > now,
                )
            )
        ).one()
        if recent >= INVITE_LIMIT:
            raise InvitationRateLimited(ceil((oldest - now).total_seconds()))
        token = token_urlsafe(32)
        row = PairInvitation(
            inviter_id=actor,
            token_hash=token_hash(token),
            expires_at=now + INVITE_LIFETIME,
        )
        db.add(row)
        await db.flush()
        return row, token


async def revoke(db, actor, invite_id):
    async with db.begin():
        await lock_users(db, actor)
        row = await db.get(PairInvitation, invite_id)
        if row is None or row.inviter_id != actor or row.pairing_id is not None:
            raise SpaceUnavailable
        if row.revoked_at is None:
            row.revoked_at = datetime.now(UTC)


async def historical(db, pair):
    """The pair's closed Spaces whose memories have not been deleted yet."""
    return list(
        await db.scalars(
            select(Pairing.space_id)
            .where(
                Pairing.first_id == pair.first_id,
                Pairing.second_id == pair.second_id,
                Pairing.ended_at > datetime.now(UTC) - KEEP_CLOSED,
                Pairing.space_id.is_not(None),
            )
            .order_by(Pairing.ended_at.desc(), Pairing.id)
        )
    )


async def activate(db, pair):
    space = Space()
    db.add(space)
    await db.flush()
    pair.space_id = space.id
    db.add_all(
        [
            Membership(space_id=space.id, user_id=pair.first_id, slot=1),
            Membership(space_id=space.id, user_id=pair.second_id, slot=2),
        ]
    )


async def accept(db, actor, token):
    async with db.begin():
        hashed = token_hash(token)
        issuer = await db.scalar(
            select(PairInvitation.inviter_id).where(PairInvitation.token_hash == hashed)
        )
        if issuer is None or issuer == actor:
            raise SpaceUnavailable
        await lock_users(db, issuer, actor)
        row = await db.scalar(
            select(PairInvitation).where(PairInvitation.token_hash == hashed)
        )
        if row.pairing_id is not None:
            pair = await current(db, actor)
            if row.accepted_by == actor and pair and pair.id == row.pairing_id:
                return pair
            raise SpaceUnavailable
        if row.revoked_at is not None or row.expires_at <= datetime.now(UTC):
            raise SpaceUnavailable
        if await current(db, issuer) or await current(db, actor):
            raise PairingConflict
        first, second = sorted((actor, issuer))
        pair = Pairing(first_id=first, second_id=second)
        if not await historical(db, pair):
            await activate(db, pair)
        db.add(pair)
        await db.flush()
        row.accepted_by, row.pairing_id = actor, pair.id
        await db.execute(
            update(PairInvitation)
            .where(
                PairInvitation.id != row.id,
                PairInvitation.inviter_id.in_((issuer, actor)),
                PairInvitation.pairing_id.is_(None),
                PairInvitation.revoked_at.is_(None),
            )
            .values(revoked_at=datetime.now(UTC))
        )
        return pair


async def locked_pair(db, actor, pair_id: UUID):
    observed = await db.get(Pairing, pair_id)
    if observed is None or actor not in (observed.first_id, observed.second_id):
        raise SpaceUnavailable
    await lock_users(db, observed.first_id, observed.second_id)
    pair = await db.get(Pairing, pair_id, populate_existing=True)
    if pair.ended_at is not None:
        raise PairingConflict
    return pair


async def choose(db, actor, pair_id, space_id=None):
    async with db.begin():
        pair = await locked_pair(db, actor, pair_id)
        if pair.space_id is not None:
            if space_id is None:
                return pair
            raise PairingConflict
        if space_id is not None:
            if space_id not in await historical(db, pair):
                raise SpaceUnavailable
            raise EntitlementRequired
        if actor == pair.first_id:
            pair.first_new = True
        else:
            pair.second_new = True
        if pair.first_new and pair.second_new:
            await activate(db, pair)
        return pair


async def unpair(db, actor, pair_id, action, request_id=None):
    async with db.begin():
        pair = await locked_pair(db, actor, pair_id)
        if pair.space_id is None:
            if action != "cancel_selection":
                raise PairingConflict
            await end(db, pair)
            return pair
        await lock_member_space(db, pair.space_id, actor)
        now = datetime.now(UTC)
        if action == "request":
            if await partner_erased(db, pair, actor):
                # Nobody is left to ask.
                await end(db, pair)
            elif pair.unpair_id is None:
                pair.unpair_id, pair.unpair_by, pair.unpair_at = uuid4(), actor, now
            return pair
        if request_id != pair.unpair_id or request_id is None:
            raise PairingConflict
        is_requester = actor == pair.unpair_by
        if (action in {"cancel", "leave"}) != is_requester:
            raise PairingConflict
        if action == "cancel":
            pair.unpair_id = pair.unpair_by = pair.unpair_at = None
            return pair
        if action == "leave" and now < pair.unpair_at + LEAVE_AFTER:
            raise PairingConflict
        await end(db, pair)
        return pair
