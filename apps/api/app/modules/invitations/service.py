from datetime import UTC, datetime, timedelta
from secrets import token_urlsafe

from sqlalchemy import func, select

from app.modules.auth.service import token_hash
from app.modules.invitations.models import Invitation
from app.modules.spaces.models import Membership
from app.modules.spaces.service import (
    MembershipChangeUnavailable,
    SpaceUnavailable,
    add_second_member,
    lock_member_space,
    require_initial_enrollment,
)


class InvitationUnavailable(Exception):
    pass


class InvitationRateLimited(Exception):
    pass


async def _pending(db, space_id, now):
    return await db.scalar(
        select(Invitation)
        .where(
            Invitation.space_id == space_id,
            Invitation.expires_at > now,
            Invitation.revoked_at.is_(None),
            Invitation.accepted_at.is_(None),
        )
        .limit(1)
    )


async def pending_invitation(db, space_id, actor):
    async with db.begin():
        await lock_member_space(db, space_id, actor)
        return await _pending(db, space_id, datetime.now(UTC))


async def issue(db, space_id, actor):
    async with db.begin():
        space, members, _ = await lock_member_space(db, space_id, actor)
        await require_initial_enrollment(db, space, members)
        now = datetime.now(UTC)
        pending = await _pending(db, space_id, now)
        if pending is not None:
            raise MembershipChangeUnavailable
        recent_count = await db.scalar(
            select(func.count())
            .select_from(Invitation)
            .where(Invitation.space_id == space_id, Invitation.expires_at > now)
        )
        if recent_count >= 5:
            raise InvitationRateLimited
        token = token_urlsafe(32)
        item = Invitation(
            space_id=space_id,
            created_by=actor,
            token_hash=token_hash(token),
            expires_at=now + timedelta(minutes=15),
        )
        db.add(item)
        await db.flush()
        return {"id": item.id, "token": token, "expires_at": item.expires_at}


async def revoke(db, space_id, actor, invitation_id):
    async with db.begin():
        await lock_member_space(db, space_id, actor)
        item = await db.scalar(
            select(Invitation).where(
                Invitation.id == invitation_id,
                Invitation.space_id == space_id,
                Invitation.created_by == actor,
            )
        )
        if item is None or item.accepted_at is not None:
            raise InvitationUnavailable
        if item.revoked_at is None:
            item.revoked_at = datetime.now(UTC)


async def accept(db, token, actor):
    async with db.begin():
        target = (
            await db.execute(
                select(Invitation.id, Invitation.space_id, Invitation.created_by).where(
                    Invitation.token_hash == token_hash(token)
                )
            )
        ).one_or_none()
        if target is None or target.created_by == actor:
            raise InvitationUnavailable
        try:
            space, members, _ = await lock_member_space(
                db, target.space_id, target.created_by
            )
        except SpaceUnavailable as exc:
            raise InvitationUnavailable from exc
        item = await db.get(Invitation, target.id)
        now = datetime.now(UTC)
        if (
            item.revoked_at is not None
            or item.accepted_at is not None
            or item.expires_at <= now
        ):
            raise InvitationUnavailable
        await require_initial_enrollment(db, space, members)
        if (
            await db.scalar(
                select(Membership.id).where(
                    Membership.user_id == actor, Membership.left_at.is_(None)
                )
            )
            is not None
        ):
            raise MembershipChangeUnavailable
        add_second_member(db, space, members, actor)
        item.accepted_at = now
        return space.id
