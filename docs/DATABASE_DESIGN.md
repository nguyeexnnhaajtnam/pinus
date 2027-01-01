# Pinus database

Revision `0007` adds a trigger that allows each user one active pairing. See
[Pairing domain](PAIRING_DOMAIN.md#authorization-and-open-policies).

Revision `0006` adds `users.display_name`, verified email accounts, pending codes, and token replay
records. See the [authentication ERD](AUTHENTICATION.md#database).

Revision `0005` adds `pairings` and Space-independent `pairing_invitations`. Deferred
constraints require the two active membership rows to match the active pairing, and
archived Spaces to have zero active memberships. See the [updated Pairing ERD and legacy
migration rules](PAIRING_DOMAIN.md). The content/media ERD below still applies.

```mermaid
erDiagram
    USERS ||--o{ SPACE_MEMBERSHIPS : joins
    SPACES ||--o{ SPACE_MEMBERSHIPS : contains
    USERS ||--o{ MEMORIES : authors
    SPACES ||--o{ MEMORIES : contains
    USERS ||--o{ AUTH_SESSIONS : authenticates
    USERS ||--o{ AUTH_IDENTITIES : links
    USERS ||--o{ SPACE_INVITATIONS : issues
    SPACES ||--o{ SPACE_INVITATIONS : authorizes
    SPACES ||--o{ MEDIA_ASSETS : owns
    USERS ||--o{ MEDIA_ASSETS : uploads
    MEMORIES o|--o{ MEDIA_ASSETS : attaches
    USERS {
        uuid id PK
    }
    SPACES {
        uuid id PK
        timestamptz created_at
        timestamptz deleted_at
        uuid deletion_request_id
    }
    SPACE_MEMBERSHIPS {
        uuid id PK
        uuid space_id FK
        uuid user_id FK
        int slot
        timestamptz joined_at
        timestamptz left_at
        timestamptz deletion_approved_at
    }
    MEMORIES {
        uuid id PK
        uuid space_id FK
        uuid author_id FK
        uuid editor_id FK
        int version
        text body
        float latitude
        float longitude
        text place_name
        timestamptz created_at
        timestamptz updated_at
        timestamptz deleted_at
    }
    AUTH_IDENTITIES {
        string provider PK
        string subject PK
        uuid user_id FK
        timestamptz created_at
    }
    AUTH_SESSIONS {
        uuid id PK
        uuid user_id FK
        string access_hash UK
        string refresh_hash UK
        timestamptz access_expires_at
        timestamptz expires_at
        timestamptz revoked_at
    }
    SPACE_INVITATIONS {
        uuid id PK
        uuid space_id FK
        uuid created_by FK
        string token_hash UK
        timestamptz expires_at
        timestamptz accepted_at
        timestamptz revoked_at
    }
    MEDIA_ASSETS {
        uuid id PK
        uuid space_id FK
        uuid uploaded_by FK
        uuid memory_id FK
        string declared_mime
        int declared_size
        int size
        int width
        int height
        float duration
        int sort_order
        timestamptz ready_at
        timestamptz expires_at
        timestamptz detached_at
        timestamptz staging_cleaned_at
    }
```

A membership is active while `left_at` is null. A partial unique index on user ID limits each
user to one active membership. Another partial unique index on Space and slot, combined with a
check permitting slots 1 and 2 only, limits a Space to two active members.

Space and memory operations lock the Space row before checking membership, so departure,
enrollment, approval, and memory mutations serialize within a Space. Both members can mutate
memories and authorship remains stable. Each active member records their own deletion approval.
Once all active members approve, the transaction marks the Space deleted and closes memberships.
Departure clears existing approvals and leaves memories intact. Logical deletion hides records
from the services while retention and purge policy remain open.

The user table holds internal UUIDs. Phase 2 invitation acceptance establishes consent
through the recipient's authenticated submission. Spaces with a departure have no replacement
workflow. Production identity, ownership, attachments, and retention rules remain open.

Revision `0001` installs the core domain. Revision `0002` adds sessions, invitations, and the
current deletion request ID. To run the full integration suite,
create a disposable loopback database named `pinus_phase1b`, set both `PINUS_DATABASE_URL` and
`PINUS_TEST_DATABASE_URL` to its asyncpg URL, then run `alembic upgrade head` and `pytest` from
`apps/api`. Run downgrade rehearsals before inserting data.

Revision `0003` adds the editor, version, place name, ordered feed index, and reservations that
become media assets. Original authorship remains unchanged during edits. A composite foreign key
binds the attachment to a memory in the same Space. The reservation UUID uniquely determines
the staging, validated original, and thumbnail keys. No binary data lives in PostgreSQL.

Revision `0004` adds `auth_identities`, which links a verified Google or Apple subject to a user.
A transaction-level advisory lock prevents concurrent first sign-ins from creating two users.
Rolling back to `0003` drops these links, so affected users could no longer reach their accounts.

Phase 3 replaces the original text-or-location check with deferred content checks over the
memory and its live attachments. They run at commit, after attachment changes have been flushed.
The prior coordinate check still enforces pairing and geographic range. A rollback to `0002`
is limited to data compatible with the old text/location constraint. The rollback cannot represent
attachments, and the migration rejects media-only memories that cannot fit the old constraint.
