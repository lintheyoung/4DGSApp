# PeerClock Scheduled Recording Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a synchronized recording mode where each iPhone manually arms capture, selects the same PeerClock-derived future start slot, records for a selected duration, and writes shared timeline timestamps into the capture output.

**Architecture:** Add a small sync layer around the current `ManualCameraController`: `SyncClockProvider` exposes PeerClock or local time, `SynchronizedRecordingScheduler` computes shared start/stop slots, and `ScheduledCaptureGate` decides when samples become valid. Existing immediate recording remains available, while scheduled recording augments `session.json` and `frames.jsonl` with PeerClock metadata.

**Tech Stack:** Swift 5, SwiftUI, AVFoundation, PeerClock Swift Package, XcodeGen, XCTest.

---

## File Structure

Create these files:

- `RigCapture/Sync/SyncClockProvider.swift`: clock source protocol, status enum, snapshot model, local fallback provider.
- `RigCapture/Sync/SynchronizedRecordingScheduler.swift`: duration choices and shared slot calculation.
- `RigCapture/Sync/ScheduledCaptureGate.swift`: pure sample gating logic for scheduled starts and fixed auto-stop.
- `RigCapture/Sync/PeerClockSyncProvider.swift`: PeerClock wrapper for live devices.
- `RigCapture/Models/SynchronizedRecordingPresentation.swift`: UI presentation model for sync status, duration, slot, and countdown.
- `RigCapture/UI/SynchronizedRecordingView.swift`: SwiftUI controls and status display.
- `RigCaptureTests/SynchronizedRecordingSchedulerTests.swift`: slot and duration tests.
- `RigCaptureTests/ScheduledCaptureGateTests.swift`: sample acceptance and stop tests.
- `RigCaptureTests/SyncClockProviderTests.swift`: local provider and snapshot encoding tests.
- `RigCaptureTests/SynchronizedRecordingPresentationTests.swift`: UI presentation behavior tests.

Modify these files:

- `project.yml`: add PeerClock Swift package dependency and add a `Sync` source folder automatically via existing `sources: RigCapture`.
- `RigCapture/App/Info.plist`: add local network permission and Bonjour service names.
- `RigCapture/Models/FrameRecord.swift`: add optional shared-time fields.
- `RigCapture/Models/SessionManifest.swift`: expand `sync` with PeerClock and schedule metadata.
- `RigCapture/Storage/SessionManager.swift`: accept optional sync metadata when creating a session.
- `RigCapture/Capture/ManualCameraController.swift`: accept a scheduled recording request, gate samples by shared time, and auto-stop fixed-duration sessions.
- `RigCapture/UI/ContentView.swift`: own the sync provider, duration selection, schedule state, and wire the new view.
- `RigCapture/UI/RecordingView.swift`: show scheduled armed/preparing states if represented in `RecordingState`.
- `RigCapture/Models/RecordingState.swift`: leave unchanged for the first implementation; keep schedule/armed UI state in `ContentView` and use existing `preparing`, `recording`, and `stopping` controller states.
- Existing tests in `RigCaptureTests/SessionManagerTests.swift` and any `FrameRecord` tests: update expected JSON fields while keeping backwards-compatible nil encoding behavior.

Use `xcodegen generate` after editing `project.yml` so the project file includes new source files and package dependency.

---

## Task 1: Add PeerClock Dependency and App Permissions

**Files:**

- Modify: `project.yml`
- Modify: `RigCapture/App/Info.plist`
- Verify generated: `RigCapture.xcodeproj/project.pbxproj`

- [ ] **Step 1: Update `project.yml` with PeerClock package**

Add this top-level package block after `settings`:

```yaml
packages:
  PeerClock:
    url: https://github.com/hakaru/PeerClock.git
    from: 0.4.3
```

Add the dependency under the `RigCapture` target:

```yaml
    dependencies:
      - package: PeerClock
```

The `RigCapture` target should still keep:

```yaml
    sources:
      - path: RigCapture
```

- [ ] **Step 2: Add local network usage strings**

In `RigCapture/App/Info.plist`, add:

```xml
  <key>NSLocalNetworkUsageDescription</key>
  <string>RigCapture uses the local network to synchronize recording clocks across iPhones.</string>
  <key>NSBonjourServices</key>
  <array>
    <string>_peerclock._udp</string>
    <string>_peerclockstar._tcp</string>
    <string>_peerclock-mpc._tcp</string>
    <string>_peerclock-mpc._udp</string>
  </array>
```

Place these near the other privacy usage descriptions.

- [ ] **Step 3: Regenerate the Xcode project**

Run:

```bash
xcodegen generate
```

Expected: command exits 0 and `RigCapture.xcodeproj/project.pbxproj` now contains `XCRemoteSwiftPackageReference` for PeerClock and a package product dependency on `PeerClock`.

- [ ] **Step 4: Verify the app builds after dependency wiring**

Run:

```bash
xcodebuild build \
  -project RigCapture.xcodeproj \
  -scheme RigCapture \
  -configuration Debug \
  -destination 'generic/platform=iOS'
```

Expected: build succeeds. If package resolution requires network, allow Xcode to resolve `hakaru/PeerClock` at `0.4.3` or newer compatible version.

- [ ] **Step 5: Commit**

```bash
git add project.yml RigCapture/App/Info.plist RigCapture.xcodeproj/project.pbxproj
git commit -m "chore: add PeerClock dependency"
```

---

## Task 2: Add Sync Clock Models and Shared Slot Scheduler

**Files:**

- Create: `RigCapture/Sync/SyncClockProvider.swift`
- Create: `RigCapture/Sync/SynchronizedRecordingScheduler.swift`
- Test: `RigCaptureTests/SyncClockProviderTests.swift`
- Test: `RigCaptureTests/SynchronizedRecordingSchedulerTests.swift`

- [ ] **Step 1: Write failing tests for sync snapshots**

Create `RigCaptureTests/SyncClockProviderTests.swift`:

```swift
import XCTest
@testable import RigCapture

final class SyncClockProviderTests: XCTestCase {
    func testLocalHostClockProviderReportsLocalOnlySnapshot() {
        let provider = LocalHostClockProvider(now: { 123_456_789 })

        let snapshot = provider.snapshot()

        XCTAssertEqual(snapshot.source, "local_host")
        XCTAssertEqual(snapshot.status, .localOnly)
        XCTAssertNil(snapshot.localPeerID)
        XCTAssertNil(snapshot.coordinatorPeerID)
        XCTAssertFalse(snapshot.isCoordinator)
        XCTAssertNil(snapshot.offsetMs)
        XCTAssertNil(snapshot.rttMs)
        XCTAssertNil(snapshot.confidence)
        XCTAssertEqual(snapshot.capturedAtPeerClockNs, 123_456_789)
    }

    func testSyncClockSnapshotEncodesSnakeCaseKeys() throws {
        let snapshot = SyncClockSnapshot(
            source: "peerclock",
            status: .synced,
            localPeerID: "local",
            coordinatorPeerID: "coord",
            isCoordinator: false,
            offsetMs: 1.25,
            rttMs: 5.5,
            confidence: 0.75,
            capturedAtPeerClockNs: 999
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(snapshot)
        let json = String(data: data, encoding: .utf8)!

        XCTAssertTrue(json.contains("\"captured_at_peerclock_ns\":999"))
        XCTAssertTrue(json.contains("\"coordinator_peer_id\":\"coord\""))
        XCTAssertTrue(json.contains("\"is_coordinator\":false"))
        XCTAssertTrue(json.contains("\"local_peer_id\":\"local\""))
        XCTAssertTrue(json.contains("\"offset_ms\":1.25"))
        XCTAssertTrue(json.contains("\"rtt_ms\":5.5"))
        XCTAssertTrue(json.contains("\"status\":\"synced\""))
    }
}
```

