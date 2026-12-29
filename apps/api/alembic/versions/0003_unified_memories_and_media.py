"""unified memories and media"""

import sqlalchemy as sa

from alembic import op

revision = "0003"
down_revision = "0002"
branch_labels = None
depends_on = None


def upgrade():
    op.add_column("memories", sa.Column("editor_id", sa.Uuid(), nullable=True))
    op.add_column(
        "memories",
        sa.Column("version", sa.Integer(), server_default="1", nullable=False),
    )
    op.add_column("memories", sa.Column("place_name", sa.Text(), nullable=True))
    op.create_index(
        "ix_memory_feed", "memories", ["space_id", "created_at", "id"], unique=False
    )
    op.create_unique_constraint("uq_memory_id_space", "memories", ["id", "space_id"])
    op.create_foreign_key(
        "fk_memory_editor", "memories", "users", ["editor_id"], ["id"]
    )
    op.create_check_constraint("ck_memory_version", "memories", "version > 0")
    op.drop_constraint("ck_memory_has_content", "memories", type_="check")
    op.create_table(
        "media_assets",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("space_id", sa.Uuid(), nullable=False),
        sa.Column("uploaded_by", sa.Uuid(), nullable=False),
        sa.Column("memory_id", sa.Uuid(), nullable=True),
        sa.Column("declared_mime", sa.String(), nullable=False),
        sa.Column("declared_size", sa.Integer(), nullable=False),
        sa.Column("size", sa.Integer(), nullable=True),
        sa.Column("width", sa.Integer(), nullable=True),
        sa.Column("height", sa.Integer(), nullable=True),
        sa.Column("duration", sa.Double(), nullable=True),
        sa.Column("sort_order", sa.Integer(), nullable=True),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.Column("ready_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("detached_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("staging_cleaned_at", sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint("declared_size > 0", name="ck_media_declared_size"),
        sa.CheckConstraint(
            "memory_id IS NULL OR ready_at IS NOT NULL",
            name="ck_media_attachment_ready",
        ),
        sa.CheckConstraint(
            "ready_at IS NULL OR (width IS NOT NULL AND width > 0 AND height IS NOT NULL AND height > 0 AND size IS NOT NULL AND size > 0)",
            name="ck_media_ready_metadata",
        ),
        sa.CheckConstraint("sort_order >= 0", name="ck_media_sort_order"),
        sa.ForeignKeyConstraint(
            ["memory_id", "space_id"],
            ["memories.id", "memories.space_id"],
            name="fk_media_memory_space",
        ),
        sa.ForeignKeyConstraint(
            ["space_id"],
            ["spaces.id"],
        ),
        sa.ForeignKeyConstraint(
            ["uploaded_by"],
            ["users.id"],
        ),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        op.f("ix_media_assets_space_id"), "media_assets", ["space_id"], unique=False
    )
    op.create_index(
        "ix_media_cleanup",
        "media_assets",
        ["expires_at", "staging_cleaned_at"],
        unique=False,
    )
    op.create_index(
        "uq_media_attachment_order",
        "media_assets",
        ["memory_id", "sort_order"],
        unique=True,
        postgresql_where=sa.text("detached_at IS NULL"),
    )
    op.execute("""
        CREATE FUNCTION pinus_check_memory_content(target uuid) RETURNS void
        LANGUAGE plpgsql AS $$
        BEGIN
            PERFORM 1 FROM memories WHERE id = target FOR UPDATE;
            IF EXISTS (
                SELECT FROM memories m
                WHERE m.id = target AND m.deleted_at IS NULL
                  AND coalesce(m.body, '') !~ '[^[:space:]]'
                  AND m.latitude IS NULL
                  AND NOT EXISTS (
                      SELECT FROM media_assets a
                      WHERE a.memory_id = m.id AND a.ready_at IS NOT NULL
                        AND a.detached_at IS NULL
                  )
            ) THEN
                RAISE EXCEPTION 'Memory must contain a valid component'
                    USING ERRCODE = '23514', CONSTRAINT = 'ck_memory_has_content';
            END IF;
        END;
        $$
    """)
    op.execute("""
        CREATE FUNCTION pinus_enforce_memory_content() RETURNS trigger
        LANGUAGE plpgsql AS $$
        BEGIN
            IF TG_TABLE_NAME = 'memories' THEN
                PERFORM pinus_check_memory_content(NEW.id);
            ELSE
                IF TG_OP <> 'DELETE' THEN
                    PERFORM pinus_check_memory_content(NEW.memory_id);
                END IF;
                IF TG_OP = 'DELETE' OR (TG_OP = 'UPDATE'
                    AND OLD.memory_id IS DISTINCT FROM NEW.memory_id) THEN
                    PERFORM pinus_check_memory_content(OLD.memory_id);
                END IF;
            END IF;
            RETURN NULL;
        END;
        $$
    """)
    op.execute("""
        CREATE CONSTRAINT TRIGGER memory_content_after_memory
        AFTER INSERT OR UPDATE ON memories DEFERRABLE INITIALLY DEFERRED
        FOR EACH ROW EXECUTE FUNCTION pinus_enforce_memory_content()
    """)
    op.execute("""
        CREATE CONSTRAINT TRIGGER memory_content_after_media
        AFTER INSERT OR UPDATE OR DELETE ON media_assets DEFERRABLE INITIALLY DEFERRED
        FOR EACH ROW EXECUTE FUNCTION pinus_enforce_memory_content()
    """)


def downgrade():
    # PostgreSQL refuses the downgrade when media-only rows cannot fit the old schema.
    op.create_check_constraint(
        "ck_memory_has_content",
        "memories",
        "nullif(btrim(body), '') IS NOT NULL OR latitude IS NOT NULL",
    )
    op.execute("DROP TRIGGER memory_content_after_media ON media_assets")
    op.execute("DROP TRIGGER memory_content_after_memory ON memories")
    op.execute("DROP FUNCTION pinus_enforce_memory_content()")
    op.execute("DROP FUNCTION pinus_check_memory_content(uuid)")
    op.drop_table("media_assets")
    op.drop_constraint("ck_memory_version", "memories", type_="check")
    op.drop_constraint("fk_memory_editor", "memories", type_="foreignkey")
    op.drop_constraint("uq_memory_id_space", "memories", type_="unique")
    op.drop_index("ix_memory_feed", table_name="memories")
    op.drop_column("memories", "place_name")
    op.drop_column("memories", "version")
    op.drop_column("memories", "editor_id")
