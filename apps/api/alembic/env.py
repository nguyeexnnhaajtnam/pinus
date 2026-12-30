import asyncio

from sqlalchemy.ext.asyncio import create_async_engine

from alembic import context
from app.core.database import Base
from app.core.settings import Settings
from app.modules.auth import models as auth_models  # noqa: F401
from app.modules.content import models as content_models  # noqa: F401
from app.modules.invitations import models as invitation_models  # noqa: F401
from app.modules.media import models as media_models  # noqa: F401
from app.modules.pairing import models as pairing_models  # noqa: F401
from app.modules.spaces import models as space_models  # noqa: F401

settings = Settings()


def migrate(connection):
    context.configure(connection=connection, target_metadata=Base.metadata)
    with context.begin_transaction():
        context.run_migrations()


async def run():
    engine = create_async_engine(
        settings.database_url.get_secret_value(), hide_parameters=True
    )
    try:
        async with engine.connect() as connection:
            await connection.run_sync(migrate)
    finally:
        await engine.dispose()


if context.is_offline_mode():
    context.configure(
        url=settings.database_url.get_secret_value(),
        target_metadata=Base.metadata,
        literal_binds=True,
    )
    with context.begin_transaction():
        context.run_migrations()
else:
    asyncio.run(run())
