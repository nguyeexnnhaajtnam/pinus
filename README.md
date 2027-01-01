# Pinus

Pinus is a private shared-memory app for two people: a Flutter app backed by FastAPI and PostgreSQL.

- `apps/mobile`: Flutter application
- `apps/api`: FastAPI service
- `infra`: local PostgreSQL and mail inbox
- `docs`: design, contracts, and [progress](docs/PROGRESS.md)

Development needs Flutter 3.44.8, [uv](https://docs.astral.sh/uv/), and Docker. Do not commit `.env`
files. CI runs the same checks as the commands below.

## Local development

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

From `apps/mobile`, run `flutter pub get --enforce-lockfile`,
`dart format --output=none --set-exit-if-changed lib test`, `flutter analyze`, and `flutter test`.
Windows native plugin setup requires symlink support.
Run the app with `flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000` on the Android
emulator and start Uvicorn with `--host 0.0.0.0` if the emulator cannot reach the loopback listener.
Use the host address appropriate to your platform.

See [architecture](docs/ARCHITECTURE.md), [deployment](docs/DEPLOYMENT.md), and
[progress](docs/PROGRESS.md).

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
