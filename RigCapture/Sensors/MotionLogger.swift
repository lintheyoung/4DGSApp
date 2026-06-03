import CoreMotion
import Foundation

enum MotionLoggerError: Error, Equatable {
    case alreadyStarted
    case invalidSampleRate
}

extension MotionLoggerError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .alreadyStarted:
            return "Motion logger is already started."
        case .invalidSampleRate:
            return "Motion logger sample rate must be greater than zero."
        }
    }
}

final class MotionLogger {
    private let manager = CMMotionManager()
    private let motionQueue: OperationQueue
    private let stateQueue = DispatchQueue(label: "com.rigcapture.motion-logger.state")
    private var writer: JSONLWriter?
    private var storedSampleCount = 0

    var isAvailable: Bool {
        manager.isDeviceMotionAvailable
    }

    var sampleCount: Int {
        stateQueue.sync {
            storedSampleCount
        }
    }

    init() {
        motionQueue = OperationQueue()
        motionQueue.name = "com.rigcapture.motion-logger.motion"
        motionQueue.maxConcurrentOperationCount = 1
    }

    func start(url: URL, sampleRateHz: Double = 200) throws {
        guard sampleRateHz.isFinite, sampleRateHz > 0 else {
            throw MotionLoggerError.invalidSampleRate
        }

        let newWriter = try JSONLWriter(url: url)

        do {
            try stateQueue.sync {
                guard writer == nil else {
                    throw MotionLoggerError.alreadyStarted
                }

                writer = newWriter
                storedSampleCount = 0
            }
        } catch {
            try? newWriter.close()
            throw error
        }

        manager.deviceMotionUpdateInterval = 1.0 / sampleRateHz
        manager.startDeviceMotionUpdates(to: motionQueue) { [weak self] motion, _ in
            guard let self, let motion else { return }

            let record = IMURecord(
                tSeconds: motion.timestamp,
                gyro: [
                    motion.rotationRate.x,
                    motion.rotationRate.y,
                    motion.rotationRate.z
                ],
                accel: [
                    motion.userAcceleration.x,
                    motion.userAcceleration.y,
                    motion.userAcceleration.z
                ],
                gravity: [
                    motion.gravity.x,
                    motion.gravity.y,
                    motion.gravity.z
                ],
                quat: [
                    motion.attitude.quaternion.x,
                    motion.attitude.quaternion.y,
                    motion.attitude.quaternion.z,
                    motion.attitude.quaternion.w
                ]
            )

            self.stateQueue.async {
                guard let writer = self.writer else { return }

                do {
                    try writer.append(record)
                    self.storedSampleCount += 1
                } catch {
                    // Capture orchestration will validate output integrity when the session stops.
                }
            }
        }
    }

    func stop() throws {
        manager.stopDeviceMotionUpdates()

        try stateQueue.sync {
            try writer?.close()
            writer = nil
        }
    }
}
