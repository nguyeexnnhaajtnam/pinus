import io
import os
import subprocess
from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, datetime, timedelta
from uuid import UUID

import httpx
import imageio_ffmpeg
import pytest
from PIL import Image
from sqlalchemy import update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import async_sessionmaker
from test_pairing_integration import accept, issue
from test_phase2_integration import (
    actors,
    database,
)

from app.core.settings import Settings
from app.modules.content.models import Memory
from app.modules.media.cleanup import cleanup
from app.modules.media.models import MediaAsset
from app.modules.media.storage import Storage, StorageUnavailable

pytestmark = pytest.mark.skipif(
    not os.getenv("PINUS_TEST_DATABASE_URL"), reason="requires disposable PostgreSQL"
)
with_storage = pytest.mark.skipif(
    not os.getenv("PINUS_TEST_MEDIA_BUCKET"),
    reason="requires real disposable S3 storage",
)


def shared_space(fixture):
    api, _ = fixture
    (user_a, a, _), (user_b, b, _), (_, outsider, _) = actors(fixture, 3)
    result = accept(api, b, issue(api, a))
    assert result.status_code == 200, result.text
    space = result.json()["space_id"]
    return api, f"/spaces/{space}", (user_a, a), (user_b, b), outsider


def end_pair(api, a, b):
    pairing = api.get("/pairing/current", headers=a).json()
    root = f"/pairing/{pairing['id']}/unpair"
    token = api.post(root, headers=a).json()["unpair_id"]
    assert api.post(f"{root}/{token}/approve", headers=b).status_code == 200


def publish(api, root, actor, **components):
    response = api.post(f"{root}/items", headers=actor, json=components)
    assert response.status_code == 201, response.text
    return response.json()


def png(color):
    output = io.BytesIO()
    Image.new("RGB", (36, 24), color).save(output, "PNG")
    return output.getvalue()


def mp4(tmp_path):
    path = tmp_path / "clip.mp4"
    subprocess.run(
        [
            imageio_ffmpeg.get_ffmpeg_exe(),
            "-hide_banner",
            "-loglevel",
            "error",
            "-f",
            "lavfi",
            "-i",
            "color=c=blue:s=64x48:d=1:r=10",
            "-c:v",
            "libx264",
            "-pix_fmt",
            "yuv420p",
            str(path),
        ],
        check=True,
        timeout=15,
        capture_output=True,
    )
    return path.read_bytes()


def authorise(api, root, actor, mime, data):
    response = api.post(
        f"{root}/media/uploads",
        headers=actor,
        json={"mime_type": mime, "size": len(data)},
    )
    assert response.status_code == 201, response.text
    upload = response.json()
    response = httpx.put(upload["url"], headers=upload["headers"], content=data)
    assert response.is_success, response.text
    return upload


def finish(api, root, actor, upload):
    return api.post(f"{root}/media/uploads/{upload['id']}/complete", headers=actor)


