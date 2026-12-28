from datetime import UTC, datetime
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.content.models import Memory
from app.modules.spaces.service import SpaceUnavailable, lock_member_space


async def list_memories(
    session: AsyncSession, space_id: UUID, actor_id: UUID
) -> list[Memory]:
    async with session.begin():
        await lock_member_space(session, space_id, actor_id)
        return list(
            await session.scalars(
                select(Memory)
                .where(Memory.space_id == space_id, Memory.deleted_at.is_(None))
                .order_by(Memory.created_at.desc(), Memory.id.desc())
            )
        )


async def write_memory(
    session: AsyncSession,
    space_id: UUID,
    actor_id: UUID,
    *,
    body: str | None,
    latitude: float | None = None,
    longitude: float | None = None,
    memory_id: UUID | None = None,
) -> UUID:
    async with session.begin():
        await lock_member_space(session, space_id, actor_id)
        if memory_id is None:
            memory = Memory(space_id=space_id, author_id=actor_id)
            session.add(memory)
        else:
            memory = await _find_memory(session, space_id, memory_id)
        memory.body = (body.strip() or None) if body else None
        memory.latitude = latitude
        memory.longitude = longitude
        memory.updated_at = datetime.now(UTC)
        await session.flush()
        return memory.id


async def delete_memory(
    session: AsyncSession, space_id: UUID, actor_id: UUID, memory_id: UUID
) -> None:
    async with session.begin():
        await lock_member_space(session, space_id, actor_id)
        memory = await _find_memory(session, space_id, memory_id)
        memory.deleted_at = memory.updated_at = datetime.now(UTC)


async def _find_memory(
    session: AsyncSession, space_id: UUID, memory_id: UUID
) -> Memory:
    memory = await session.scalar(
        select(Memory).where(
            Memory.id == memory_id,
            Memory.space_id == space_id,
            Memory.deleted_at.is_(None),
        )
    )
    if memory is None:
        raise SpaceUnavailable
    return memory
