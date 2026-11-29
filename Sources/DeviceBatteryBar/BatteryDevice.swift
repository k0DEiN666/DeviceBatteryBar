import Foundation

struct BatteryDevice: Identifiable, Equatable {
    let id: String
    let name: String
    let percent: Int?
    let isCharging: Bool
}
