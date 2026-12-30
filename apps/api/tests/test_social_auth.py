import os
from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, datetime, timedelta
from hashlib import sha256
from types import SimpleNamespace
from uuid import uuid4

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa
from fastapi.testclient import TestClient

from app.core.settings import Settings
from app.main import create_app
from app.modules.auth import router as auth_router
from app.modules.auth.social import IdentityVerifier, SignInLimiter, SignInRateLimited

KEY = rsa.generate_private_key(public_exponent=65537, key_size=2048)
OTHER_KEY = rsa.generate_private_key(public_exponent=65537, key_size=2048)
URL = os.getenv("PINUS_TEST_DATABASE_URL")
ISSUERS = {
    "google": "https://accounts.google.com",
    "apple": "https://appleid.apple.com",
}
NONCE = "raw-nonce"


class Keys:
    failure = None

    def get_signing_key_from_jwt(self, token):
        jwt.get_unverified_header(token)
        if self.failure:
            raise self.failure
        return SimpleNamespace(key=KEY.public_key()).key


def token(provider="google", key=KEY, algorithm="RS256", drop=(), **changes):
    now = datetime.now(UTC)
    claims = {
        "iss": ISSUERS[provider],
        "aud": f"pinus-{provider}",
        "sub": "subject",
        "jti": uuid4().hex,
        "iat": now,
        "exp": now + timedelta(minutes=5),
    }
    if provider == "apple":
        claims["nonce"] = sha256(NONCE.encode()).hexdigest()
    claims.update(changes)
    for name in drop:
        claims.pop(name)
    return jwt.encode(claims, key, algorithm=algorithm)


def application(database="postgresql+asyncpg://test:test@127.0.0.1:1/pinus_test", **kw):
    options = {"google_audiences": {"pinus-google"}, "apple_audiences": {"pinus-apple"}}
    app = create_app(
        Settings(
            _env_file=None,
            **({"environment": "production", "database_url": database} | options | kw),
        )
    )
    for provider in app.state.identity_verifiers:
        app.state.identity_verifiers[provider] = IdentityVerifier(
            provider, {f"pinus-{provider}"}, Keys()
        )
    app.state.sign_in_limiter = SignInLimiter(limit=1000)
    return app


@pytest.fixture
def client(monkeypatch):
    async def signed_in(db, provider, claims):
        return {"accessToken": provider, "refreshToken": claims.subject}

    monkeypatch.setattr(auth_router, "provider_sign_in", signed_in)
    with TestClient(application()) as test_client:
        yield test_client


def google(client, value):
    return client.post("/auth/social/google", json={"identityToken": value})


def apple(client, value, nonce=NONCE):
    return client.post(
        "/auth/social/apple", json={"identityToken": value, "rawNonce": nonce}
    )


def test_valid_tokens_resolve_the_verified_subject(client):
    assert google(client, token()).json() == {
        "version": 1,
        "accessToken": "google",
        "refreshToken": "subject",
    }
    assert google(client, token(iss="accounts.google.com")).status_code == 200
    assert apple(client, token("apple")).json()["accessToken"] == "apple"


@pytest.mark.parametrize(
    "value",
    [
        "not-a-token",
        token(key=OTHER_KEY),
        token(key="s" * 32, algorithm="HS256"),
        token(key=None, algorithm="none"),
        token(iss="https://attacker.example"),
        token(aud="another-app"),
        token(sub=" "),
        token(sub="x" * 256),
        token(exp=datetime.now(UTC) - timedelta(minutes=5)),
        token(iat=datetime.now(UTC) + timedelta(minutes=5)),
        *(token(drop=[name]) for name in ("iss", "aud", "sub", "iat", "exp")),
    ],
)
def test_untrusted_google_tokens_are_rejected(client, value):
    response = google(client, value)
    assert response.status_code == 401
    assert response.json()["error"]["code"] == "unauthorized"


def test_tokens_are_not_interchangeable_between_providers(client):
    assert apple(client, token()).status_code == 401
    assert google(client, token("apple")).status_code == 401


@pytest.mark.parametrize(
    ("value", "nonce"),
    [
        (token("apple"), "another-nonce"),
        (token("apple", drop=["nonce"]), NONCE),
        (token("apple", nonce=NONCE), NONCE),
        (token("apple", nonce=7), NONCE),
    ],
)
def test_apple_requires_the_bound_nonce(client, value, nonce):
    assert apple(client, value, nonce).status_code == 401


def test_client_asserted_identity_is_rejected(client):
    response = client.post(
        "/auth/social/google", json={"identityToken": token(), "email": "a@b.c"}
    )
    assert response.status_code == 422
    assert client.post("/auth/social/github", json={}).status_code == 404


@pytest.mark.parametrize(
    "failure", [jwt.PyJWKClientConnectionError("down"), ValueError("bad json")]
)
def test_provider_outage_is_retryable(client, failure):
    client.app.state.identity_verifiers["google"].keys.failure = failure
    response = google(client, token())
    assert response.status_code == 503
    assert "down" not in response.text


def test_unknown_signing_key_is_rejected(client):
    keys = client.app.state.identity_verifiers["google"].keys
    keys.failure = jwt.PyJWKClientError("no matching key")
    assert google(client, token()).status_code == 401


def test_attempts_are_limited_per_address(client):
    client.app.state.sign_in_limiter = SignInLimiter()
    assert [google(client, "bad").status_code for _ in range(11)] == [401] * 10 + [429]


def test_limiter_is_bounded_and_expires():
    limiter = SignInLimiter(limit=1, window=0, addresses=2)
    for address in ("a", "a", "b", "c"):
        limiter.check(address)
    assert list(limiter.attempts) == ["b", "c"]
    strict = SignInLimiter(limit=1)
    strict.check("a")
    strict.check("b")
    with pytest.raises(SignInRateLimited):
        strict.check("a")


def test_unconfigured_provider_is_disabled():
    with TestClient(application(apple_audiences=set())) as client:
        assert apple(client, token("apple")).status_code == 404


@pytest.mark.skipif(not URL, reason="requires disposable PostgreSQL")
def test_production_sign_in_reuses_one_user_and_full_session_lifecycle():
    with TestClient(application(URL)) as client:
        subject = uuid4().hex

        def sign_in(_=None):
            response = google(client, token(sub=subject))
            assert response.status_code == 200, response.text
            return response.json()

        def me(pair):
            return client.get(
                "/me", headers={"Authorization": f"Bearer {pair['accessToken']}"}
            )

        with ThreadPoolExecutor(6) as pool:
            pairs = list(pool.map(sign_in, range(6)))
        assert len({me(pair).json()["id"] for pair in pairs}) == 1

        same_subject = apple(client, token("apple", sub=subject)).json()
        assert me(same_subject).json()["id"] != me(pairs[0]).json()["id"]

        renewed = client.post(
            "/auth/refresh", json={"refreshToken": pairs[0]["refreshToken"]}
        ).json()
        assert me(pairs[0]).status_code == 401
        headers = {"Authorization": f"Bearer {renewed['accessToken']}"}
        assert client.post("/auth/sign-out", headers=headers).status_code == 204
        assert me(renewed).status_code == 401
