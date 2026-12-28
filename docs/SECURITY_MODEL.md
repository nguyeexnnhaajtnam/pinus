# Phase 2 security model

The legacy NestJS implementation provides refresh rotation, separate access and refresh token
validation, session-state checks, and current or other-device sign-out. It describes provider
verification as a future adapter. No production provider, upstream issuer, audience, client ID,
or mobile OAuth callback implementation was verified. Flutter reuses secure token storage, its
Riverpod auth controller, Dio interceptor, and single-flight refresh coordinator.

Development sign-in proves possession of an explicitly configured high-entropy credential
mapped to a stable UUID. The request accepts no caller-selected UUID. Production settings
reject development credentials, and protected routes fail closed with no configured development
credentials. The Flutter development form also requires a build define. Treat this as an
isolated development workflow. Provider trust and callback integration are production blockers.

FastAPI manages one session lifecycle for this workflow. Opaque random access and refresh
tokens are stored only as hashes. Access expires after 15 minutes and the session after seven
days. Rotation locks the session row, replaces both hashes, and leaves the absolute session
expiration unchanged. A consumed refresh token receives 401. Sign-out revokes the current
session. Subsequent access resolution checks the database, so revoked and rotated tokens fail.
Requests that have already passed authentication may finish.

Invitations expire after 15 minutes. The hash is unique, acceptance is single-use, and
revocation and acceptance serialize through the Space row lock. Only one pending invitation
per Space is issued and issuance is limited to five per 15-minute window per Space, including
revoked invitations. Development login and token verification rely on high-entropy inputs
and an isolated environment. A production edge abuse policy remains part of the provider
integration. Tokens are sent in request bodies or bearer headers. Use `--no-access-log` for
the local Uvicorn process. Structured application logs contain request IDs and status only.

Deletion requests are bound to a UUID and the current active membership. Approval, rejection,
enrollment and departure serialize on the Space row. Rejection and membership changes clear
stale approvals. Deletion marks the Space and closes memberships while retaining stored records.
Account deletion, ownership, replacement membership, physical purging, and long-term retention
remain unresolved.
