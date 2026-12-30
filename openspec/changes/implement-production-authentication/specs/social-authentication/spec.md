## ADDED Requirements

### Requirement: Google identity tokens are single use
The backend SHALL accept each Google identity token once during its lifetime.

#### Scenario: Token is submitted again
- **WHEN** an accepted Google token is submitted a second time
- **THEN** the backend rejects it and creates no session

### Requirement: Address conflicts are reported without merging
The backend SHALL refuse a first Google sign-in whose verified address belongs to another User.

#### Scenario: Address has a password account
- **WHEN** an unknown Google subject reports an address that has an account
- **THEN** the backend returns 409 and creates or links nothing
