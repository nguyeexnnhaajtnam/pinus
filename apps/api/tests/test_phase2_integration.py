import asyncio
import os
import secrets
import socket
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, datetime, timedelta
from threading import Thread
from uuid import UUID, uuid4

import httpx
import pytest
import uvicorn
from sqlalchemy import update
from sqlalchemy.engine import make_url
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine

from app.core.settings import Settings
from app.main import create_app
from app.modules.auth.models import Session
from app.modules.content.models import Memory
from app.modules.content.service import write_memory
from app.modules.invitations.models import Invitation

URL = os.getenv("PINUS_TEST_DATABASE_URL")
pytestmark = pytest.mark.skipif(not URL, reason="requires disposable PostgreSQL")


@pytest.fixture(scope="module")
def running_api():
    url = make_url(URL)
    assert url.drivername == "postgresql+asyncpg"
    assert url.host in {"127.0.0.1", "::1", "localhost"}
    assert url.database in {"pinus_phase1b", "pinus_phase2"}
    # Each test gets fresh identities from the configured pool.
    credentials = {uuid4(): secrets.token_urlsafe(32) for _ in range(16)}
    config = Settings(
        _env_file=None,
        environment="test",
        database_url=URL,
        dev_credentials=credentials,
    )
    server = uvicorn.Server(
        uvicorn.Config(
            create_app(config),
            host="127.0.0.1",
            port=0,
            log_level="warning",
            access_log=False,
        )
    )
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        address = f"http://127.0.0.1:{sock.getsockname()[1]}"
        thread = Thread(target=server.run, kwargs={"sockets": [sock]}, daemon=True)
        thread.start()
        try:
            deadline = time.monotonic() + 10
            while (
                not server.started and thread.is_alive() and time.monotonic() < deadline
            ):
                time.sleep(0.01)
            assert server.started
            with httpx.Client(base_url=address) as api:
                assert api.get("/ready").status_code == 200
                yield api, iter(credentials.items())
        finally:
            server.should_exit = True
            thread.join(timeout=10)
            assert not thread.is_alive()


def actors(fixture, count):
    api, credentials = fixture
    result = []
    for _ in range(count):
        user_id, credential = next(credentials)
        reply = api.post("/auth/dev/sign-in", json={"credential": credential})
        assert reply.status_code == 200
        pair = reply.json()
        result.append(
            (user_id, {"Authorization": f"Bearer {pair['accessToken']}"}, pair)
        )
    return result


def create(api, headers):
    reply = api.post("/spaces", headers=headers)
    assert reply.status_code == 201, reply.text
    return reply.json()["id"]


def invite(api, headers, space):
    reply = api.post(f"/spaces/{space}/invitations", headers=headers)
    assert reply.status_code == 201, reply.text
    return reply.json()


def accept(api, headers, invitation):
    return api.post(
        "/invitations/accept", headers=headers, json={"token": invitation["token"]}
    )


def database(operation):
    async def run():
        engine = create_async_engine(URL)
        try:
            async with async_sessionmaker(engine, expire_on_commit=False)() as db:
                return await operation(db)
        finally:
            await engine.dispose()

    return asyncio.run(run())


def test_authentication_rotation_expiration_and_revocation(running_api):
    api, _ = running_api
    ((user, headers, pair),) = actors(running_api, 1)
    assert api.get("/me").status_code == 401
    assert (
        api.get("/me", headers={"Authorization": "Bearer invalid"}).status_code == 401
    )
    assert (
        api.post("/auth/dev/sign-in", json={"credential": "x" * 32}).status_code == 401
    )
    assert (
        api.post("/spaces", headers=headers, json={"user_id": str(uuid4())}).status_code
        == 422
    )
    assert api.get("/me", headers=headers).json()["id"] == str(user)

    async def expire_access(db):
        async with db.begin():
            await db.execute(
                update(Session)
                .where(Session.user_id == user)
                .values(access_expires_at=datetime.now(UTC) - timedelta(seconds=1))
            )

    database(expire_access)
    assert api.get("/me", headers=headers).status_code == 401
    body = {"refreshToken": pair["refreshToken"]}
    result = api.post("/auth/refresh", json=body)
    assert result.status_code == 200
    assert api.post("/auth/refresh", json=body).status_code == 401
    fresh = result.json()
    new_headers = {"Authorization": f"Bearer {fresh['accessToken']}"}
    assert api.get("/me", headers=new_headers).status_code == 200
    assert api.post("/auth/sign-out", headers=new_headers).status_code == 204
    assert api.get("/me", headers=new_headers).status_code == 401
    assert (
        api.post(
            "/auth/refresh", json={"refreshToken": fresh["refreshToken"]}
        ).status_code
        == 401
    )


def test_expired_session_blocks_access_and_refresh(running_api):
    api, _ = running_api
    ((user, headers, pair),) = actors(running_api, 1)

    async def expire(db):
        async with db.begin():
            await db.execute(
                update(Session)
                .where(Session.user_id == user)
                .values(expires_at=datetime.now(UTC) - timedelta(seconds=1))
            )

    database(expire)
    assert api.get("/me", headers=headers).status_code == 401
    assert (
        api.post(
            "/auth/refresh", json={"refreshToken": pair["refreshToken"]}
        ).status_code
        == 401
    )


