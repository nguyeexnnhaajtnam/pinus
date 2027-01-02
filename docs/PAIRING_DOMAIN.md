# Pairing domain

Pairing owns consent, invitations, Space activation, history selection, and
unpairing. Spaces, memories, and media retain their IDs and existing access checks.

```mermaid
stateDiagram-v2
    [*] --> UNPAIRED
    UNPAIRED --> INVITATION_PENDING: authenticated issuer creates invitation
    INVITATION_PENDING --> UNPAIRED: issuer revokes or token expires
    INVITATION_PENDING --> PAIR_CONFIRMED: distinct eligible recipient accepts
    PAIR_CONFIRMED --> ACTIVE: first pairing creates both memberships
    PAIR_CONFIRMED --> SPACE_SELECTION_REQUIRED: exact pair has history
    SPACE_SELECTION_REQUIRED --> ACTIVE: both choose new Space
    SPACE_SELECTION_REQUIRED --> ENDED: either cancels pending selection
    ACTIVE --> UNPAIR_PENDING: either member requests
    UNPAIR_PENDING --> ACTIVE: requester cancels
    UNPAIR_PENDING --> ENDED: other member approves matching request
    UNPAIR_PENDING --> ENDED: requester leaves after 14 days
    ACTIVE --> ENDED: member leaves after the partner was erased
    ENDED --> UNPAIRED: next current-state read
```

Invitation-pending is derived from an owned, unexpired token row. Pair-confirmed is a
transient decision within acceptance. Selection, active and ended derive from the Pairing
row's Space and end timestamp. Unpair-pending derives from a request UUID and its requester.

```mermaid
erDiagram
    USERS ||--o{ PAIRINGS : participates
    USERS ||--o{ PAIRING_INVITATIONS : issues
    PAIRINGS o|--o{ PAIRING_INVITATIONS : consumes
    PAIRINGS o|--o| SPACES : activates
    SPACES ||--o{ SPACE_MEMBERSHIPS : contains
    SPACES ||--o{ MEMORIES : owns
```

```mermaid
sequenceDiagram
    participant User
    participant Pairing
    participant DB as PostgreSQL
    User->>Pairing: Accept bearer invitation
    Pairing->>DB: Lock both users in UUID order
    Pairing->>DB: Recheck token, eligibility, and exact pair history
    alt New pair
        Pairing->>DB: Insert Pairing, Space, and two memberships
    else Historical pair
        Pairing->>DB: Reserve pair pending both members' selection
    end
    Pairing->>DB: Consume invite and revoke conflicting invites
    Pairing-->>User: Authoritative status
```

```mermaid
sequenceDiagram
    participant A as Requester
    participant B as Other member
    participant DB as Pairing transaction
    A->>DB: Request unpairing
    B->>DB: Approve request UUID
    DB->>DB: Lock users and Space, verify requester and recipient
    DB->>DB: End pairing, close both memberships and archive Space
    DB-->>B: ENDED
```

## Legacy migration

Revision `0005` extends `0004`. It links existing two-member active Spaces to pairs and
records ended pairs for archived Spaces with exactly two distinct historical members. Legacy
live Spaces with fewer than two members are archived, with their active memberships closed.
Their content and membership history stay in the database. A single-member legacy Space is
ineligible for couple restoration. Outstanding legacy deletion requests are cleared, and the
legacy invitation routes are retired. Downgrading removes Pairing tables and consistency
triggers while preserving archive markers and closed memberships.

## Authorization and open policies

Mutations lock participant rows in canonical UUID order. Revision `0007` adds a trigger that
rejects a second active pairing for either user, including one still waiting for a Space, which
has no memberships to check. The upgrade stops without changing data if such pairings already
exist. Deferred checks require each live Space to match exactly
its Pairing's two members. Selection and unpair approval serialize with these locks. Historical
eligibility exposes only Space IDs for the exact two mutually consenting users, and only for the 14
days before a closed Space is emptied. Restoration
fails closed until server-verified entitlement and billing are defined. Pending approval keeps
the Space active. Issued media URLs can remain usable for up to 120 seconds after unpairing.

A requester whose partner has not approved can leave after 14 days, and a person whose partner was
erased can leave at once. Erasing an account leaves an active Space open for the partner. It ends a
pairing that has no Space yet, or whose other member was erased before.
[DEC-005](decisions/DEC-005-leaving-and-deletion.md) has the rules and what is still open.

Users are locked without blocking rows that refer to them. Otherwise saving a memory, which holds the
Space, and unpairing, which holds the users, could wait for each other.
