# Pinus API

Email accounts, Google sign-in, and sessions are described in [Authentication](AUTHENTICATION.md#api).

## Phase 3.1 Pair-first API

The current onboarding uses the following authenticated endpoints. Standalone Space creation,
Space-scoped invitations, unilateral leave, and the old Space deletion request routes are retired.
Space reads, membership reads, and all existing content, media, and Map paths continue.

| Endpoint | Result |
|---|---|
| `GET /pairing/current` | Current pairing, outgoing invitation metadata, or unpaired status |
| `POST /pairing/invitations` | Single-use independent invitation and one-time raw token |
| `POST /pairing/invitations/accept` | Accept token and return active Space or selection state |
| `DELETE /pairing/invitations/{id}` | Revoke an owned pending invitation |
| `GET /pairing/{id}/history` | Eligible historical Space IDs visible to the exact pair during selection |
| `POST /pairing/{id}/space` | Record the caller's new-Space vote with `{}`. `restore_space_id` requires verified entitlement. |
| `DELETE /pairing/{id}/selection` | Cancel a pairing that has yet to activate |
| `POST /pairing/{id}/unpair` | Start or return the current unpair request |
| `POST /pairing/{id}/unpair/{request_id}/{action}` | Non-requester approves/rejects, or requester cancels |

The sections below also record historical Phase 2 contracts. Use the Pair-first routes for
pairing and unpairing.

All routes below except sign-in and refresh require an access bearer token. Requests
and responses use JSON where a body is present. The error envelope contains
`error.code`, `error.message`, and `error.request_id`. Responses carry `X-Request-ID` and
`Cache-Control: no-store`. The API returns 401 for unusable sessions, 404 for private resources
outside the caller's membership or unusable invitations, 409 for membership conflicts, and
422 for invalid payloads.

| Method and route | Contract |
|---|---|
| `POST /auth/dev/sign-in` | Takes `credential`. Returns a versioned token pair. Route is disabled without development credentials. |
| `POST /auth/social/google` | Takes `identityToken`. Returns a token pair. Each token works once. Returns 409 when the address has another account and 404 without configured Google audiences. |
| `POST /auth/social/apple` | Takes `identityToken` and `rawNonce`. Returns a token pair. Returns 404 without configured Apple audiences. |
| `POST /auth/refresh` | Takes `refreshToken`. Returns the replacement `version`, `accessToken`, and `refreshToken`. Reusing an old token after 10 seconds revokes the session. |
| `POST /auth/sign-out` | Revokes the current session and returns 204. |
| `GET /me` | Returns `id`, `display_name` ("Pinus member" when unset), nullable `avatar_ref`, and nullable `active_space_id`. |
| `POST /spaces` | Takes an optional empty object. Returns 201 with `id`. |
| `GET /spaces/current` | Returns `id` and `can_invite`, or JSON null. |
| `GET /spaces/{id}` | Returns the active member's Space reference. |
| `GET /spaces/{id}/members` | Returns active members with `user_id` and `joined_at`. |
| `POST /spaces/{id}/leave` | Closes the membership and returns 204. |
| `POST /spaces/{id}/invitations` | Returns 201 with `id`, `token`, and `expires_at`. |
| `GET /spaces/{id}/invitation` | Returns current invitation metadata or null. The raw token is available only at issuance. |
| `DELETE /spaces/{id}/invitations/{invitation_id}` | The issuer can revoke an unconsumed invitation. Returns 204. |
| `POST /invitations/accept` | Takes `token`. Returns `{id}` for the joined Space. |
| `GET /spaces/{id}/deletion-request` | Returns nullable request `id` and `approved_by`. |
| `POST /spaces/{id}/deletion-request` | Starts a request or returns the existing one. |
| `POST /spaces/{id}/deletion-request/{request_id}/approve` | Adds the caller's approval and returns `{deleted}`. A completed request tombstones the Space. |
| `DELETE /spaces/{id}/deletion-request/{request_id}` | An active member cancels or rejects the request. Returns 204. |

Space profile updates need a defined editable profile. Ownership-dependent operations and
replacement enrollment remain gated. Shared memory HTTP routes and media are outside Phase 2.

## Phase 3 endpoints

All paths in this table begin with `/spaces/{space_id}` and require an active member.

| Method and suffix | Contract |
|---|---|
| `GET /items` | Returns `items` and nullable `next_cursor`. Use `limit` from 1 to 50 and pass `cursor` unchanged. |
| `POST /items` | Accepts optional `body`, `location`, and ordered `media_ids`. Returns the published memory with 201. |
| `GET /items/{id}` | Returns one visible memory with authorship, editor, timestamps, and version. |
| `PATCH /items/{id}` | Supplies the current `version` and changed fields. Explicit null clears body or location. An empty `media_ids` clears attachments. |
| `DELETE /items/{id}?version=...` | Tombstones the memory and returns 204. |
| `GET /map` | Returns geotagged marker IDs, location, and optional `thumbnail_id`, with the same cursor envelope. |
| `POST /media/uploads` | Takes `mime_type` and `size`. Returns reservation ID, signed staging PUT URL, exact headers, and expiration. |
| `POST /media/uploads/{id}/complete` | Validates and seals the uploader's reservation. Returns the same asset ID on a successful retry. |
| `GET /media/{id}/access` | Returns a short-lived preview URL. Pass `original=true` for a validated full-size image or playable MP4. |

Location has `latitude`, `longitude` and optional `place_name`. Each attachment in an item
contains ID, MIME type, dimensions, and optional duration. Feed and Map carry references only.
A stale edit/delete returns 409 with `stale_memory`. Missing or unauthorized content returns
404. Invalid content/media returns 422. Storage failures return 503.
