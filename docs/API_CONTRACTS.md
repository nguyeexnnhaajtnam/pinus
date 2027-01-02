# Pinus API

Email accounts, Google sign-in, and sessions are described in [Authentication](AUTHENTICATION.md#api).

## Phase 3.1 Pair-first API

These authenticated endpoints cover pairing and unpairing. Only pairing creates a Space, and only
unpairing closes one.

| Endpoint | Result |
|---|---|
| `GET /pairing/current` | Current pairing, outgoing invitation metadata, or unpaired status. `can_leave_at` is when the requester of a pending unpair can leave alone. `partner_erased` is true when the other account no longer exists. |
| `POST /pairing/invitations` | Single-use independent invitation and one-time raw token. Returns 429 with `Retry-After` after five in 15 minutes. |
| `POST /pairing/invitations/accept` | Accept token and return active Space or selection state |
| `DELETE /pairing/invitations/{id}` | Revoke an owned pending invitation |
| `GET /pairing/{id}/history` | Eligible historical Space IDs visible to the exact pair during selection |
| `POST /pairing/{id}/space` | Record the caller's new-Space vote with `{}`. `restore_space_id` requires verified entitlement. |
| `DELETE /pairing/{id}/selection` | Cancel a pairing that has yet to activate |
| `POST /pairing/{id}/unpair` | Start or return the current unpair request. Ends the pairing at once if the partner was erased. |
| `POST /pairing/{id}/unpair/{request_id}/{action}` | The partner can `approve`. The requester can `cancel`, or `leave` from `can_leave_at`. Anything earlier returns 409. |

## Sign-in and Spaces

All routes below except sign-in and refresh require an access bearer token. Requests
and responses use JSON where a body is present. The error envelope contains
`error.code`, `error.message`, and `error.request_id`. Responses carry `X-Request-ID` and
`Cache-Control: no-store`. The API returns 401 for unusable sessions, 404 for private resources
outside the caller's membership or unusable invitations, 409 for conflicts, 413 with
`body_too_large` for bodies over 512 KiB, and 422 for invalid payloads.

| Method and route | Contract |
|---|---|
| `POST /auth/dev/sign-in` | Takes `credential`. Returns a versioned token pair. Route is disabled without development credentials. |
| `POST /auth/social/google` | Takes `identityToken`. Returns a token pair. Each token works once. Returns 409 when the address has another account and 404 without configured Google audiences. |
| `POST /auth/social/apple` | Takes `identityToken` and `rawNonce`. Returns a token pair. Returns 404 without configured Apple audiences. |
| `POST /auth/refresh` | Takes `refreshToken`. Returns the replacement `version`, `accessToken`, and `refreshToken`. Reusing an old token after 10 seconds revokes the session. |
| `POST /auth/sign-out` | Revokes the current session and returns 204. |
| `DELETE /auth/account` | Signs out every session and returns `eraseAfter`. Signing in before then cancels the deletion. |
| `GET /me` | Returns `id`, `display_name` ("Pinus member" when unset), nullable `avatar_ref`, and nullable `active_space_id`. |
| `GET /spaces/current` | Returns `id`, or JSON null. |
| `GET /spaces/{id}` | Returns the active member's Space reference. |
| `GET /spaces/{id}/members` | Returns active members with `user_id`, `display_name`, `is_me`, and `joined_at`. An erased person is called "Former member". |

## Phase 3 endpoints

All paths in this table begin with `/spaces/{space_id}` and require an active member.

| Method and suffix | Contract |
|---|---|
| `GET /items` | Returns `items` and nullable `next_cursor`. Use `limit` from 1 to 50 and pass `cursor` unchanged. |
| `POST /items` | Accepts optional `body`, `location`, and ordered `media_ids`. Returns the published memory with 201. |
| `GET /items/{id}` | Returns one visible memory with authorship, editor, timestamps, and version. |
| `PATCH /items/{id}` | Supplies the current `version` and changed fields. Explicit null clears body or location. An empty `media_ids` clears attachments. |
| `DELETE /items/{id}?version=...` | Tombstones the memory and returns 204. |
| `GET /map` | Returns geotagged marker IDs, location, and optional `thumbnail_id`, with the same cursor envelope. `limit` is 1 to 500 and defaults to 500. |
| `POST /media/uploads` | Takes `mime_type` and `size`. Returns reservation ID, signed staging PUT URL, exact headers, and expiration. |
| `POST /media/uploads/{id}/complete` | Validates and seals the uploader's reservation. Returns the same asset ID on a successful retry. |
| `GET /media/{id}/access` | Returns a short-lived preview URL. Pass `original=true` for a validated full-size image or playable MP4. |

Location has `latitude`, `longitude` and optional `place_name`. Each attachment in an item
contains ID, MIME type, dimensions, and optional duration. Feed and Map carry references only.
A stale edit/delete returns 409 with `stale_memory`. Missing or unauthorized content returns
404. Invalid content/media returns 422. Storage failures return 503.
