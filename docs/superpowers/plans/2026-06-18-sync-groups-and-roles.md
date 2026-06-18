# Sync Groups And Roles Implementation Plan

## Steps

1. Add tests for sync group normalization, role permissions, and command payload round-tripping.
2. Add sync group/role models and extend synchronized command payload with optional group metadata.
3. Surface PeerClock peer summaries from `PeerClockSyncProvider`.
4. Wire group/role settings into `ContentView` command broadcast and remote command filtering.
5. Update sync sheet UI to show group controls and peer list.
6. Run targeted tests, then full iOS test suite and a device build.
