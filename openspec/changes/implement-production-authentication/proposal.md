## Why

Pinus can only be entered with a development credential or a social provider that is not configured yet. People need an account they can create, prove, recover, and keep signed in to before pairing.

## What Changes

- Add email and password accounts: registration, email confirmation, sign-in, and password recovery.
- Store verified addresses and Argon2id password hashes, and keep pending requests apart from users.
- Accept each Google identity token once and refuse to merge accounts that share an address.
- Replace the sign-in screen with the approved welcome screen and add the email screens.
- Offer Google as the only social provider. The Apple backend and adapter stay unused.

## Capabilities

### New Capabilities

- `email-accounts`: Registration, confirmation, sign-in, and recovery by email on the backend.
- `mobile-email-accounts`: The welcome and email account screens in Flutter.

### Modified Capabilities

- `social-authentication`: Google tokens are single use, and address conflicts are reported.
- `mobile-social-login`: Google is the only provider offered.

## Impact

- Adds revision `0006`, SMTP settings, and the `argon2-cffi` and `email-validator` packages to FastAPI.
- Existing users, sessions, pairings, and Spaces keep their IDs. Authentication creates no pairing or Space.
- Needs an email provider and Google client IDs before release.
