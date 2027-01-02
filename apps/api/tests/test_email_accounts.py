import logging
import os
from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, datetime, timedelta
from unicodedata import normalize
from uuid import UUID, uuid4

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import func, select, update
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from test_phase2_integration import database
from test_social_auth import application, google, token

from app.core.settings import Settings
from app.modules.auth import accounts, passwords
from app.modules.auth.cleanup import cleanup
from app.modules.auth.models import (
    AccountEmail,
    ActionToken,
    ConsumedRefresh,
    GoogleExchange,
    Identity,
    Session,
)
from app.modules.auth.social import SignInLimiter
from app.modules.spaces.models import Membership

URL = os.getenv("PINUS_TEST_DATABASE_URL")
live = pytest.mark.skipif(not URL, reason="requires disposable PostgreSQL")
PASSWORD = "correct horse battery"


@pytest.fixture
def client(inbox):
    # TLS is mandatory in production, so the loopback inbox needs development.
    app = application(
        URL,
        environment="development",
        smtp_host="127.0.0.1",
        smtp_port=inbox.server_address[1],
        smtp_security="plain",
        smtp_sender="Pinus <no-reply@example.com>",
    )
    app.state.password_limiter = SignInLimiter(limit=1000)
    inbox.reject = False
    with TestClient(app) as test_client:
        yield test_client


@pytest.fixture
def email():
    return f"{uuid4().hex}@example.com"


def register(client, email, password=PASSWORD, name="An"):
    return client.post(
        "/auth/register",
        json={"email": email, "password": password, "displayName": name},
    )


def verify(client, request, code):
    return client.post(
        "/auth/email/verify",
        json={"requestToken": request["requestToken"], "code": code},
    )


def login(client, email, password=PASSWORD):
    return client.post("/auth/login", json={"email": email, "password": password})


def forgot(client, email):
    return client.post("/auth/password/forgot", json={"email": email})


def reset(client, request, code, password="a brand new password"):
    return client.post(
        "/auth/password/reset",
        json={
            "requestToken": request["requestToken"],
            "code": code,
            "password": password,
        },
    )


def bearer(pair):
    return {"Authorization": f"Bearer {pair['accessToken']}"}


def me(client, pair):
    return client.get("/me", headers=bearer(pair))


def create_account(client, inbox, email, password=PASSWORD):
    request = register(client, email, password).json()
    reply = verify(client, request, inbox.code(email))
    assert reply.status_code == 200, reply.text
    return reply.json()


def change(model, where, **values):
    async def run(db):
        async with db.begin():
            await db.execute(update(model).where(where).values(**values))

    database(run)


def count(model, *where):
    async def run(db):
        return await db.scalar(select(func.count()).select_from(model).where(*where))

    return database(run)


def error_code(response):
    return response.json()["error"]["code"]


def wait_out_resend(email):
    change(
        ActionToken,
        ActionToken.email == email,
        sent_at=datetime.now(UTC) - timedelta(minutes=2),
    )


# Rules that need no database


def test_email_normalization():
    assert (
        accounts.normalize_email("  An.Le+Pinus@Example.COM ")
        == "an.le+pinus@example.com"
    )
    for bad in ("", "an", "an@", "@example.com", "an@example", "a b@example.com"):
        with pytest.raises(ValueError):
            accounts.normalize_email(bad)


def test_password_policy_and_hashing():
    typed = "mật khẩu dài"
    assert passwords.acceptable(normalize("NFD", typed)) == normalize("NFC", typed)
    for bad in ("short", "x" * 257):
        with pytest.raises(ValueError):
            passwords.acceptable(bad)
    stored = passwords.hasher.hash(PASSWORD)
    assert stored.startswith("$argon2id$")
    assert stored != passwords.hasher.hash(PASSWORD)
    assert passwords._matches(stored, PASSWORD)
    assert not passwords._matches(stored, PASSWORD + " ")
    assert not passwords._matches(None, "no account has this password")


@pytest.mark.parametrize(
    "options",
    [
        {"smtp_host": "smtp.example.com"},
        {"smtp_host": "smtp.example.com", "smtp_sender": "a", "smtp_username": "u"},
        {
            "smtp_host": "smtp.example.com",
            "smtp_sender": "a",
            "smtp_security": "plain",
        },
        {
            "environment": "production",
            "smtp_host": "127.0.0.1",
            "smtp_sender": "a",
            "smtp_security": "plain",
        },
    ],
)
def test_unsafe_mail_settings_are_rejected(options):
    with pytest.raises(ValueError):
        Settings(
            _env_file=None,
            database_url="postgresql+asyncpg://test:test@127.0.0.1:1/pinus_test",
            **options,
        )


