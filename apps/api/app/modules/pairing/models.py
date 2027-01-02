from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import CheckConstraint, DateTime, ForeignKey, String
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base


class Pairing(Base):
    __tablename__ = "pairings"
    __table_args__ = (
        CheckConstraint("first_id < second_id", name="ck_pair_distinct_ordered"),
        CheckConstraint(
            "(unpair_id IS NULL) = (unpair_by IS NULL)",
            name="ck_unpair_request_complete",
        ),
        CheckConstraint(
            "(unpair_id IS NULL) = (unpair_at IS NULL)",
            name="ck_unpair_request_time",
        ),
        CheckConstraint(
            "unpair_by IS NULL OR unpair_by IN (first_id, second_id)",
            name="ck_unpair_request_member",
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    first_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"), index=True)
    second_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"), index=True)
    space_id: Mapped[UUID | None] = mapped_column(ForeignKey("spaces.id"), unique=True)
    first_new: Mapped[bool] = mapped_column(default=False, server_default="false")
    second_new: Mapped[bool] = mapped_column(default=False, server_default="false")
    ended_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    unpair_id: Mapped[UUID | None]
    unpair_by: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    unpair_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class PairInvitation(Base):
    __tablename__ = "pairing_invitations"

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    inviter_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"), index=True)
    token_hash: Mapped[str] = mapped_column(String(64), unique=True)
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    revoked_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    accepted_by: Mapped[UUID | None] = mapped_column(ForeignKey("users.id"))
    pairing_id: Mapped[UUID | None] = mapped_column(ForeignKey("pairings.id"))
