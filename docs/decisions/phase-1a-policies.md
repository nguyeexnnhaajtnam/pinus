# Decisions pending after Phase 1A

Phase 1B confirmed one active Space per user, two active members per Space, shared memory
editing and deletion, mutual approval for deleting a two-member Space, and memory preservation
on departure. The user confirmed there is no production data to preserve. The table below
records the earlier decision context. Production identity, ownership, replacement membership,
and account and media retention remain open.

| Decision | Schema and authorization impact |
|---|---|
| Production identity provider | Determines issuer and subject mapping, credential verification, and session revocation. |
| Production user and data inventory | Establishes whether account, content, and object imports are necessary. |
| User UUID preservation | Determines whether existing IDs can be retained directly or require an import mapping. |
| Space ownership | Defines owner constraints, transfer rules, and who can invite or archive. |
| Active Spaces per user | Determines whether a partial uniqueness constraint is needed on memberships. |
| Member departure | Defines membership history, rejoining, and access revocation, including signed media URL expiry. |
| Shared memory retention | Determines whether items remain in Space and how attribution survives departure. |
| Account deletion | Determines author foreign key behavior, anonymization, and identity revocation. |
| Media deletion | Determines tombstones, recovery periods, purge jobs, and backup expiry. |
| Production migration strategy | Determines backup, identity reconciliation, rehearsal, cutover, and recovery steps. |