def test_email_routes_are_disabled_without_smtp():
    with TestClient(application()) as client:
        assert register(client, "a@example.com").status_code == 404
        assert login(client, "a@example.com").status_code == 404


# Registration and verification


@live
def test_registration_requires_verification_and_creates_no_space(client, inbox, email):
    reply = register(client, f"  {email.upper()} ", name="  An   Le ")
    assert reply.status_code == 202
    assert set(reply.json()) == {"requestToken", "codeExpiresIn", "resendAfter"}
    denied = login(client, email)
    assert denied.status_code == 401
    assert count(AccountEmail, AccountEmail.email == email) == 0

    code = inbox.code(email)
    pair = verify(client, reply.json(), code.lower()).json()
    profile = me(client, pair).json()
    assert profile["display_name"] == "An Le"
    assert profile["active_space_id"] is None
    assert client.get("/pairing/current", headers=bearer(pair)).json()["state"] == (
        "UNPAIRED"
    )
    assert count(Membership, Membership.user_id == UUID(profile["id"])) == 0

    assert me(client, login(client, email).json()).json()["id"] == profile["id"]
    assert verify(client, reply.json(), code).status_code == 400
    wrong = login(client, email, "not the password")
    assert (wrong.status_code, error_code(wrong)) == (401, error_code(denied))
    stranger = login(client, f"x{email}")
    assert (stranger.status_code, error_code(stranger)) == (401, error_code(denied))


@live
@pytest.mark.parametrize(
    "changes",
    [
        {"email": "not-an-address"},
        {"password": "short"},
        {"password": "x" * 257},
        {"displayName": "   "},
        {"displayName": "x" * 81},
        {"displayName": "a\u202eb"},
        {"user_id": str(uuid4())},
    ],
)
def test_registration_input_is_validated(client, email, changes):
    body = {"email": email, "password": PASSWORD, "displayName": "An"} | changes
    reply = client.post("/auth/register", json=body)
    assert reply.status_code == 422
    assert PASSWORD not in reply.text


@live
def test_existing_accounts_are_not_revealed(client, inbox, email):
    create_account(client, inbox, email)
    again = register(client, email, "an attacker's guess")
    fresh = register(client, f"x{email}")
    assert again.status_code == fresh.status_code == 202
    assert set(again.json()) == set(fresh.json())
    assert "already" in inbox.sent(email)[-1]["Subject"]
    assert verify(client, again.json(), "AAAAAAAA").status_code == 400
    assert login(client, email, "an attacker's guess").status_code == 401

    known, unknown = forgot(client, email), forgot(client, f"y{email}")
    assert known.status_code == unknown.status_code == 202
    assert set(known.json()) == set(unknown.json())
    assert inbox.sent(f"y{email}") == []
    assert error_code(reset(client, known.json(), "AAAAAAAA")) == error_code(
        reset(client, unknown.json(), "AAAAAAAA")
    )


@live
def test_another_registration_cannot_capture_an_address(client, inbox, email):
    mine = register(client, email).json()
    my_code = inbox.code(email)
    theirs = register(client, email, "attacker password").json()
    their_code = inbox.code(email)
    # Each code works only on the device that asked for it.
    assert verify(client, mine, their_code).status_code == 400
    assert verify(client, theirs, my_code).status_code == 400
    assert verify(client, mine, my_code).status_code == 200
    assert verify(client, theirs, their_code).status_code == 400
    assert login(client, email, "attacker password").status_code == 401
    assert login(client, email).status_code == 200
    assert (
        count(
            ActionToken,
            ActionToken.email == email,
            ActionToken.password_hash.is_not(None),
        )
        == 0
    )


@live
def test_concurrent_registration_creates_one_account(client, inbox, email):
    with ThreadPoolExecutor(4) as pool:
        replies = list(pool.map(lambda _: register(client, email), range(4)))
    assert [reply.status_code for reply in replies] == [202] * 4
    codes = [mail.get_content()[:8] for mail in inbox.sent(email)]
    assert len(set(codes)) == 4
    attempts = [(reply.json(), code) for reply in replies for code in codes]
    with ThreadPoolExecutor(4) as pool:
        results = list(pool.map(lambda pair: verify(client, *pair), attempts))
    assert sorted(result.status_code for result in results) == [200] + [400] * 15
    assert count(AccountEmail, AccountEmail.email == email) == 1


