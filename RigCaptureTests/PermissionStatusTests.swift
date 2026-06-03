import AVFoundation
import XCTest
@testable import RigCapture

final class PermissionStatusTests: XCTestCase {
    func testCameraAndMicrophoneAuthorizationLabels() {
        XCTAssertEqual(PermissionState(authorizationStatus: .authorized).displayText, "Authorized")
        XCTAssertEqual(PermissionState(authorizationStatus: .notDetermined).displayText, "Not requested")
        XCTAssertEqual(PermissionState(authorizationStatus: .denied).displayText, "Denied")
        XCTAssertEqual(PermissionState(authorizationStatus: .restricted).displayText, "Restricted")
    }

    func testMotionAvailabilityLabels() {
        XCTAssertEqual(PermissionState(motionAvailable: nil).displayText, "Not scanned")
        XCTAssertEqual(PermissionState(motionAvailable: true).displayText, "Available")
        XCTAssertEqual(PermissionState(motionAvailable: false).displayText, "Unavailable")
    }
}
