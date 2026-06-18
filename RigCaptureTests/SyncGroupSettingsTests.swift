import XCTest
@testable import RigCapture

final class SyncGroupSettingsTests: XCTestCase {
    func testDefaultSettingsUseRig01Controller() {
        let settings = SyncGroupSettings.default

        XCTAssertEqual(settings.normalizedGroupID, "rig-01")
        XCTAssertEqual(settings.role, .controller)
        XCTAssertTrue(settings.canArmSynchronizedRecording)
    }

    func testRoleControlsExposeIconFriendlyLabels() {
        XCTAssertEqual(SyncCaptureRole.controller.symbolName, "target")
        XCTAssertEqual(SyncCaptureRole.controller.compactTitle, "Lead")
        XCTAssertEqual(SyncCaptureRole.participant.symbolName, "iphone")
        XCTAssertEqual(SyncCaptureRole.participant.compactTitle, "Follow")
    }

    func testNormalizesGroupIDForMatching() {
        let settings = SyncGroupSettings(groupID: "  Rig-Alpha  ", role: .participant)

        XCTAssertEqual(settings.normalizedGroupID, "rig-alpha")
        XCTAssertTrue(settings.matches(commandGroupID: "rig-alpha"))
        XCTAssertTrue(settings.matches(commandGroupID: " RIG-ALPHA "))
        XCTAssertFalse(settings.matches(commandGroupID: "rig-beta"))
    }

    func testEmptyGroupIDFallsBackToDefault() {
        let settings = SyncGroupSettings(groupID: "   ", role: .controller)

        XCTAssertEqual(settings.normalizedGroupID, "rig-01")
        XCTAssertTrue(settings.matches(commandGroupID: "rig-01"))
    }

    func testLegacyCommandWithoutGroupOnlyMatchesDefaultGroup() {
        XCTAssertTrue(SyncGroupSettings(groupID: "rig-01", role: .participant).matches(commandGroupID: nil))
        XCTAssertFalse(SyncGroupSettings(groupID: "rig-alpha", role: .participant).matches(commandGroupID: nil))
    }

    func testOnlyParticipantFollowsRemoteCommands() {
        XCTAssertTrue(SyncGroupSettings(groupID: "rig-01", role: .participant).canFollowRemoteRecordingCommand)
        XCTAssertFalse(SyncGroupSettings(groupID: "rig-01", role: .controller).canFollowRemoteRecordingCommand)
    }

    func testRigPresencePayloadRoundTripsThroughCommandCodec() throws {
        let payload = RigPresencePayload(
            senderPeerID: "peer-a",
            groupID: "Rig-01",
            role: .participant,
            isReady: true,
            durationSeconds: 20,
            issuedAtPeerClockNs: 123_000_000
        )

        let encoded = try RigPresenceCommandCodec.encode(payload)
        let decoded = try XCTUnwrap(try RigPresenceCommandCodec.decode(
            type: RigPresenceCommandCodec.commandType,
            payload: encoded
        ))

        XCTAssertEqual(decoded, payload)
    }

    func testRigPresenceDirectoryKeepsLatestRoleForPeer() {
        var directory = RigPresenceDirectory()

        directory.upsert(
            RigPresencePayload(
                senderPeerID: "peer-a",
                groupID: "rig-01",
                role: .participant,
                isReady: true,
                durationSeconds: 10,
                issuedAtPeerClockNs: 1_000
            ),
            receivedAtPeerClockNs: 1_000
        )
        directory.upsert(
            RigPresencePayload(
                senderPeerID: "peer-a",
                groupID: "rig-01",
                role: .controller,
                isReady: true,
                durationSeconds: 20,
                issuedAtPeerClockNs: 2_000
            ),
            receivedAtPeerClockNs: 2_000
        )

        let members = directory.members(
            matching: SyncGroupSettings(groupID: "RIG-01", role: .controller),
            nowPeerClockNs: 3_000,
            staleAfterNs: 10_000
        )

        XCTAssertEqual(members.count, 1)
        XCTAssertEqual(members.first?.role, .controller)
        XCTAssertEqual(members.first?.durationText, "20s")
    }

    func testRigPresenceDirectoryFiltersOtherGroupsAndStaleMembers() {
        var directory = RigPresenceDirectory()

        directory.upsert(
            RigPresencePayload(
                senderPeerID: "same-fresh",
                groupID: "rig-01",
                role: .participant,
                isReady: true,
                durationSeconds: 10,
                issuedAtPeerClockNs: 9_000
            ),
            receivedAtPeerClockNs: 9_000
        )
        directory.upsert(
            RigPresencePayload(
                senderPeerID: "same-stale",
                groupID: "rig-01",
                role: .participant,
                isReady: true,
                durationSeconds: 10,
                issuedAtPeerClockNs: 1_000
            ),
            receivedAtPeerClockNs: 1_000
        )
        directory.upsert(
            RigPresencePayload(
                senderPeerID: "other-group",
                groupID: "rig-02",
                role: .controller,
                isReady: true,
                durationSeconds: 10,
                issuedAtPeerClockNs: 9_500
            ),
            receivedAtPeerClockNs: 9_500
        )

        let members = directory.members(
            matching: SyncGroupSettings(groupID: "rig-01", role: .controller),
            nowPeerClockNs: 10_000,
            staleAfterNs: 5_000
        )

        XCTAssertEqual(members.map(\.id), ["same-fresh"])
    }
}
