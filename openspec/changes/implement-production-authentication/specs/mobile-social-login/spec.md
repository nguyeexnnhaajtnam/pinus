## RENAMED Requirements

- FROM: `### Requirement: Mobile supports Google and Apple sign-in`
- TO: `### Requirement: Mobile offers Google sign-in`

## MODIFIED Requirements

### Requirement: Mobile offers Google sign-in
The mobile application SHALL offer Google as the only social provider, and only where it is configured and available on the current platform.

#### Scenario: Provider is available
- **WHEN** Google is configured and supported on the current platform
- **THEN** the application makes its sign-in action available

#### Scenario: Provider is unavailable
- **WHEN** Google is unsupported, unavailable, or not configured
- **THEN** the application disables the action without blocking email accounts
