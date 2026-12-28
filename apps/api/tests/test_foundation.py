from types import SimpleNamespace
from unittest.mock import AsyncMock

import pytest
from fastapi.testclient import TestClient
from pydantic import ValidationError
from sqlalchemy.exc import OperationalError

from app.core.settings import Settings
from app.main import create_app


@pytest.fixture
def client():
    settings = Settings(
        _env_file=None,
        environment="test",
        database_url="postgresql+asyncpg://test:test@127.0.0.1:1/pinus_test",
    )
    with TestClient(create_app(settings)) as test_client:
        yield test_client


def test_startup_and_health(client):
    assert callable(client.app.state.sessions)
    response = client.get("/health")
    assert response.json() == {"status": "healthy"}
    assert (
        response.headers["X-Request-ID"]
        != client.get("/health").headers["X-Request-ID"]
    )


def test_invalid_configuration():
    with pytest.raises(ValidationError, match="PostgreSQL"):
        Settings(_env_file=None, database_url="sqlite:///invalid")


def test_development_credentials_are_rejected_in_production():
    with pytest.raises(ValidationError, match="forbidden in production"):
        Settings(
            _env_file=None,
            environment="production",
            database_url="postgresql+asyncpg://test:test@127.0.0.1:1/pinus_test",
            dev_credentials={"11111111-1111-4111-8111-111111111111": "x" * 32},
        )


def test_production_auth_fails_closed():
    settings = Settings(
        _env_file=None,
        environment="production",
        database_url="postgresql+asyncpg://test:test@127.0.0.1:1/pinus_test",
    )
    with TestClient(create_app(settings)) as client:
        assert (
            client.post("/auth/dev/sign-in", json={"credential": "x" * 32}).status_code
            == 404
        )
        assert (
            client.get("/me", headers={"Authorization": "Bearer opaque"}).status_code
            == 401
        )


@pytest.mark.parametrize("available", [True, False])
def test_readiness_and_session_cleanup(client, available):
    execute = AsyncMock()
    if not available:
        execute.side_effect = OperationalError(None, None, Exception("private detail"))
    context = AsyncMock()
    context.__aenter__.return_value = SimpleNamespace(execute=execute)
    client.app.state.sessions = lambda: context
    response = client.get("/ready")
    execute.assert_awaited_once()
    assert str(execute.call_args.args[0]) == "SELECT 1"
    context.__aexit__.assert_awaited_once()
    if available:
        assert response.json() == {"status": "ready"}
    else:
        assert response.status_code == 503
        assert response.json()["error"]["code"] == "database_unavailable"
        assert "private detail" not in response.text


def test_error_envelope(client):
    response = client.get("/unknown")
    assert response.status_code == 404
    assert response.json() == {
        "error": {
            "code": "http_error",
            "message": "Request failed",
            "request_id": response.headers["X-Request-ID"],
        }
    }
