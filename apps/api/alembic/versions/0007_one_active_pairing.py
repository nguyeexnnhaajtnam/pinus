"""Allow each person one active pairing, also before its Space exists."""

from alembic import op

revision = "0007"
down_revision = "0006"
branch_labels = None
depends_on = None


def upgrade():
    # A unique index cannot span first_id and second_id. Locking both users, in the
    # order the service uses, makes a concurrent pairing visible to the check.
    op.execute("""
        CREATE FUNCTION pinus_one_active_pairing() RETURNS trigger LANGUAGE plpgsql AS $$
        BEGIN
            PERFORM id FROM users WHERE id IN (NEW.first_id, NEW.second_id)
                ORDER BY id FOR UPDATE;
            IF EXISTS (
                SELECT 1 FROM pairings WHERE ended_at IS NULL AND id <> NEW.id
                    AND (first_id IN (NEW.first_id, NEW.second_id)
                        OR second_id IN (NEW.first_id, NEW.second_id))
            ) THEN
                RAISE EXCEPTION 'A user can have only one active pairing'
                    USING ERRCODE = '23505', CONSTRAINT = 'uq_pairings_active_user';
            END IF;
            RETURN NEW;
        END;
        $$
    """)
    op.execute("""
        CREATE TRIGGER one_active_pairing
        BEFORE INSERT OR UPDATE OF first_id, second_id, ended_at ON pairings
        FOR EACH ROW WHEN (NEW.ended_at IS NULL)
        EXECUTE FUNCTION pinus_one_active_pairing()
    """)
    # Creating the trigger blocks writes, so nothing can slip in before this check.
    # Which pairing to end is the operator's decision.
    op.execute("""
        DO $$
        DECLARE duplicates bigint;
        BEGIN
            SELECT count(*) INTO duplicates FROM (
                SELECT person FROM pairings
                CROSS JOIN LATERAL (VALUES (first_id), (second_id)) people(person)
                WHERE ended_at IS NULL GROUP BY person HAVING count(*) > 1
            ) conflicts;
            IF duplicates > 0 THEN
                RAISE EXCEPTION '% users have several active pairings', duplicates
                    USING HINT = 'End the extra pairings, then run the migration again.';
            END IF;
        END;
        $$
    """)


def downgrade():
    op.execute("DROP TRIGGER one_active_pairing ON pairings")
    op.execute("DROP FUNCTION pinus_one_active_pairing()")