@live
def test_codes_expire_and_allow_few_attempts(client, inbox, email):
    request, code = register(client, email).json(), inbox.code(email)
    for _ in range(5):
        assert verify(client, request, "AAAAAAAA").status_code == 400
    assert verify(client, request, code).status_code == 400

    resend = {"requestToken": request["requestToken"]}
    early = client.post("/auth/email/resend", json=resend)
    assert (early.status_code, error_code(early)) == (429, "email_rate_limited")
    wait_out_resend(email)
    assert client.post("/auth/email/resend", json=resend).status_code == 202
    renewed = inbox.code(email)
    assert renewed != code
    assert verify(client, request, code).status_code == 400
    past = datetime.now(UTC) - timedelta(seconds=1)
    change(ActionToken, ActionToken.email == email, expires_at=past)
    assert verify(client, request, renewed).status_code == 400

    wait_out_resend(email)
    assert client.post("/auth/email/resend", json=resend).status_code == 202
    day_ago = datetime.now(UTC) - timedelta(days=1)
    change(ActionToken, ActionToken.email == email, created_at=day_ago)
    assert verify(client, request, inbox.code(email)).status_code == 400
    assert client.post("/auth/email/resend", json=resend).status_code == 400


@live
def test_messages_per_address_are_limited(client, inbox, email):
    assert [register(client, email).status_code for _ in range(6)] == [202] * 5 + [429]
    assert len(inbox.sent(email)) == 5
    # Recovery has its own allowance.
    assert forgot(client, email).status_code == 202


@live
def test_mail_failure_keeps_the_request_and_logs_no_address(
    client, inbox, email, caplog
):
    inbox.reject = True
    with caplog.at_level(logging.INFO):
        request = register(client, email).json()
    assert "Account email failed" in caplog.text
    assert email not in caplog.text and PASSWORD not in caplog.text
    inbox.reject = False
    wait_out_resend(email)
    reply = client.post(
        "/auth/email/resend", json={"requestToken": request["requestToken"]}
    )
    assert reply.status_code == 202
    assert verify(client, request, inbox.code(email)).status_code == 200


@live
def test_attempts_are_limited(client, inbox, email):
    client.app.state.password_limiter = SignInLimiter(limit=2)
    assert [login(client, email).status_code for _ in range(3)] == [401, 401, 429]
    client.app.state.sign_in_limiter = SignInLimiter(limit=1)
    assert [forgot(client, email).status_code for _ in range(2)] == [202, 429]


# Password recovery


@live
def test_reset_replaces_the_password_and_ends_sessions(client, inbox, email):
    first = create_account(client, inbox, email)
    second = login(client, email).json()
    request, code = forgot(client, email).json(), inbox.code(email)
    other = forgot(client, email).json()
    other_code = inbox.code(email)
    assert reset(client, request, code, "short").status_code == 422
    assert reset(client, request, code).status_code == 204
    for pair in (first, second):
        assert me(client, pair).status_code == 401
        refresh = {"refreshToken": pair["refreshToken"]}
        assert client.post("/auth/refresh", json=refresh).status_code == 401
    assert login(client, email).status_code == 401
    assert login(client, email, "a brand new password").status_code == 200
    assert reset(client, request, code).status_code == 400
    assert reset(client, other, other_code).status_code == 400


@live
def test_reset_is_redeemed_once(client, inbox, email):
    create_account(client, inbox, email)
    request, code = forgot(client, email).json(), inbox.code(email)
    choices = [f"new password {n}" for n in range(4)]
    with ThreadPoolExecutor(4) as pool:
        results = list(
            pool.map(lambda chosen: reset(client, request, code, chosen), choices)
        )
    assert sorted(result.status_code for result in results) == [204, 400, 400, 400]
    winner = choices[[result.status_code for result in results].index(204)]
    assert login(client, email, winner).status_code == 200


@live
def test_expired_reset_and_mixed_purposes_fail(client, inbox, email):
    create_account(client, inbox, email)
    request, code = forgot(client, email).json(), inbox.code(email)
    assert verify(client, request, code).status_code == 400
    past = datetime.now(UTC) - timedelta(seconds=1)
    change(ActionToken, ActionToken.email == email, expires_at=past)
    assert reset(client, request, code).status_code == 400
    assert login(client, email).status_code == 200


# Google and email together. Tokens here are signed with a test key.


def google_token(address, sub, **claims):
    values = {"email": address, "email_verified": True, "name": "An Le"} | claims
    return token(sub=sub, **values)


