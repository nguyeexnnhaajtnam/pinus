import base64
import binascii
from datetime import datetime
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Query, Request
from pydantic import BaseModel, ConfigDict, Field

from app.modules.auth.router import Actor, Database
from app.modules.content import service
from app.modules.content.models import Memory
from app.modules.media.models import MediaAsset

router = APIRouter(prefix="/spaces/{space_id}")
PageSize = Annotated[int, Query(ge=1, le=50)]
# Markers are small, and the app always loads all of them.
MapPageSize = Annotated[int, Query(ge=1, le=500)]
Cursor = Annotated[str | None, Query(max_length=140)]


class Location(BaseModel):
    model_config = ConfigDict(extra="forbid")
    latitude: float = Field(ge=-90, le=90, allow_inf_nan=False)
    longitude: float = Field(ge=-180, le=180, allow_inf_nan=False)
    place_name: str | None = Field(default=None, max_length=240)


class Components(BaseModel):
    model_config = ConfigDict(extra="forbid")
    body: str | None = Field(default=None, max_length=20_000)
    location: Location | None = None
    media_ids: list[UUID] = Field(default_factory=list, max_length=20)


class Edit(Components):
    version: int = Field(gt=0)


class Attachment(BaseModel):
    id: UUID
    mime_type: str
    width: int
    height: int
    duration: float | None


class Item(BaseModel):
    id: UUID
    created_by: UUID
    updated_by: UUID
    body: str | None
    location: Location | None
    version: int
    created_at: datetime
    updated_at: datetime
    media: list[Attachment]


class Marker(BaseModel):
    id: UUID
    location: Location
    thumbnail_id: UUID | None


class FeedPage(BaseModel):
    items: list[Item]
    next_cursor: str | None


class MapPage(BaseModel):
    items: list[Marker]
    next_cursor: str | None


def changes(body: Components) -> dict:
    payload = body.model_dump(exclude_unset=True, exclude={"version"})
    if "location" in payload:
        payload.update(
            payload.pop("location")
            or {"latitude": None, "longitude": None, "place_name": None}
        )
        payload.setdefault("place_name", None)
    return payload


def decode_cursor(value: str | None) -> tuple[datetime, UUID] | None:
    if value is None:
        return None
    try:
        timestamp, identifier = (
            base64.b64decode(value, altchars=b"-_", validate=True).decode().split("|")
        )
        date = datetime.fromisoformat(timestamp)
        if date.tzinfo is None:
            raise ValueError
        return date, UUID(identifier)
    except (ValueError, binascii.Error) as exc:
        raise service.InvalidContent from exc


def next_cursor(rows: list[Memory], limit: int) -> str | None:
    if len(rows) <= limit:
        return None
    last = rows[limit - 1]
    return base64.urlsafe_b64encode(
        f"{last.created_at.isoformat()}|{last.id}".encode()
    ).decode()


def location(row: Memory) -> Location | None:
    if row.latitude is None or row.longitude is None:
        return None
    return Location(
        latitude=row.latitude, longitude=row.longitude, place_name=row.place_name
    )


def item(row: Memory, media: list[MediaAsset]) -> Item:
    return Item(
        id=row.id,
        body=row.body,
        location=location(row),
        version=row.version,
        created_by=row.author_id,
        updated_by=row.editor_id or row.author_id,
        created_at=row.created_at,
        updated_at=row.updated_at,
        media=[
            Attachment(
                id=asset.id,
                mime_type=asset.mime_type,
                width=asset.width,
                height=asset.height,
                duration=asset.duration,
            )
            for asset in media
        ],
    )


@router.get("/items")
async def feed(
    space_id: UUID,
    db: Database,
    actor: Actor,
    limit: PageSize = 20,
    cursor: Cursor = None,
) -> FeedPage:
    rows, media = await service.page_bundle(
        db, space_id, actor, after=decode_cursor(cursor), limit=limit + 1
    )
    return FeedPage(
        items=[item(row, media.get(row.id, [])) for row in rows[:limit]],
        next_cursor=next_cursor(rows, limit),
    )


@router.get("/map")
async def map_projection(
    space_id: UUID,
    db: Database,
    actor: Actor,
    limit: MapPageSize = 500,
    cursor: Cursor = None,
) -> MapPage:
    rows, media = await service.page_bundle(
        db, space_id, actor, after=decode_cursor(cursor), limit=limit + 1, located=True
    )
    markers = [
        Marker(
            id=row.id,
            location=point,
            thumbnail_id=media[row.id][0].id if media.get(row.id) else None,
        )
        for row in rows[:limit]
        if (point := location(row)) is not None
    ]
    return MapPage(items=markers, next_cursor=next_cursor(rows, limit))


@router.get("/items/{memory_id}")
async def details(space_id: UUID, memory_id: UUID, db: Database, actor: Actor) -> Item:
    row, media = await service.detail_bundle(db, space_id, actor, memory_id)
    return item(row, media)


@router.post("/items", status_code=201)
async def publish(
    space_id: UUID, body: Components, db: Database, actor: Actor, request: Request
) -> Item:
    row, media = await service.publish_memory(
        db,
        space_id,
        actor,
        changes(body),
        maximum=request.app.state.settings.memory_max_attachments,
    )
    return item(row, media)


@router.patch("/items/{memory_id}")
async def edit(
    space_id: UUID,
    memory_id: UUID,
    body: Edit,
    db: Database,
    actor: Actor,
    request: Request,
) -> Item:
    row, media = await service.publish_memory(
        db,
        space_id,
        actor,
        changes(body),
        memory_id=memory_id,
        version=body.version,
        maximum=request.app.state.settings.memory_max_attachments,
    )
    return item(row, media)


@router.delete("/items/{memory_id}", status_code=204)
async def delete(
    space_id: UUID,
    memory_id: UUID,
    db: Database,
    actor: Actor,
    version: Annotated[int, Query(gt=0)],
) -> None:
    await service.delete_memory(db, space_id, actor, memory_id, version=version)
