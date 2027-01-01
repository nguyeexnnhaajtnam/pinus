# local-development-foundation Specification

## Purpose

Provide a reproducible, validated local environment in which developers can run the approved Pinus mobile, API, and database foundation.

## Requirements

### Requirement: Approved repository layout
The project SHALL place the Flutter application in `apps/mobile`, the FastAPI application in `apps/api`, and local infrastructure definitions in `infra`.

#### Scenario: Foundation files are inspected
- **WHEN** a developer inspects the initialized repository
- **THEN** the mobile, API, and infrastructure projects are located in their approved directories

### Requirement: Local database
The local development environment SHALL provide PostgreSQL through Docker Compose.

#### Scenario: Database stack starts
- **WHEN** a developer starts the documented Docker Compose services
- **THEN** PostgreSQL becomes reachable

### Requirement: Migration workflow
The API project SHALL connect to the local database through SQLAlchemy and SHALL provide a documented Alembic workflow for applying migrations.

#### Scenario: Developer prepares a clean database
- **WHEN** a developer follows the documented migration workflow against a fresh local database
- **THEN** all migrations apply successfully

### Requirement: Configuration validation
Each application SHALL validate its required environment configuration and SHALL report missing or invalid values before attempting normal operation.

#### Scenario: Required configuration is missing
- **WHEN** the mobile or API application starts without a required environment value
- **THEN** startup stops or the application presents an explicit configuration error identifying the invalid setting

### Requirement: Reproducible local setup documentation
The repository SHALL document prerequisites, environment-file creation, dependency installation, database startup, migrations, API startup, mobile startup, linting, and tests without requiring a production provider or paid service.

#### Scenario: New developer follows setup guide
- **WHEN** a developer with the documented prerequisites follows the local setup instructions from a clean clone
- **THEN** the database, API, and mobile application can run and communicate locally without committed secrets