@live
def test_google_account_keeps_its_identity(client, inbox, email):
    sub = uuid4().hex
    first = google(client, google_token(email, sub)).json()
    profile = me(client, first).json()
    assert profile["display_name"] == "An Le"
    assert profile["active_space_id"] is None
    # A new address at Google changes neither the account nor its owner.
    moved = google(client, google_token(f"new{email}", sub)).json()
    assert me(client, moved).json()["id"] == profile["id"]

    # Email registration and recovery cannot take over the Google account.
    request = register(client, f"new{email}").json()
    assert "Google" in inbox.sent(f"new{email}")[-1]["Subject"]
    assert verify(client, request, "AAAAAAAA").status_code == 400
    recovery = forgot(client, f"new{email}").json()
    assert "Google" in inbox.sent(f"new{email}")[-1]["Subject"]
    assert reset(client, recovery, "AAAAAAAA").status_code == 400
    assert login(client, f"new{email}").status_code == 401


@live
def test_google_never_joins_a_password_account(client, inbox, email):
    owner = me(client, create_account(client, inbox, email)).json()["id"]
    sub = uuid4().hex
    reply = google(client, google_token(email, sub))
    assert (reply.status_code, error_code(reply)) == (409, "account_conflict")
    assert count(Identity, Identity.subject == sub) == 0
    assert me(client, login(client, email).json()).json()["id"] == owner


@live
def test_pending_registration_cannot_claim_a_google_account(client, inbox, email):
    request = register(client, email, "attacker password").json()
    code = inbox.code(email)
    pair = google(client, google_token(email, uuid4().hex)).json()
    assert verify(client, request, code).status_code == 400
    assert login(client, email, "attacker password").status_code == 401
    assert me(client, pair).status_code == 200


@live
@pytest.mark.parametrize(
    "claims", [{"email_verified": False}, {"email_verified": "true"}, {"email": 7}]
)
def test_unverified_google_address_reserves_nothing(client, inbox, email, claims):
    pair = google(client, google_token(email, uuid4().hex, **claims))
    assert pair.status_code == 200
    assert count(AccountEmail, AccountEmail.email == email) == 0
    create_account(client, inbox, email)


@live
def test_google_token_is_accepted_once(client, email):
    value = google_token(email, uuid4().hex)
    with ThreadPoolExecutor(4) as pool:
        replies = list(pool.map(lambda _: google(client, value), range(4)))
    assert sorted(reply.status_code for reply in replies) == [200, 401, 401, 401]


@live
def test_verification_and_google_race_to_one_owner(client, inbox, email):
    request, code = register(client, email).json(), inbox.code(email)
    value = google_token(email, uuid4().hex)
    with ThreadPoolExecutor(2) as pool:
        by_code = pool.submit(verify, client, request, code)
        by_google = pool.submit(google, client, value)
    outcome = (by_code.result().status_code, by_google.result().status_code)
    assert outcome in {(200, 409), (400, 200)}
    assert count(AccountEmail, AccountEmail.email == email) == 1


# Sessions


@live
def test_reused_refresh_token_ends_the_session(client, inbox, email):
    old = create_account(client, inbox, email)
    renew = {"refreshToken": old["refreshToken"]}
    with ThreadPoolExecutor(4) as pool:
        replies = list(
            pool.map(lambda _: client.post("/auth/refresh", json=renew), range(4))
        )
    assert sorted(reply.status_code for reply in replies) == [200, 401, 401, 401]
    current = next(r.json() for r in replies if r.status_code == 200)
    # A race just after rotation leaves the session usable.
    assert me(client, current).status_code == 200

    change(
        ConsumedRefresh,
        ConsumedRefresh.digest == accounts.token_hash(old["refreshToken"]),
        consumed_at=datetime.now(UTC) - timedelta(minutes=1),
    )
    assert client.post("/auth/refresh", json=renew).status_code == 401
    assert me(client, current).status_code == 401
    latest = {"refreshToken": current["refreshToken"]}
    assert client.post("/auth/refresh", json=latest).status_code == 401


@live
def test_cleanup_deletes_only_expired_records(client, inbox, email):
    pair = create_account(client, inbox, email)
    user = UUID(me(client, pair).json()["id"])
    expired = login(client, email).json()
    digest = accounts.token_hash(expired["accessToken"])
    past = datetime.now(UTC) - timedelta(days=2)
    change(Session, Session.access_hash == digest, expires_at=past)
    google(client, google_token(f"g{email}", uuid4().hex))
    change(GoogleExchange, GoogleExchange.digest.is_not(None), expires_at=past)
    register(client, f"x{email}")
    change(ActionToken, ActionToken.email == f"x{email}", created_at=past)

    async def run(_):
        engine = create_async_engine(URL)
        try:
            return await cleanup(async_sessionmaker(engine))
        finally:
            await engine.dispose()

    removed = database(run)
    assert all(removed[name] >= 1 for name in ("requests", "google_tokens", "sessions"))
    assert count(Session, Session.user_id == user) == 1
    assert me(client, pair).status_code == 200
