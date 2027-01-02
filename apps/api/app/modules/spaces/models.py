from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import CheckConstraint, DateTime, ForeignKey, Index, String, func, text
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base


class User(Base):
    __tablename__ = "users"

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    display_name: Mapped[str | None] = mapped_column(String(80))
    # Set while a requested deletion can still be cancelled by signing in.
    erase_after: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    erased_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))

    __table_args__ = (
        Index(
            "ix_users_erase_after",
            "erase_after",
            postgresql_where=text("erase_after IS NOT NULL"),
        ),
    )


class Space(Base):
    __tablename__ = "spaces"

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
    deleted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    deletion_request_id: Mapped[UUID | None]


class Membership(Base):
    __tablename__ = "space_memberships"
    __table_args__ = (
        CheckConstraint("slot IN (1, 2)", name="ck_space_membership_slot"),
        Index(
            "uq_active_membership_user",
            "user_id",
            unique=True,
            postgresql_where=text("left_at IS NULL"),
        ),
        Index(
            "uq_active_membership_slot",
            "space_id",
            "slot",
            unique=True,
            postgresql_where=text("left_at IS NULL"),
        ),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    space_id: Mapped[UUID] = mapped_column(ForeignKey("spaces.id"), index=True)
    user_id: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    slot: Mapped[int]
    joined_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
    left_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    deletion_approved_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True)
    )
