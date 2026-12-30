from datetime import UTC, datetime
from uuid import UUID, uuid4

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import aliased

from app.modules.spaces.models import Membership, Space, User


class SpaceUnavailable(Exception):
    """The actor cannot access this Space."""


class MembershipChangeUnavailable(Exception):
    """The requested change falls outside initial enrollment."""


async def lock_member_space(
    session: AsyncSession, space_id: UUID, actor_id: UUID
) -> tuple[Space, list[Membership], Membership]:
    space = await session.scalar(
        select(Space)
        .where(Space.id == space_id, Space.deleted_at.is_(None))
        .with_for_update()
    )
    if space is None:
        raise SpaceUnavailable
    members = list(
        await session.scalars(
            select(Membership).where(
                Membership.space_id == space_id, Membership.left_at.is_(None)
            )
        )
    )
    actor = next((member for member in members if member.user_id == actor_id), None)
    if actor is None:
        raise SpaceUnavailable
    return space, members, actor


async def create_space(session: AsyncSession, user_id: UUID) -> UUID:
    async with session.begin():
        space = Space()
        session.add(space)
        await session.flush()
        session.add(Membership(space_id=space.id, user_id=user_id, slot=1))
        return space.id


async def enroll_second_member(
    session: AsyncSession, space_id: UUID, actor_id: UUID, consenting_user_id: UUID
) -> None:
    """Internal operation. The caller must establish the second user's consent."""
    async with session.begin():
        space, members, _ = await lock_member_space(session, space_id, actor_id)
        await require_initial_enrollment(session, space, members)
        add_second_member(session, space, members, consenting_user_id)


async def require_initial_enrollment(session, space, members):
    departure = await session.scalar(
        select(Membership.id)
        .where(Membership.space_id == space.id, Membership.left_at.is_not(None))
        .limit(1)
    )
    if len(members) != 1 or departure is not None:
        raise MembershipChangeUnavailable


def add_second_member(session, space, members, user_id):
    clear_deletion_request(space, members)
    session.add(Membership(space_id=space.id, user_id=user_id, slot=2))


def clear_deletion_request(space, members):
    space.deletion_request_id = None
    for member in members:
        member.deletion_approved_at = None


async def leave_space(session: AsyncSession, space_id: UUID, actor_id: UUID) -> None:
    async with session.begin():
        space, members, actor = await lock_member_space(session, space_id, actor_id)
        actor.left_at = datetime.now(UTC)
        clear_deletion_request(space, members)


async def approve_space_deletion(
    session: AsyncSession,
    space_id: UUID,
    actor_id: UUID,
    request_id: UUID | None = None,
) -> bool:
    async with session.begin():
        space, members, actor = await lock_member_space(session, space_id, actor_id)
        if request_id is not None and request_id != space.deletion_request_id:
            raise SpaceUnavailable
        now = datetime.now(UTC)
        actor.deletion_approved_at = now
        if any(member.deletion_approved_at is None for member in members):
            return False
        space.deleted_at = now
        for member in members:
            member.left_at = now
        return True


async def deletion_request(
    session, space_id, actor_id, *, initiate=False, cancel_id=None
):
    async with session.begin():
        space, members, _ = await lock_member_space(session, space_id, actor_id)
        if cancel_id is not None:
            if space.deletion_request_id != cancel_id:
                raise SpaceUnavailable
            clear_deletion_request(space, members)
        elif initiate and space.deletion_request_id is None:
            clear_deletion_request(space, members)
            space.deletion_request_id = uuid4()
        return {
            "id": space.deletion_request_id,
            "approved_by": [
                member.user_id for member in members if member.deletion_approved_at
            ],
        }


async def display_name(session, actor_id) -> str | None:
    async with session.begin():
        return await session.scalar(
            select(User.display_name).where(User.id == actor_id)
        )


async def current_space_id(session, actor_id):
    async with session.begin():
        return await session.scalar(
            select(Membership.space_id).where(
                Membership.user_id == actor_id, Membership.left_at.is_(None)
            )
        )


async def current_space_state(
    session: AsyncSession, actor_id: UUID
) -> tuple[UUID, bool] | None:
    historical = aliased(Membership)
    total_memberships = (
        select(func.count())
        .where(historical.space_id == Membership.space_id)
        .correlate(Membership)
        .scalar_subquery()
    )
    async with session.begin():
        row = (
            await session.execute(
                select(Membership.space_id, total_memberships == 1).where(
                    Membership.user_id == actor_id, Membership.left_at.is_(None)
                )
            )
        ).one_or_none()
        return (row[0], row[1]) if row is not None else None


async def space_members(session, space_id, actor_id):
    async with session.begin():
        _, members, _ = await lock_member_space(session, space_id, actor_id)
        return sorted(members, key=lambda member: member.slot)
