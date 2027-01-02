"""Leaving a Space alone after the wait, and deleting an account."""

import asyncio
import os
from datetime import UTC, datetime, timedelta
from uuid import UUID

import pytest
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from test_email_accounts import (
    PASSWORD,
    bearer,
    change,
    client,  # noqa: F401 - fixture
    count,
    create_account,
    email,  # noqa: F401 - fixture
    forgot,
    login,
)
from test_phase2_integration import actors, database
from test_phase3_integration import end_pair, shared_space

from app.modules.auth.cleanup import cleanup
from app.modules.auth.models import AccountEmail, ActionToken, Identity, Session
from app.modules.content.models import Memory
from app.modules.media.cleanup import purge_closed
from app.modules.media.models import MediaAsset
from app.modules.media.storage import StorageUnavailable
from app.modules.pairing.models import Pairing, PairInvitation
from app.modules.pairing.service import lock_users
from app.modules.spaces.models import Membership, Space, User

pytestmark = pytest.mark.skipif(
    not os.getenv("PINUS_TEST_DATABASE_URL"), reason="requires disposable PostgreSQL"
)


def read(query):
    async def run(db):
        return await db.scalar(query)

    return database(run)


def current(api, who):
    return api.get("/pairing/current", headers=who).json()


def my_id(api, who):
    return UUID(api.get("/me", headers=who).json()["id"])


def run_cleanup():
    async def run(_):
        engine = create_async_engine(os.environ["PINUS_TEST_DATABASE_URL"])
        try:
            return await cleanup(async_sessionmaker(engine))
        finally:
            await engine.dispose()

    return database(run)


def erase(user_id):
    change(User, User.id == user_id, erase_after=datetime.now(UTC))
    run_cleanup()


def pair_up(api, a, b):
    token = api.post("/pairing/invitations", headers=a).json()["token"]
    reply = api.post("/pairing/invitations/accept", headers=b, json={"token": token})
    assert reply.status_code == 200, reply.text
    return reply.json()


def test_the_requester_can_leave_alone_after_the_wait(running_api):
    api, _ = running_api
    (_, a, _), (_, b, _) = actors(running_api, 2)
    pair = pair_up(api, a, b)
    path, items = f"/pairing/{pair['id']}", f"/spaces/{pair['space_id']}/items"
    opened = api.post(f"{path}/unpair", headers=a).json()
    request = f"{path}/unpair/{opened['unpair_id']}"
    wait = datetime.fromisoformat(opened["can_leave_at"]) - datetime.now(UTC)
    assert timedelta(days=13) < wait <= timedelta(days=14)
    # Asking again does not move the date, and the partner sees it as well.
    assert (
        api.post(f"{path}/unpair", headers=b).json()["unpair_id"]
        == (opened["unpair_id"])
    )
    assert current(api, b)["can_leave_at"] == opened["can_leave_at"]
    assert api.post(f"{request}/leave", headers=a).status_code == 409
    # The partner cannot hold the requester back or use the wait themselves.
    assert api.post(f"{request}/reject", headers=b).status_code == 404

    change(
        Pairing,
        Pairing.id == UUID(pair["id"]),
        unpair_at=datetime.now(UTC) - timedelta(days=14),
    )
    assert api.post(f"{request}/leave", headers=b).status_code == 409
    assert api.get(items, headers=b).status_code == 200
    assert api.post(f"{request}/leave", headers=a).json()["state"] == "ENDED"
    for member in (a, b):
        assert api.get(items, headers=member).status_code == 404
        assert current(api, member)["state"] == "UNPAIRED"


def test_cancelling_starts_the_wait_again(running_api):
    api, _ = running_api
    (_, a, _), (_, b, _) = actors(running_api, 2)
    pair = pair_up(api, a, b)
    path = f"/pairing/{pair['id']}"
    first = api.post(f"{path}/unpair", headers=a).json()["unpair_id"]
    change(
        Pairing,
        Pairing.id == UUID(pair["id"]),
        unpair_at=datetime.now(UTC) - timedelta(days=20),
    )
    assert api.post(f"{path}/unpair/{first}/cancel", headers=a).json()["state"] == (
        "ACTIVE"
    )
    second = api.post(f"{path}/unpair", headers=a).json()["unpair_id"]
    for request in (first, second):
        reply = api.post(f"{path}/unpair/{request}/leave", headers=a)
        assert reply.status_code == 409


