"""Run with python -m app.modules.media.cleanup against a configured storage bucket.

Removes expired uploads, and everything in Spaces that closed 14 days ago.
"""

import asyncio
from datetime import UTC, datetime, timedelta

from sqlalchemy import delete, or_, select
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from starlette.concurrency import run_in_threadpool

from app.core.settings import Settings
from app.modules.content.models import Memory
from app.modules.media.models import MediaAsset
from app.modules.media.storage import Storage, StorageUnavailable
from app.modules.pairing.service import KEEP_CLOSED
from app.modules.spaces.models import Space


async def cleanup(sessions, storage: Storage, *, now: datetime, batch: int = 100):
    # Let uploads accepted shortly before the signed URL expires finish first.
    cutoff = now - timedelta(hours=1)
    eligible = (
        MediaAsset.staging_cleaned_at.is_(None),
        MediaAsset.expires_at <= cutoff,
    )
    async with sessions() as db:
        ids = list(
            await db.scalars(
                select(MediaAsset.id)
                .where(*eligible)
                .order_by(MediaAsset.expires_at)
                .limit(batch)
            )
        )
    cleaned = failed = 0
    for asset_id in ids:
        try:
            async with sessions.begin() as db:
                row = await db.scalar(
                    select(MediaAsset)
                    .where(MediaAsset.id == asset_id, *eligible)
                    .with_for_update(skip_locked=True)
                )
                if row is None:
                    continue
                await run_in_threadpool(storage.delete, row.staging_key)
                # Published or detached shared objects remain under the retention gate.
                if row.memory_id is None:
                    await run_in_threadpool(storage.delete, row.thumbnail_key)
                    await run_in_threadpool(storage.delete, row.original_key)
                row.staging_cleaned_at = now
            cleaned += 1
        except StorageUnavailable:
            failed += 1
    return cleaned, failed


async def purge_closed(sessions, storage: Storage, *, now: datetime):
    """Deletes the memories and files of each Space whose keeping time is over.

    The files go first, so a failure leaves the records for the next run.
    """
    eligible = (
        Space.deleted_at <= now - KEEP_CLOSED,
        or_(
            select(Memory.id).where(Memory.space_id == Space.id).exists(),
            select(MediaAsset.id).where(MediaAsset.space_id == Space.id).exists(),
        ),
    )
    async with sessions() as db:
        ids = list(await db.scalars(select(Space.id).where(*eligible)))
    purged = failed = 0
    for space_id in ids:
        try:
            async with sessions.begin() as db:
                space = await db.scalar(
                    select(Space)
                    .where(Space.id == space_id, *eligible)
                    .with_for_update(skip_locked=True)
                )
                if space is None:
                    continue
                for row in await db.scalars(
                    select(MediaAsset).where(MediaAsset.space_id == space_id)
                ):
                    for key in (row.staging_key, row.thumbnail_key, row.original_key):
                        await run_in_threadpool(storage.delete, key)
                await db.execute(
                    delete(MediaAsset).where(MediaAsset.space_id == space_id)
                )
                await db.execute(delete(Memory).where(Memory.space_id == space_id))
            purged += 1
        except StorageUnavailable:
            failed += 1
    return purged, failed


async def main() -> int:
    settings = Settings()
    storage = Storage(settings)
    engine = create_async_engine(
        settings.database_url.get_secret_value(), hide_parameters=True
    )
    sessions = async_sessionmaker(engine)
    try:
        cleaned = failed = 0
        while True:
            done, missed = await cleanup(sessions, storage, now=datetime.now(UTC))
            cleaned, failed = cleaned + done, failed + missed
            if missed or not done:
                break
        print(f"Expired upload cleanup: {cleaned} cleaned, {failed} failed")
        purged, kept = await purge_closed(sessions, storage, now=datetime.now(UTC))
        print(f"Closed Spaces: {purged} emptied, {kept} failed")
        return int(failed + kept > 0)
    finally:
        await engine.dispose()


if __name__ == "__main__":
    try:
        raise SystemExit(asyncio.run(main()))
    except StorageUnavailable:
        raise SystemExit("Media storage is unavailable") from None
