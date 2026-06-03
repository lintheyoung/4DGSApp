import Foundation

struct IMURecord: Codable, Equatable {
    let tSeconds: Double
    let gyro: [Double]
    let accel: [Double]
    let gravity: [Double]
    let quat: [Double]

    enum CodingKeys: String, CodingKey {
        case tSeconds = "t_seconds"
        case gyro
        case accel
        case gravity
        case quat
    }
}
