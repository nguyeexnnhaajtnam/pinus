"""Add Pair-first lifecycle, retaining historical content."""

import sqlalchemy as sa

from alembic import op

revision = "0005"
down_revision = "0004"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "pairings",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("first_id", sa.Uuid(), sa.ForeignKey("users.id"), nullable=False),
        sa.Column("second_id", sa.Uuid(), sa.ForeignKey("users.id"), nullable=False),
        sa.Column("space_id", sa.Uuid(), sa.ForeignKey("spaces.id"), unique=True),
        sa.Column("first_new", sa.Boolean(), nullable=False, server_default="false"),
        sa.Column("second_new", sa.Boolean(), nullable=False, server_default="false"),
        sa.Column("ended_at", sa.DateTime(timezone=True)),
        sa.Column("unpair_id", sa.Uuid()),
        sa.Column("unpair_by", sa.Uuid(), sa.ForeignKey("users.id")),
        sa.CheckConstraint("first_id < second_id", name="ck_pair_distinct_ordered"),
        sa.CheckConstraint(
            "(unpair_id IS NULL) = (unpair_by IS NULL)",
            name="ck_unpair_request_complete",
        ),
        sa.CheckConstraint(
            "unpair_by IS NULL OR unpair_by IN (first_id, second_id)",
            name="ck_unpair_request_member",
        ),
    )
    op.create_index("ix_pairings_first_id", "pairings", ["first_id"])
    op.create_index("ix_pairings_second_id", "pairings", ["second_id"])
    op.create_table(
        "pairing_invitations",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("inviter_id", sa.Uuid(), sa.ForeignKey("users.id"), nullable=False),
        sa.Column("token_hash", sa.String(64), unique=True, nullable=False),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("revoked_at", sa.DateTime(timezone=True)),
        sa.Column("accepted_by", sa.Uuid(), sa.ForeignKey("users.id")),
        sa.Column("pairing_id", sa.Uuid(), sa.ForeignKey("pairings.id")),
    )
    op.create_index(
        "ix_pairing_invitations_inviter_id", "pairing_invitations", ["inviter_id"]
    )
    op.execute("""
        INSERT INTO pairings (id, first_id, second_id, space_id, ended_at)
        SELECT gen_random_uuid(), people[1], people[2], id, deleted_at
        FROM (
            SELECT s.id, s.deleted_at, array_agg(DISTINCT m.user_id ORDER BY m.user_id) people
            FROM spaces s JOIN space_memberships m ON m.space_id = s.id
            WHERE s.deleted_at IS NOT NULL OR m.left_at IS NULL
            GROUP BY s.id, s.deleted_at
        ) old_spaces
        WHERE cardinality(people) = 2
    """)
    op.execute("""
        UPDATE spaces SET deleted_at = now(), deletion_request_id = NULL
        WHERE deleted_at IS NULL AND NOT EXISTS (
            SELECT 1 FROM pairings WHERE space_id = spaces.id
        )
    """)
    op.execute("""
        UPDATE space_memberships m
        SET left_at = coalesce(m.left_at, s.deleted_at), deletion_approved_at = NULL
        FROM spaces s WHERE s.id = m.space_id
    """)
    op.execute("UPDATE spaces SET deletion_request_id = NULL")
    op.execute("""
        CREATE FUNCTION pinus_pair_space(target uuid) RETURNS void LANGUAGE plpgsql AS $$
        DECLARE archived timestamptz; people uuid[]; expected uuid[];
        BEGIN
            SELECT deleted_at INTO archived FROM spaces WHERE id = target FOR UPDATE;
            IF NOT FOUND THEN RETURN; END IF;
            SELECT array_agg(user_id ORDER BY user_id) INTO people FROM space_memberships
                WHERE space_id = target AND left_at IS NULL;
            SELECT ARRAY[first_id, second_id] INTO expected FROM pairings
                WHERE space_id = target AND ended_at IS NULL;
            IF (archived IS NULL AND (expected IS NULL OR people IS DISTINCT FROM expected))
                OR (archived IS NOT NULL AND (people IS NOT NULL OR expected IS NOT NULL)) THEN
                RAISE EXCEPTION 'Space must match its active pairing and memberships'
                    USING ERRCODE = '23514', CONSTRAINT = 'ck_pair_space_membership';
            END IF;
        END;
        $$
    """)
    op.execute("""
        CREATE FUNCTION pinus_pair_space_trigger() RETURNS trigger LANGUAGE plpgsql AS $$
        BEGIN
            IF TG_TABLE_NAME = 'spaces' THEN
                PERFORM pinus_pair_space(NEW.id);
            ELSE
                IF TG_OP <> 'DELETE' THEN PERFORM pinus_pair_space(NEW.space_id); END IF;
                IF TG_OP = 'DELETE' OR (TG_OP = 'UPDATE'
                    AND OLD.space_id IS DISTINCT FROM NEW.space_id) THEN
                    PERFORM pinus_pair_space(OLD.space_id);
                END IF;
            END IF;
            RETURN NULL;
        END;
        $$
    """)
    for table in ("spaces", "space_memberships", "pairings"):
        events = (
            "INSERT OR UPDATE" if table == "spaces" else "INSERT OR UPDATE OR DELETE"
        )
        op.execute(
            f"CREATE CONSTRAINT TRIGGER pairing_consistency_{table} AFTER {events} ON {table} "
            "DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION pinus_pair_space_trigger()"
        )


def downgrade():
    # Archived legacy Spaces stay archived. A downgrade cannot reinstate prior access.
    for table in ("spaces", "space_memberships", "pairings"):
        op.execute(f"DROP TRIGGER pairing_consistency_{table} ON {table}")
    op.execute("DROP FUNCTION pinus_pair_space_trigger()")
    op.execute("DROP FUNCTION pinus_pair_space(uuid)")
    op.drop_table("pairing_invitations")
    op.drop_table("pairings")