- [ ] **Step 2: Write failing tests for shared slot scheduling**

Create `RigCaptureTests/SynchronizedRecordingSchedulerTests.swift`:

```swift
import XCTest
@testable import RigCapture

final class SynchronizedRecordingSchedulerTests: XCTestCase {
    func testComputesNextSharedSlotAfterMinimumLead() {
        let scheduler = SynchronizedRecordingScheduler(
            minimumLeadSeconds: 5,
            slotIntervalSeconds: 10
        )

        let schedule = scheduler.schedule(
            nowNs: 101_200_000_000,
            duration: .seconds(10)
        )

        XCTAssertEqual(schedule.scheduledStartPeerClockNs, 110_000_000_000)
        XCTAssertEqual(schedule.scheduledStopPeerClockNs, 120_000_000_000)
        XCTAssertEqual(schedule.slotID, 11)
        XCTAssertEqual(schedule.durationSeconds, 10)
    }

    func testDifferentTapTimesInsideSameWindowChooseSameSlot() {
        let scheduler = SynchronizedRecordingScheduler(
            minimumLeadSeconds: 5,
            slotIntervalSeconds: 10
        )

        let early = scheduler.schedule(nowNs: 101_200_000_000, duration: .seconds(5))
        let late = scheduler.schedule(nowNs: 104_900_000_000, duration: .seconds(5))

        XCTAssertEqual(early.scheduledStartPeerClockNs, 110_000_000_000)
        XCTAssertEqual(late.scheduledStartPeerClockNs, 110_000_000_000)
        XCTAssertEqual(early.slotID, late.slotID)
    }

    func testLateTapMovesToNextSlotWhenLeadCannotBeMet() {
        let scheduler = SynchronizedRecordingScheduler(
            minimumLeadSeconds: 5,
            slotIntervalSeconds: 10
        )

        let schedule = scheduler.schedule(nowNs: 105_100_000_000, duration: .seconds(5))

        XCTAssertEqual(schedule.scheduledStartPeerClockNs, 120_000_000_000)
        XCTAssertEqual(schedule.scheduledStopPeerClockNs, 125_000_000_000)
        XCTAssertEqual(schedule.slotID, 12)
    }

    func testManualDurationHasNoScheduledStop() {
        let scheduler = SynchronizedRecordingScheduler(
            minimumLeadSeconds: 5,
            slotIntervalSeconds: 10
        )

        let schedule = scheduler.schedule(nowNs: 101_200_000_000, duration: .manual)

        XCTAssertEqual(schedule.scheduledStartPeerClockNs, 110_000_000_000)
        XCTAssertNil(schedule.scheduledStopPeerClockNs)
        XCTAssertNil(schedule.durationSeconds)
    }
}
```

- [ ] **Step 3: Run tests and verify they fail**

Run:

```bash
xcodebuild test \
  -project RigCapture.xcodeproj \
  -scheme RigCapture \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

Expected: fails because `SyncClockSnapshot`, `LocalHostClockProvider`, `SynchronizedRecordingScheduler`, and `SynchronizedRecordingDuration` do not exist.

- [ ] **Step 4: Implement sync clock models**

Create `RigCapture/Sync/SyncClockProvider.swift`:

```swift
import Foundation
import QuartzCore

enum SyncClockStatus: String, Codable, Equatable {
    case synced
    case discovering
    case localOnly = "local_only"
    case stale
    case error
}

struct SyncClockSnapshot: Codable, Equatable {
    let source: String
    let status: SyncClockStatus
    let localPeerID: String?
    let coordinatorPeerID: String?
    let isCoordinator: Bool
    let offsetMs: Double?
    let rttMs: Double?
    let confidence: Double?
    let capturedAtPeerClockNs: UInt64

    enum CodingKeys: String, CodingKey {
        case source
        case status
        case localPeerID = "local_peer_id"
        case coordinatorPeerID = "coordinator_peer_id"
        case isCoordinator = "is_coordinator"
        case offsetMs = "offset_ms"
        case rttMs = "rtt_ms"
        case confidence
        case capturedAtPeerClockNs = "captured_at_peerclock_ns"
    }
}

@MainActor
protocol SyncClockProvider {
    var nowNs: UInt64 { get }
    func snapshot() -> SyncClockSnapshot
}

@MainActor
final class LocalHostClockProvider: SyncClockProvider {
    private let nowProvider: () -> UInt64

    init(now: @escaping () -> UInt64 = {
        UInt64(CACurrentMediaTime() * 1_000_000_000)
    }) {
        self.nowProvider = now
    }

    var nowNs: UInt64 {
        nowProvider()
    }

    func snapshot() -> SyncClockSnapshot {
        SyncClockSnapshot(
            source: "local_host",
            status: .localOnly,
            localPeerID: nil,
            coordinatorPeerID: nil,
            isCoordinator: false,
            offsetMs: nil,
            rttMs: nil,
            confidence: nil,
            capturedAtPeerClockNs: nowNs
        )
    }
}
```

- [ ] **Step 5: Implement scheduler models**

Create `RigCapture/Sync/SynchronizedRecordingScheduler.swift`:

```swift
import Foundation

enum SynchronizedRecordingDuration: Equatable, CaseIterable {
    case seconds(Int)
    case manual

    static var allCases: [SynchronizedRecordingDuration] {
        [.seconds(5), .seconds(10), .seconds(20), .seconds(30), .manual]
    }

    var title: String {
        switch self {
        case .seconds(let seconds):
            return "\(seconds)s"
        case .manual:
            return "Manual"
        }
    }

    var secondsValue: Double? {
        switch self {
        case .seconds(let seconds):
            return Double(seconds)
        case .manual:
            return nil
        }
    }
}

struct SynchronizedRecordingSchedule: Equatable {
    let mode: String
    let minimumLeadSeconds: Double
    let slotIntervalSeconds: Double
    let slotID: UInt64
    let scheduledStartPeerClockNs: UInt64
    let scheduledStopPeerClockNs: UInt64?
    let durationSeconds: Double?
}

struct SynchronizedRecordingScheduler {
    let minimumLeadSeconds: Double
    let slotIntervalSeconds: Double

    func schedule(
        nowNs: UInt64,
        duration: SynchronizedRecordingDuration
    ) -> SynchronizedRecordingSchedule {
        let leadNs = UInt64(minimumLeadSeconds * 1_000_000_000)
        let slotNs = UInt64(slotIntervalSeconds * 1_000_000_000)
        let earliest = nowNs + leadNs
        let slotID = (earliest + slotNs - 1) / slotNs
        let startNs = slotID * slotNs
        let durationSeconds = duration.secondsValue
        let stopNs = durationSeconds.map {
            startNs + UInt64($0 * 1_000_000_000)
        }

        return SynchronizedRecordingSchedule(
            mode: "shared_slot",
            minimumLeadSeconds: minimumLeadSeconds,
            slotIntervalSeconds: slotIntervalSeconds,
            slotID: slotID,
            scheduledStartPeerClockNs: startNs,
            scheduledStopPeerClockNs: stopNs,
            durationSeconds: durationSeconds
        )
    }
}
```

- [ ] **Step 6: Run tests and verify they pass**

Run:

```bash
xcodebuild test \
  -project RigCapture.xcodeproj \
  -scheme RigCapture \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

Expected: new tests pass. If the named simulator is unavailable, run `xcrun simctl list devices available` and choose an available iOS simulator.

- [ ] **Step 7: Commit**

```bash
git add RigCapture/Sync RigCaptureTests/SyncClockProviderTests.swift RigCaptureTests/SynchronizedRecordingSchedulerTests.swift RigCapture.xcodeproj/project.pbxproj
git commit -m "feat: add synchronized recording scheduler"
```

