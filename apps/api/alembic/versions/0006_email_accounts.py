"""Add email accounts, action codes, and token replay records."""

import sqlalchemy as sa

from alembic import op

revision = "0006"
down_revision = "0005"
branch_labels = None
depends_on = None


def moment(name, nullable=False):
    return sa.Column(name, sa.DateTime(timezone=True), nullable=nullable)


def upgrade():
    op.add_column("users", sa.Column("display_name", sa.String(80)))
    op.create_table(
        "auth_account_emails",
        sa.Column("email", sa.String(254), primary_key=True),
        sa.Column(
            "user_id",
            sa.Uuid(),
            sa.ForeignKey("users.id"),
            nullable=False,
            unique=True,
        ),
        moment("verified_at"),
        sa.Column("password_hash", sa.String(255)),
        moment("password_changed_at", nullable=True),
        sa.CheckConstraint("email = lower(email)", name="ck_auth_account_email_lower"),
    )
    op.create_table(
        "auth_action_tokens",
        sa.Column("id", sa.Uuid(), primary_key=True),
        sa.Column("purpose", sa.String(8), nullable=False),
        sa.Column("email", sa.String(254), nullable=False),
        sa.Column("secret_digest", sa.String(64), nullable=False, unique=True),
        sa.Column("code_digest", sa.String(64)),
        sa.Column("attempts", sa.Integer(), nullable=False),
        sa.Column("sends", sa.Integer(), nullable=False),
        moment("created_at"),
        moment("sent_at"),
        moment("expires_at"),
        moment("consumed_at", nullable=True),
        sa.Column("display_name", sa.String(80)),
        sa.Column("password_hash", sa.String(255)),
        sa.CheckConstraint(
            "purpose IN ('verify', 'reset')", name="ck_auth_action_purpose"
        ),
    )
    op.create_index(
        "ix_auth_action_email",
        "auth_action_tokens",
        ["email", "purpose", "created_at"],
    )
    op.create_index(
        "ix_auth_action_tokens_created_at", "auth_action_tokens", ["created_at"]
    )
    op.create_table(
        "auth_consumed_refresh",
        sa.Column("digest", sa.String(64), primary_key=True),
        sa.Column(
            "session_id",
            sa.Uuid(),
            sa.ForeignKey("auth_sessions.id", ondelete="CASCADE"),
            nullable=False,
        ),
        moment("consumed_at"),
    )
    op.create_index(
        "ix_auth_consumed_refresh_session_id", "auth_consumed_refresh", ["session_id"]
    )
    op.create_table(
        "auth_google_exchanges",
        sa.Column("digest", sa.String(64), primary_key=True),
        moment("expires_at"),
    )
    op.create_index(
        "ix_auth_google_exchanges_expires_at", "auth_google_exchanges", ["expires_at"]
    )


def downgrade():
    # Removes passwords and verified addresses. Email accounts keep their rows in
    # users but cannot sign in again.
    op.drop_table("auth_google_exchanges")
    op.drop_table("auth_consumed_refresh")
    op.drop_table("auth_action_tokens")
    op.drop_table("auth_account_emails")
    op.drop_column("users", "display_name")
