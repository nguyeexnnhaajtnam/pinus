# Pinus implementation plan

Phases 1A, 1B, and 2 established the framework, database invariants, and development-authenticated
Space workflows. Phase 3 adds unified memory APIs, cursor pagination and geotagged projection,
private staged media uploads, and a development Flutter composer and feed.

Pairing (Phase 3.1) and [authentication](AUTHENTICATION.md) with Google and email are implemented.
Before production rollout, finish the items under
[Before production](AUTHENTICATION.md#before-production), configure private S3
permissions and staging lifecycle rules, schedule the media and authentication cleanup commands, and test media playback
and feed performance on physical devices. Confirm ownership, replacement membership, account
deletion, and retention before introducing any purge workflow for shared content.

Phase 4 delivers the mobile UI in the Cherry Milk identity, including the Map shell. Phase 5
integrates MapLibre with photo pins, clustering, neutral light and dark map styles,
and cherry accents for selected markers. Tiles come
from MapTiler, or from OpenFreeMap without a key. Onyx remains post-MVP.

Phase 6 prepares the release. The security review, measurements, restore rehearsal, and production
image are done. The rest waits for the [decisions](DEPLOYMENT.md#decisions-before-release), real
provider accounts, iOS, and physical devices. Phase 7, paid restoration, needs an approved billing
specification.