---

## Task 3: Add Scheduled Capture Gate and Shared Frame Metadata

**Files:**

- Create: `RigCapture/Sync/ScheduledCaptureGate.swift`
- Modify: `RigCapture/Models/FrameRecord.swift`
- Test: `RigCaptureTests/ScheduledCaptureGateTests.swift`
- Test: add `RigCaptureTests/FrameRecordTests.swift` if none exists.

- [ ] **Step 1: Write failing gate tests**

Create `RigCaptureTests/ScheduledCaptureGateTests.swift`:

```swift
import XCTest
@testable import RigCapture

final class ScheduledCaptureGateTests: XCTestCase {
    func testDiscardsSamplesBeforeScheduledStart() {
        var gate = ScheduledCaptureGate(
            scheduledStartPeerClockNs: 1_000_000_000,
            scheduledStopPeerClockNs: 2_000_000_000
        )

        XCTAssertEqual(gate.decision(forPeerClockTimeNs: 999_999_999), .discard)
        XCTAssertEqual(gate.decision(forPeerClockTimeNs: 1_000_000_000), .record)
        XCTAssertEqual(gate.decision(forPeerClockTimeNs: 1_500_000_000), .record)
    }

    func testStopsAtFixedDurationBoundary() {
        var gate = ScheduledCaptureGate(
            scheduledStartPeerClockNs: 1_000_000_000,
            scheduledStopPeerClockNs: 2_000_000_000
        )

        XCTAssertEqual(gate.decision(forPeerClockTimeNs: 1_999_999_999), .record)
        XCTAssertEqual(gate.decision(forPeerClockTimeNs: 2_000_000_000), .stop)
        XCTAssertEqual(gate.decision(forPeerClockTimeNs: 2_100_000_000), .stop)
    }

    func testManualDurationNeverAutoStops() {
        var gate = ScheduledCaptureGate(
            scheduledStartPeerClockNs: 1_000_000_000,
            scheduledStopPeerClockNs: nil
        )

        XCTAssertEqual(gate.decision(forPeerClockTimeNs: 999_999_999), .discard)
        XCTAssertEqual(gate.decision(forPeerClockTimeNs: 1_000_000_000), .record)
        XCTAssertEqual(gate.decision(forPeerClockTimeNs: 10_000_000_000), .record)
    }

    func testGlobalTimeSecondsIsRelativeToScheduledStart() {
        let gate = ScheduledCaptureGate(
            scheduledStartPeerClockNs: 1_000_000_000,
            scheduledStopPeerClockNs: nil
        )

        XCTAssertEqual(
            gate.globalTimeSeconds(forPeerClockTimeNs: 1_250_000_000),
            0.25,
            accuracy: 0.000001
        )
    }
}
```

- [ ] **Step 2: Write failing frame record encoding test**

Create `RigCaptureTests/FrameRecordTests.swift`:

```swift
import XCTest
@testable import RigCapture

final class FrameRecordTests: XCTestCase {
    func testFrameRecordEncodesOptionalSharedTimeFieldsWhenPresent() throws {
        let record = FrameRecord(
            frameID: 7,
            ptsSeconds: 10.0,
            hostTimeSeconds: 20.0,
            durationSeconds: 1.0 / 120.0,
            peerClockTimeNs: 123_456_789,
            globalTimeSeconds: 0.25,
            syncOffsetMs: 311842565.39,
            syncRTTMs: 5.8,
            syncConfidence: 0.5
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(record)
        let json = String(data: data, encoding: .utf8)!

        XCTAssertTrue(json.contains("\"frame_id\":7"))
        XCTAssertTrue(json.contains("\"peerclock_time_ns\":123456789"))
        XCTAssertTrue(json.contains("\"global_time_seconds\":0.25"))
        XCTAssertTrue(json.contains("\"sync_offset_ms\":311842565.39"))
        XCTAssertTrue(json.contains("\"sync_rtt_ms\":5.8"))
        XCTAssertTrue(json.contains("\"sync_confidence\":0.5"))
    }

    func testFrameRecordOmitsSharedTimeFieldsWhenAbsent() throws {
        let record = FrameRecord(
            frameID: 7,
            ptsSeconds: 10.0,
            hostTimeSeconds: 20.0,
            durationSeconds: 1.0 / 120.0
        )

        let data = try JSONEncoder().encode(record)
        let json = String(data: data, encoding: .utf8)!

        XCTAssertFalse(json.contains("peerclock_time_ns"))
        XCTAssertFalse(json.contains("global_time_seconds"))
        XCTAssertFalse(json.contains("sync_offset_ms"))
        XCTAssertFalse(json.contains("sync_rtt_ms"))
        XCTAssertFalse(json.contains("sync_confidence"))
    }
}
```

- [ ] **Step 3: Run tests and verify they fail**

Run:

```bash
xcodebuild test \
  -project RigCapture.xcodeproj \
  -scheme RigCapture \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

Expected: fails because `ScheduledCaptureGate` and new `FrameRecord` initializer/fields do not exist.

- [ ] **Step 4: Implement scheduled capture gate**

Create `RigCapture/Sync/ScheduledCaptureGate.swift`:

```swift
import Foundation

enum ScheduledCaptureDecision: Equatable {
    case discard
    case record
    case stop
}

struct ScheduledCaptureGate: Equatable {
    let scheduledStartPeerClockNs: UInt64
    let scheduledStopPeerClockNs: UInt64?

    func decision(forPeerClockTimeNs peerClockTimeNs: UInt64) -> ScheduledCaptureDecision {
        if let scheduledStopPeerClockNs,
           peerClockTimeNs >= scheduledStopPeerClockNs {
            return .stop
        }

        if peerClockTimeNs < scheduledStartPeerClockNs {
            return .discard
        }

        return .record
    }

    func globalTimeSeconds(forPeerClockTimeNs peerClockTimeNs: UInt64) -> Double {
        Double(Int64(peerClockTimeNs) - Int64(scheduledStartPeerClockNs)) / 1_000_000_000
    }
}
```

- [ ] **Step 5: Extend `FrameRecord`**

Modify `RigCapture/Models/FrameRecord.swift`:

```swift
import Foundation

struct FrameRecord: Codable, Equatable {
    let frameID: Int
    let ptsSeconds: Double
    let hostTimeSeconds: Double
    let durationSeconds: Double
    let peerClockTimeNs: UInt64?
    let globalTimeSeconds: Double?
    let syncOffsetMs: Double?
    let syncRTTMs: Double?
    let syncConfidence: Double?

    init(
        frameID: Int,
        ptsSeconds: Double,
        hostTimeSeconds: Double,
        durationSeconds: Double,
        peerClockTimeNs: UInt64? = nil,
        globalTimeSeconds: Double? = nil,
        syncOffsetMs: Double? = nil,
        syncRTTMs: Double? = nil,
        syncConfidence: Double? = nil
    ) {
        self.frameID = frameID
        self.ptsSeconds = ptsSeconds
        self.hostTimeSeconds = hostTimeSeconds
        self.durationSeconds = durationSeconds
        self.peerClockTimeNs = peerClockTimeNs
        self.globalTimeSeconds = globalTimeSeconds
        self.syncOffsetMs = syncOffsetMs
        self.syncRTTMs = syncRTTMs
        self.syncConfidence = syncConfidence
    }

