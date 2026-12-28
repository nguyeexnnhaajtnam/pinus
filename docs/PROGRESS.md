# Pinus progress

## Phase 2

### Phase 1B verification before public APIs

| Area | Finding at Phase 2 start |
|---|---|
| Active limits, transactions, concurrent enrollment | Implemented and tested in PostgreSQL. |
| Shared content permissions and departure | Implemented and tested, including preserved memories and revoked access. |
| Mutual deletion approval | Implemented and tested for two active members. |
| Stale deletion approval after membership change | Departure cleared approval; request identity and API coverage were missing. |
| Cross-Space access | Services scoped Space and item queries; explicit cross-Space HTTP verification was missing. |
| Invitation persistence | Missing. Initial enrollment existed as an internal operation. |
| Content and coordinates | Database constraints implemented. Invalid coordinate pairs were tested; broader content API validation is deferred. |
| Optimistic concurrency | Missing. Content editing contracts are deferred to Phase 3. |
| Media metadata | Deferred to Phase 3. |
| Replacement membership, ownership, and retention | Blocked by product decisions. |

### Delivered

Development-only sessions, user and Space APIs, one-time invitation lifecycle, and request-ID-bound
logical deletion are implemented. The Flutter Space screen connects to these endpoints. See the
[architecture workflows](ARCHITECTURE.md), [API contracts](API_CONTRACTS.md),
[database ERD](DATABASE_DESIGN.md), and [security model](SECURITY_MODEL.md).

Production sign-in remains blocked on the verified provider configuration and callback contract.
Phase 3 requires approval. Ownership transfer, replacement membership, account deletion, and
long-term retention remain open.

### Verification

- `ruff check app tests alembic` and `ruff format --check app tests alembic` passed.
- `python -m pytest -q` passed 17 tests, including 10 live PostgreSQL scenarios. The test client
  emitted one existing deprecation warning. The HTTP acceptance workflow ran against Uvicorn
  on loopback with real development credentials and the disposable PostgreSQL cluster.
- `alembic upgrade head` passed from the Phase 1B database and from a fresh database.
  The fresh database also passed downgrade to `0001`, re-upgrade, downgrade to base, and
  re-upgrade. `alembic check` found no drift at `0002`.
- `flutter analyze --no-pub` passed and `flutter test --no-pub --reporter expanded`
  passed 21 tests. The tracked Windows build link was temporarily moved and restored.
  The automated end-to-end check used HTTP clients. Device-level Flutter walkthrough remains
  unverified.

## Phase 1B

Implemented the internal Space and memory services on `feature/pinus-phase-1b`.
PostgreSQL enforces the active membership limits. Space row locks serialize enrollment,
departure, mutual deletion approval, and memory writes. Departure revokes access and preserves
shared memories. Deletion uses tombstones pending a retention policy.

Used the Phase 1A disposable PostgreSQL 18 cluster with a fresh `pinus_phase1b` database.
Revision `0001` passed upgrade, downgrade to base, and re-upgrade. Alembic detected no schema
drift. Ruff lint and formatting passed. Pytest reported eight passed, including three live
PostgreSQL integration scenarios, with one existing TestClient deprecation warning.
See the [database ERD](DATABASE_DESIGN.md).

## Phase 1A

Added the FastAPI foundation, locked Python dependencies, Alembic wiring, request-scoped database
sessions, request IDs, safe error responses, and a local PostgreSQL Compose service. Kept Flutter's
existing navigation and networking foundations and added warm light and dark themes. The original
NestJS source remains available. Phase 1B awaits approval and the open decisions in
[the policy record](decisions/phase-1a-policies.md).

## Verification

- Ruff lint and formatting passed. Five Pytest tests passed, with one TestClient deprecation warning.
- Flutter analysis reported no issues and all 20 Flutter tests passed. On this Windows checkout,
  package restore downloaded the locked dependencies but reported missing native plugin symlink
  support. The tracked `apps/mobile/build` link was checked out as a file and blocked Flutter's
  test output. It was moved aside for the test run and restored afterward.
- Docker was unavailable. A disposable, loopback-only PostgreSQL 18 cluster returned HTTP 200
  through the real FastAPI readiness route. The cluster was stopped after verification.
- The 53 passing and eight skipped tests from Phase 0.1 were for Pinny. No migration or production
  database connection was used in Phase 1A.
