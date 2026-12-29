from datetime import datetime
from uuid import UUID, uuid4

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    Index,
    func,
    text,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base


class MediaAsset(Base):
    """A reservation becomes an attachment after validation and publication."""

    __tablename__ = "media_assets"
    __table_args__ = (
        ForeignKeyConstraint(
            ["memory_id", "space_id"],
            ["memories.id", "memories.space_id"],
            name="fk_media_memory_space",
        ),
        CheckConstraint("declared_size > 0", name="ck_media_declared_size"),
        CheckConstraint(
            "ready_at IS NULL OR (width IS NOT NULL AND width > 0 "
            "AND height IS NOT NULL AND height > 0 AND size IS NOT NULL AND size > 0)",
            name="ck_media_ready_metadata",
        ),
        CheckConstraint(
            "memory_id IS NULL OR ready_at IS NOT NULL",
            name="ck_media_attachment_ready",
        ),
        CheckConstraint("sort_order >= 0", name="ck_media_sort_order"),
        Index(
            "uq_media_attachment_order",
            "memory_id",
            "sort_order",
            unique=True,
            postgresql_where=text("detached_at IS NULL"),
        ),
        Index("ix_media_cleanup", "expires_at", "staging_cleaned_at"),
    )

    id: Mapped[UUID] = mapped_column(primary_key=True, default=uuid4)
    space_id: Mapped[UUID] = mapped_column(ForeignKey("spaces.id"), index=True)
    uploaded_by: Mapped[UUID] = mapped_column(ForeignKey("users.id"))
    memory_id: Mapped[UUID | None]
    declared_mime: Mapped[str]
    declared_size: Mapped[int]
    size: Mapped[int | None]
    width: Mapped[int | None]
    height: Mapped[int | None]
    duration: Mapped[float | None]
    sort_order: Mapped[int | None]
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
    ready_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    detached_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    staging_cleaned_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))

    @property
    def staging_key(self) -> str:
        return f"staging/{self.id}"

    @property
    def original_key(self) -> str:
        return f"validated/{self.id}/original"

    @property
    def thumbnail_key(self) -> str:
        return f"validated/{self.id}/thumbnail.jpg"

    @property
    def mime_type(self) -> str:
        return "video/mp4" if self.declared_mime == "video/mp4" else "image/jpeg"
