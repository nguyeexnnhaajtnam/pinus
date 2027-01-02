# Pinus progress

## Phase 6: release preparation, in progress

### Closed Spaces and interface polish

- The media cleanup command deletes the memories and files of a Space 14 days after it closes. It was
  run against a scratch database and storage, where the records and the file were gone afterwards.
- The app uses one text family, which covers Vietnamese. Confirmations, status pages, member initials,
  and memory tiles were restyled. On a short page with large text, the save button of a memory now
  scrolls with the fields, which had almost no room left.
- 100 backend and 118 Flutter tests passed. The changed screens were checked on an Android emulator.

### Leaving and account deletion

People can delete their account in Settings, with 30 days to change their mind, and can leave a Space
14 days after asking when the partner has not approved. Revision `0008` stores both dates.
[DEC-005](decisions/DEC-005-leaving-and-deletion.md) has the rules.

- 99 backend and 118 Flutter tests passed. Revision `0008` was applied, downgraded, and applied again,
  and `alembic check` found no drift.
- On an Android emulator with the live API: requesting, the offer to leave after the wait, cancelling,
  deleting an account with its email, and keeping it by signing in again.
- Saving a memory while a pairing ended could deadlock in the database. A test now covers it.

### Security, speed, and packaging

Done without a product decision: a review of security and authorization, measurements, a restore
rehearsal, a production image, and Android release signing. [Deployment](DEPLOYMENT.md) has the
steps and timings, and the [security model](SECURITY_MODEL.md#checks-by-threat) lists the checks.

- Processing an upload used to block the whole Space until it finished. It no longer does, and the
  new test for it fails on the earlier code.
- Reads share the Space lock. Loading 2,500 places takes 5 requests instead of 50.
- Production hides the API description, and large request bodies are refused. Logs gained the route
  and duration without private values.
- The media cleanup command now continues until nothing is left, not only for 100 uploads.
- An Android release build without the release key is unsigned. One with a throwaway key carried
  that key. Android backup excludes the app's data.
- At the largest Android text size, on a small phone and sideways, every signed-in screen now fits or
  scrolls. Titles and coordinates are no longer cut off, buttons keep their margins, and headings are
  marked for screen readers. `accessibility_test.dart` walks through the screens.
- 92 backend and 114 Flutter tests passed. On an Android emulator with the new API, the app kept its
  session and showed Space and Map. The largest text size was checked there too.

CI builds the image, migrates a database with it, and starts it.

Not checked: any real host, provider, or release key; TalkBack and VoiceOver; iOS; and physical
devices. Sideways with the largest text, the card of a chosen place covers part of the map buttons. The open decisions are listed in [Deployment](DEPLOYMENT.md#decisions-before-release).

## Production authentication foundation

People can register with an email address and password, confirm it with a code, sign in, and reset
the password. Google tokens are single use and accounts with the same address are never merged.
The approved welcome screen replaces the earlier sign-in screen. Revision `0006` follows pairing.
[Authentication](AUTHENTICATION.md) has the design, limits, and setup.

- The backend run passed 82 tests with PostgreSQL 18 and SeaweedFS and skipped 8. The skipped tests
  cover standalone Spaces, which Phase 3.1 retired. Ruff and `alembic check` passed.
- Revision `0006` was applied to an empty database and to a copy with Phase 3 data, downgraded, and
  applied again. User IDs, memories, and memberships were unchanged.
- `dart analyze` reported no issues and 93 Flutter tests passed.
- On an Android emulator with the live API and a local mail server: registration, a restart before
  confirming, a wrong and a correct code, pairing, session restoration, sign-out, password reset,
  rejection of the old password and old session, and sign-in to Home as a paired person.
  [Captures](design/cherry-milk/android-emulator) start with `auth-`.
- Registration was later split into email, password, and name steps and walked through again with
  a new account.
- The welcome screen now offers Apple beside Google, and both buttons follow the companies' rules.
  97 Flutter tests passed, and the screen was checked on the emulator in both themes. Apple has not
  been run on an iPhone.
- CI now lints the FastAPI service, runs its migrations both ways, and runs its tests with
  PostgreSQL and SeaweedFS.
- The NestJS backend, its Prisma schema, `infrastructure`, and the code for standalone Spaces and
  their invitations were removed, with the 8 tests that were already skipped. Git history keeps
  them. No table or data changed.
- Revision `0007` makes PostgreSQL reject a second active pairing for a person. It was applied to an
  empty database, downgraded, and applied again, and it refused a database that already had such
  pairings without changing it. The backend run passed 84 tests and skipped 8.
- Each person can make five pairing invitations in 15 minutes. After that the API returns 429 and the
  app asks them to wait. 85 backend and 98 Flutter tests passed.
- Memory shows its author, pages through several photos and videos, and opens them full screen with
  zoom and video playback. Invitations go through the share sheet (`share_plus`), and accepting one
  plays the two-person animation. 85 backend and 99 Flutter tests passed, and each flow was walked
  through on an Android emulator. Pinching with two fingers and iOS have not been tried.
- A release build with `PINUS_DEV_SIGN_IN=true` contains no development sign-in text or endpoint.

Real Google and Apple sign-in, email delivery through a provider, iOS, and a release signing key
remain unverified or missing. The full list is under [Before production](AUTHENTICATION.md#before-production).

## Phase 3.1 — Pairing

Implemented Space-independent invitations, automatic two-member Space activation, mutual
unpairing, and a consent gate for creating a fresh Space after re-pairing. Added revision
`0005` above provider identities `0004`. A seeded rehearsal preserved a legacy single
member's memory while archiving its Space and linked the legacy two-member Space to an
active pairing. Upgrade, downgrade to `0004`, re-upgrade, and schema drift checks passed
on disposable PostgreSQL. [Domain and ERD](PAIRING_DOMAIN.md)

- Ruff lint and formatting checks passed. The current backend run passed 45 tests using
  disposable PostgreSQL and SeaweedFS, including the pairing and paired-content regressions.
  A targeted follow-up passed four pairing and session tests. Four original Phase 1B
  service scenarios passed separately at revision `0004`. Obsolete Phase 2 standalone
  Space HTTP scenarios were excluded from the Pair-first test run.
- `flutter analyze --no-pub` found no issues. The full Flutter run passed 80 tests, including
  accessibility, session restoration, pairing success, remote unpair on resume, and the
  two visual capture tests. [Cherry Milk screenshots](visual-review/README.md)

Paid restoration remains disabled pending verified entitlement. The Map shell and Flutter
floating navigation are available for Phase 4 handoff. Native Liquid Glass, device validation,
and safety or account recovery without partner approval remain open.

## Sign-in screen redesign

Superseded by the welcome screen above, and its screenshots were removed.

Sign-in now shows the Pinus wordmark, a three-tile composition in the Space squircle, "Life,
together.", and Google and Apple actions near the bottom. Providers without configuration are
disabled and named as unavailable. When only one is configured, builds without development sign-in
hide the other. Terms of Service and Privacy Policy say that they are not published yet.

The development form moved to a bottom sheet. It needs `PINUS_DEV_SIGN_IN=true` and is compiled out
of release builds: an Android release build with that define contained neither the form's text nor
its endpoint path.

- `dart analyze` reported no issues and 77 Flutter tests passed.
- On an Android emulator with the live API, a rejected credential, development sign-in, session
  restoration after a restart, refresh of an expired access token, and sign-out worked.
- No Google or Apple account has signed in. The OAuth client IDs, provider consoles, and
  mobile callbacks remain unverified.

## Space thumbnail grid

Space shows photos, videos, notes, and places as square tiles in a fixed three-column grid with
12-pixel gaps, grouped into today, this week, and earlier months. Dates and captions moved to
memory details. All tiles share the squircle in `apps/mobile/lib/app/squircle.dart`.

The shape was fitted to the supplied Instagram Instants screenshot, which is not stored here.
Average mismatch, as a share of half the tile width, was 0.7% for the chosen curve, 1.2% to 1.4%
for the best plain superellipse (exponent 3.4), 2.1% for the best `ClipRSuperellipse` radius, and
3.2% for an exponent of 4. 67 Flutter tests passed, and all four kinds of tile and video playback
worked on an Android emulator against the live API.

## Google and Apple sign-in

The branch includes `main` at `8fcde7e`. Its Flutter provider adapters now sit behind the Cherry
Milk sign-in screen, and FastAPI verifies the identity tokens with revision `0004`. World
Styles are superseded by
[DEC-003](decisions/DEC-003-cherry-milk-visual-identity.md).

- 53 backend tests passed with live PostgreSQL 18 and SeaweedFS. Alembic passed upgrade, downgrade
  to `0003` and to base, and re-upgrade, with no drift.
- 65 Flutter tests passed and `dart analyze` reported no issues.
- Tokens in the tests are signed with local keys. Sign-in with a real Google or Apple account
  still needs OAuth client IDs and a device check.

## Phase 5: map

Map now draws saved places with MapLibre: photo and location pins, native groups with counts, a
preview card, a list of all places, and light and dark styles. A new memory can take its location
from the map. The camera and selection stay when switching views and after saving.

- `dart analyze` reported no issues and 110 Flutter tests passed. The map itself is a native view,
  so tests replace it with a fake.
- On an Android emulator with the live API and made-up places, in both themes: groups opening on
  tap, several memories at one place, pin selection, the list, choosing a place and saving it,
  switching views, and restarting without a network, with tiles that were already stored.
- Tiles come from MapTiler when a key is configured, with its logo and credits, and otherwise from
  OpenFreeMap. Both were checked on the emulator. The map asks for the location when first opened, starts there, and
  marks the person. The permission dialog, the marker, and choosing the current place were checked on
  the emulator with its built-in position. Refusal is covered by tests only.

Not checked: iPhone, which now needs iOS 15.5; physical devices; pinch zoom; large collections;
and a failed refresh over the map.

## Phase 4: mobile UI in Cherry Milk

The app now has Map and Space destinations, a global compose action, and separate sign-in,
onboarding, memory details, invitation, and settings screens. Colors are defined once in
`apps/mobile/lib/app/cherry_milk.dart`. No API or database behavior changed.

- `dart analyze` reported no issues and 43 Flutter tests passed. They cover WCAG AA contrast of
  the palette in both themes, disabled and destructive buttons, tap targets, labels, large text,
  onboarding, invitations, departure, deletion across both views, retry, failed refresh, theme
  persistence, and sign-out.
- [Screenshots](design/cherry-milk) of 11 states in each theme are rendered by Flutter's test
  engine with a fake API and generated pictures. `test/visual_review_test.dart` describes how to
  recreate them.
- A debug build ran on an Android emulator against live FastAPI, PostgreSQL 18, and SeaweedFS.
  Development sign-in, Space creation, invitation copy, photo display, editing, deletion, offline
  refresh, theme persistence, and sign-out worked.
  [Emulator captures](design/cherry-milk/android-emulator) show it. The second member and the
  photos were added through the API, so the photo picker was not exercised.

A physical-device walkthrough and performance measurements remain unverified.

## Phase 3

Phase 2 is checkpointed at `df6c9d5`. Implementation is on `feature/pinus-phase-3`.
The new revision is `0003`. The Space feed and Map projection read the same versioned
memories. The development Flutter feed and composer use the content API, direct object
uploads, thumbnail loading, and on-demand playback.

- Ruff lint and formatting passed. `python -m pytest -x -q` reported 24 passed and one
  existing Starlette TestClient deprecation warning.
- Alembic upgraded from `0002` and from empty PostgreSQL 18. The clean database downgraded
  to `0002` and base and re-upgraded. `alembic check` reported no drift.
- Real HTTP acceptance ran with Uvicorn, PostgreSQL 18, and private loopback SeaweedFS 4.59.
  It covered text, images, video, mixed location memories, shared feed and Map, authorship,
  conflicts, deletion, denied outsiders and former members, signed range playback, staging
  overwrite isolation, and expired staging cleanup with attached objects preserved.
- `flutter analyze --no-pub` passed and `flutter test --no-pub --reporter expanded` passed
  25 tests. Flutter tests covered feed, composing, conflict draft retention, deletion, and
  upload retry/refresh. The Windows build-link workaround was restored after the run.

Production identity configuration, physical-device playback and performance, and production
storage configuration remain unverified. Ownership and shared retention policies remain open.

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

Production sign-in was blocked at the end of this phase. See Google and Apple sign-in above.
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
NestJS source was kept at that time. Phase 1B awaits approval and the open decisions in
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