    enum CodingKeys: String, CodingKey {
        case frameID = "frame_id"
        case ptsSeconds = "pts_seconds"
        case hostTimeSeconds = "host_time_seconds"
        case durationSeconds = "duration_seconds"
        case peerClockTimeNs = "peerclock_time_ns"
        case globalTimeSeconds = "global_time_seconds"
        case syncOffsetMs = "sync_offset_ms"
        case syncRTTMs = "sync_rtt_ms"
        case syncConfidence = "sync_confidence"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(frameID, forKey: .frameID)
        try container.encode(ptsSeconds, forKey: .ptsSeconds)
        try container.encode(hostTimeSeconds, forKey: .hostTimeSeconds)
        try container.encode(durationSeconds, forKey: .durationSeconds)
        try container.encodeIfPresent(peerClockTimeNs, forKey: .peerClockTimeNs)
        try container.encodeIfPresent(globalTimeSeconds, forKey: .globalTimeSeconds)
        try container.encodeIfPresent(syncOffsetMs, forKey: .syncOffsetMs)
        try container.encodeIfPresent(syncRTTMs, forKey: .syncRTTMs)
        try container.encodeIfPresent(syncConfidence, forKey: .syncConfidence)
    }
}
```

- [ ] **Step 6: Run tests and verify they pass**

Run:

```bash
xcodebuild test \
  -project RigCapture.xcodeproj \
  -scheme RigCapture \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

Expected: all scheduler, gate, and frame record tests pass.

- [ ] **Step 7: Commit**

```bash
git add RigCapture/Sync/ScheduledCaptureGate.swift RigCapture/Models/FrameRecord.swift RigCaptureTests/ScheduledCaptureGateTests.swift RigCaptureTests/FrameRecordTests.swift RigCapture.xcodeproj/project.pbxproj
git commit -m "feat: add scheduled capture frame timing"
```

---

## Task 4: Extend Session Manifest Sync Metadata

**Files:**

- Modify: `RigCapture/Models/SessionManifest.swift`
- Modify: `RigCapture/Storage/SessionManager.swift`
- Modify: `RigCaptureTests/SessionManagerTests.swift`

- [ ] **Step 1: Write failing manifest test**

Append this test to `RigCaptureTests/SessionManagerTests.swift`:

```swift
func testCreateSessionStoresPeerClockScheduleMetadata() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let manager = SessionManager(rootDirectory: root)
    let format = CaptureFormatOption(
        cameraPosition: "back",
        lens: "wide",
        width: 1920,
        height: 1080,
        minFPS: 30,
        maxFPS: 120,
        supportsCustomExposure: true,
        supportsWhiteBalanceLock: true,
        supportsFocusLock: true
    )
    let sync = SessionManifest.Sync.peerClockScheduled(
        clock: SyncClockSnapshot(
            source: "peerclock",
            status: .synced,
            localPeerID: "local",
            coordinatorPeerID: "coord",
            isCoordinator: false,
            offsetMs: 1.2,
            rttMs: 5.6,
            confidence: 0.5,
            capturedAtPeerClockNs: 123
        ),
        schedule: SynchronizedRecordingSchedule(
            mode: "shared_slot",
            minimumLeadSeconds: 5,
            slotIntervalSeconds: 10,
            slotID: 11,
            scheduledStartPeerClockNs: 110_000_000_000,
            scheduledStopPeerClockNs: 120_000_000_000,
            durationSeconds: 10
        )
    )

    let session = try manager.createSession(
        deviceLabel: "iphone_00",
        selectedFormat: format,
        targetFPS: 120,
        selectionReason: "best_available_120fps_format",
        sync: sync
    )

    XCTAssertEqual(session.manifest.sync.status, "peerclock_synced")
    XCTAssertEqual(session.manifest.sync.source, "peerclock")
    XCTAssertEqual(session.manifest.sync.timeModelID, "peerclock_live_v1")
    XCTAssertEqual(session.manifest.sync.peerClock?.localPeerID, "local")
    XCTAssertEqual(session.manifest.sync.peerClock?.coordinatorPeerID, "coord")
    XCTAssertEqual(session.manifest.sync.schedule?.slotID, 11)
    XCTAssertEqual(session.manifest.sync.schedule?.durationSeconds, 10)
}
```

- [ ] **Step 2: Run the manifest test and verify it fails**

Run:

```bash
xcodebuild test \
  -project RigCapture.xcodeproj \
  -scheme RigCapture \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:RigCaptureTests/SessionManagerTests/testCreateSessionStoresPeerClockScheduleMetadata
```

Expected: fails because `SessionManifest.Sync.peerClockScheduled`, `peerClock`, `schedule`, and the `sync:` parameter do not exist.

- [ ] **Step 3: Extend `SessionManifest.Sync`**

Modify the nested `Sync` struct in `RigCapture/Models/SessionManifest.swift`:

```swift
struct Sync: Codable, Equatable {
    struct PeerClock: Codable, Equatable {
        let localPeerID: String?
        let coordinatorPeerID: String?
        let isCoordinator: Bool
        let offsetMs: Double?
        let rttMs: Double?
        let confidence: Double?
        let transport: String?

        enum CodingKeys: String, CodingKey {
            case localPeerID = "local_peer_id"
            case coordinatorPeerID = "coordinator_peer_id"
            case isCoordinator = "is_coordinator"
            case offsetMs = "offset_ms"
            case rttMs = "rtt_ms"
            case confidence
            case transport
        }
    }

    struct Schedule: Codable, Equatable {
        let mode: String
        let minimumLeadSeconds: Double
        let slotIntervalSeconds: Double
        let slotID: UInt64
        let scheduledStartPeerClockNs: UInt64
        let scheduledStopPeerClockNs: UInt64?
        let durationSeconds: Double?

        enum CodingKeys: String, CodingKey {
            case mode
            case minimumLeadSeconds = "minimum_lead_seconds"
            case slotIntervalSeconds = "slot_interval_seconds"
            case slotID = "slot_id"
            case scheduledStartPeerClockNs = "scheduled_start_peerclock_ns"
            case scheduledStopPeerClockNs = "scheduled_stop_peerclock_ns"
            case durationSeconds = "duration_seconds"
        }
    }

    let status: String
    let source: String
    let timeModelID: String?
    let peerClock: PeerClock?
    let schedule: Schedule?

    enum CodingKeys: String, CodingKey {
        case status
        case source
        case timeModelID = "time_model_id"
        case peerClock = "peerclock"
        case schedule
    }

    static let notConfigured = Sync(
        status: "not_configured",
        source: "none",
        timeModelID: nil,
        peerClock: nil,
        schedule: nil
    )

    static func peerClockScheduled(
        clock: SyncClockSnapshot,
        schedule: SynchronizedRecordingSchedule,
        transport: String? = "mesh"
    ) -> Sync {
        Sync(
            status: clock.status == .synced ? "peerclock_synced" : "peerclock_not_synced",
            source: "peerclock",
            timeModelID: "peerclock_live_v1",
            peerClock: PeerClock(
                localPeerID: clock.localPeerID,
                coordinatorPeerID: clock.coordinatorPeerID,
                isCoordinator: clock.isCoordinator,
                offsetMs: clock.offsetMs,
                rttMs: clock.rttMs,
                confidence: clock.confidence,
                transport: transport
            ),
            schedule: Schedule(
                mode: schedule.mode,
                minimumLeadSeconds: schedule.minimumLeadSeconds,
                slotIntervalSeconds: schedule.slotIntervalSeconds,
                slotID: schedule.slotID,
                scheduledStartPeerClockNs: schedule.scheduledStartPeerClockNs,
                scheduledStopPeerClockNs: schedule.scheduledStopPeerClockNs,
                durationSeconds: schedule.durationSeconds
            )
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(status, forKey: .status)
        try container.encode(source, forKey: .source)
        if let timeModelID {
            try container.encode(timeModelID, forKey: .timeModelID)
        } else {
            try container.encodeNil(forKey: .timeModelID)
        }
        if let peerClock {
            try container.encode(peerClock, forKey: .peerClock)
        } else {
            try container.encodeNil(forKey: .peerClock)
        }
        if let schedule {
            try container.encode(schedule, forKey: .schedule)
        } else {
            try container.encodeNil(forKey: .schedule)
        }
    }
}
```

