import XCTest
@testable import RigCapture

final class CameraParameterRecordTests: XCTestCase {
    func testInitialCameraParamRecordEncodesRequestedAndAppliedValues() throws {
        let record = CameraParamRecord.initial(
            tSeconds: 0,
            requestedISO: 200,
            appliedISO: 200,
            requestedExposureDurationSeconds: 1.0 / 240.0,
            appliedExposureDurationSeconds: 1.0 / 240.0,
            whiteBalanceTemperature: 5200,
            whiteBalanceTint: 0,
            lensPosition: 0.72,
            zoomFactor: 1.0,
            focusMode: "locked",
            exposureMode: "custom",
            whiteBalanceMode: "locked"
        )

        let data = try JSONEncoder().encode(record)
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]

        XCTAssertEqual(object?["kind"] as? String, "initial")
        XCTAssertEqual(object?["requested_iso"] as? Double, 200)
        XCTAssertEqual(object?["applied_iso"] as? Double, 200)
    }

    func testFrameRecordEncodesSnakeCaseFields() throws {
        let record = FrameRecord(
            frameID: 1,
            ptsSeconds: 0.008333,
            hostTimeSeconds: 123456.0084,
            durationSeconds: 0.008333
        )

        let data = try JSONEncoder().encode(record)
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]

        XCTAssertEqual(object?["frame_id"] as? Int, 1)
        XCTAssertEqual(object?["pts_seconds"] as? Double, 0.008333)
    }
}