def test_saving_a_memory_does_not_wait_for_locked_users(running_api):
    api, space, (_, a), _, _ = shared_space(running_api)
    person = my_id(api, a)

    async def run(db):
        async with db.begin():
            await lock_users(db, person)
            # Unpairing asks for the Space next, which saving holds.
            save = asyncio.to_thread(
                api.post, f"{space}/items", headers=a, json={"body": "Together"}
            )
            return (await save).status_code

    # The client gives up after five seconds if the two wait for each other.
    assert database(run) == 201


def test_signing_in_cancels_a_deletion(client, inbox, email):  # noqa: F811
    pair = create_account(client, inbox, email)
    person = my_id(client, bearer(pair))
    second = login(client, email).json()
    reply = client.delete("/auth/account", headers=bearer(pair))
    assert reply.status_code == 200, reply.text
    after = datetime.fromisoformat(reply.json()["eraseAfter"])
    assert timedelta(days=29) < after - datetime.now(UTC) <= timedelta(days=30)
    for session in (pair, second):
        assert client.get("/me", headers=bearer(session)).status_code == 401
        refreshed = client.post(
            "/auth/refresh", json={"refreshToken": session["refreshToken"]}
        )
        assert refreshed.status_code == 401
    message = inbox.sent(email)[-1]
    assert message["Subject"] == "Your Pinus account will be deleted"
    assert str(after.year) in message.get_content()

    # A wrong password or the daily cleanup changes nothing.
    assert login(client, email, "not the password").status_code == 401
    run_cleanup()
    waiting = select(User.erase_after).where(User.id == person)
    assert read(waiting) is not None
    back = login(client, email)
    assert back.status_code == 200
    assert read(waiting) is None
    assert client.get("/me", headers=bearer(back.json())).json()["display_name"] == "An"


def test_erasing_an_account_keeps_the_partners_space(client, inbox, email):  # noqa: F811
    a = create_account(client, inbox, email)
    b = create_account(client, inbox, f"partner-{email}")
    gone, left = bearer(a), bearer(b)
    pair = pair_up(client, gone, left)
    space = f"/spaces/{pair['space_id']}"
    reply = client.post(f"{space}/items", headers=gone, json={"body": "Our lake"})
    memory = reply.json()["id"]
    person = my_id(client, gone)
    forgot(client, email)
    client.delete("/auth/account", headers=gone)
    # Nothing changes for the partner during the wait.
    names = [
        m["display_name"] for m in client.get(f"{space}/members", headers=left).json()
    ]
    assert names == ["An", "An"]
    assert current(client, left)["partner_erased"] is False

    erase(person)
    for model, column in (
        (Identity, Identity.user_id),
        (AccountEmail, AccountEmail.user_id),
        (Session, Session.user_id),
    ):
        assert count(model, column == person) == 0
    assert count(ActionToken, ActionToken.email == email) == 0
    assert count(User, User.id == person, User.display_name.is_(None)) == 1
    assert login(client, email).status_code == 401

    members = client.get(f"{space}/members", headers=left).json()
    assert {m["user_id"]: m["display_name"] for m in members}[str(person)] == (
        "Former member"
    )
    assert client.get(f"{space}/items/{memory}", headers=left).json()["body"] == (
        "Our lake"
    )
    shown = current(client, left)
    assert (shown["state"], shown["partner_erased"]) == ("ACTIVE", True)
    # Nobody is left to agree, so leaving needs no wait.
    ended = client.post(f"/pairing/{pair['id']}/unpair", headers=left)
    assert ended.json()["state"] == "ENDED"
    assert client.get(f"{space}/items", headers=left).status_code == 404

    # The address is free for a new and empty account.
    again = bearer(create_account(client, inbox, email, PASSWORD))
    assert my_id(client, again) != person
    assert current(client, again)["state"] == "UNPAIRED"


