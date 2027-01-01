from datetime import datetime
from uuid import UUID

from fastapi import APIRouter
from pydantic import BaseModel

from app.modules.auth.router import Actor, Database
from app.modules.spaces import service as spaces

router = APIRouter()
UNNAMED = "Pinus member"


class SpaceRef(BaseModel):
    id: UUID


class Profile(BaseModel):
    id: UUID
    display_name: str
    avatar_ref: str | None = None
    active_space_id: UUID | None


class Member(BaseModel):
    user_id: UUID
    display_name: str
    is_me: bool
    joined_at: datetime


@router.get("/me")
async def me(db: Database, actor: Actor) -> Profile:
    return Profile(
        id=actor,
        display_name=await spaces.display_name(db, actor) or UNNAMED,
        active_space_id=await spaces.current_space_id(db, actor),
    )


@router.get("/spaces/current")
async def current(db: Database, actor: Actor) -> SpaceRef | None:
    space_id = await spaces.current_space_id(db, actor)
    return SpaceRef(id=space_id) if space_id is not None else None


@router.get("/spaces/{space_id}")
async def detail(space_id: UUID, db: Database, actor: Actor) -> SpaceRef:
    await spaces.space_members(db, space_id, actor)
    return SpaceRef(id=space_id)


@router.get("/spaces/{space_id}/members")
async def members(space_id: UUID, db: Database, actor: Actor) -> list[Member]:
    return [
        Member(
            user_id=row.user_id,
            display_name=name or UNNAMED,
            is_me=row.user_id == actor,
            joined_at=row.joined_at,
        )
        for row, name in await spaces.named_members(db, space_id, actor)
    ]
