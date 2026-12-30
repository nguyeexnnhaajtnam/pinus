import os
import re
import secrets
import socket
import socketserver
import time
from email import message_from_bytes, policy
from threading import Thread
from uuid import uuid4

import httpx
import pytest
import uvicorn
from sqlalchemy.engine import make_url

from app.core.settings import Settings
from app.main import create_app


class Inbox(socketserver.ThreadingTCPServer):
    """A loopback SMTP server that keeps messages in memory."""

    daemon_threads = True

    class RequestHandlerClass(socketserver.StreamRequestHandler):
        def reply(self, text):
            self.wfile.write(f"{text}\r\n".encode())

        def handle(self):
            self.reply("220 test")
            while line := self.rfile.readline():
                command = line[:4].upper()
                if command == b"DATA":
                    self.reply("354 go ahead")
                    data = b""
                    while (line := self.rfile.readline()) != b".\r\n":
                        data += line
                    self.server.messages.append(
                        message_from_bytes(data, policy=policy.default)
                    )
                    self.reply("250 stored")
                elif command == b"QUIT":
                    self.reply("221 bye")
                    return
                elif self.server.reject and command == b"RCPT":
                    self.reply("550 rejected")
                else:
                    self.reply("250 ok")

    def __init__(self):
        super().__init__(("127.0.0.1", 0), self.RequestHandlerClass)
        self.messages, self.reject = [], False

    def sent(self, address):
        return [mail for mail in self.messages if mail["To"] == address]

    def code(self, address):
        body = self.sent(address)[-1].get_content()
        return re.match(r"[2-9A-Z]{8}", body).group()


@pytest.fixture(scope="module")
def inbox():
    with Inbox() as server:
        Thread(target=server.serve_forever, daemon=True).start()
        yield server
        server.shutdown()


@pytest.fixture(scope="module")
def running_api():
    url = make_url(os.environ["PINUS_TEST_DATABASE_URL"])
    assert url.drivername == "postgresql+asyncpg"
    assert url.host in {"127.0.0.1", "::1", "localhost"}
    assert url.database in {
        "pinus_phase1b",
        "pinus_phase2",
        "pinus_pairing",
        "pinus_auth",
    }
    credentials = {uuid4(): secrets.token_urlsafe(32) for _ in range(64)}
    config = Settings(
        _env_file=None,
        environment="test",
        database_url=url.render_as_string(hide_password=False),
        dev_credentials=credentials,
        media_bucket=os.getenv("PINUS_TEST_MEDIA_BUCKET"),
        media_endpoint=os.getenv("PINUS_TEST_MEDIA_ENDPOINT"),
        media_access_key=os.getenv("PINUS_TEST_MEDIA_ACCESS_KEY"),
        media_secret_key=os.getenv("PINUS_TEST_MEDIA_SECRET_KEY"),
    )
    if config.media_bucket:
        assert config.media_bucket.startswith("pinus-test-")
        assert config.media_endpoint and config.media_endpoint.host in {
            "127.0.0.1",
            "localhost",
        }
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
