from datetime import datetime
from uuid import UUID

from fastapi import APIRouter
from pydantic import BaseModel, ConfigDict, Field

from app.modules.auth.router import Actor, Database
from app.modules.pairing import service
from app.modules.spaces.service import SpaceUnavailable

router = APIRouter(prefix="/pairing")


class Token(BaseModel):
    model_config = ConfigDict(extra="forbid")
    token: str = Field(min_length=1, max_length=128)


class Outcome(BaseModel):
    model_config = ConfigDict(extra="forbid")
    restore_space_id: UUID | None = None


class Status(BaseModel):
    state: str
    id: UUID | None = None
    space_id: UUID | None = None
    invitation_id: UUID | None = None
    invitation_expires_at: datetime | None = None
    partner_id: UUID | None = None
    unpair_id: UUID | None = None
    requested_by_me: bool = False
    can_leave_at: datetime | None = None
    partner_erased: bool = False
    selected_new: bool = False


class InvitationIssued(BaseModel):
    id: UUID
    token: str
    expires_at: datetime


def status(pair, actor) -> Status:
    state = (
        "ENDED"
        if pair.ended_at
        else "SPACE_SELECTION_REQUIRED"
        if pair.space_id is None
        else "UNPAIR_PENDING"
        if pair.unpair_id
        else "ACTIVE"
    )
    first = actor == pair.first_id
    return Status(
        state=state,
        id=pair.id,
        space_id=pair.space_id if not pair.ended_at else None,
        partner_id=pair.second_id if first else pair.first_id,
        unpair_id=pair.unpair_id,
        requested_by_me=actor == pair.unpair_by,
        can_leave_at=pair.unpair_at + service.LEAVE_AFTER if pair.unpair_at else None,
        selected_new=pair.first_new if first else pair.second_new,
    )


@router.get("/current")
async def current(db: Database, actor: Actor) -> Status:
    async with db.begin():
        pair = await service.current(db, actor)
        if pair:
            shown = status(pair, actor)
            shown.partner_erased = await service.partner_erased(db, pair, actor)
            return shown
        invite = await service.pending_invite(db, actor)
        if invite:
            return Status(
                state="INVITATION_PENDING",
                invitation_id=invite.id,
                invitation_expires_at=invite.expires_at,
            )
        return Status(state="UNPAIRED")


@router.post("/invitations", status_code=201)
async def issue(db: Database, actor: Actor) -> InvitationIssued:
    invitation, token = await service.issue(db, actor)
    return InvitationIssued(
        id=invitation.id, token=token, expires_at=invitation.expires_at
    )


@router.post("/invitations/accept")
async def accept(body: Token, db: Database, actor: Actor) -> Status:
    return status(await service.accept(db, actor, body.token), actor)


@router.delete("/invitations/{invitation_id}", status_code=204)
async def revoke(invitation_id: UUID, db: Database, actor: Actor) -> None:
    await service.revoke(db, actor, invitation_id)


@router.get("/{pair_id}/history")
async def history(pair_id: UUID, db: Database, actor: Actor) -> list[UUID]:
    async with db.begin():
        pair = await service.current(db, actor)
        if pair is None or pair.id != pair_id or pair.space_id is not None:
            raise SpaceUnavailable
        return await service.historical(db, pair)


@router.post("/{pair_id}/space")
async def choose(pair_id: UUID, body: Outcome, db: Database, actor: Actor) -> Status:
    return status(
        await service.choose(db, actor, pair_id, body.restore_space_id), actor
    )


@router.delete("/{pair_id}/selection")
async def cancel_selection(pair_id: UUID, db: Database, actor: Actor) -> Status:
    return status(await service.unpair(db, actor, pair_id, "cancel_selection"), actor)


@router.post("/{pair_id}/unpair")
async def request_unpair(pair_id: UUID, db: Database, actor: Actor) -> Status:
    return status(await service.unpair(db, actor, pair_id, "request"), actor)


@router.post("/{pair_id}/unpair/{request_id}/{action}")
async def resolve_unpair(
    pair_id: UUID, request_id: UUID, action: str, db: Database, actor: Actor
) -> Status:
    if action not in {"approve", "cancel", "leave"}:
        raise SpaceUnavailable
    return status(await service.unpair(db, actor, pair_id, action, request_id), actor)