def test_end_to_end_space_workflow(running_api):
    api, _ = running_api
    (creator, a, _), (_, b, _), (_, c, _) = actors(running_api, 3)
    space = create(api, a)
    path = f"/spaces/{space}"
    assert api.get("/spaces/current", headers=a).json() == {
        "id": space,
        "can_invite": True,
    }
    assert api.get(path, headers=c).status_code == 404
    assert api.post(f"{path}/invitations", headers=c).status_code == 404
    invitation = invite(api, a, space)
    assert accept(api, b, invitation).json() == {"id": space}
    assert (
        api.get(path, headers=a).json()
        == api.get(path, headers=b).json()
        == {"id": space}
    )
    assert (
        api.get(f"{path}/members", headers=a).json()
        == api.get(f"{path}/members", headers=b).json()
    )
    assert len(api.get(f"{path}/members", headers=b).json()) == 2
    assert accept(api, c, invitation).status_code == 404
    assert api.post(f"{path}/invitations", headers=a).status_code == 409
    assert api.get(f"{path}/members", headers=c).status_code == 404

    async def seed(db):
        return await write_memory(db, UUID(space), creator, body="Preserved memory")

    memory = database(seed)
    deletion = api.post(f"{path}/deletion-request", headers=a).json()["id"]
    assert api.post(
        f"{path}/deletion-request/{deletion}/approve", headers=a
    ).json() == {"deleted": False}
    assert api.post(f"{path}/leave", headers=b).status_code == 204
    assert api.get("/spaces/current", headers=a).json() == {
        "id": space,
        "can_invite": False,
    }
    assert api.get(path, headers=b).status_code == 404
    assert (
        api.post(f"{path}/deletion-request/{deletion}/approve", headers=a).status_code
        == 404
    )
    assert api.post(f"{path}/invitations", headers=a).status_code == 409

    async def preserved(db):
        record = await db.get(Memory, memory)
        return record.body, record.deleted_at

    assert database(preserved) == ("Preserved memory", None)


def test_expired_and_revoked_invitations(running_api):
    api, _ = running_api
    (_, a, _), (_, b, _) = actors(running_api, 2)
    space = create(api, a)
    expired = invite(api, a, space)

    async def expire(db):
        async with db.begin():
            await db.execute(
                update(Invitation)
                .where(Invitation.id == UUID(expired["id"]))
                .values(expires_at=datetime.now(UTC) - timedelta(seconds=1))
            )

    database(expire)
    assert accept(api, b, expired).status_code == 404
    revoked = invite(api, a, space)
    assert (
        api.delete(
            f"/spaces/{space}/invitations/{revoked['id']}", headers=b
        ).status_code
        == 404
    )
    assert (
        api.delete(
            f"/spaces/{space}/invitations/{revoked['id']}", headers=a
        ).status_code
        == 204
    )
    assert accept(api, b, revoked).status_code == 404
    for _ in range(4):
        item = invite(api, a, space)
        assert (
            api.delete(
                f"/spaces/{space}/invitations/{item['id']}", headers=a
            ).status_code
            == 204
        )
    assert api.post(f"/spaces/{space}/invitations", headers=a).status_code == 429


def test_concurrent_acceptance(running_api):
    api, _ = running_api
    (_, a, _), (_, b, _), (_, c, _), (_, d, _), (_, e, _) = actors(running_api, 5)
    first = invite(api, a, create(api, a))
    with ThreadPoolExecutor(max_workers=2) as pool:
        futures = [pool.submit(accept, api, candidate, first) for candidate in (b, c)]
        assert sorted(job.result().status_code for job in futures) == [200, 404]
    invitations = [invite(api, owner, create(api, owner)) for owner in (d, e)]
    loser = next(
        candidate
        for candidate in (b, c)
        if api.get("/spaces/current", headers=candidate).json() is None
    )
    with ThreadPoolExecutor(max_workers=2) as pool:
        futures = [
            pool.submit(accept, api, loser, invitation) for invitation in invitations
        ]
        assert sorted(job.result().status_code for job in futures) == [200, 409]


def test_reject_and_concurrent_deletion_approval(running_api):
    api, _ = running_api
    (_, a, _), (_, b, _) = actors(running_api, 2)
    space = create(api, a)
    assert accept(api, b, invite(api, a, space)).status_code == 200
    path = f"/spaces/{space}/deletion-request"
    first = api.post(path, headers=a).json()["id"]
    assert api.post(path, headers=b).json()["id"] == first
    assert api.post(f"{path}/{first}/approve", headers=a).json() == {"deleted": False}
    assert api.delete(f"{path}/{first}", headers=b).status_code == 204
    assert api.get(f"/spaces/{space}", headers=a).status_code == 200
    second = api.post(path, headers=a).json()["id"]
    assert first != second
    assert api.post(f"{path}/{first}/approve", headers=b).status_code == 404
    with ThreadPoolExecutor(max_workers=2) as pool:
        jobs = [
            pool.submit(api.post, f"{path}/{second}/approve", headers=actor)
            for actor in (a, b)
        ]
        assert sorted(job.result().json()["deleted"] for job in jobs) == [False, True]
    assert api.get(f"/spaces/{space}", headers=a).status_code == 404