def test_text_location_versions_feed_and_access(running_api):
    api, root, (first, a), (editor, b), outsider = shared_space(running_api)
    assert (
        api.post(f"{root}/items", headers=a, json={"body": " \t "}).status_code == 422
    )
    assert api.post(f"{root}/items", headers=a, json={}).status_code == 422
    for latitude in (91, "NaN", "Infinity"):
        assert (
            api.post(
                f"{root}/items",
                headers=a,
                json={"location": {"latitude": latitude, "longitude": 0}},
            ).status_code
            == 422
        )
    point = publish(api, root, b, location={"latitude": -90, "longitude": 180})
    note = publish(api, root, a, body="original")
    assert api.get(f"{root}/map", headers=b).json()["items"][0]["id"] == point["id"]
    assert api.get(f"{root}/items", headers=outsider).status_code == 404
    assert api.get(f"{root}/items/{note['id']}", headers=outsider).status_code == 404
    page = api.get(f"{root}/items", headers=a, params={"limit": 1}).json()
    assert [row["id"] for row in page["items"]] == [note["id"]]
    tail = api.get(
        f"{root}/items", headers=b, params={"limit": 1, "cursor": page["next_cursor"]}
    ).json()
    assert [row["id"] for row in tail["items"]] == [point["id"]]
    assert tail["next_cursor"] is None

    async def tie_timestamps(db):
        async with db.begin():
            await db.execute(
                update(Memory)
                .where(Memory.id.in_([UUID(note["id"]), UUID(point["id"])]))
                .values(created_at=datetime.now(UTC))
            )

    database(tie_timestamps)
    tied = api.get(f"{root}/items", headers=b, params={"limit": 1}).json()
    second_page = api.get(
        f"{root}/items",
        headers=b,
        params={
            "limit": 1,
            "cursor": tied["next_cursor"],
        },
    ).json()
    assert [tied["items"][0]["id"], second_page["items"][0]["id"]] == sorted(
        [point["id"], note["id"]], reverse=True
    )
    detail = f"{root}/items/{note['id']}"
    edited = api.patch(detail, headers=b, json={"version": 1, "body": "shared"}).json()
    assert edited["version"] == 2
    assert (edited["created_by"], edited["updated_by"]) == (str(first), str(editor))
    assert (
        api.patch(detail, headers=a, json={"version": 1, "body": "stale"}).status_code
        == 409
    )
    assert (
        api.patch(detail, headers=a, json={"version": 2, "body": None}).status_code
        == 422
    )
    assert (
        api.delete(
            f"{root}/items/{point['id']}", headers=a, params={"version": 1}
        ).status_code
        == 204
    )
    assert api.get(f"{root}/map", headers=b).json()["items"] == []
    assert api.get(f"{root}/items/{point['id']}", headers=b).status_code == 404
    assert api.get(detail, headers=a).json()["body"] == "shared"
    end_pair(api, a, b)
    assert api.get(detail, headers=b).status_code == 404
    assert api.get(detail, headers=a).status_code == 404


def test_content_races_and_postgres_guard(running_api):
    api, root, (author, a), (_, b), _ = shared_space(running_api)
    point = {"latitude": 4, "longitude": 5}
    mixed = publish(api, root, a, body="note", location=point)
    detail = f"{root}/items/{mixed['id']}"
    with ThreadPoolExecutor(2) as pool:
        jobs = [
            pool.submit(
                api.patch, detail, headers=a, json={"version": 1, "body": None}
            ),
            pool.submit(
                api.patch, detail, headers=b, json={"version": 1, "location": None}
            ),
        ]
        assert sorted(job.result().status_code for job in jobs) == [200, 409]
    assert (
        api.patch(
            detail, headers=b, json={"version": 2, "body": None, "location": None}
        ).status_code
        == 422
    )
    with ThreadPoolExecutor(2) as pool:
        jobs = [
            pool.submit(
                api.patch, detail, headers=a, json={"version": 2, "body": "change"}
            ),
            pool.submit(api.delete, detail, headers=b, params={"version": 2}),
        ]
        assert sorted(job.result().status_code for job in jobs) in (
            [200, 409],
            [204, 404],
        )

    async def direct_empty(db):
        with pytest.raises(IntegrityError, match="Memory must contain"):
            async with db.begin():
                db.add(
                    Memory(
                        space_id=UUID(root.split("/")[-1]),
                        author_id=author,
                        body=" \t ",
                    )
                )

    database(direct_empty)


