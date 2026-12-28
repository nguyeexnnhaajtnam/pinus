# Pinus Phase 1B database

```mermaid
erDiagram
    USERS ||--o{ SPACE_MEMBERSHIPS : joins
    SPACES ||--o{ SPACE_MEMBERSHIPS : contains
    USERS ||--o{ MEMORIES : authors
    SPACES ||--o{ MEMORIES : contains
    USERS ||--o{ AUTH_SESSIONS : authenticates
    USERS ||--o{ SPACE_INVITATIONS : issues
    SPACES ||--o{ SPACE_INVITATIONS : authorizes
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
        text body
        float latitude
        float longitude
        timestamptz created_at
        timestamptz updated_at
        timestamptz deleted_at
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
