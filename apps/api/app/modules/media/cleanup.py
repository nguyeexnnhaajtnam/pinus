"""Run with python -m app.modules.media.cleanup against a configured storage bucket."""

import asyncio
from datetime import UTC, datetime, timedelta

from sqlalchemy import select
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from starlette.concurrency import run_in_threadpool

from app.core.settings import Settings
from app.modules.media.models import MediaAsset
from app.modules.media.storage import Storage, StorageUnavailable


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


async def main() -> int:
    settings = Settings()
    storage = Storage(settings)
    engine = create_async_engine(
        settings.database_url.get_secret_value(), hide_parameters=True
    )
    try:
        cleaned = failed = 0
        while True:
            done, missed = await cleanup(
                async_sessionmaker(engine), storage, now=datetime.now(UTC)
            )
            cleaned, failed = cleaned + done, failed + missed
            if missed or not done:
                break
        print(f"Expired upload cleanup: {cleaned} cleaned, {failed} failed")
        return int(failed > 0)
    finally:
        await engine.dispose()


if __name__ == "__main__":
    try:
        raise SystemExit(asyncio.run(main()))
    except StorageUnavailable:
        raise SystemExit("Media storage is unavailable") from None
