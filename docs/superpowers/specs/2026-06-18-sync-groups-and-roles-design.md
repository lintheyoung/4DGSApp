# RigCapture Sync Groups And Roles Design

## Goal

Add an application-level sync group and capture role on top of PeerClock so a multi-iPhone rig can clearly show discovered peers and let one device act as the recording controller while other devices participate.

## Design

- Keep PeerClock coordinator automatic. The PeerClock coordinator is a clock-sync implementation detail, not the operator's recording role.
- Add `SyncGroupSettings` with:
  - `groupID`: normalized app-level rig group, default `rig-01`.
  - `role`: `controller` or `participant`.
- A Controller can arm synchronized recording.
- A Participant follows remote synchronized recording commands only when `group_id` matches its local group.
- Remote commands from another group are ignored.
- Legacy commands without `group_id` are accepted only by the default group, preserving local test compatibility without leaking into custom groups.
- Sync UI shows:
  - Local group and role controls.
  - PeerClock clock status.
  - Discovered peers with connection state, device name, coordinator marker, RTT, and confidence when available.

## Non-Goal

This version does not force a specific PeerClock clock coordinator. If we later need deterministic clock topology, evaluate PeerClock star/auto topology separately from recording control.
