# Pinus security model

## Email accounts

Passwords are hashed with Argon2id at 64 MiB, four at a time. Codes and request secrets are stored as
digests, and a code's digest includes the secret that only the requesting device holds. Replies to
registration, recovery, and sign-in do not reveal whether an address has an account, and unknown
accounts go through the same hashing. A password reset revokes every session. Matching addresses
never merge accounts. Rules, limits, and open risks are in [Authentication](AUTHENTICATION.md).

Phase 3.1 authorizes pairing actions from the current user, uses opaque hashed invitation
tokens, and requires the other current member to approve a specific unpair request. Unpairing
closes both memberships in the Space transaction. Media URLs issued earlier may remain usable
for two minutes. The Flutter client checks the pairing on resume and while foregrounded and
clears media cache upon observing revocation. See the [Pairing security and recovery rules](PAIRING_DOMAIN.md).

## Google and Apple sign-in

FastAPI verifies identity tokens itself. It accepts RS256 signatures from the provider's published
keys and requires the expected issuer, a configured audience, subject, issue time, and expiry.
Apple tokens must also carry the SHA-256 hash of the raw nonce sent with the request. Requests
that include any other identity field are rejected. The provider name and subject
identify the account. A Google address is stored only when Google reports it as verified. Identity
tokens are stored only as digests until they expire, and neither they nor addresses are logged.

`PINUS_GOOGLE_AUDIENCES` and `PINUS_APPLE_AUDIENCES` are JSON lists. A provider without audiences
returns 404, and protected routes fail closed when no sign-in method is configured. Attempts are
limited to 10 per minute per address in each process. Behind a proxy or with several processes,
enforce the limit at the edge. An unreachable provider returns 503. Google and Apple accounts are
never linked automatically. The legacy limit of five active sessions is not implemented here.

## Development sign-in and sessions

The legacy NestJS implementation provides refresh rotation, separate access and refresh token
validation, session-state checks, and current or other-device sign-out. It describes provider
verification as a future adapter. No live provider client ID or device sign-in has been verified. Flutter reuses secure token storage, its
Riverpod auth controller, Dio interceptor, and single-flight refresh coordinator.

Development sign-in proves possession of an explicitly configured high-entropy credential
mapped to a stable UUID. The request accepts no caller-selected UUID. Production settings
reject development credentials. The Flutter development form also requires a build define and is compiled out of release builds. Treat this as an
isolated development workflow.

FastAPI manages one session lifecycle for this workflow. Opaque random access and refresh
tokens are stored only as hashes. Access expires after 15 minutes and the session after seven
days. Rotation locks the session row, replaces both hashes, and leaves the absolute session
expiration unchanged. A consumed refresh token receives 401, and reusing it after 10 seconds
revokes the session. Sign-out revokes the current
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

## Phase 3 private media

Uploads use a signed PUT on a UUID-derived staging key with signed length and MIME headers.
Completion downloads the exact number of bytes and validates those bytes locally. Only the
server writes distinct validated keys. Replaying the signed PUT cannot change those keys.
Completion commits ready metadata only after both writes succeed. A retry can replace partial
validated output until the ready transaction commits. Only the uploader can complete or first
attach the asset. Both active members can retain, reorder, or remove existing attachments.

Images are decoded with a pixel limit, oriented, and exported to metadata-free JPEG with a
bounded thumbnail. MP4 input uses the bundled FFmpeg runtime, a time budget and dimension and
duration limits. Playback output preserves H.264 video and optional audio with container metadata
removed. Keep processing dependencies patched. Storage, format and thumbnail failures keep the
reservation unpublished. Configure bucket privacy independently of the API.

Private signed GETs expire after two minutes. Membership revocation or tombstoning blocks new
authorizations, and issued links can remain usable until expiration. The cleanup command uses
retryable database claims, preserves attached and historically attached objects, and removes
expired staging and abandoned validated copies. Configure a storage-side expiry rule for the
`staging/` prefix as a backstop for late uploads. Keep the `validated/` prefix outside that rule.