@with_storage
def test_live_mixed_media_acceptance(running_api, tmp_path):
    api, root, (user_a, a), (user_b, b), outsider = shared_space(running_api)
    text = publish(api, root, a, body="first")
    image = authorise(api, root, b, "image/png", png("red").ljust(512, b"\x00"))
    different_headers = {**image["headers"], "Content-Type": "image/jpeg"}
    assert (
        httpx.put(
            image["url"],
            headers=different_headers,
            content=png("red").ljust(512, b"\x00"),
        ).status_code
        == 403
    )
    assert finish(api, root, a, image).status_code == 404
    assert finish(api, root, b, image).json() == {"id": image["id"]}
    # The staging upload remains replayable until expiry. It cannot change the sealed copy.
    replacement = png("blue").ljust(512, b"\x00")
    assert httpx.put(
        image["url"], headers=image["headers"], content=replacement
    ).is_success
    assert finish(api, root, b, image).json() == {"id": image["id"]}
    image_item = publish(api, root, b, media_ids=[image["id"]])
    video = authorise(api, root, a, "video/mp4", mp4(tmp_path))
    response = finish(api, root, a, video)
    assert response.status_code == 200, response.text
    video_item = publish(api, root, a, media_ids=[video["id"]])
    assert video_item["media"][0]["duration"] > 0
    extra = authorise(api, root, b, "image/png", png("green"))
    assert finish(api, root, b, extra).status_code == 200
    mixed = publish(
        api,
        root,
        b,
        body="place",
        location={"latitude": 1, "longitude": 2},
        media_ids=[extra["id"]],
    )
    assert (
        api.get(f"{root}/items", headers=a).json()
        == api.get(f"{root}/items", headers=b).json()
    )
    markers = api.get(f"{root}/map", headers=a).json()["items"]
    assert [(row["id"], row["thumbnail_id"]) for row in markers] == [
        (mixed["id"], extra["id"])
    ]
    edited = api.patch(
        f"{root}/items/{text['id']}", headers=b, json={"version": 1, "body": "edited"}
    ).json()
    assert (edited["created_by"], edited["updated_by"]) == (str(user_a), str(user_b))
    assert (
        api.patch(
            f"{root}/items/{text['id']}",
            headers=a,
            json={"version": 1, "body": "stale"},
        ).status_code
        == 409
    )
    path = f"{root}/media/{image['id']}/access"
    assert api.get(path, headers=outsider).status_code == 404
    signed = api.get(path, headers=a).json()["url"]
    assert httpx.get(signed.split("?")[0]).status_code in (401, 403)
    result = httpx.get(signed)
    assert result.status_code == 200
    with Image.open(io.BytesIO(result.content)) as thumbnail:
        r, g, blue = thumbnail.getpixel((0, 0))
        assert r > 200 and g < 50 and blue < 50
    video_access = api.get(
        f"{root}/media/{video['id']}/access", headers=b, params={"original": True}
    )
    assert (
        httpx.get(
            video_access.json()["url"], headers={"Range": "bytes=0-31"}
        ).status_code
        == 206
    )
    assert (
        api.delete(
            f"{root}/items/{mixed['id']}", headers=a, params={"version": 1}
        ).status_code
        == 204
    )
    assert api.get(f"{root}/map", headers=b).json()["items"] == []
    assert api.get(f"{root}/media/{extra['id']}/access", headers=b).status_code == 404
    assert api.get(f"{root}/items/{mixed['id']}", headers=b).status_code == 404
    end_pair(api, a, b)
    assert api.get(path, headers=b).status_code == 404
    assert api.get(f"{root}/items/{image_item['id']}", headers=a).status_code == 404

    async def preserved(db):
        memory = await db.get(Memory, UUID(image_item["id"]))
        asset = await db.get(MediaAsset, UUID(image["id"]))
        return memory.deleted_at, asset.memory_id

    assert database(preserved) == (None, UUID(image_item["id"]))


