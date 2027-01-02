# Authentication

People sign in with Google, Apple, or an email address and password. All three end in the same
`users` row and the same session, and none creates a pairing or a Space. Apple works only on iOS:
Android would need Apple's web flow and a server callback, which are not built, so the button there
says that Apple sign-in is unavailable.

Code: `apps/api/app/modules/auth`, `apps/mobile/lib/features/auth`, `apps/mobile/lib/core/auth`.

## Architecture

```mermaid
flowchart LR
    subgraph Flutter
        Screens[Welcome and email screens] --> Session[AuthenticationController]
        Session --> Secure[(Secure storage)]
        Router[Route guard] --> Session
        Dio[AuthInterceptor] --> Coordinator[Single-flight refresh]
        Coordinator --> Session
    end
    subgraph FastAPI
        R[auth/router.py] --> A[accounts.py: email, codes, recovery]
        R --> S[social.py: Google verification]
        A --> T[service.py: identities and sessions]
        S --> T
        A --> P[passwords.py: Argon2id]
        R --> M[mail.py: SMTP]
    end
    Screens --> R
    Dio --> R
    T --> DB[(PostgreSQL)]
    A --> DB
```

## Application states

```mermaid
stateDiagram-v2
    [*] --> Initializing
    Initializing --> Welcome: no session
    Initializing --> CodeRequired: saved registration or reset
    Initializing --> CheckingPairing: saved session
    Welcome --> CodeRequired: register or forgot password
    CodeRequired --> CheckingPairing: email confirmed
    CodeRequired --> Welcome: abandoned
    CodeRequired --> SignIn: password reset
    Welcome --> SignIn
    SignIn --> CheckingPairing: accepted
    Welcome --> CheckingPairing: Google accepted
    CheckingPairing --> Pairing: unpaired, invited, or choosing a Space
    CheckingPairing --> Home: active Space
    CheckingPairing --> RetryableError: network or server error
    RetryableError --> CheckingPairing: retry
    Pairing --> Home: both people agreed
    Pairing --> Welcome: signed out or revoked
    Home --> Welcome: signed out or revoked
```

`guard` in `apps/mobile/lib/app/router.dart` picks the page. It is a convenience: the API checks
the session and membership on every request. Invitations are pasted codes. The app has no
invitation deep links, so there is no link to carry through sign-in.

## Email registration

```mermaid
sequenceDiagram
    participant App
    participant API
    participant DB as PostgreSQL
    participant Mail as SMTP
    App->>API: POST /auth/register
    API->>API: Normalize email, hash password
    API->>DB: Lock address, check hourly limit, save pending request
    API-->>App: 202 requestToken
    API->>Mail: Code, or "you already have an account"
    App->>API: POST /auth/email/verify requestToken + code
    API->>DB: Lock address and request, consume it
    API->>DB: Create user and verified address, close other requests
    API-->>App: Session
```

Confirming needs two things: the code sent to the address, and the `requestToken` held by the
device that registered. Without the second, someone could register your address with their own
password and wait for you to confirm it for them. Several people can hold a pending request for one
address. The first to confirm owns it, and the others end.

A pending registration is not an account. Signing in before confirming gets the same 401 as a wrong
password. The app returns to the code screen on its own, also after a restart. On another device,
register again.

## Google sign-in

```mermaid
sequenceDiagram
    participant App
    participant Google
    participant API
    participant DB as PostgreSQL
    App->>Google: google_sign_in authenticate
    Google-->>App: ID token
    App->>API: POST /auth/social/google
    API->>Google: Fetch signing keys (cached)
    API->>API: Check signature, issuer, audience, expiry
    API->>DB: Record token as used, find identity by subject
    alt Known subject
        API-->>App: Session
    else Address belongs to another account
        API-->>App: 409 account_conflict
    else New
        API->>DB: Create user, identity, verified address
        API-->>App: Session
    end
```

The subject is the identity key. An ID token works once until it expires, which is the replay
protection for this flow. No Google access or refresh token is requested or stored.

## Accounts that share an address

| Situation | Result |
|---|---|
| Google or password user returns | Same user |
| Google address already has an account | 409. Nothing is linked or created |
| Google user registers the same address by email | 202 as usual. The email says to use Google |
| Pending registration, then Google sign-in with that address | Google user owns it. The pending request is deleted |
| Google account changes its address | Same user, found by subject. The stored address follows unless the account has a password |
| Google does not vouch for the address | User is created without an address |
| Both at once | One wins. PostgreSQL allows one owner per address |

Linking a second method to an existing account is not built. It should start from a signed-in
session, take a fresh Google token, and add the `auth_identities` row to the current user.

## Password recovery

```mermaid
sequenceDiagram
    participant App
    participant API
    participant DB as PostgreSQL
    App->>API: POST /auth/password/forgot
    API-->>App: 202 requestToken, always
    API->>App: Emailed code, only if the account has a password
    App->>API: POST /auth/password/reset requestToken + code + password
    API->>DB: Consume request, replace hash, revoke every session
    API-->>App: 204
    App->>API: POST /auth/login
```

## Session refresh

