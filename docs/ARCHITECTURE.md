# Pinus architecture

Sign-in, sessions, and routing between welcome, pairing, and Home are described in
[Authentication](AUTHENTICATION.md). Authentication never creates a pairing or a Space.

Phase 3.1 introduces Pairing as the lifecycle owner for a shared Space. Auth establishes
internal UUIDs, Pairing binds two users and activates their Space, and Content/Media continue
to scope access through Space memberships. See the [Pairing state and request diagrams](PAIRING_DOMAIN.md).

`D:\pinus` is the authoritative product checkout. Phase 0.1 proposals were previously written in
`D:\pinny\docs`. This document supersedes those proposals for Pinus. The 53 passing Python tests
reported then belonged to Pinny's AI-chat service.

Flutter lives in `apps/mobile`. Its Riverpod bootstrap, GoRouter, Dio, environment configuration,
secure token storage, refresh coordination, and diagnostic screen are reusable. The diagnostic
screen currently exercises the API health contract. The primary destinations are Map and Space,
with composition available globally. Both read the same memory records and reload when
`contentRevisionProvider` changes. `app/home_screen.dart` chooses between sign-in, onboarding, and
the two views. Map draws its markers with MapLibre in strict 2D.

The map is one native view behind `PinMap` (`features/map/pin_map.dart`), which tests replace
through `pinMapRendererProvider`. Markers are one clustered GeoJSON source drawn by symbol layers.
Up to 64 thumbnails, only for pins on screen, are kept as map images, and the source is rewritten
only when markers or thumbnails change. `map_style.dart` builds the light and dark styles from the
palette. Tiles come from OpenFreeMap unless `MAP_TILES_URL` and `MAP_GLYPHS_URL` select another
source in the OpenMapTiles schema. `core/device_location.dart` reads the device's position while the
app is open. It is never stored, sent to the API, or shown to the partner. The tile provider sees
which areas are viewed, but never memories, photos, or accounts.

`apps/api` is the FastAPI service, with one package per feature in `app/modules`. PostgreSQL is the
system of record and private S3-compatible storage holds binaries. Onyx is a post-MVP decision.

```mermaid
flowchart LR
    Mobile[Mobile app] --> API[FastAPI]
    API --> Session[Database session]
    Session --> DB[(PostgreSQL)]
```

Flutter's `features/health/data/health_api_client.dart` calls liveness. In `apps/api/app/main.py`,
the application factory validates settings, opens an engine at startup, and disposes it at shutdown.
Request middleware assigns a generated ID, logs it with the method, route template, status, and
duration, and returns the ID in `X-Request-ID`. Liveness is independent of the database. Readiness opens a request-scoped session
through `app/core/database.py`, runs a bounded `SELECT 1`, and closes the session. A failed probe
returns 503 with the same error envelope used for HTTP and validation errors.

## Implemented HTTP contracts

- `GET /health` returns 200 with `{"status":"healthy"}`.
- `GET /ready` returns 200 with `{"status":"ready"}` or 503 with
  `{"error":{"code":"database_unavailable","message":"Service is not ready","request_id":"..."}}`.

Alembic uses the same validated database settings and SQLAlchemy metadata. Revision `0001`
adds the Phase 1B domain schema. Revision `0002` adds sessions, invitations, and deletion request IDs.
FastAPI exposes Space and memory operations through feature routers.
See [database design](DATABASE_DESIGN.md) for the current schema and transaction boundaries.

Reads hold a shared lock on the Space, so they run side by side. Writes, pairing changes, and
unpairing hold it alone. [Deployment](DEPLOYMENT.md) covers the production image, releases, and backups.

## Authentication

```mermaid
sequenceDiagram
    participant Flutter
    participant Auth as auth/router.py login
    participant DB as auth/service.py dev_sign_in
    Flutter->>Auth: POST credential
    Auth->>DB: Verify configured dev credential and issue session
    DB-->>Flutter: Versioned access and refresh tokens
    Flutter->>Flutter: Store tokens in secure storage
```

## Session restoration

```mermaid
sequenceDiagram
    participant Controller as AuthenticationController.initialize
    participant Storage as SecureTokenStorage
    participant API as AuthInterceptor and FastAPI
    Controller->>Storage: Read stored token pair
    Storage-->>Controller: Stored session
    Controller->>API: Fetch current Space
    opt Access token rejected
        API->>API: POST refresh and rotate the pair
        API->>Storage: Persist rotated tokens
        API->>API: Retry original request once
    end
```

## Unified content and media

`content/router.py` serves the feed, lightweight Map projection, and memory operations.
`content/service.py` controls versions, publication, and attachment changes. `media/router.py`
authorizes upload and download. `media/service.py`, `storage.py`, and `processing.py` verify and
seal uploads using the S3 SDK, Pillow, and bundled FFmpeg. Flutter's `features/content` connects
the composer, lazy feed, and on-demand media playback to these endpoints.

### Direct upload, validation, and publication

```mermaid
sequenceDiagram
    participant F as Flutter ContentApi
    participant A as FastAPI media router
    participant S as Private S3 bucket
    participant P as Pillow or FFmpeg
    participant D as PostgreSQL
    F->>A: Reserve upload with MIME and byte length
    A->>D: Verify active member and reserve asset
    A-->>F: Signed staging PUT and required headers
    F->>S: Stream file directly to staging
    F->>A: Complete reservation
    A->>S: Read bounded snapshot from staging
    A->>P: Verify bytes and generate preview
    P-->>A: Validated full object and thumbnail
    A->>S: Write validated keys inaccessible to upload URL
    A->>D: Commit validated metadata
    F->>A: Publish memory with ready asset IDs
    A->>D: Commit memory and attachment ordering together
```

### Feed retrieval and Map projection

```mermaid
flowchart LR
    Client --> Authorization[Current Space membership]
    Authorization --> Query[Scoped cursor query over live memories]
    Query --> Feed[Space feed with attachments]
    Query --> Geotag[Rows with a location]
    Geotag --> Map[Map markers with optional thumbnail IDs]
```

### Optimistic concurrency

```mermaid
sequenceDiagram
    participant A as Member A
    participant B as Member B
    participant API as publish_memory
    participant D as PostgreSQL
    A->>API: Edit version 1
    API->>D: Lock Space then check version and write version 2
    B->>API: Edit version 1
    API->>D: Lock Space and read version 2
    API-->>B: HTTP 409
    Note over B: Composer keeps the draft
```

### Media access and cleanup

```mermaid
flowchart LR
    Member --> Access[access_media checks membership and live attached memory]
    Access --> Signed[Two-minute GET for preview or original]
    Signed --> Store[(Private S3)]
    Delete[Versioned logical deletion] --> Denied[Future access denied]
    Run[Cleanup CLI] --> Claim[Lock expired reservation]
    Claim --> Remove[Delete staging and eligible unattached keys]
    Remove -->|Success| Done[Commit cleanup marker]
    Remove -->|Failure| Retry[Leave row eligible for retry]
```