@with_storage
def test_media_rejection_and_attachment_concurrency(running_api):
    api, root, (_, a), (_, b), outsider = shared_space(running_api)
    for mime, size in [("text/plain", 1), ("image/png", 80 * 1024**2)]:
        assert (
            api.post(
                f"{root}/media/uploads",
                headers=a,
                json={"mime_type": mime, "size": size},
            ).status_code
            == 422
        )
    invalid = authorise(api, root, a, "image/png", b"not an image")
    assert finish(api, root, a, invalid).status_code == 422
    assert (
        api.post(
            f"{root}/items", headers=a, json={"media_ids": [invalid["id"]]}
        ).status_code
        == 422
    )
    first = authorise(api, root, a, "image/png", png("red"))
    second = authorise(api, root, a, "image/png", png("green"))
    ((_, partner, _),) = actors(running_api, 1)
    other_pair = accept(api, partner, issue(api, outsider)).json()
    other = f"/spaces/{other_pair['space_id']}"
    foreign = authorise(api, other, outsider, "image/png", png("blue"))
    for target, actor, asset in [
        (root, a, first),
        (root, a, second),
        (other, outsider, foreign),
    ]:
        assert finish(api, target, actor, asset).status_code == 200
    assert (
        api.post(
            f"{root}/items", headers=a, json={"media_ids": [foreign["id"]]}
        ).status_code
        == 422
    )
    memory = publish(api, root, a, media_ids=[first["id"], second["id"]])

    async def invalid_reference(db):
        with pytest.raises(IntegrityError, match="fk_media_memory_space"):
            async with db.begin():
                await db.execute(
                    update(MediaAsset)
                    .where(MediaAsset.id == UUID(foreign["id"]))
                    .values(memory_id=UUID(memory["id"]), sort_order=9)
                )

    database(invalid_reference)
    path = f"{root}/items/{memory['id']}"
    with ThreadPoolExecutor(2) as pool:
        jobs = [
            pool.submit(
                api.patch,
                path,
                headers=member,
                json={"version": 1, "media_ids": [asset["id"]]},
            )
            for member, asset in [(a, first), (b, second)]
        ]
        assert sorted(job.result().status_code for job in jobs) == [200, 409]
    kept = api.get(path, headers=b).json()["media"][0]["id"]
    removed = second["id"] if kept == first["id"] else first["id"]
    assert api.get(f"{root}/media/{removed}/access", headers=a).status_code == 404
    assert (
        api.patch(path, headers=b, json={"version": 2, "media_ids": []}).status_code
        == 422
    )

    expired = authorise(api, root, a, "image/png", png("yellow"))

    async def force_expiry(db):
        async with db.begin():
            await db.execute(
                update(MediaAsset)
                .where(MediaAsset.id == UUID(expired["id"]))
                .values(expires_at=datetime.now(UTC) - timedelta(hours=2))
            )

    database(force_expiry)
    assert finish(api, root, a, expired).status_code == 422

    storage = Storage(
        Settings(
            _env_file=None,
            environment="test",
            database_url=os.environ["PINUS_TEST_DATABASE_URL"],
            media_bucket=os.environ["PINUS_TEST_MEDIA_BUCKET"],
            media_endpoint=os.environ["PINUS_TEST_MEDIA_ENDPOINT"],
            media_access_key=os.environ["PINUS_TEST_MEDIA_ACCESS_KEY"],
            media_secret_key=os.environ["PINUS_TEST_MEDIA_SECRET_KEY"],
        )
    )

    async def cleanup_expired(db):
        return await cleanup(
            async_sessionmaker(db.bind), storage, now=datetime.now(UTC)
        )

    cleaned, failed = database(cleanup_expired)
    assert cleaned >= 1 and failed == 0
    assert httpx.get(storage.access(f"staging/{expired['id']}", 120)).status_code == 404
    retained = api.get(f"{root}/media/{kept}/access", headers=a).json()["url"]
    assert httpx.get(retained).status_code == 200


def test_cleanup_failure_is_retryable(running_api):
    _, root, (user, _), _, _ = shared_space(running_api)

    class StorageDouble:
        def __init__(self):
            self.fail = True
            self.deleted = []

        def delete(self, key):
            if self.fail:
                raise StorageUnavailable
            self.deleted.append(key)

    async def scenario(db):
        storage = StorageDouble()
        now = datetime.now(UTC)
        async with db.begin():
            asset = MediaAsset(
                space_id=UUID(root.split("/")[-1]),
                uploaded_by=user,
                declared_mime="image/png",
                declared_size=1,
                expires_at=now - timedelta(hours=2),
            )
            db.add(asset)
            await db.flush()
            identifier = asset.id
        sessions = async_sessionmaker(db.bind)
        assert (await cleanup(sessions, storage, now=now))[1] >= 1
        storage.fail = False
        assert (await cleanup(sessions, storage, now=now))[0] >= 1
        assert f"staging/{identifier}" in storage.deleted
        assert f"validated/{identifier}/original" in storage.deleted

    database(scenario)
