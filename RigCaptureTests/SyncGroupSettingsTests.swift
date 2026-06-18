import XCTest
@testable import RigCapture

final class SyncGroupSettingsTests: XCTestCase {
    func testDefaultSettingsUseRig01Controller() {
        let settings = SyncGroupSettings.default

        XCTAssertEqual(settings.normalizedGroupID, "rig-01")
        XCTAssertEqual(settings.role, .controller)
        XCTAssertTrue(settings.canArmSynchronizedRecording)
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
}
