# DEC-004: Email accounts beside Google and Apple

Status: accepted, December 2026. Apple was added to the welcome screen in January 2027.

Pinus supports Google, Apple, and email with a password. This replaces the choice in
[DEC-002](DEC-002-authentication-strategy.md) to offer only Google and Apple.

- Accounts are never merged because their addresses match.
- Registration asks for the password once, with a button to show it.
- Registration and recovery use an emailed code together with a secret kept on the requesting
  device. Emailed links would need a verified domain and app links, which do not exist yet.
- Sessions stay as implemented in FastAPI: 15-minute access and seven days in total.

Details are in [Authentication](../AUTHENTICATION.md).
