from datetime import datetime
from uuid import UUID

from fastapi import APIRouter
from pydantic import BaseModel, ConfigDict, Field

from app.modules.auth.router import Actor, Database
from app.modules.invitations import service as invitations
from app.modules.spaces import service as spaces

router = APIRouter()


class SpaceRef(BaseModel):
    id: UUID


class CurrentSpace(SpaceRef):
    can_invite: bool


class CreateSpace(BaseModel):
    model_config = ConfigDict(extra="forbid")


class Profile(BaseModel):
    id: UUID
    display_name: str
    avatar_ref: str | None = None
    active_space_id: UUID | None


class Member(BaseModel):
    user_id: UUID
    joined_at: datetime


class InviteToken(BaseModel):
    model_config = ConfigDict(extra="forbid")
    token: str = Field(min_length=1, max_length=128)


class InvitationSummary(BaseModel):
    id: UUID
    expires_at: datetime


class InvitationIssued(InvitationSummary):
    token: str


class DeletionRequest(BaseModel):
    id: UUID | None
    approved_by: list[UUID]


class DeletionResult(BaseModel):
    deleted: bool


@router.get("/me")
async def me(db: Database, actor: Actor) -> Profile:
    return Profile(
        id=actor,
        display_name="Pinus member",
        active_space_id=await spaces.current_space_id(db, actor),
    )


@router.post("/spaces", status_code=201)
async def create(
    db: Database, actor: Actor, body: CreateSpace | None = None
) -> SpaceRef:
    return SpaceRef(id=await spaces.create_space(db, actor))


@router.get("/spaces/current")
async def current(db: Database, actor: Actor) -> CurrentSpace | None:
    state = await spaces.current_space_state(db, actor)
    return CurrentSpace(id=state[0], can_invite=state[1]) if state is not None else None


@router.get("/spaces/{space_id}")
async def detail(space_id: UUID, db: Database, actor: Actor) -> SpaceRef:
    await spaces.space_members(db, space_id, actor)
    return SpaceRef(id=space_id)


@router.get("/spaces/{space_id}/members")
async def members(space_id: UUID, db: Database, actor: Actor) -> list[Member]:
    return [
        Member(user_id=row.user_id, joined_at=row.joined_at)
        for row in await spaces.space_members(db, space_id, actor)
    ]


@router.post("/spaces/{space_id}/leave", status_code=204)
async def leave(space_id: UUID, db: Database, actor: Actor) -> None:
    await spaces.leave_space(db, space_id, actor)


@router.post("/spaces/{space_id}/invitations", status_code=201)
async def issue(space_id: UUID, db: Database, actor: Actor) -> InvitationIssued:
    return InvitationIssued(**await invitations.issue(db, space_id, actor))


@router.get("/spaces/{space_id}/invitation")
async def pending(
    space_id: UUID, db: Database, actor: Actor
) -> InvitationSummary | None:
    item = await invitations.pending_invitation(db, space_id, actor)
    return InvitationSummary(id=item.id, expires_at=item.expires_at) if item else None


@router.post("/invitations/accept")
async def accept(body: InviteToken, db: Database, actor: Actor) -> SpaceRef:
    return SpaceRef(id=await invitations.accept(db, body.token, actor))


@router.delete("/spaces/{space_id}/invitations/{invitation_id}", status_code=204)
async def revoke(
    space_id: UUID, invitation_id: UUID, db: Database, actor: Actor
) -> None:
    await invitations.revoke(db, space_id, actor, invitation_id)


@router.post("/spaces/{space_id}/deletion-request")
async def initiate(space_id: UUID, db: Database, actor: Actor) -> DeletionRequest:
    return DeletionRequest(
        **await spaces.deletion_request(db, space_id, actor, initiate=True)
    )


@router.get("/spaces/{space_id}/deletion-request")
async def status(space_id: UUID, db: Database, actor: Actor) -> DeletionRequest:
    return DeletionRequest(**await spaces.deletion_request(db, space_id, actor))


@router.post("/spaces/{space_id}/deletion-request/{request_id}/approve")
async def approve(
    space_id: UUID, request_id: UUID, db: Database, actor: Actor
) -> DeletionResult:
    return DeletionResult(
        deleted=await spaces.approve_space_deletion(db, space_id, actor, request_id)
    )


@router.delete("/spaces/{space_id}/deletion-request/{request_id}", status_code=204)
async def cancel(space_id: UUID, request_id: UUID, db: Database, actor: Actor) -> None:
    await spaces.deletion_request(db, space_id, actor, cancel_id=request_id)
