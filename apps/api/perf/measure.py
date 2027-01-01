"""Measures the API against a large, made-up, local database.

    python perf/measure.py seed      fill an empty, migrated database
    python perf/measure.py run       print query plans and request times

Both read PINUS_DATABASE_URL and refuse anything but a local "pinus_perf".
"""

import asyncio
import os
import socket
import statistics
import subprocess
import sys
import time

import httpx
from sqlalchemy import text
from sqlalchemy.engine import make_url
from sqlalchemy.ext.asyncio import create_async_engine

from app.modules.auth.service import token_hash

TOKEN = "perf-access-token"
SEED = [
    # 2,000 couples. The first has 5,000 memories and the others 100 each.
    (
        "INSERT INTO users (id, display_name) SELECT md5('u'||n)::uuid, 'Person '||n"
        " FROM generate_series(1, 4000) n"
    ),
    "INSERT INTO spaces (id) SELECT md5('s'||n)::uuid FROM generate_series(1, 2000) n",
    (
        "INSERT INTO space_memberships (id, space_id, user_id, slot)"
        " SELECT md5('m'||n)::uuid, md5('s'||(n + 1) / 2)::uuid, md5('u'||n)::uuid,"
        " 2 - n % 2 FROM generate_series(1, 4000) n"
    ),
    (
        "INSERT INTO pairings (id, first_id, second_id, space_id)"
        " SELECT md5('p'||n)::uuid, least(a, b), greatest(a, b), md5('s'||n)::uuid FROM"
        " (SELECT n, md5('u'||(2 * n - 1))::uuid a, md5('u'||(2 * n))::uuid b"
        " FROM generate_series(1, 2000) n) pairs"
    ),
    (
        "INSERT INTO memories (id, space_id, author_id, body, latitude, longitude,"
        " created_at) SELECT md5('i'||s||'-'||n)::uuid, md5('s'||s)::uuid,"
        " md5('u'||(2 * s - n % 2))::uuid, repeat('A made-up memory. ', 5),"
        " CASE WHEN n % 2 = 0 THEN 10 + random() * 10 END,"
        " CASE WHEN n % 2 = 0 THEN 104 + random() * 5 END,"
        " now() - n * interval '3 hours' FROM generate_series(1, 2000) s,"
        " generate_series(1, CASE WHEN s = 1 THEN 5000 ELSE 100 END) n"
    ),
    (
        "INSERT INTO media_assets (id, space_id, uploaded_by, memory_id, declared_mime,"
        " declared_size, size, width, height, sort_order, expires_at, ready_at)"
        " SELECT md5('a'||id)::uuid, space_id, author_id, id, 'image/jpeg', 1, 1, 4, 3,"
        " 0, now(), now() FROM memories WHERE get_byte(uuid_send(id), 0) % 2 = 0"
    ),
    "ANALYZE",
]
PLANS = {
    "session": "SELECT * FROM auth_sessions WHERE access_hash = 'x'",
    "feed page": "SELECT * FROM memories WHERE space_id = md5('s1')::uuid"
    " AND deleted_at IS NULL ORDER BY created_at DESC, id DESC LIMIT 21",
    "map page": "SELECT * FROM memories WHERE space_id = md5('s1')::uuid"
    " AND deleted_at IS NULL AND latitude IS NOT NULL"
    " ORDER BY created_at DESC, id DESC LIMIT 501",
    "attachments": "SELECT * FROM media_assets WHERE detached_at IS NULL AND memory_id"
    " IN (SELECT id FROM memories WHERE space_id = md5('s1')::uuid"
    " ORDER BY created_at DESC LIMIT 21) ORDER BY sort_order",
}


def database() -> str:
    value = os.environ["PINUS_DATABASE_URL"]
    url = make_url(value)
    if url.host not in {"127.0.0.1", "localhost"} or url.database != "pinus_perf":
        raise SystemExit("Use a local database named pinus_perf")
    return value


async def seed() -> None:
    engine = create_async_engine(database())
    async with engine.begin() as db:
        for statement in SEED:
            await db.execute(text(statement))
        await db.execute(
            text(
                "INSERT INTO auth_sessions (id, user_id, access_hash, refresh_hash,"
                " access_expires_at, expires_at) VALUES (gen_random_uuid(),"
                " md5('u1')::uuid, :access, 'none',"
                " now() + interval '1 year', now() + interval '1 year')"
            ).bindparams(access=token_hash(TOKEN))
        )
    await engine.dispose()


async def plans() -> None:
    engine = create_async_engine(database())
    async with engine.connect() as db:
        for name, query in PLANS.items():
            rows = [
                row[0] for row in await db.execute(text(f"EXPLAIN (ANALYZE) {query}"))
            ]
            scans = [row.strip(" ->").split("  (")[0] for row in rows if "Scan" in row]
            print(f"{name}: {rows[-1].strip()}; {'; '.join(scans)}")
    await engine.dispose()


async def load(base: str) -> None:
    async with httpx.AsyncClient(
        base_url=base,
        headers={"Authorization": f"Bearer {TOKEN}"},
        limits=httpx.Limits(max_connections=20),
        timeout=30,
    ) as api:
        space = (await api.get("/pairing/current")).json()["space_id"]

        async def timed(path: str) -> float:
            start = time.perf_counter()
            (await api.get(path)).raise_for_status()
            return (time.perf_counter() - start) * 1000

        for path in ("/health", "/pairing/current", f"/spaces/{space}/items"):
            await timed(path)
            for clients in (1, 20):
                times: list[float] = []

                async def client(path=path, times=times, clients=clients) -> None:
                    for _ in range(200 // clients):
                        times.append(await timed(path))

                start = time.perf_counter()
                await asyncio.gather(*(client() for _ in range(clients)))
                rate = len(times) / (time.perf_counter() - start)
                cuts = statistics.quantiles(times, n=100)
                print(
                    f"{path.replace(space, '…')} with {clients}: median"
                    f" {cuts[49]:.0f} ms, p95 {cuts[94]:.0f} ms, {rate:.0f}/s"
                )
        start, cursor, pages, markers = time.perf_counter(), None, 0, 0
        while pages == 0 or cursor:
            page = (
                await api.get(
                    f"/spaces/{space}/map", params={"cursor": cursor} if cursor else {}
                )
            ).json()
            cursor, pages = page["next_cursor"], pages + 1
            markers += len(page["items"])
        elapsed = (time.perf_counter() - start) * 1000
        print(f"Whole map: {markers} markers, {pages} requests, {elapsed:.0f} ms")


def run() -> None:
    asyncio.run(plans())
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]
    # A process of its own, so that the load does not slow the server down.
    server = subprocess.Popen(
        [sys.executable, "-m", "uvicorn", "app.main:create_app", "--factory"]
        + ["--port", str(port), "--no-access-log", "--log-level", "warning"],
        env=os.environ
        | {"PINUS_DATABASE_URL": database(), "PINUS_GOOGLE_AUDIENCES": '["perf"]'},
    )
    base = f"http://127.0.0.1:{port}"
    try:
        for _ in range(100):
            try:
                httpx.get(f"{base}/ready").raise_for_status()
                break
            except httpx.HTTPError:
                time.sleep(0.1)
        asyncio.run(load(base))
    finally:
        server.terminate()
        server.wait(10)


if __name__ == "__main__":
    if sys.argv[1:] == ["seed"]:
        asyncio.run(seed())
    elif sys.argv[1:] == ["run"]:
        run()
    else:
        raise SystemExit(__doc__)
