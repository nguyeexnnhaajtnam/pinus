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
the two views. Map currently lists its markers. MapLibre and MapTiler will render it in strict 2D.

`apps/api` contains the FastAPI foundation alongside the recoverable NestJS source. Product code
will live in feature packages as features are built. PostgreSQL is the system of record and private
S3-compatible storage is planned for binaries. Onyx is a post-MVP decision.

```mermaid
flowchart LR
    Mobile[Mobile app] --> API[FastAPI]
    API --> Session[Database session]
    Session --> DB[(PostgreSQL)]
```

Flutter's `features/health/data/health_api_client.dart` calls liveness. In `apps/api/app/main.py`,
the application factory validates settings, opens an engine at startup, and disposes it at shutdown.
Request middleware assigns a generated ID, logs the ID and status, and returns the ID in
`X-Request-ID`. Liveness is independent of the database. Readiness opens a request-scoped session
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

## Space creation

```mermaid
sequenceDiagram
    participant Flutter
    participant Route as spaces/router.py create
    participant Service as spaces/service.py create_space
    Flutter->>Route: POST /spaces with bearer
    Route->>Service: Create Space for resolved actor
    Service->>Service: Commit Space and first membership together
    Route-->>Flutter: Space ID
```

## Invitation creation

```mermaid
sequenceDiagram
    participant Member
    participant API as spaces/router.py issue
    participant Service as invitations/service.py issue
    Member->>API: POST invitation request
    API->>Service: Lock Space and check membership and capacity
    Service->>Service: Generate token and store hash and expiration
    API-->>Member: Raw token for sharing
```

## Invitation acceptance

```mermaid
sequenceDiagram
    participant Recipient
    participant API as spaces/router.py accept
    participant Service as invitations/service.py accept
    Recipient->>API: POST token with bearer
    API->>Service: Find token hash and lock the Space
    Service->>Service: Validate token and enroll actor in one transaction
    API-->>Recipient: Joined Space ID
```

## Member departure

```mermaid
sequenceDiagram
    participant Member
    participant API as spaces/router.py leave
    participant Service as spaces/service.py leave_space
    Member->>API: Confirm and POST leave
    API->>Service: Lock Space and resolve active membership
    Service->>Service: Close membership and clear pending deletion
    API-->>Member: HTTP 204
```

## Mutual deletion approval

```mermaid
sequenceDiagram
    participant A as Member A
    participant B as Member B
    participant Service as spaces/service.py
    A->>Service: Start request via deletion_request
    A->>Service: Approve request ID via approve_space_deletion
    Service-->>A: Pending second approval
    B->>Service: Approve the same request ID
    Service->>Service: Lock Space and tombstone after both current approvals
    Service-->>B: Deleted from active view
```

Flutter's `features/auth` and `features/space` screens drive development sign-in, create, invitation
copy/accept, member state, departure, and sign-out using the existing Dio providers. Mutual
deletion approval is available through the API.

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
