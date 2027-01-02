from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.spaces.models import Membership, Space, User

FORMER = "Former member"


class SpaceUnavailable(Exception):
    """The actor cannot access this Space."""


async def lock_member_space(
    session: AsyncSession, space_id: UUID, actor_id: UUID, *, share: bool = False
) -> tuple[Space, list[Membership], Membership]:
    """Holds the Space while the caller works on it.

    With `share`, readers do not wait for each other, only for writers.
    """
    space = await session.scalar(
        select(Space)
        .where(Space.id == space_id, Space.deleted_at.is_(None))
        .with_for_update(read=share)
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


async def space_members(session, space_id, actor_id):
    async with session.begin():
        _, members, _ = await lock_member_space(session, space_id, actor_id, share=True)
        return sorted(members, key=lambda member: member.slot)


async def named_members(session, space_id, actor_id):
    """Each active member with their display name, in slot order."""
    members = await space_members(session, space_id, actor_id)
    async with session.begin():
        rows = await session.execute(
            select(User.id, User.display_name, User.erased_at).where(
                User.id.in_([member.user_id for member in members])
            )
        )
        names = {row.id: FORMER if row.erased_at else row.display_name for row in rows}
    return [(member, names[member.user_id]) for member in members]