```mermaid
sequenceDiagram
    participant A as Requests
    participant C as Refresh coordinator
    participant API
    participant DB as PostgreSQL
    A->>API: Expired access token
    API-->>A: 401
    A->>C: One shared refresh
    C->>API: POST /auth/refresh
    API->>DB: Lock session, record old token, rotate both
    API-->>C: New pair
    C-->>A: Retry each request once
    Note over API,DB: The old token again after 10 s revokes the session
```

Access tokens last 15 minutes and sessions seven days. A refresh repeated within 10 seconds is
treated as a race and only rejected. A network or server error keeps the stored session. Only 400,
401, or 403 from the refresh endpoint signs the user out.

## Database

```mermaid
erDiagram
    USERS ||--o| AUTH_ACCOUNT_EMAILS : owns
    USERS ||--o{ AUTH_IDENTITIES : links
    USERS ||--o{ AUTH_SESSIONS : opens
    AUTH_SESSIONS ||--o{ AUTH_CONSUMED_REFRESH : rotated
    USERS {
        uuid id PK
        string display_name
    }
    AUTH_ACCOUNT_EMAILS {
        string email PK
        uuid user_id UK
        timestamptz verified_at
        string password_hash "null for Google only"
        timestamptz password_changed_at
    }
    AUTH_IDENTITIES {
        string provider PK
        string subject PK
        uuid user_id FK
    }
    AUTH_SESSIONS {
        uuid id PK
        uuid user_id FK
        string access_hash UK
        string refresh_hash UK
        timestamptz access_expires_at
        timestamptz expires_at
        timestamptz revoked_at
    }
    AUTH_CONSUMED_REFRESH {
        string digest PK
        uuid session_id FK
        timestamptz consumed_at
    }
    AUTH_ACTION_TOKENS {
        uuid id PK
        string purpose "verify or reset"
        string email
        string secret_digest UK
        string code_digest
        int attempts
        int sends
        timestamptz created_at
        timestamptz sent_at
        timestamptz expires_at
        timestamptz consumed_at
        string display_name
        string password_hash
    }
    AUTH_GOOGLE_EXCHANGES {
        string digest PK
        timestamptz expires_at
    }
```

`auth_account_emails` holds the verified address and password together, so there is one record of
each. `auth_action_tokens` has no user key because a pending registration has no user yet.

Revision `0006` adds these tables and `users.display_name`. Existing users keep their IDs and have
no name until one is set. The API shows "Pinus member" for them. Downgrading to `0005` deletes
passwords and verified addresses, so email accounts can no longer sign in.

## API

| Endpoint | Body | Success |
|---|---|---|
| `POST /auth/register` | `displayName`, `email`, `password` | 202 code request |
| `POST /auth/email/verify` | `requestToken`, `code` | 200 token pair |
| `POST /auth/email/resend` | `requestToken`, `purpose` (`verify` or `reset`) | 202 code request |
| `POST /auth/login` | `email`, `password` | 200 token pair |
| `POST /auth/password/forgot` | `email` | 202 code request |
| `POST /auth/password/reset` | `requestToken`, `code`, `password` | 204 |
| `POST /auth/social/google` | `identityToken` | 200 token pair |
| `POST /auth/refresh` | `refreshToken` | 200 token pair |
| `POST /auth/sign-out` | none, bearer token | 204 |
| `DELETE /auth/account` | none, bearer token | 200 with `eraseAfter` |
| `GET /me` | none, bearer token | `id`, `display_name`, `active_space_id` |

```http
POST /auth/register
{"displayName": "An", "email": "an@example.com", "password": "a long password"}

202 Accepted
{"requestToken": "…", "codeExpiresIn": 1800, "resendAfter": 60}
```

```http
POST /auth/email/verify
{"requestToken": "…", "code": "ABCD2345"}

200 OK
{"version": 1, "accessToken": "…", "refreshToken": "…"}
```

| Status | `error.code` | Meaning |
|---|---|---|
| 400 | `invalid_code` | Wrong, expired, used, or superseded code or request |
| 401 | `unauthorized` | Wrong email or password, or unusable session |
| 404 | `http_error` | Method not configured on this server |
| 409 | `account_conflict` | Google address belongs to another account |
| 422 | `validation_error` | Malformed input |
| 429 | `sign_in_rate_limited`, `email_rate_limited` | Wait, see `Retry-After` |

FastAPI serves the schema at `/openapi.json`. Repeating `register` or `forgot` starts another
request. `resend` keeps the request token and replaces the code.

## Limits and policies

| Rule | Value |
|---|---|
| Password | 10 to 256 characters, any characters, Unicode NFC |
| Email | Trimmed and lowercased. Dots and `+tags` are kept. Non-ASCII local parts are rejected |
| Code | 8 characters, 30 minutes, 5 attempts |
| Resend | After 60 seconds, 5 messages per request |
| Messages to one address | About 5 per hour for each purpose |
| Pending request | 24 hours |
| Attempts from one network address | 10 per minute across sign-in, registration, and recovery |
| Password attempts for one email | 10 per 5 minutes |

