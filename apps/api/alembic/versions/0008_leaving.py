"""Record when unpairing was requested, and accounts waiting to be erased."""

import sqlalchemy as sa

from alembic import op

revision = "0008"
down_revision = "0007"
branch_labels = None
depends_on = None


def upgrade():
    moment = sa.DateTime(timezone=True)
    op.add_column("users", sa.Column("erase_after", moment))
    op.add_column("users", sa.Column("erased_at", moment))
    op.create_index(
        "ix_users_erase_after",
        "users",
        ["erase_after"],
        postgresql_where=sa.text("erase_after IS NOT NULL"),
    )
    op.add_column("pairings", sa.Column("unpair_at", moment))
    # The wait for requests that are already open starts now.
    op.execute("UPDATE pairings SET unpair_at = now() WHERE unpair_id IS NOT NULL")
    op.create_check_constraint(
        "ck_unpair_request_time",
        "pairings",
        "(unpair_id IS NULL) = (unpair_at IS NULL)",
    )


def downgrade():
    op.drop_constraint("ck_unpair_request_time", "pairings")
    op.drop_column("pairings", "unpair_at")
    op.drop_index("ix_users_erase_after", "users")
    op.drop_column("users", "erased_at")
    op.drop_column("users", "erase_after")
