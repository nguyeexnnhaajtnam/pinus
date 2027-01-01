import asyncio
import os
from datetime import UTC, datetime, timedelta
from uuid import uuid4

import pytest
from sqlalchemy import update
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine

from app.modules.auth.models import Session

URL = os.getenv("PINUS_TEST_DATABASE_URL")
pytestmark = pytest.mark.skipif(not URL, reason="requires disposable PostgreSQL")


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
        api.post(
            "/pairing/invitations/accept",
            headers=headers,
            json={"token": "x", "user_id": str(uuid4())},
        ).status_code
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