Keep the custom `encode(to:)` so existing JSON keeps explicit nulls for absent sync fields.

- [ ] **Step 4: Update default session creation**

Modify `SessionManager.createSession(...)` signature:

```swift
func createSession(
    deviceLabel: String,
    selectedFormat: CaptureFormatOption,
    targetFPS: Double,
    selectionReason: String,
    sync: SessionManifest.Sync = .notConfigured
) throws -> CaptureSessionFiles
```

Set the manifest field:

```swift
sync: sync,
```

instead of constructing `SessionManifest.Sync(status: "not_configured", source: "none", timeModelID: nil)`.

- [ ] **Step 5: Update existing tests**

In `SessionManagerTests.testCreateSessionBuildsRequiredPathsAndManifest`, keep these expectations:

```swift
XCTAssertEqual(session.manifest.sync.status, "not_configured")
XCTAssertEqual(session.manifest.sync.source, "none")
XCTAssertNil(session.manifest.sync.timeModelID)
XCTAssertNil(session.manifest.sync.peerClock)
XCTAssertNil(session.manifest.sync.schedule)
```

- [ ] **Step 6: Run tests**

Run:

```bash
xcodebuild test \
  -project RigCapture.xcodeproj \
  -scheme RigCapture \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

Expected: all tests pass.

- [ ] **Step 7: Commit**

```bash
git add RigCapture/Models/SessionManifest.swift RigCapture/Storage/SessionManager.swift RigCaptureTests/SessionManagerTests.swift
git commit -m "feat: record synchronized session metadata"
```

---

## Task 5: Wrap PeerClock as the Live Sync Provider

**Files:**

- Create: `RigCapture/Sync/PeerClockSyncProvider.swift`
- Test: add focused non-PeerClock tests to `RigCaptureTests/SyncClockProviderTests.swift`

- [ ] **Step 1: Add a testable status conversion helper**

Append this test to `RigCaptureTests/SyncClockProviderTests.swift`:

```swift
func testPeerClockSnapshotQualityMapsToSyncedStatusWhenCoordinatorExists() {
    let snapshot = PeerClockSnapshotMapper.snapshot(
        localPeerID: "local",
        coordinatorPeerID: "coord",
        isCoordinator: false,
        offsetMs: 10,
        rttMs: 5,
        confidence: 0.5,
        nowNs: 42
    )

    XCTAssertEqual(snapshot.source, "peerclock")
    XCTAssertEqual(snapshot.status, .synced)
    XCTAssertEqual(snapshot.localPeerID, "local")
    XCTAssertEqual(snapshot.coordinatorPeerID, "coord")
    XCTAssertFalse(snapshot.isCoordinator)
    XCTAssertEqual(snapshot.offsetMs, 10)
    XCTAssertEqual(snapshot.rttMs, 5)
    XCTAssertEqual(snapshot.confidence, 0.5)
    XCTAssertEqual(snapshot.capturedAtPeerClockNs, 42)
}
```

- [ ] **Step 2: Run test and verify it fails**

Run:

```bash
xcodebuild test \
  -project RigCapture.xcodeproj \
  -scheme RigCapture \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:RigCaptureTests/SyncClockProviderTests/testPeerClockSnapshotQualityMapsToSyncedStatusWhenCoordinatorExists
```

Expected: fails because `PeerClockSnapshotMapper` does not exist.

- [ ] **Step 3: Implement `PeerClockSyncProvider`**

Create `RigCapture/Sync/PeerClockSyncProvider.swift`:

```swift
import Foundation
import Combine
import PeerClock

enum PeerClockSnapshotMapper {
    static func snapshot(
        localPeerID: String,
        coordinatorPeerID: String?,
        isCoordinator: Bool,
        offsetMs: Double?,
        rttMs: Double?,
        confidence: Double?,
        nowNs: UInt64
    ) -> SyncClockSnapshot {
        let status: SyncClockStatus = coordinatorPeerID == nil ? .discovering : .synced
        return SyncClockSnapshot(
            source: "peerclock",
            status: status,
            localPeerID: localPeerID,
            coordinatorPeerID: coordinatorPeerID,
            isCoordinator: isCoordinator,
            offsetMs: offsetMs,
            rttMs: rttMs,
            confidence: confidence,
            capturedAtPeerClockNs: nowNs
        )
    }
}

@MainActor
final class PeerClockSyncProvider: ObservableObject, SyncClockProvider {
    @Published private(set) var latestSnapshot: SyncClockSnapshot

    private let clock = PeerClock(topology: .mesh)
    private var syncTask: Task<Void, Never>?
    private var coordinatorTask: Task<Void, Never>?
    private var latestOffsetMs: Double?
    private var latestRTTMs: Double?
    private var latestConfidence: Double?

    init() {
        latestSnapshot = SyncClockSnapshot(
            source: "peerclock",
            status: .discovering,
            localPeerID: nil,
            coordinatorPeerID: nil,
            isCoordinator: false,
            offsetMs: nil,
            rttMs: nil,
            confidence: nil,
            capturedAtPeerClockNs: 0
        )
    }

    var nowNs: UInt64 {
        clock.now
    }

    func snapshot() -> SyncClockSnapshot {
        latestSnapshot
    }

