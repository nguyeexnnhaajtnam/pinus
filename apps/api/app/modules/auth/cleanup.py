"""Run with python -m app.modules.auth.cleanup.

Deletes expired sign-in records and erases accounts whose deletion is due.
"""

import asyncio
from datetime import UTC, datetime

from sqlalchemy import delete
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine

from app.core.settings import Settings
from app.modules.auth.accounts import purge_requests
from app.modules.auth.deletion import erase_due
from app.modules.auth.models import GoogleExchange, Session


async def cleanup(sessions) -> dict[str, int]:
    now = datetime.now(UTC)
    async with sessions.begin() as db:
        requests = await purge_requests(db)
        exchanges = await db.execute(
            delete(GoogleExchange).where(GoogleExchange.expires_at <= now)
        )
        # Consumed refresh tokens go with their session.
        expired = await db.execute(delete(Session).where(Session.expires_at <= now))
    return {
        "requests": requests,
        "google_tokens": exchanges.rowcount,
        "sessions": expired.rowcount,
        "accounts": await erase_due(sessions),
    }


async def main() -> None:
    engine = create_async_engine(
        Settings().database_url.get_secret_value(), hide_parameters=True
    )
    try:
        print(f"Deleted: {await cleanup(async_sessionmaker(engine))}")
    finally:
        await engine.dispose()


if __name__ == "__main__":
    asyncio.run(main())
