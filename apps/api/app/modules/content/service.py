from datetime import UTC, datetime
from uuid import UUID

from sqlalchemy import select, tuple_
from sqlalchemy.ext.asyncio import AsyncSession

from app.modules.content.models import Memory
from app.modules.media.models import MediaAsset
from app.modules.spaces.service import SpaceUnavailable, lock_member_space


class InvalidContent(Exception):
    pass


class StaleMemory(Exception):
    pass


async def list_memories(
    session: AsyncSession,
    space_id: UUID,
    actor_id: UUID,
    *,
    after: tuple[datetime, UUID] | None = None,
    limit: int = 51,
    located: bool = False,
) -> list[Memory]:
    rows, _ = await page_bundle(
        session, space_id, actor_id, after=after, limit=limit, located=located
    )
    return rows


async def page_bundle(
    session, space_id, actor_id, *, after=None, limit=51, located=False
):
    async with session.begin():
        await lock_member_space(session, space_id, actor_id, share=True)
        query = select(Memory).where(
            Memory.space_id == space_id, Memory.deleted_at.is_(None)
        )
        if after:
            query = query.where(tuple_(Memory.created_at, Memory.id) < after)
        if located:
            query = query.where(Memory.latitude.is_not(None))
        rows = list(
            await session.scalars(
                query.order_by(Memory.created_at.desc(), Memory.id.desc()).limit(limit)
            )
        )
        return rows, await attachments(session, [row.id for row in rows])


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
    memory, _ = await publish_memory(
        session,
        space_id,
        actor_id,
        {"body": body, "latitude": latitude, "longitude": longitude},
        memory_id=memory_id,
    )
    return memory.id


async def publish_memory(
    session: AsyncSession,
    space_id: UUID,
    actor_id: UUID,
    changes: dict,
    *,
    memory_id: UUID | None = None,
    version: int | None = None,
    maximum: int = 6,
) -> tuple[Memory, list[MediaAsset]]:
    async with session.begin():
        await lock_member_space(session, space_id, actor_id)
        now = datetime.now(UTC)
        if memory_id is None:
            memory = Memory(space_id=space_id, author_id=actor_id, version=1)
            session.add(memory)
        else:
            memory = await _find_memory(session, space_id, memory_id)
            check_version(memory, version)
            memory.version += 1
        memory.editor_id = actor_id
        if "body" in changes:
            memory.body = (changes["body"] or "").strip() or None
        for field in ("latitude", "longitude", "place_name"):
            if field in changes:
                setattr(memory, field, changes[field])
        memory.updated_at = now
        await session.flush()
        existing = await attachments(session, [memory.id])
        media = existing.get(memory.id, [])
        if "media_ids" in changes:
            media = await replace_attachments(
                session, memory, actor_id, media, changes["media_ids"], now, maximum
            )
        if not (memory.body or memory.latitude is not None or media):
            raise InvalidContent
        await session.flush()
        return memory, media


async def replace_attachments(session, memory, actor, current, ids, now, maximum):
    if len(ids) > maximum or len(set(ids)) != len(ids):
        raise InvalidContent
    rows = {
        row.id: row
        for row in await session.scalars(
            select(MediaAsset)
            .where(
                MediaAsset.id.in_(ids),
                MediaAsset.space_id == memory.space_id,
                MediaAsset.ready_at.is_not(None),
                MediaAsset.detached_at.is_(None),
            )
            .with_for_update()
        )
    }
    for media_id in ids:
        row = rows.get(media_id)
        if row is None:
            raise InvalidContent
        if row.memory_id != memory.id and (
            row.memory_id is not None
            or row.uploaded_by != actor
            or row.expires_at <= now
        ):
            raise InvalidContent
    for row in current:
        row.sort_order = None
        if row.id not in rows:
            row.detached_at = now
    await session.flush()
    for position, media_id in enumerate(ids):
        row = rows[media_id]
        row.memory_id = memory.id
        row.sort_order = position
    return [rows[media_id] for media_id in ids]


async def attachments(
    session: AsyncSession, memory_ids: list[UUID]
) -> dict[UUID, list[MediaAsset]]:
    if not memory_ids:
        return {}
    grouped: dict[UUID, list[MediaAsset]] = {}
    rows = await session.scalars(
        select(MediaAsset)
        .where(MediaAsset.memory_id.in_(memory_ids), MediaAsset.detached_at.is_(None))
        .order_by(MediaAsset.sort_order)
    )
    for row in rows:
        if row.memory_id is not None:
            grouped.setdefault(row.memory_id, []).append(row)
    return grouped


def check_version(memory: Memory, version: int | None) -> None:
    if version is not None and memory.version != version:
        raise StaleMemory


async def detail_bundle(session, space_id, actor_id, memory_id):
    async with session.begin():
        await lock_member_space(session, space_id, actor_id, share=True)
        row = await _find_memory(session, space_id, memory_id)
        media = await attachments(session, [memory_id])
        return row, media.get(memory_id, [])


async def delete_memory(
    session: AsyncSession,
    space_id: UUID,
    actor_id: UUID,
    memory_id: UUID,
    *,
    version: int | None = None,
) -> None:
    async with session.begin():
        await lock_member_space(session, space_id, actor_id)
        memory = await _find_memory(session, space_id, memory_id)
        check_version(memory, version)
        memory.deleted_at = memory.updated_at = datetime.now(UTC)
        memory.version += 1
        memory.editor_id = actor_id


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