The last two are counted in memory per API process. Enforce them at the edge when running several
processes or behind a proxy. The per-address limits let someone who knows an address delay its
owner's sign-in or recovery for a few minutes to an hour.

Run `python -m app.modules.auth.cleanup` daily from `apps/api`. It deletes pending requests older
than 24 hours, expired Google token records, and expired sessions. Expired rows are already refused
without it. It also erases accounts 30 days after their deletion was requested, which nothing else
does. See [DEC-005](decisions/DEC-005-leaving-and-deletion.md).

## Local setup

```sh
docker compose -f infra/compose.yaml up -d --wait   # PostgreSQL and the Mailpit inbox
cd apps/api
uv sync --locked
uv run --locked alembic upgrade head
uv run --locked uvicorn app.main:create_app --factory --no-access-log
```

In `apps/api/.env.pinus`:

```sh
PINUS_SMTP_HOST=127.0.0.1
PINUS_SMTP_PORT=1025
PINUS_SMTP_SECURITY=plain
PINUS_SMTP_SENDER=Pinus <no-reply@example.com>
```

Read messages at http://127.0.0.1:8025. Development sign-in needs a build with
`PINUS_DEV_SIGN_IN=true`. Press and hold the logo on the welcome screen. Release builds omit the
form.

## Production email

Set `PINUS_SMTP_HOST`, `PINUS_SMTP_SENDER`, `PINUS_SMTP_USERNAME`, and `PINUS_SMTP_PASSWORD`.
`PINUS_SMTP_SECURITY` is `starttls` on port 587 by default, or `tls`, usually on port 465. `plain`
is rejected in production and for any host other than loopback. Verify the sender's domain with the
provider, including SPF, DKIM, and DMARC. Without SMTP settings the email endpoints return 404.

Messages go out after the response, with one attempt. A failure is logged as `Account email failed`
without the address, and the person can ask for a new code.

## Google configuration

1. In Google Cloud, set up the OAuth consent screen with the `openid`, `email`, and `profile` scopes.
2. Create a **Web application** client. Its ID is the audience of every token the app sends.
   - API: `PINUS_GOOGLE_AUDIENCES=["<web-client-id>"]`
   - Flutter: `--dart-define=GOOGLE_SERVER_CLIENT_ID=<web-client-id>`
3. Create an **Android** client for each signing key, with package `com.pinus.pinus_mobile` and the
   key's SHA-1. Debug, upload, and Play App Signing keys each need one. For the debug key:
   `keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android`
4. Create an **iOS** client for bundle ID `com.pinus.pinusMobile`. `Info.plist` already has a client
   ID in `GIDClientID` and its reversed form as a URL scheme. Confirm that this client belongs to
   the project used above.

Use separate projects or clients for development and production. Client IDs are not secrets, and
this flow uses no client secret.

## Apple setup

1. In Apple Developer, enable Sign in with Apple for the App ID `com.pinus.pinusMobile`. The
   entitlement is already in the iOS project.
2. Configure both sides:
   - API: `PINUS_APPLE_AUDIENCES=["com.pinus.pinusMobile"]`
   - Flutter: `--dart-define=ENABLE_APPLE_SIGN_IN=true`

## Provider buttons

`ProviderButton` follows the [Google](https://developers.google.com/identity/branding-guidelines)
and [Apple](https://developer.apple.com/design/human-interface-guidelines/sign-in-with-apple) rules.
Do not recolor the logos or reword the labels. Both buttons have the same size, and both are white
on the dark page and black on the light one. Their colors are `CherryMilk.provider`. The Google logo
is the official image, and its label uses Google Sans.

## Troubleshooting

| Symptom | Check |
|---|---|
| "Google sign-in is unavailable in this build" | `GOOGLE_SERVER_CLIENT_ID` is missing from the build |
| "Apple sign-in is unavailable in this build" | The app is not on iOS, or `ENABLE_APPLE_SIGN_IN` is missing from the build |
| Google's account sheet closes or fails on Android | Package name and SHA-1 of the installed build's key |
| Google returns 401 | `PINUS_GOOGLE_AUDIENCES` must contain the web client ID |
| Email endpoints return 404 | SMTP settings are missing |
| No message arrives | API log for `Account email failed`, then the hourly limit |
| Release build shows a configuration error | `API_BASE_URL` must use HTTPS |

## Before production

- Real Google sign-in on Android and iOS, and real Apple sign-in on an iPhone. Automated tests sign
  tokens with a local key.
- Apple sign-in on Android, or a decision to hide its button there.
- An email provider, verified domain, and a delivery test.
- A release signing key. [Without one](DEPLOYMENT.md#android-release), the Android release build is
  unsigned.
- HTTPS termination and rate limits at the edge.
- Terms of Service and Privacy Policy, which app stores require. Google Play also asks for a web page
  where people can request account deletion.
- Revoking Sign in with Apple tokens when an account is deleted, which needs the Apple developer key.
- App Store guideline 4.8 on login services. Sign in with Apple is meant to satisfy it, so it must
  work in the submitted build.
- Account linking, a compromised-password check, and a session list.
