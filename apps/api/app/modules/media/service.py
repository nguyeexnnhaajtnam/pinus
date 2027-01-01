from datetime import UTC, datetime, timedelta
from uuid import UUID

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from starlette.concurrency import run_in_threadpool

from app.core.settings import Settings
from app.modules.content.models import Memory
from app.modules.media.models import MediaAsset
from app.modules.media.processing import process
from app.modules.media.storage import InvalidMedia, Storage
from app.modules.spaces.service import SpaceUnavailable, lock_member_space

UPLOAD_SECONDS = 600
ASSET_HOURS = 24
ACCESS_SECONDS = 120


class UploadLimit(Exception):
    pass


async def reserve_upload(
    db: AsyncSession,
    settings: Settings,
    storage: Storage,
    space_id: UUID,
    actor: UUID,
    mime: str,
    size: int,
) -> tuple[MediaAsset, str]:
    maximum = (
        settings.video_max_bytes if mime == "video/mp4" else settings.image_max_bytes
    )
    if mime not in settings.media_formats or not 0 < size <= maximum:
        raise InvalidMedia
    async with db.begin():
        await lock_member_space(db, space_id, actor)
        now = datetime.now(UTC)
        outstanding = await db.scalar(
            select(func.count())
            .select_from(MediaAsset)
            .where(
                MediaAsset.space_id == space_id,
                MediaAsset.uploaded_by == actor,
                MediaAsset.memory_id.is_(None),
                MediaAsset.expires_at > now,
            )
        )
        if outstanding >= settings.memory_max_attachments * 3:
            raise UploadLimit
        row = MediaAsset(
            space_id=space_id,
            uploaded_by=actor,
            declared_mime=mime,
            declared_size=size,
            expires_at=now + timedelta(seconds=UPLOAD_SECONDS),
        )
        db.add(row)
        await db.flush()
        url = await run_in_threadpool(
            storage.authorise_upload, row.staging_key, mime, size, UPLOAD_SECONDS
        )
        return row, url


def seal(storage: Storage, row: MediaAsset, settings: Settings):
    data = storage.snapshot(row.staging_key, row.declared_size)
    result = process(data, row.declared_mime, settings.video_max_seconds)
    storage.store(row.original_key, result.original, row.mime_type)
    storage.store(row.thumbnail_key, result.thumbnail, "image/jpeg")
    return result


async def complete_upload(
    db: AsyncSession,
    settings: Settings,
    storage: Storage,
    space_id: UUID,
    actor: UUID,
    media_id: UUID,
) -> MediaAsset:
    asset = select(MediaAsset).where(
        MediaAsset.id == media_id,
        MediaAsset.space_id == space_id,
        MediaAsset.uploaded_by == actor,
    )
    async with db.begin():
        await lock_member_space(db, space_id, actor, share=True)
        row = await db.scalar(asset)
        if row is None:
            raise SpaceUnavailable
        if row.ready_at is not None:
            return usable(row)
    async with db.begin():
        # Processing can take many seconds. Only the asset stays locked, so that
        # the Space can be used meanwhile.
        row = await db.scalar(
            asset.with_for_update().execution_options(populate_existing=True)
        )
        if row is None:
            raise SpaceUnavailable
        if usable(row).ready_at is None:
            processed = await run_in_threadpool(seal, storage, row, settings)
            # The pair may have ended while the file was processed.
            await lock_member_space(db, space_id, actor, share=True)
            row.ready_at = datetime.now(UTC)
            row.expires_at = row.ready_at + timedelta(hours=ASSET_HOURS)
            row.size = len(processed.original)
            row.width, row.height = processed.width, processed.height
            row.duration = processed.duration
        return row


def usable(row: MediaAsset) -> MediaAsset:
    if row.memory_id is None and row.expires_at <= datetime.now(UTC):
        raise InvalidMedia
    return row


async def access_media(
    db: AsyncSession,
    storage: Storage,
    space_id: UUID,
    actor: UUID,
    media_id: UUID,
    *,
    original: bool,
) -> str:
    async with db.begin():
        await lock_member_space(db, space_id, actor, share=True)
        row = await db.scalar(
            select(MediaAsset)
            .join(Memory, MediaAsset.memory_id == Memory.id)
            .where(
                MediaAsset.id == media_id,
                MediaAsset.space_id == space_id,
                MediaAsset.ready_at.is_not(None),
                MediaAsset.detached_at.is_(None),
                Memory.deleted_at.is_(None),
            )
        )
        if row is None:
            raise SpaceUnavailable
        key = row.original_key if original else row.thumbnail_key
        return await run_in_threadpool(storage.access, key, ACCESS_SECONDS)
