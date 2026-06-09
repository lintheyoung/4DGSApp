import XCTest
@testable import RigCapture

final class DepthFrameRecordTests: XCTestCase {
    func testDepthFrameRecordEncodesStableJSONKeys() throws {
        let record = DepthFrameRecord(
            depthFrameID: 7,
            videoFrameID: 42,
            videoPTSSeconds: 10.125,
            depthPTSSeconds: 10.126,
            hostTimeSeconds: 100.5,
            width: 320,
            height: 240,
            depthDataType: "hdep",
            depthWasDropped: false,
            droppedReason: nil,
            calibrationAvailable: true,
            timeOffsetFromVideoSeconds: 0.001
        )

        let data = try JSONEncoder().encode(record)
        let json = try XCTUnwrap(String(data: data, encoding: .utf8))

        XCTAssertTrue(json.contains("\"depth_frame_id\":7"))
        XCTAssertTrue(json.contains("\"video_frame_id\":42"))
        XCTAssertTrue(json.contains("\"depth_pts_seconds\":10.126"))
        XCTAssertTrue(json.contains("\"depth_data_type\":\"hdep\""))
        XCTAssertTrue(json.contains("\"calibration_available\":true"))
        XCTAssertTrue(json.contains("\"time_offset_from_video_seconds\":0.001"))
    }
}
