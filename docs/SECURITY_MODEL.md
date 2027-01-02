# Pinus security model

## Email accounts

Passwords are hashed with Argon2id at 64 MiB, four at a time. Codes and request secrets are stored as
digests, and a code's digest includes the secret that only the requesting device holds. Replies to
registration, recovery, and sign-in do not reveal whether an address has an account, and unknown
accounts go through the same hashing. A password reset revokes every session. Matching addresses
never merge accounts. Rules, limits, and open risks are in [Authentication](AUTHENTICATION.md).

Phase 3.1 authorizes pairing actions from the current user, uses opaque hashed invitation
tokens, and lets the other current member approve a specific unpair request, or the requester leave
after 14 days. Unpairing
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
never linked automatically. There is no limit on active sessions.

## Development sign-in and sessions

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
revocation and acceptance serialize through locks on the users. Each person has at most one pending
invitation and can make five in 15 minutes, including revoked ones. Development login and token
verification rely on high-entropy inputs and an isolated environment. A production edge abuse policy
is listed in [Deployment](DEPLOYMENT.md). Tokens are sent in request bodies or bearer headers. Use `--no-access-log` for
the local Uvicorn process. Structured application logs contain the request ID, method, route template, status, and
duration. A failure adds the error's type and code locations. IDs, text, addresses, and tokens are
left out.

Unpairing marks the Space as deleted and closes both memberships while retaining stored records.
Account deletion erases who a person was after 30 days and
keeps shared memories, as set out in [DEC-005](decisions/DEC-005-leaving-and-deletion.md). Memories
and files in a closed Space are deleted after 14 days. How long backups are kept is unresolved.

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
retryable database claims, preserves attached and historically attached objects while their Space is
open, and removes expired staging and abandoned validated copies. It empties Spaces 14 days after
they close. Configure a storage-side expiry rule for the
`staging/` prefix as a backstop for late uploads. Keep the `validated/` prefix outside that rule.

Completing an upload holds no lock on the Space while the file is processed. Membership is checked
again before the file is marked ready, so someone unpaired meanwhile receives 404.

## Requests and devices

Request bodies over 512 KiB are refused, since files go to storage. In production the API
description is not served, and development credentials stop the API from starting. Android backup
and device transfer exclude the app's data. The database connection is encrypted only if its URL
asks for it, as shown in [Deployment](DEPLOYMENT.md).

## Checks by threat

Tests are in `apps/api/tests`.

| Threat | Check |
|---|---|
| A new route is left open | `test_only_sign_in_and_health_are_public` |
| An outsider or former member reads or changes a Space | `test_space_routes_reject_outsiders_and_former_members` |
| One pair reaches another's memory by its ID | `test_another_pair_cannot_reach_a_memory_through_its_own_space` |
| A stolen refresh token is reused | `test_reused_refresh_token_ends_the_session` |
| A Google or Apple token is forged or replayed | `test_untrusted_google_tokens_are_rejected`, `test_google_token_is_accepted_once`, `test_apple_requires_the_bound_nonce` |
| Someone claims another person's address | `test_another_registration_cannot_capture_an_address`, `test_google_never_joins_a_password_account` |
| Codes or passwords are guessed | `test_codes_expire_and_allow_few_attempts`, `test_attempts_are_limited` |
| A person joins two pairings at once | `test_database_rejects_concurrent_pairings` |
| A file is invalid or a photo carries its location | `test_media_rejection_and_attachment_concurrency`, `test_image_orientation_thumbnail_bound_and_metadata_removal` |
| Saving and unpairing block each other | `test_saving_a_memory_does_not_wait_for_locked_users` |
| An erased account leaves personal data or can sign in | `test_erasing_an_account_keeps_the_partners_space` |
| Logs reveal private content | `test_logs_describe_requests_without_their_values` |

Not covered: an independent security review, real provider sign-in, TLS and limits at the proxy,
bucket permissions, and someone holding an unlocked phone.
