import json
import logging
import os
from threading import Event, Thread
from uuid import uuid4

import pytest
from fastapi.routing import APIRoute
from fastapi.testclient import TestClient
from test_pairing_integration import accept, issue
from test_phase2_integration import actors
from test_phase3_integration import (
    authorise,
    end_pair,
    finish,
    png,
    publish,
    shared_space,
    with_storage,
)

from app.core.settings import Settings
from app.main import MAX_BODY, create_app
from app.modules.media import service as media_service

with_database = pytest.mark.skipif(
    not os.getenv("PINUS_TEST_DATABASE_URL"), reason="requires disposable PostgreSQL"
)
PUBLIC = {
    "/health",
    "/ready",
    "/auth/dev/sign-in",
    "/auth/social/google",
    "/auth/social/apple",
    "/auth/register",
    "/auth/email/verify",
    "/auth/email/resend",
    "/auth/login",
    "/auth/password/forgot",
    "/auth/password/reset",
    "/auth/refresh",
}


def app(environment="test"):
    return create_app(
        Settings(
            _env_file=None,
            environment=environment,
            database_url="postgresql+asyncpg://pinus:pinus@127.0.0.1:1/none",
            google_audiences={"client"},
        )
    )


def routes():
    """Every operation the service offers, as method and path."""
    found = []

    def collect(router, prefix=""):
        for route in router.routes:
            if isinstance(route, APIRoute):
                found.extend((method, prefix + route.path) for method in route.methods)
            elif hasattr(route, "original_router"):
                collect(route.original_router, prefix + route.include_context.prefix)

    collect(app())
    return sorted(set(found))


def fill(path, **values):
    for name in ("space_id", "memory_id", "media_id", "pairing_id", "request_id"):
        path = path.replace(f"{{{name}}}", str(values.get(name) or uuid4()))
    while "{" in path:
        start, end = path.index("{"), path.index("}")
        path = path[:start] + str(uuid4()) + path[end + 1 :]
    return path


def test_only_sign_in_and_health_are_public():
    found = routes()
    assert len(found) > 25
    assert PUBLIC <= {path for _, path in found}
    with TestClient(app()) as client:
        for method, path in found:
            if path not in PUBLIC:
                response = client.request(method, fill(path))
                assert response.status_code == 401, (method, path)


def test_production_hides_the_api_description():
    for environment, status in (("production", 404), ("test", 200)):
        with TestClient(app(environment)) as client:
            assert client.get("/openapi.json").status_code == status
            assert client.get("/docs").status_code == status


def test_oversized_bodies_are_refused():
    with TestClient(app()) as client:
        body = b'{"refreshToken":"' + b"x" * MAX_BODY + b'"}'
        assert client.post("/auth/refresh", content=body).status_code == 413
        chunks = (b"x" * 1024 for _ in range(MAX_BODY // 1024 + 1))
        assert client.post("/auth/refresh", content=chunks).status_code == 413


def test_logs_describe_requests_without_their_values(caplog, monkeypatch):
    # Attached directly, since servers started by other tests stop propagation.
    logger = logging.getLogger("uvicorn.error")
    monkeypatch.setattr(logger, "propagate", False)
    monkeypatch.setattr(logger, "handlers", [caplog.handler])
    caplog.set_level(logging.INFO, logger=logger.name)
    service = app()

    @service.get("/fail/{secret}")
    async def fail(secret: str):
        raise RuntimeError(secret)

    with TestClient(service) as client:
        response = client.get("/fail/private-value?token=private-token")
        assert response.status_code == 500
        assert "private" not in response.text
    events = [
        json.loads(record.message)
        for record in caplog.records
        if record.message.startswith("{")
    ]
    failure, request = events[-2:]
    assert failure["event"] == "failure" and failure["error"] == "RuntimeError"
    assert any("test_security" in frame for frame in failure["at"])
    assert request["route"] == "/fail/{secret}" and request["ms"] >= 0
    assert request["request_id"] == failure["request_id"]
    assert "private" not in caplog.text


@with_database
def test_space_routes_reject_outsiders_and_former_members(running_api):
    api, root, (_, a), (_, b), outsider = shared_space(running_api)
    memory = publish(api, root, a, body="Private")
    space_id = root.rpartition("/")[2]
    bodies = {"POST": {"body": "x", "mime_type": "image/png", "size": 1}}

    def check(actor):
        tested = 0
        for method, path in routes():
            if not path.startswith("/spaces/{space_id}"):
                continue
            target = fill(path, space_id=space_id, memory_id=memory["id"])
            body = bodies.get(method)
            if path.endswith("/items") and method == "POST":
                body = {"body": "x"}
            elif path.endswith("/uploads"):
                body = {"mime_type": "image/png", "size": 1}
            elif method == "PATCH":
                body = {"version": 1, "body": "x"}
            response = api.request(
                method, target, headers=actor, json=body, params={"version": 1}
            )
            # Storage that is not configured answers before the Space is read.
            assert response.status_code in {404, 503}, (method, path, response.text)
            assert "Private" not in response.text
            tested += 1
        assert tested >= 8

    check(outsider)
    assert api.get(f"{root}/items/{memory['id']}", headers=b).json()["version"] == 1
    end_pair(api, a, b)
    check(a)
    check(b)


@with_database
def test_another_pair_cannot_reach_a_memory_through_its_own_space(running_api):
    api, root, (_, a), _, _ = shared_space(running_api)
    memory = publish(api, root, a, body="Private")
    (_, c, _), (_, d, _) = actors(running_api, 2)
    other = f"/spaces/{accept(api, d, issue(api, c)).json()['space_id']}"
    path = f"{other}/items/{memory['id']}"
    assert api.get(path, headers=c).status_code == 404
    edit = {"version": 1, "body": "x"}
    assert api.patch(path, headers=c, json=edit).status_code == 404
    assert api.delete(path, headers=c, params={"version": 1}).status_code == 404


@with_database
@with_storage
def test_processing_an_upload_leaves_the_space_usable(running_api, monkeypatch):
    api, root, (_, a), (_, b), _ = shared_space(running_api)
    upload = authorise(api, root, a, "image/png", png("red"))
    begun, proceed, results = Event(), Event(), []
    original = media_service.process

    def slow(*arguments):
        begun.set()
        assert proceed.wait(20)
        return original(*arguments)

    monkeypatch.setattr(media_service, "process", slow)
    worker = Thread(target=lambda: results.append(finish(api, root, a, upload)))
    worker.start()
    try:
        assert begun.wait(10)
        assert api.get(f"{root}/items", headers=b, timeout=3).status_code == 200
        reply = api.post(f"{root}/items", headers=b, json={"body": "Hi"}, timeout=3)
        assert reply.status_code == 201
        end_pair(api, a, b)
    finally:
        proceed.set()
        worker.join(20)
    # The pair ended meanwhile, so the file must not become usable.
    assert results[0].status_code == 404
