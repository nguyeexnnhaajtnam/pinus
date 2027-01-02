import asyncio
import os
from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, datetime, timedelta
from uuid import UUID, uuid4

import pytest
from sqlalchemy import select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession
from test_phase2_integration import actors, database

from app.modules.pairing.models import Pairing, PairInvitation

pytestmark = pytest.mark.skipif(
    not os.getenv("PINUS_TEST_DATABASE_URL"), reason="requires disposable PostgreSQL"
)


def issue(api, actor):
    response = api.post("/pairing/invitations", headers=actor)
    assert response.status_code == 201, response.text
    return response.json()


def accept(api, actor, invite):
    return api.post(
        "/pairing/invitations/accept", headers=actor, json={"token": invite["token"]}
    )


def test_pairing_unpair_and_same_partner_new_space(running_api):
    api, _ = running_api
    (_, a, _), (_, b, _), (_, c, _) = actors(running_api, 3)
    assert api.post("/spaces", headers=a).status_code in {404, 405}
    invite = issue(api, a)
    assert accept(api, a, invite).status_code == 404
    response = accept(api, b, invite)
    assert response.status_code == 200, response.text
    original = response.json()
    assert original["state"] == "ACTIVE"
    assert accept(api, b, invite).json()["id"] == original["id"]
    assert accept(api, c, invite).status_code == 404
    space = original["space_id"]
    path = f"/spaces/{space}"
    pair = f"/pairing/{original['id']}"
    members = api.get(f"{path}/members", headers=b).json()
    assert [member["display_name"] for member in members] == ["Pinus member"] * 2
    me = api.get("/me", headers=b).json()["id"]
    assert [m["user_id"] for m in members if m["is_me"]] == [me]
    assert api.get(f"{path}/members", headers=c).status_code == 404
    assert api.post(f"{path}/leave", headers=a).status_code == 404
    assert (
        api.post(
            f"{path}/items", headers=a, json={"body": "Private history"}
        ).status_code
        == 201
    )
    first = api.post(f"{pair}/unpair", headers=a).json()["unpair_id"]
    assert api.post(f"{pair}/unpair/{first}/approve", headers=a).status_code == 409
    assert api.get(path, headers=b).status_code == 200
    assert api.post(f"{pair}/unpair/{first}/cancel", headers=b).status_code == 409
    assert api.post(f"{pair}/unpair/{first}/cancel", headers=a).status_code == 200
    second = api.post(f"{pair}/unpair", headers=b).json()["unpair_id"]
    assert api.post(f"{pair}/unpair/{second}/cancel", headers=b).status_code == 200
    third = api.post(f"{pair}/unpair", headers=a).json()["unpair_id"]
    assert api.post(f"{pair}/unpair/{first}/approve", headers=b).status_code == 409
    with ThreadPoolExecutor(2) as pool:
        results = list(
            pool.map(
                lambda _: api.post(f"{pair}/unpair/{third}/approve", headers=b),
                range(2),
            )
        )
    assert sorted(result.status_code for result in results) == [200, 409]
    assert [
        api.get(f"{path}/items", headers=member).status_code for member in (a, b)
    ] == [404, 404]
    repeat = accept(api, b, issue(api, a)).json()
    assert repeat["state"] == "SPACE_SELECTION_REQUIRED"
    pending = f"/pairing/{repeat['id']}"
    assert api.get(f"{pending}/history", headers=a).json() == [space]
    assert api.get(f"{pending}/history", headers=c).status_code == 404
    assert (
        api.post(
            f"{pending}/space", headers=a, json={"restore_space_id": space}
        ).status_code
        == 403
    )
    assert (
        api.post(
            f"{pending}/space", headers=a, json={"restore_space_id": str(uuid4())}
        ).status_code
        == 404
    )
    assert api.post(f"{pending}/space", headers=a, json={}).json()["space_id"] is None
    new_space = api.post(f"{pending}/space", headers=b, json={}).json()["space_id"]
    assert new_space != space
    assert api.get(f"/spaces/{new_space}/items", headers=a).json()["items"] == []
    final_request = api.post(f"{pending}/unpair", headers=b).json()["unpair_id"]
    assert (
        api.post(f"{pending}/unpair/{final_request}/approve", headers=a).status_code
        == 200
    )
    different = accept(api, c, issue(api, a)).json()
    assert different["state"] == "ACTIVE"
    assert different["space_id"] not in {space, new_space}