def test_the_space_closes_when_both_accounts_are_erased(running_api):
    api, _ = running_api
    (_, a, _), (_, b, _) = actors(running_api, 2)
    people = [my_id(api, who) for who in (a, b)]
    pair = UUID(pair_up(api, a, b)["id"])
    ended = select(Pairing.ended_at).where(Pairing.id == pair)
    erase(people[0])
    assert read(ended) is None
    erase(people[1])
    assert read(ended) is not None
    assert (
        count(Membership, Membership.user_id.in_(people), Membership.left_at.is_(None))
        == 0
    )


def test_erasing_ends_an_unopened_pairing_and_invitations(running_api):
    api, _ = running_api
    (_, a, _), (_, b, _), (_, c, _) = actors(running_api, 3)
    first = pair_up(api, a, b)
    opened = api.post(f"/pairing/{first['id']}/unpair", headers=a).json()
    api.post(f"/pairing/{first['id']}/unpair/{opened['unpair_id']}/approve", headers=b)
    assert pair_up(api, a, b)["state"] == "SPACE_SELECTION_REQUIRED"
    erase(my_id(api, a))
    assert current(api, b)["state"] == "UNPAIRED"

    person = my_id(api, c)
    token = api.post("/pairing/invitations", headers=c).json()["token"]
    assert api.delete("/auth/account", headers=c).status_code == 200
    reply = api.post("/pairing/invitations/accept", headers=b, json={"token": token})
    assert reply.status_code == 404
    erase(person)
    assert count(PairInvitation, PairInvitation.inviter_id == person) == 0


class StorageDouble:
    def __init__(self):
        self.fail = False
        self.deleted = []

    def delete(self, key):
        if self.fail:
            raise StorageUnavailable
        self.deleted.append(key)


def closed_space(running_api, age):
    """A pair whose Space, holding one photo, one note, and one upload, closed."""
    api, root, (user, a), (_, b), _ = shared_space(running_api)
    space = UUID(root.split("/")[-1])
    now = datetime.now(UTC)

    async def fill(db):
        async with db.begin():
            photo = Memory(space_id=space, author_id=user)
            db.add_all([photo, Memory(space_id=space, author_id=user, body="Note")])
            await db.flush()
            details = {
                "space_id": space,
                "uploaded_by": user,
                "declared_mime": "image/png",
                "declared_size": 1,
                "expires_at": now + timedelta(hours=1),
            }
            attached = MediaAsset(
                **details,
                memory_id=photo.id,
                ready_at=now,
                size=1,
                width=1,
                height=1,
                sort_order=0,
            )
            db.add_all([attached, MediaAsset(**details)])
            await db.flush()
            return attached.id

    photo = database(fill)
    end_pair(api, a, b)
    change(Space, Space.id == space, deleted_at=now - age)
    change(Pairing, Pairing.space_id == space, ended_at=now - age)
    return api, a, b, space, photo


def kept(space):
    return tuple(
        read(select(func.count()).select_from(model).where(model.space_id == space))
        for model in (Memory, MediaAsset)
    )


def run_purge(storage):
    async def run(db):
        return await purge_closed(
            async_sessionmaker(db.bind), storage, now=datetime.now(UTC)
        )

    return database(run)


def test_closed_spaces_are_emptied_after_two_weeks(running_api):
    recent = closed_space(running_api, timedelta(days=13, hours=23))
    due = closed_space(running_api, timedelta(days=14))
    _, active, *_ = shared_space(running_api)
    storage = StorageDouble()
    # Nothing is forgotten when a file cannot be deleted.
    storage.fail = True
    assert run_purge(storage)[1] >= 1
    assert kept(due[3]) == (2, 2)

    storage.fail = False
    assert run_purge(storage)[1] == 0
    assert kept(due[3]) == (0, 0)
    assert f"validated/{due[4]}/original" in storage.deleted
    assert f"validated/{due[4]}/thumbnail.jpg" in storage.deleted
    assert kept(recent[3]) == (2, 2)
    assert not any(str(recent[4]) in key for key in storage.deleted)
    assert (
        read(select(Space.deleted_at).where(Space.id == UUID(active.split("/")[-1])))
        is None
    )

    # A pair is asked about an old Space only while its memories still exist.
    api, a, b, *_ = recent
    assert pair_up(api, a, b)["state"] == "SPACE_SELECTION_REQUIRED"
    api, a, b, *_ = due
    assert pair_up(api, a, b)["state"] == "ACTIVE"
