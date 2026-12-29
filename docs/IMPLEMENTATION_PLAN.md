# Pinus implementation plan

Phases 1A, 1B, and 2 established the framework, database invariants, and development-authenticated
Space workflows. Phase 3 adds unified memory APIs, cursor pagination and geotagged projection,
private staged media uploads, and a development Flutter composer and feed.

Before production rollout, verify the identity provider and callback, configure private S3
permissions and staging lifecycle rules, schedule the cleanup command, and test media playback
and feed performance on physical devices. Confirm ownership, replacement membership, account
deletion, and retention before introducing any purge workflow for shared content.

Phase 4 delivers the mobile UI in the Cherry Milk identity, including the Map shell. Phase 5
integrates MapLibre and MapTiler with photo pins, clustering, neutral light and dark map styles,
and cherry accents for selected markers. Onyx remains post-MVP.
