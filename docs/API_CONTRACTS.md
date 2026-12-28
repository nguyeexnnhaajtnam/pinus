# Phase 2 API

All routes below except development sign-in and refresh require an access bearer token. Requests
and responses use JSON where a body is present. The error envelope contains
`error.code`, `error.message`, and `error.request_id`. Responses carry `X-Request-ID` and
`Cache-Control: no-store`. The API returns 401 for unusable sessions, 404 for private resources
outside the caller's membership or unusable invitations, 409 for membership conflicts, and
422 for invalid payloads.

| Method and route | Contract |
|---|---|
| `POST /auth/dev/sign-in` | Takes `credential`. Returns a versioned token pair. Route is disabled without development credentials. |
| `POST /auth/refresh` | Takes `refreshToken`. Returns the replacement `version`, `accessToken`, and `refreshToken`. |
| `POST /auth/sign-out` | Revokes the current session and returns 204. |
| `GET /me` | Returns `id`, a default `display_name`, nullable `avatar_ref`, and nullable `active_space_id`. |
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