    func start() async {
        do {
            try await clock.start()
        } catch {
            latestSnapshot = SyncClockSnapshot(
                source: "peerclock",
                status: .error,
                localPeerID: "\(clock.localPeerID)",
                coordinatorPeerID: nil,
                isCoordinator: false,
                offsetMs: nil,
                rttMs: nil,
                confidence: nil,
                capturedAtPeerClockNs: clock.now
            )
            return
        }

        refreshSnapshot()

        syncTask = Task { [weak self] in
            guard let self else { return }
            for await state in clock.syncState {
                await MainActor.run {
                    self.apply(syncState: state)
                }
            }
        }

        coordinatorTask = Task { [weak self] in
            while !Task.isCancelled {
                await MainActor.run {
                    self?.refreshSnapshot()
                }
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }

    func stop() async {
        syncTask?.cancel()
        coordinatorTask?.cancel()
        syncTask = nil
        coordinatorTask = nil
        await clock.stop()
    }

    private func apply(syncState: SyncState) {
        switch syncState {
        case .synced(let offset, let quality):
            latestOffsetMs = offset * 1000
            latestRTTMs = Double(quality.roundTripDelayNs) / 1_000_000
            latestConfidence = quality.confidence
        case .idle, .discovering, .syncing, .error:
            break
        }
        refreshSnapshot()
    }

    private func refreshSnapshot() {
        let coordinator = clock.coordinatorID
        let isCoordinator = coordinator == clock.localPeerID
        if isCoordinator {
            latestOffsetMs = 0
            latestRTTMs = 0
            latestConfidence = 1
        }
        latestSnapshot = PeerClockSnapshotMapper.snapshot(
            localPeerID: "\(clock.localPeerID)",
            coordinatorPeerID: coordinator.map { "\($0)" },
            isCoordinator: isCoordinator,
            offsetMs: latestOffsetMs,
            rttMs: latestRTTMs,
            confidence: latestConfidence,
            nowNs: clock.now
        )
    }
}
```

- [ ] **Step 4: Run tests**

Run:

```bash
xcodebuild test \
  -project RigCapture.xcodeproj \
  -scheme RigCapture \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

Expected: tests pass with the `@MainActor` `SyncClockProvider` protocol defined in Task 2.

- [ ] **Step 5: Commit**

```bash
git add RigCapture/Sync/PeerClockSyncProvider.swift RigCaptureTests/SyncClockProviderTests.swift
git commit -m "feat: add PeerClock sync provider"
```

---

## Task 6: Add Scheduled Recording to ManualCameraController

**Files:**

- Modify: `RigCapture/Capture/ManualCameraController.swift`
- Modify: existing tests if compile requires model initializer changes.

- [ ] **Step 1: Add scheduled recording request model**

Create this type in `RigCapture/Sync/SynchronizedRecordingScheduler.swift` after `SynchronizedRecordingSchedule`:

```swift
struct SynchronizedRecordingRequest: Equatable {
    let schedule: SynchronizedRecordingSchedule
    let clockSnapshot: SyncClockSnapshot
}
```

- [ ] **Step 2: Add controller properties**

In `ManualCameraController`, add private properties:

```swift
private var syncClockProvider: SyncClockProvider = LocalHostClockProvider()
private var synchronizedRequest: SynchronizedRecordingRequest?
private var scheduledCaptureGate: ScheduledCaptureGate?
private var scheduledStopRequested = false
```

- [ ] **Step 3: Add provider injection**

Add this method to `ManualCameraController`:

```swift
@MainActor
func setSyncClockProvider(_ provider: SyncClockProvider) {
    syncClockProvider = provider
}
```

- [ ] **Step 4: Add a scheduled start entrypoint**

Add this method next to `start(config:selectionReason:)`:

```swift
@MainActor
func startScheduled(
    config: CaptureConfig,
    selectionReason: String,
    request: SynchronizedRecordingRequest
) async {
    synchronizedRequest = request
    scheduledCaptureGate = ScheduledCaptureGate(
        scheduledStartPeerClockNs: request.schedule.scheduledStartPeerClockNs,
        scheduledStopPeerClockNs: request.schedule.scheduledStopPeerClockNs
    )
    await start(config: config, selectionReason: selectionReason)
}
```

- [ ] **Step 5: Reset scheduled state on new starts**

In `resetSessionStateForStart()`, add:

```swift
scheduledStopRequested = false
```

Do not clear `synchronizedRequest` or `scheduledCaptureGate` there because `startScheduled(...)` sets them before calling `start(...)`. Clear them in finalization after the manifest is written.

- [ ] **Step 6: Pass sync metadata to session creation**

In `start(config:selectionReason:)`, before `sessionManager.createSession(...)`, add:

```swift
let syncMetadata = synchronizedRequest.map {
    SessionManifest.Sync.peerClockScheduled(
        clock: $0.clockSnapshot,
        schedule: $0.schedule
    )
} ?? .notConfigured
```

Change `createSession(...)` call to:

```swift
let files = try sessionManager.createSession(
    deviceLabel: "iphone_00",
    selectedFormat: config.selectedFormat,
    targetFPS: config.targetFPS,
    selectionReason: selectionReason,
    sync: syncMetadata
)
```

- [ ] **Step 7: Gate accepted video samples by PeerClock time**

In `processVideoSampleBuffer(...)`, after `hostTimeSeconds` is computed and before `warmupGate.recordingDecision(...)`, add:

```swift
let syncSnapshot = syncClockProvider.snapshot()
let peerClockTimeNs = syncSnapshot.capturedAtPeerClockNs

if let scheduledCaptureGate {
    switch scheduledCaptureGate.decision(forPeerClockTimeNs: peerClockTimeNs) {
    case .discard:
        return
    case .stop:
        requestScheduledStopIfNeeded()
        return
    case .record:
        break
    }
}
```

Add the helper:

```swift
private func requestScheduledStopIfNeeded() {
    guard !scheduledStopRequested else { return }
    scheduledStopRequested = true
    DispatchQueue.main.async { [weak self] in
        self?.stop()
    }
}
```

- [ ] **Step 8: Write shared-time fields into frame records**

When creating `FrameRecord`, replace the current initializer with:

```swift
let globalTimeSeconds = scheduledCaptureGate?.globalTimeSeconds(forPeerClockTimeNs: peerClockTimeNs)
let record = FrameRecord(
    frameID: nextFrameID,
    ptsSeconds: ptsSeconds,
    hostTimeSeconds: hostTimeSeconds,
    durationSeconds: durationSeconds,
    peerClockTimeNs: synchronizedRequest == nil ? nil : peerClockTimeNs,
    globalTimeSeconds: globalTimeSeconds,
    syncOffsetMs: synchronizedRequest == nil ? nil : syncSnapshot.offsetMs,
    syncRTTMs: synchronizedRequest == nil ? nil : syncSnapshot.rttMs,
    syncConfidence: synchronizedRequest == nil ? nil : syncSnapshot.confidence
)
```

Use the existing local variable names in the file. If the frame ID variable is currently inline, keep the existing value.

- [ ] **Step 9: Clear scheduled state after finalization**

At the end of `finishManifest(...)`, before leaving the method, add:

```swift
synchronizedRequest = nil
scheduledCaptureGate = nil
scheduledStopRequested = false
```

Place it before setting final `state` if possible, or ensure it runs on both success and failure paths.

- [ ] **Step 10: Build**

Run:

```bash
xcodebuild build \
  -project RigCapture.xcodeproj \
  -scheme RigCapture \
  -configuration Debug \
  -destination 'generic/platform=iOS'
```

Expected: build succeeds.

- [ ] **Step 11: Run tests**

Run:

```bash
xcodebuild test \
  -project RigCapture.xcodeproj \
  -scheme RigCapture \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

Expected: tests pass.

- [ ] **Step 12: Commit**

```bash
git add RigCapture/Capture/ManualCameraController.swift RigCapture/Sync/SynchronizedRecordingScheduler.swift
git commit -m "feat: gate recording by PeerClock schedule"
```

---

## Task 7: Add Sync Recording UI

**Files:**

- Create: `RigCapture/Models/SynchronizedRecordingPresentation.swift`
- Create: `RigCapture/UI/SynchronizedRecordingView.swift`
- Modify: `RigCapture/UI/ContentView.swift`
- Test: `RigCaptureTests/SynchronizedRecordingPresentationTests.swift`

- [ ] **Step 1: Write presentation tests**

Create `RigCaptureTests/SynchronizedRecordingPresentationTests.swift`:

```swift
import XCTest
@testable import RigCapture

final class SynchronizedRecordingPresentationTests: XCTestCase {
    func testSyncedSnapshotEnablesArmControl() {
        let presentation = SynchronizedRecordingPresentation(
            snapshot: SyncClockSnapshot(
                source: "peerclock",
                status: .synced,
                localPeerID: "local",
                coordinatorPeerID: "coord",
                isCoordinator: false,
                offsetMs: 1,
                rttMs: 5,
                confidence: 0.5,
                capturedAtPeerClockNs: 100
            ),
            schedule: nil,
            nowNs: 100
        )

        XCTAssertTrue(presentation.canArm)
        XCTAssertEqual(presentation.statusText, "Synced")
        XCTAssertEqual(presentation.coordinatorText, "coord")
        XCTAssertEqual(presentation.rttText, "5.00 ms")
    }

    func testLocalOnlySnapshotDisablesArmControl() {
        let presentation = SynchronizedRecordingPresentation(
            snapshot: LocalHostClockProvider(now: { 100 }).snapshot(),
            schedule: nil,
            nowNs: 100
        )

        XCTAssertFalse(presentation.canArm)
        XCTAssertEqual(presentation.statusText, "Local Only")
    }

    func testCountdownUsesScheduleStartTime() {
        let schedule = SynchronizedRecordingSchedule(
            mode: "shared_slot",
            minimumLeadSeconds: 5,
            slotIntervalSeconds: 10,
            slotID: 11,
            scheduledStartPeerClockNs: 110_000_000_000,
            scheduledStopPeerClockNs: 120_000_000_000,
            durationSeconds: 10
        )
        let presentation = SynchronizedRecordingPresentation(
            snapshot: SyncClockSnapshot(
                source: "peerclock",
                status: .synced,
                localPeerID: "local",
                coordinatorPeerID: "coord",
                isCoordinator: false,
                offsetMs: 1,
                rttMs: 5,
                confidence: 0.5,
                capturedAtPeerClockNs: 105_500_000_000
            ),
            schedule: schedule,
            nowNs: 105_500_000_000
        )

        XCTAssertEqual(presentation.slotText, "11")
        XCTAssertEqual(presentation.countdownText, "4.50 s")
    }
}
```

- [ ] **Step 2: Run tests and verify they fail**

Run:

```bash
xcodebuild test \
  -project RigCapture.xcodeproj \
  -scheme RigCapture \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:RigCaptureTests/SynchronizedRecordingPresentationTests
```

Expected: fails because `SynchronizedRecordingPresentation` does not exist.

- [ ] **Step 3: Implement presentation model**

Create `RigCapture/Models/SynchronizedRecordingPresentation.swift`:

```swift
import Foundation

struct SynchronizedRecordingPresentation: Equatable {
    let snapshot: SyncClockSnapshot
    let schedule: SynchronizedRecordingSchedule?
    let nowNs: UInt64

    var canArm: Bool {
        snapshot.status == .synced
    }

    var statusText: String {
        switch snapshot.status {
        case .synced:
            return "Synced"
        case .discovering:
            return "Discovering"
        case .localOnly:
            return "Local Only"
        case .stale:
            return "Stale"
        case .error:
            return "Error"
        }
    }

    var coordinatorText: String {
        snapshot.coordinatorPeerID ?? "--"
    }

    var localPeerText: String {
        snapshot.localPeerID ?? "--"
    }

    var rttText: String {
        guard let rttMs = snapshot.rttMs else { return "--" }
        return String(format: "%.2f ms", rttMs)
    }

    var confidenceText: String {
        guard let confidence = snapshot.confidence else { return "--" }
        return String(format: "%.0f%%", confidence * 100)
    }

    var slotText: String {
        guard let schedule else { return "--" }
        return "\(schedule.slotID)"
    }

    var countdownText: String {
        guard let schedule else { return "--" }
        let remainingNs = Int64(schedule.scheduledStartPeerClockNs) - Int64(nowNs)
        let remaining = max(0, Double(remainingNs) / 1_000_000_000)
        return String(format: "%.2f s", remaining)
    }
}
```

- [ ] **Step 4: Create SwiftUI view**

Create `RigCapture/UI/SynchronizedRecordingView.swift`:

```swift
import SwiftUI

struct SynchronizedRecordingView: View {
    let presentation: SynchronizedRecordingPresentation
    @Binding var duration: SynchronizedRecordingDuration
    let isArmed: Bool
    let armAction: () -> Void
    let cancelAction: () -> Void

    var body: some View {
        Section("Sync Recording") {
            Picker("Duration", selection: $duration) {
                ForEach(SynchronizedRecordingDuration.allCases, id: \.title) { duration in
                    Text(duration.title).tag(duration)
                }
            }

            LabeledContent("Sync", value: presentation.statusText)
            LabeledContent("Coordinator", value: presentation.coordinatorText)
            LabeledContent("Local Peer", value: presentation.localPeerText)
            LabeledContent("RTT", value: presentation.rttText)
            LabeledContent("Confidence", value: presentation.confidenceText)
            LabeledContent("Slot", value: presentation.slotText)
            LabeledContent("Countdown", value: presentation.countdownText)

            if isArmed {
                Button("Cancel Sync Recording", role: .destructive) {
                    cancelAction()
                }
            } else {
                Button {
                    armAction()
                } label: {
                    Label("Arm Sync Recording", systemImage: "timer")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!presentation.canArm)
            }
        }
    }
}
```

- [ ] **Step 5: Wire `ContentView` state**

In `ContentView`, add state:

```swift
@StateObject private var syncProvider = PeerClockSyncProvider()
@State private var syncDuration = SynchronizedRecordingDuration.seconds(10)
@State private var syncSchedule: SynchronizedRecordingSchedule?
@State private var syncNowNs: UInt64 = 0
@State private var syncTickerTask: Task<Void, Never>?
```

In `body`, place `SynchronizedRecordingView` near the current controls:

```swift
SynchronizedRecordingView(
    presentation: SynchronizedRecordingPresentation(
        snapshot: syncProvider.snapshot(),
        schedule: syncSchedule,
        nowNs: syncNowNs
    ),
    duration: $syncDuration,
    isArmed: syncSchedule != nil,
    armAction: armSynchronizedRecording,
    cancelAction: cancelSynchronizedRecording
)
```

Start PeerClock in `.onAppear`:

```swift
.onAppear {
    if capabilities == nil {
        scanDevice()
    }
    camera.setSyncClockProvider(syncProvider)
    syncTickerTask = Task {
        await syncProvider.start()
        while !Task.isCancelled {
            await MainActor.run {
                syncNowNs = syncProvider.nowNs
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }
}
```

Add this cleanup:

```swift
.onDisappear {
    syncTickerTask?.cancel()
    syncTickerTask = nil
    Task {
        await syncProvider.stop()
    }
}
```

- [ ] **Step 6: Add arm/cancel methods**

Add methods to `ContentView`:

```swift
private func armSynchronizedRecording() {
    guard canStartRecording, let selection else { return }
    let snapshot = syncProvider.snapshot()
    guard snapshot.status == .synced else { return }

    let scheduler = SynchronizedRecordingScheduler(
        minimumLeadSeconds: 5,
        slotIntervalSeconds: 10
    )
    let schedule = scheduler.schedule(nowNs: syncProvider.nowNs, duration: syncDuration)
    syncSchedule = schedule

    let config = currentManualSettings.captureConfig(
        selectedFormat: selection.format,
        targetFPS: selection.targetFPS
    )
    let request = SynchronizedRecordingRequest(
        schedule: schedule,
        clockSnapshot: snapshot
    )

    Task {
        await camera.startScheduled(
            config: config,
            selectionReason: selection.reason,
            request: request
        )
        await MainActor.run {
            freeDiskBytes = diskSpaceMonitor.freeBytes()
        }
    }
}

private func cancelSynchronizedRecording() {
    syncSchedule = nil
    if isBusy || isRecording {
        camera.stop()
    }
}
```

- [ ] **Step 7: Clear schedule when recording completes**

Add `.onChange(of: camera.state)`:

```swift
.onChange(of: camera.state) { _, newState in
    switch newState {
    case .completed, .failed, .idle:
        syncSchedule = nil
    case .preparing, .recording, .stopping:
        break
    }
}
```

- [ ] **Step 8: Run presentation tests**

Run:

```bash
xcodebuild test \
  -project RigCapture.xcodeproj \
  -scheme RigCapture \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  -only-testing:RigCaptureTests/SynchronizedRecordingPresentationTests
```

Expected: pass.

- [ ] **Step 9: Build app**

Run:

```bash
xcodebuild build \
  -project RigCapture.xcodeproj \
  -scheme RigCapture \
  -configuration Debug \
  -destination 'generic/platform=iOS'
```

Expected: build succeeds.

- [ ] **Step 10: Commit**

```bash
git add RigCapture/Models/SynchronizedRecordingPresentation.swift RigCapture/UI/SynchronizedRecordingView.swift RigCapture/UI/ContentView.swift RigCaptureTests/SynchronizedRecordingPresentationTests.swift RigCapture.xcodeproj/project.pbxproj
git commit -m "feat: add synchronized recording controls"
```

---

## Task 8: Device Validation and Data Pull

**Files:**

- Modify: `docs/superpowers/specs/2026-06-09-peerclock-scheduled-recording-design.md`
- Create: `docs/superpowers/specs/2026-06-09-peerclock-scheduled-recording-validation.md`

- [ ] **Step 1: Build and install on both devices**

Run:

```bash
xcodebuild build \
  -project RigCapture.xcodeproj \
  -scheme RigCapture \
  -configuration Debug \
  -destination 'generic/platform=iOS' \
  DEVELOPMENT_TEAM=7PFV5LQYXG \
  PRODUCT_BUNDLE_IDENTIFIER=com.rigcapture.app \
  CODE_SIGN_STYLE=Automatic \
  -allowProvisioningUpdates
```

Install:

```bash
APP="$HOME/Library/Developer/Xcode/DerivedData/RigCapture-*/Build/Products/Debug-iphoneos/RigCapture.app"
xcrun devicectl device install app --device FE007244-860D-5985-83B6-E635597F221E $APP
xcrun devicectl device install app --device A31FBBE8-8615-534A-9DB9-6D3D1E7B850B $APP
```

If shell glob expansion fails for `APP`, locate the app with:

```bash
find "$HOME/Library/Developer/Xcode/DerivedData" -path '*Debug-iphoneos/RigCapture.app' -print | tail -1
```

- [ ] **Step 2: Launch both apps**

Run:

```bash
xcrun devicectl device process launch --device FE007244-860D-5985-83B6-E635597F221E --terminate-existing com.rigcapture.app
xcrun devicectl device process launch --device A31FBBE8-8615-534A-9DB9-6D3D1E7B850B --terminate-existing com.rigcapture.app
```

Expected: both apps launch. On first run, tap Allow for local network permission.

- [ ] **Step 3: Record a 5 s synchronized session**

On each iPhone:

1. Confirm `Sync` shows `Synced`.
2. Select `5s`.
3. Tap `Arm Sync Recording`.
4. Confirm both phones show the same `Slot`.
5. Wait for recording to complete.

Expected: both sessions complete automatically.

- [ ] **Step 4: Pull sessions**

Use app container copy:

```bash
mkdir -p captures/sync_test_iphone17 captures/sync_test_iphone12
xcrun devicectl device copy from \
  --device FE007244-860D-5985-83B6-E635597F221E \
  --domain-type appDataContainer \
  --domain-identifier com.rigcapture.app \
  --source Documents/RigCaptureSessions \
  --destination captures/sync_test_iphone17
xcrun devicectl device copy from \
  --device A31FBBE8-8615-534A-9DB9-6D3D1E7B850B \
  --domain-type appDataContainer \
  --domain-identifier com.rigcapture.app \
  --source Documents/RigCaptureSessions \
  --destination captures/sync_test_iphone12
```

- [ ] **Step 5: Verify shared start metadata**

Run:

```bash
python3 - <<'PY'
import json, pathlib
roots = [
    pathlib.Path('captures/sync_test_iphone17'),
    pathlib.Path('captures/sync_test_iphone12'),
]
for root in roots:
    sessions = sorted(root.rglob('session.json'), key=lambda p: p.stat().st_mtime)
    path = sessions[-1]
    data = json.loads(path.read_text())
    sync = data['sync']
    print(path)
    print('  status:', sync['status'])
    print('  slot:', sync['schedule']['slot_id'])
    print('  start:', sync['schedule']['scheduled_start_peerclock_ns'])
    print('  stop:', sync['schedule'].get('scheduled_stop_peerclock_ns'))
PY
```

Expected: both latest sessions have matching `slot_id` and `scheduled_start_peerclock_ns`.

- [ ] **Step 6: Verify frame timeline**

Run:

```bash
python3 - <<'PY'
import json, pathlib, statistics
for root in [pathlib.Path('captures/sync_test_iphone17'), pathlib.Path('captures/sync_test_iphone12')]:
    session = sorted(root.rglob('session.json'), key=lambda p: p.stat().st_mtime)[-1]
    frames = session.parent / 'frames.jsonl'
    rows = [json.loads(line) for line in frames.read_text().splitlines() if line.strip()]
    globals_ = [r['global_time_seconds'] for r in rows if 'global_time_seconds' in r]
    peer = [r['peerclock_time_ns'] for r in rows if 'peerclock_time_ns' in r]
    deltas = [globals_[i] - globals_[i-1] for i in range(1, len(globals_))]
    print(session.parent.name)
    print('  frames:', len(rows))
    print('  global first/last:', globals_[0], globals_[-1])
    print('  monotonic:', all(peer[i] > peer[i-1] for i in range(1, len(peer))))
    print('  frame delta mean/max:', statistics.mean(deltas), max(deltas))
PY
```

Expected:

- `global_time_seconds` starts near 0 on both devices.
- `peerclock_time_ns` is monotonic.
- Mean frame delta is near 1/120 s for 120 fps sessions.
- Last global time is near selected duration.

- [ ] **Step 7: Document validation result**

Create `docs/superpowers/specs/2026-06-09-peerclock-scheduled-recording-validation.md` with:

```markdown
# PeerClock Scheduled Recording Validation

Date: 2026-06-09

## Devices

| Device | Result |
|---|---|
| iPhone 17 | Completed / Failed |
| iPhone 12 mini | Completed / Failed |

## Shared Schedule

| Field | iPhone 17 | iPhone 12 mini |
|---|---:|---:|
| slot_id |  |  |
| scheduled_start_peerclock_ns |  |  |
| scheduled_stop_peerclock_ns |  |  |

## Frame Timeline

| Field | iPhone 17 | iPhone 12 mini |
|---|---:|---:|
| frame_count |  |  |
| first_global_time_seconds |  |  |
| last_global_time_seconds |  |  |
| mean_frame_delta_seconds |  |  |
| max_frame_delta_seconds |  |  |

## Notes

- Local network permission:
- PeerClock RTT:
- Any warnings:
```

Fill the table with measured values from the pulled sessions.

- [ ] **Step 8: Commit validation docs**

```bash
git add docs/superpowers/specs/2026-06-09-peerclock-scheduled-recording-validation.md
git commit -m "docs: validate PeerClock scheduled recording"
```

---

## Final Verification

Run full tests:

```bash
xcodebuild test \
  -project RigCapture.xcodeproj \
  -scheme RigCapture \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

Run generic device build:

```bash
xcodebuild build \
  -project RigCapture.xcodeproj \
  -scheme RigCapture \
  -configuration Debug \
  -destination 'generic/platform=iOS'
```

Expected:

- All unit tests pass.
- Generic iOS build succeeds.
- Real-device 5 s synchronized recording produces matching `scheduled_start_peerclock_ns`.
- Both `frames.jsonl` files include `peerclock_time_ns` and `global_time_seconds`.
- Existing immediate single-device recording still works.

## Plan Self-Review

Spec coverage:

- PeerClock shared clock provider: Task 1 and Task 5.
- Duration choices: Task 2 and Task 7.
- Shared future start slot: Task 2.
- Auto-stop fixed durations: Task 3 and Task 6.
- Session metadata: Task 4.
- Per-frame shared timestamps: Task 3 and Task 6.
- Existing single-device mode: preserved by local fallback and existing immediate button.
- Real-device validation: Task 8.

Placeholder scan:

- No unfinished placeholder instructions are intentionally left.
- Code snippets provide concrete type names and file paths.

Type consistency:

- `SyncClockSnapshot`, `SynchronizedRecordingSchedule`, `SynchronizedRecordingDuration`, `SynchronizedRecordingRequest`, and `ScheduledCaptureGate` are introduced before use in later tasks.
- Manifest field names match the design spec's snake_case JSON.
