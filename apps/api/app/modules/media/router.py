from datetime import datetime
from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, Request
from pydantic import BaseModel, ConfigDict, Field

from app.modules.auth.router import Actor, Database
from app.modules.media import service
from app.modules.media.storage import Storage, StorageUnavailable

router = APIRouter(prefix="/spaces/{space_id}/media")


def get_storage(request: Request) -> Storage:
    if request.app.state.storage is None:
        raise StorageUnavailable
    return request.app.state.storage


ObjectStorage = Annotated[Storage, Depends(get_storage)]


class UploadInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    mime_type: str = Field(max_length=60)
    size: int = Field(gt=0)


class UploadAuthorization(BaseModel):
    id: UUID
    url: str
    headers: dict[str, str]
    expires_at: datetime


class MediaRef(BaseModel):
    id: UUID


class Access(BaseModel):
    url: str
    expires_in: int


@router.post("/uploads", status_code=201)
async def reserve(
    space_id: UUID,
    body: UploadInput,
    db: Database,
    actor: Actor,
    storage: ObjectStorage,
    request: Request,
) -> UploadAuthorization:
    row, url = await service.reserve_upload(
        db,
        request.app.state.settings,
        storage,
        space_id,
        actor,
        body.mime_type,
        body.size,
    )
    return UploadAuthorization(
        id=row.id,
        url=url,
        expires_at=row.expires_at,
        headers={"Content-Type": body.mime_type, "Content-Length": str(body.size)},
    )


@router.post("/uploads/{media_id}/complete")
async def complete(
    space_id: UUID,
    media_id: UUID,
    db: Database,
    actor: Actor,
    storage: ObjectStorage,
    request: Request,
) -> MediaRef:
    async with request.app.state.media_processing_slots:
        row = await service.complete_upload(
            db, request.app.state.settings, storage, space_id, actor, media_id
        )
    return MediaRef(id=row.id)


@router.get("/{media_id}/access")
async def access(
    space_id: UUID,
    media_id: UUID,
    db: Database,
    actor: Actor,
    storage: ObjectStorage,
    original: bool = False,
) -> Access:
    url = await service.access_media(
        db, storage, space_id, actor, media_id, original=original
    )
    return Access(url=url, expires_in=service.ACCESS_SECONDS)
