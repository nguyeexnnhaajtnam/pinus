# Pinus

For the current FastAPI foundation, see [Phase 1A local development](#phase-1a-local-development).

Pinus is a Flutter mobile application backed by a NestJS modular monolith. This repository currently provides the local technical foundation only.

## Supported toolchain

- Flutter 3.44.8 and Dart 3.12.2
- Node.js 24.19.0 and npm 12.0.2
- Docker Engine 29.6.2 and Docker Compose 5.3.1

The CI workflow pins the same Flutter and Node major/tool versions. Docker versions newer than those listed should remain compatible with the Compose file.
The pinned PostGIS image runs as `linux/amd64`; Docker Desktop uses emulation on Apple Silicon because this upstream tag does not publish an ARM64 manifest.

## Repository layout

- `apps/mobile`: Flutter application
- `apps/api`: NestJS API
- `infrastructure`: local PostgreSQL/PostGIS Docker Compose configuration

## Local setup

1. Install the supported toolchain above.
2. Copy `infrastructure/.env.example` to `infrastructure/.env` and change local credentials if needed.
3. Copy `apps/api/.env.example` to `apps/api/.env`; keep its database credentials aligned with the infrastructure file.
4. Start PostgreSQL/PostGIS:

   ```sh
   docker compose --env-file infrastructure/.env -f infrastructure/docker-compose.yml up -d
   ```

5. Prepare and run the API:

   ```sh
   cd apps/api
   npm ci
   npm run prisma:generate
   npm run prisma:deploy
   npm run start:dev
   ```

   The API is available at `http://localhost:3000`, Swagger at `http://localhost:3000/docs`, and health at `http://localhost:3000/health`.

6. In another terminal, run the mobile app:

   ```sh
   cd apps/mobile
   flutter pub get
   flutter run --dart-define=API_BASE_URL=http://localhost:3000
   ```

   For the Android emulator, use `http://10.0.2.2:3000`. For the iOS Simulator, use `http://localhost:3000`. A physical device must use the development machine's LAN address and permit local network access.

Missing or malformed API configuration produces an explicit configuration-error screen. Do not commit `.env` files; only safe `.env.example` templates belong in source control.

## Quality commands

Backend:

```sh
cd apps/api
npm run format:check
npm run lint
npm test -- --runInBand
npm run test:e2e -- --runInBand
```

Mobile:

```sh
cd apps/mobile
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

## Local database verification

```sh
docker compose --env-file infrastructure/.env -f infrastructure/docker-compose.yml exec postgres \
  psql -U pinus -d pinus -c "SELECT PostGIS_Version();"
```

Local volumes persist between restarts. Removing a volume destroys local data and is intentionally not part of the setup workflow.
## Phase 1A local development

The Flutter app and FastAPI foundation live in this repository. The older NestJS instructions
below apply to the legacy backend.

From the repository root, start PostgreSQL with
`docker compose -f infra/compose.yaml up -d --wait`. Copy the root `.env.example` to
`apps/api/.env.pinus`. The included credentials are for the loopback development instance only.
Set `PINUS_DATABASE_URL` with the `postgresql+asyncpg` driver. Use a separate disposable database
for database tests. Provide production settings through the deployment secret store.

From `apps/api`, run `uv sync --locked` and
`uv run --locked uvicorn app.main:create_app --factory --no-access-log`.
The API listens at port 8000 and exposes `/health` and `/ready`.
Run `uv run --locked ruff check app tests alembic`,
`uv run --locked ruff format --check app tests alembic`, and `uv run --locked pytest`.
For the Phase 1B schema and disposable database tests, see [database design](docs/DATABASE_DESIGN.md).

From `apps/mobile`, run `flutter pub get --enforce-lockfile`, `flutter analyze`, and `flutter test`.
Windows native plugin setup requires symlink support.
Run the app with `flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000` on the Android
emulator and start Uvicorn with `--host 0.0.0.0` if the emulator cannot reach the loopback listener.
Use the host address appropriate to your platform.

See [architecture](docs/ARCHITECTURE.md) and [progress](docs/PROGRESS.md).

## Phase 2 development workflow

Apply `uv run --locked alembic upgrade head` to your disposable development database. In
`apps/api/.env.pinus` set `PINUS_ENVIRONMENT=development` and `PINUS_DEV_CREDENTIALS` to a JSON
object mapping test UUIDs to distinct randomly generated secrets. Generate one secret per test
user with `python -c "import secrets; print(secrets.token_urlsafe(32))"`. Keep these values in
the ignored local environment file. Start FastAPI with the command above.

Add `--dart-define=PINUS_DEV_SIGN_IN=true` to the Flutter run command. Release builds ignore it.
Press and hold the logo on the welcome screen, enter one configured credential, and copy the pairing invitation. Use another device or sign out and sign
in with a second credential to accept it. For the automated suite, point
`PINUS_TEST_DATABASE_URL` at an upgraded disposable loopback database named `pinus_phase1b`.
The HTTP integration fixture starts Uvicorn on a loopback ephemeral port.

See [API contracts](docs/API_CONTRACTS.md) and [security model](docs/SECURITY_MODEL.md).
Email accounts and Google sign-in need the settings in [Authentication](docs/AUTHENTICATION.md).

## Phase 3 development media

Set `PINUS_MEDIA_BUCKET` to an existing private bucket and optionally set
`PINUS_MEDIA_ENDPOINT` and `PINUS_MEDIA_REGION` for a compatible S3 service. Use the SDK
credential chain or fill `PINUS_MEDIA_ACCESS_KEY` and `PINUS_MEDIA_SECRET_KEY` in the ignored
environment file. The endpoint must be reachable from both FastAPI and Flutter because signed
URLs preserve its host. For Android debug with loopback storage, forward both service ports
with ADB reverse and build with a loopback API URL. Use HTTPS for a shared environment.

Development proposals default to 10 MiB per image, 40 MiB per video, six attachments per memory,
and 90 seconds per H.264 MP4. Override with `PINUS_IMAGE_MAX_BYTES`, `PINUS_VIDEO_MAX_BYTES`,
`PINUS_MEMORY_MAX_ATTACHMENTS`, and `PINUS_VIDEO_MAX_SECONDS`. Supported inputs are configured
with the JSON list `PINUS_MEDIA_FORMATS` and default to JPEG, PNG, WebP, and MP4.
Upload reservations expire after 10 minutes. Ready uploads can be attached for 24 hours.

Run `uv run --locked python -m app.modules.media.cleanup` periodically from `apps/api`.
The command is retryable and reports failed rows without marking them cleaned. Give the storage
bucket a staging-only lifecycle rule as a fallback. Shared content retains its stored binaries.

To enable the opt-in S3 tests, use a disposable loopback endpoint and a private bucket with a
`pinus-test-` prefix. Set `PINUS_TEST_MEDIA_ENDPOINT`, `PINUS_TEST_MEDIA_BUCKET`,
`PINUS_TEST_MEDIA_ACCESS_KEY`, and `PINUS_TEST_MEDIA_SECRET_KEY` alongside the test database URL.