def test_invitation_races_revocation_and_expiry(running_api):
    api, _ = running_api
    (_, a, _), (_, b, _), (_, c, _), (_, d, _) = actors(running_api, 4)
    revoked = issue(api, a)
    assert (
        api.delete(f"/pairing/invitations/{revoked['id']}", headers=a).status_code
        == 204
    )
    assert accept(api, b, revoked).status_code == 404
    expired = issue(api, a)

    async def expire(db):
        async with db.begin():
            await db.execute(
                update(PairInvitation)
                .where(PairInvitation.id == UUID(expired["id"]))
                .values(expires_at=datetime.now(UTC) - timedelta(seconds=1))
            )

    database(expire)
    assert accept(api, b, expired).status_code == 404
    first, second = issue(api, a), issue(api, c)
    with ThreadPoolExecutor(2) as pool:
        results = list(
            pool.map(lambda invitation: accept(api, b, invitation), (first, second))
        )
    assert sorted(response.status_code for response in results) == [200, 409]
    assert api.get("/pairing/current", headers=b).json()["state"] == "ACTIVE"
    assert accept(api, b, issue(api, d)).status_code == 409


def test_invitations_are_limited_per_person(running_api):
    api, _ = running_api
    (a_id, a, _), (_, b, _) = actors(running_api, 2)

    def revoke(invite):
        url = f"/pairing/invitations/{invite['id']}"
        assert api.delete(url, headers=a).status_code == 204

    for _ in range(4):
        revoke(issue(api, a))
    # Two requests for the last invitation cannot both get one.
    with ThreadPoolExecutor(2) as pool:
        replies = list(
            pool.map(lambda _: api.post("/pairing/invitations", headers=a), range(2))
        )
    assert sorted(reply.status_code for reply in replies) == [201, 409]
    revoke(next(reply.json() for reply in replies if reply.status_code == 201))
    limited = api.post("/pairing/invitations", headers=a)
    assert limited.status_code == 429
    assert limited.json()["error"]["code"] == "invitation_rate_limited"
    assert 0 < int(limited.headers["Retry-After"]) <= 900
    issue(api, b)

    async def age(db):
        async with db.begin():
            oldest = (
                select(PairInvitation.id)
                .where(PairInvitation.inviter_id == UUID(str(a_id)))
                .order_by(PairInvitation.expires_at)
                .limit(1)
            )
            await db.execute(
                update(PairInvitation)
                .where(PairInvitation.id == oldest.scalar_subquery())
                .values(expires_at=datetime.now(UTC) - timedelta(seconds=1))
            )

    database(age)
    revoke(issue(api, a))
    assert api.post("/pairing/invitations", headers=a).status_code == 429


def active_pair(one, two, **values):
    first, second = sorted((one, two))
    return Pairing(first_id=first, second_id=second, **values)


def test_database_allows_one_active_pairing_per_user(running_api):
    a, b, c, d = sorted(UUID(str(person[0])) for person in actors(running_api, 4))

    async def check(db):
        async def rejected(*pairs):
            with pytest.raises(IntegrityError, match="only one active pairing"):
                async with db.begin():
                    db.add_all(pairs)

        await rejected(active_pair(a, b), active_pair(b, c))
        ended, pair = uuid4(), uuid4()
        async with db.begin():
            db.add(active_pair(a, c, id=ended, ended_at=datetime.now(UTC)))
            db.add(active_pair(b, c, id=pair))
        # The shared user can sit in either column.
        for one, two in ((a, b), (b, d), (a, c), (c, d), (b, c)):
            await rejected(active_pair(one, two))
        with pytest.raises(IntegrityError, match="only one active pairing"):
            async with db.begin():
                await db.execute(
                    update(Pairing).where(Pairing.id == ended).values(ended_at=None)
                )
        async with db.begin():
            await db.execute(
                update(Pairing)
                .where(Pairing.id == pair)
                .values(ended_at=datetime.now(UTC))
            )
            db.add(active_pair(b, d))

    database(check)


def test_database_rejects_concurrent_pairings(running_api):
    a, b, c = (UUID(str(person[0])) for person in actors(running_api, 3))

    async def race(db):
        async with AsyncSession(db.bind) as other:
            db.add(active_pair(a, b))
            await db.flush()
            other.add(active_pair(b, c))
            second = asyncio.create_task(other.flush())
            await asyncio.sleep(0.3)
            assert not second.done()
            await db.commit()
            with pytest.raises(IntegrityError, match="only one active pairing"):
                await second

    database(race)
