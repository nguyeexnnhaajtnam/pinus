# Running Pinus in production

Nothing is deployed yet. The hosting provider and region, the email provider, and the release key
still need a decision, and the [account rules](#decisions-before-release) below come first. This
page describes what any deployment needs, and says which steps have been rehearsed.

## Parts

One API container, one PostgreSQL database, and one private S3-compatible bucket. Phones talk to the
API over HTTPS and exchange files with the bucket directly through signed links. Email goes out
through an SMTP provider. There is no queue, cache, or second service.

The image comes from `apps/api/Dockerfile`. CI builds it, migrates a database with it, and checks
that it starts. Run it behind a proxy or load balancer that ends HTTPS.

Uploads are checked inside the API process, two at a time. Each may hold a 40 MiB video and run
FFmpeg, so give the container memory to spare and measure it on the chosen host.

## Settings

Keep these in the host's secret store, never in the image or in Git.

| Setting | Value |
|---|---|
| `PINUS_ENVIRONMENT` | `production`, already set in the image. Development sign-in is refused and the API description is hidden. |
| `PINUS_DATABASE_URL` | `postgresql+asyncpg://USER:PASSWORD@HOST/DATABASE?ssl=verify-full` |
| `PGSSLROOTCERT` | The database provider's CA file, needed by `verify-full`. Nothing enforces TLS if the URL leaves `ssl` out. |
| `FORWARDED_ALLOW_IPS` | The proxy's address. Without it, everyone shares the proxy's sign-in limit. With `*`, callers can invent an address, so use that only if the container cannot be reached except through the proxy. |
| `PINUS_MEDIA_BUCKET`, `PINUS_MEDIA_REGION`, `PINUS_MEDIA_ENDPOINT` | The private bucket. The endpoint must use HTTPS and be reachable from phones. |
| `PINUS_MEDIA_ACCESS_KEY`, `PINUS_MEDIA_SECRET_KEY` | A key limited to reading, writing, and deleting objects in that bucket. Leave both out if the host supplies credentials. |
| `PINUS_GOOGLE_AUDIENCES`, `PINUS_APPLE_AUDIENCES`, `PINUS_SMTP_*` | See [Authentication](AUTHENTICATION.md). |

Sign-in limits are counted in each process. With more than one, enforce them at the proxy.

## Releasing a version

1. Back up the database.
2. Run `alembic upgrade head` once, in a container of the new image, before replacing the API.
3. Start the new image. Send it traffic when `/ready` returns 200. `/health` does not check the
   database.
4. Sign in with a test pair, open Space and Map, and add and delete a photo.

Migrations never run by themselves at startup.

**Going back:** start the previous image. That is safe while the new version's migrations only
added things, so check each one before release. Do not run `alembic downgrade` in production: it
drops the columns and tables of the newer version along with what people saved in them. If a migration damages data, restore the
backup into a new database instead.

## Scheduled jobs

Run both with the same image and settings:

- `python -m app.modules.auth.cleanup` daily: old pending requests, token records, and sessions. It
  also erases accounts whose 30 days are over, so deletion stops working if this job stops.
- `python -m app.modules.media.cleanup` hourly: temporary copies of every upload, and uploads
  that were never used. It also deletes the memories and files of Spaces that closed 14 days ago, for
  good. It exits with an error
  if any removal failed, and can be run again.

Also expire objects under `staging/` after a day in the bucket's own rules. Never expire
`validated/`, which holds people's photos and videos.

## Backup and restore

Turn on the database provider's automatic backups with point-in-time recovery, and versioning on the
bucket. How long to keep either depends on the erasure rules that are still to be decided.

A restore was rehearsed on a made-up local database with 204,900 memories:

```sh
pg_dump -Fc -d "$SOURCE" -f pinus.dump          # 2.0 s, 14 MB
createdb pinus_restore
pg_restore --no-owner --exit-on-error -d pinus_restore pinus.dump   # 5.4 s
```

Row counts, memory text, the migration revision, and the six triggers matched, and `alembic check`
found no drift. Times on a hosted database will differ. Restoring bucket objects has not been
rehearsed.

Always restore into a new database, check it, and then point `PINUS_DATABASE_URL` at it. A database
older than the bucket is fine: extra objects stay unused. A bucket older than the database leaves
memories without their photos, so keep versions in the bucket at least as long as database backups.

Rehearse again on the chosen host before release, and regularly after that.

## Watching it

The API writes one JSON line per request with `event`, `request_id`, `method`, `route`, `status`, and
`ms`. Failures add a line with the error's type and code locations. Neither holds IDs, text, or
addresses. Keep `--no-access-log`, because access logs would contain full paths. Alert on:

- `/ready` failing.
- Status 500 or 503, and lines with `"event": "failure"`.
- `Account email failed`.
- Rising `ms`, and many 429 replies on `/auth` routes.
- A failed or missing cleanup or backup.
- Database storage and connections. Each process opens up to 15.

The app shows its user no request ID yet, so match a report to the logs by time.

## Speed

Measured with `apps/api/perf/measure.py` on a development PC, with API and database on one machine and
4,000 people, 204,900 memories, and 102,288 photos. These show where time goes and are not promises
about a hosted service.

| Request | One client | 20 clients at once |
|---|---|---|
| Space feed, median / slowest 5% | 12 / 13 ms | 158 / 294 ms, 114 requests a second |
| Map with 2,500 places | 168 ms in 5 requests, 724 ms in 50 before | |

Every query used an index and took less than 1 ms. To repeat it, migrate an empty local database
named `pinus_perf`, then run `seed` and `run`.

## Android release

Create an upload key once, and keep it and its passwords in a password manager with a second copy:

```sh
keytool -genkeypair -v -keystore pinus-upload.jks -alias upload -keyalg RSA -keysize 4096 -validity 10000
```

Put the file in `apps/mobile/android` and describe it in `apps/mobile/android/key.properties`. Git
ignores both.

```properties
storeFile=pinus-upload.jks
storePassword=...
keyAlias=upload
keyPassword=...
```

Then run `flutter build appbundle --release --dart-define-from-file=...` with the production
configuration. Without `key.properties` the build is unsigned and cannot be installed. Register the
SHA-1 of the upload key and of Google Play's signing key for Google sign-in. Android backup and
device transfer leave the app's data out, so people sign in again on a new phone.

## Decisions before release

- How long to keep backups, which still hold erased accounts and emptied Spaces until they expire. Restoring one brings back accounts erased since, which then have to
  be erased again.
- Data export, and how abuse is reported. [DEC-005](decisions/DEC-005-leaving-and-deletion.md) covers deletion
  and leaving.
- Hosting provider and region, and the cost that follows from them.
- Email provider and domain.
- Who holds the release key and the provider accounts.
- Map tiles for a commercial release. The app uses MapTiler's free plan, which is for non-commercial
  use and requires its logo. OpenFreeMap needs neither, and comes without a service guarantee.

The remaining checks are under [Before production](AUTHENTICATION.md#before-production).
