import asyncio
import os
from uuid import uuid4

import pytest
from sqlalchemy import select
from sqlalchemy.engine import make_url
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine

from app.modules.content.models import Memory
from app.modules.content.service import delete_memory, list_memories, write_memory
from app.modules.spaces.models import Membership, User
from app.modules.spaces.service import (
    MembershipChangeUnavailable,
    SpaceUnavailable,
    approve_space_deletion,
    create_space,
    enroll_second_member,
    leave_space,
)

DATABASE_URL = os.getenv("PINUS_TEST_DATABASE_URL")
pytestmark = pytest.mark.skip(
    reason="Single-member Spaces were retired by Phase 3.1. See test_pairing_integration"
)


def run_scenario(scenario):
    async def run():
        url = make_url(DATABASE_URL)
        assert url.drivername == "postgresql+asyncpg"
        assert url.host in {"127.0.0.1", "::1", "localhost"}
        assert url.database == "pinus_phase1b"
        engine = create_async_engine(url)
        try:
            sessions = async_sessionmaker(engine, expire_on_commit=False)
            users = [uuid4() for _ in range(3)]
            async with sessions.begin() as session:
                session.add_all(User(id=user) for user in users)
            await scenario(sessions, *users)
        finally:
            await engine.dispose()

    asyncio.run(run())


def test_concurrent_membership_invariants():
    async def scenario(sessions, first, second, third):
        async def create():
            async with sessions() as session:
                return await create_space(session, first)

        results = await asyncio.gather(create(), create(), return_exceptions=True)
        assert sum(isinstance(result, IntegrityError) for result in results) == 1
        space = next(result for result in results if not isinstance(result, Exception))

        async def enroll(user):
            async with sessions() as session:
                await enroll_second_member(session, space, first, user)

        results = await asyncio.gather(
            enroll(second), enroll(third), return_exceptions=True
        )
        assert sum(result is None for result in results) == 1
        assert (
            sum(isinstance(result, MembershipChangeUnavailable) for result in results)
            == 1
        )
        async with sessions() as session:
            session.add(Membership(space_id=space, user_id=third, slot=3))
            with pytest.raises(IntegrityError, match="ck_space_membership_slot"):
                await session.commit()

    run_scenario(scenario)


def test_membership_requires_existing_user():
    async def scenario(sessions, first, second, third):
        async with sessions() as session:
            with pytest.raises(IntegrityError, match="space_memberships_user_id_fkey"):
                await create_space(session, uuid4())

    run_scenario(scenario)


def test_shared_memory_permissions_and_departure():
    async def scenario(sessions, first, second, third):
        async with sessions() as session:
            space = await create_space(session, first)
            await enroll_second_member(session, space, first, second)
            memory_id = await write_memory(session, space, first, body="original")
            await write_memory(
                session, space, second, body="edited", memory_id=memory_id
            )
            other_memory = await write_memory(session, space, second, body="second")
            await delete_memory(session, space, first, other_memory)
            with pytest.raises(SpaceUnavailable):
                await delete_memory(session, space, third, memory_id)
            with pytest.raises(IntegrityError, match="ck_memory_coordinates"):
                await write_memory(session, space, first, body=None, latitude=1)
            await leave_space(session, space, second)
            with pytest.raises(SpaceUnavailable):
                await list_memories(session, space, second)
            assert [item.id for item in await list_memories(session, space, first)] == [
                memory_id
            ]
            with pytest.raises(SpaceUnavailable):
                await write_memory(
                    session, space, second, body="revoked", memory_id=memory_id
                )
            with pytest.raises(MembershipChangeUnavailable):
                await enroll_second_member(session, space, first, third)
            memory = await session.get(Memory, memory_id)
            assert (memory.body, memory.author_id, memory.deleted_at) == (
                "edited",
                first,
                None,
            )

    run_scenario(scenario)


def test_mutual_deletion_is_transactional():
    async def scenario(sessions, first, second, third):
        async with sessions() as session:
            space = await create_space(session, first)
            await enroll_second_member(session, space, first, second)
            memory = await write_memory(
                session, space, second, body="retain for policy"
            )
            with pytest.raises(SpaceUnavailable):
                await approve_space_deletion(session, space, third)

        async def approve(user):
            async with sessions() as session:
                return await approve_space_deletion(session, space, user)

        assert sorted(await asyncio.gather(approve(first), approve(second))) == [
            False,
            True,
        ]
        async with sessions() as session:
            with pytest.raises(SpaceUnavailable):
                await write_memory(session, space, first, body="closed")
            assert (
                await session.scalar(
                    select(Membership.id).where(
                        Membership.space_id == space, Membership.left_at.is_(None)
                    )
                )
                is None
            )
            assert (await session.get(Memory, memory)).body == "retain for policy"

    run_scenario(scenario)
