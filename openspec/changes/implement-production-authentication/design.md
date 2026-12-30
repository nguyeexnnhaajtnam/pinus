## Context

FastAPI owns sessions, provider identities, and pairing. Diagrams, limits, and the API are in [Authentication](../../../docs/AUTHENTICATION.md).

## Decisions

- **Pending requests are not users.** Registration and recovery live in `auth_action_tokens`, so an unconfirmed address never reserves an account.
- **A code and a device secret.** Confirming needs the emailed code and the secret returned to the requesting device. A code alone would let someone choose the password for an address they do not own. Links were rejected because there is no verified domain or app link yet.
- **No merging by address.** A Google address that has another account returns 409. Linking needs a signed-in session and is left for later.
- **Reset ends every session.** The person signs in again with the new password.
- **SMTP only.** Any provider works without a new dependency or a vendor choice.

## Risks

- Request limits per network address and password limits per email are held in process memory. Several API processes need limits at the edge.
- Someone who knows an address can use up its hourly message allowance.
- Real Google sign-in and email delivery are unverified without provider accounts.
