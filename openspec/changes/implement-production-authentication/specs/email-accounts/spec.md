## ADDED Requirements

### Requirement: Registration does not create an account until the email is confirmed
The backend SHALL keep a registration pending until the requesting device submits the emailed code, and SHALL create the User and verified address together.

#### Scenario: Code is confirmed
- **WHEN** the requesting device submits the current code within its lifetime
- **THEN** one User is created and a session is returned

#### Scenario: Code is submitted without the device's request token
- **WHEN** a code is submitted with a missing or different request token
- **THEN** the backend rejects it and creates nothing

#### Scenario: Two requests confirm the same address together
- **WHEN** two valid confirmations for one address run concurrently
- **THEN** exactly one account is created

### Requirement: Responses do not reveal accounts
Registration, recovery, and sign-in SHALL answer the same way whether or not the address has an account.

#### Scenario: Address already has an account
- **WHEN** someone registers an address that has an account
- **THEN** the response matches a new registration and the owner is told by email

#### Scenario: Sign-in fails
- **WHEN** the address is unknown, unconfirmed, or the password is wrong
- **THEN** the backend returns the same 401 response

### Requirement: Passwords and codes are stored only as hashes
The backend MUST hash passwords with Argon2id, store codes and request tokens as digests, and never log them.

#### Scenario: Password is saved
- **WHEN** a password is registered or changed
- **THEN** only its Argon2id hash is stored

### Requirement: Password recovery ends existing sessions
A successful password reset SHALL consume its request and revoke every session of the User in the same transaction.

#### Scenario: Password is reset
- **WHEN** a valid reset is submitted
- **THEN** earlier access and refresh tokens stop working and only the new password signs in

### Requirement: Email account operations are limited
The backend SHALL limit code attempts, messages per address, password attempts per email, and requests per network address.

#### Scenario: Limit is reached
- **WHEN** a limit is exceeded
- **THEN** the backend returns 429 with a retry time, or rejects the exhausted code
