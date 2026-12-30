# DEC-004: Email accounts beside Google

Status: accepted, December 2026.

Pinus supports Google and email with a password. This replaces the choice in
[DEC-002](DEC-002-authentication-strategy.md) to offer only Google and Apple. Apple is not offered
in this phase, and its backend and adapter stay in the code.

- Accounts are never merged because their addresses match.
- Registration and recovery use an emailed code together with a secret kept on the requesting
  device. Emailed links would need a verified domain and app links, which do not exist yet.
- Sessions stay as implemented in FastAPI: 15-minute access and seven days in total.

Details are in [Authentication](../AUTHENTICATION.md).
