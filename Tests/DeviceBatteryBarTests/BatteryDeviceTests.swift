import XCTest
@testable import DeviceBatteryBar

final class BatteryReaderTests: XCTestCase {
    func testParsesBluetoothMousePercentage() {
        let reader = BatteryReader()
        let output = """
        Now drawing from 'AC Power'
        -Logitech MX Anywhere 3 (id=AA-BB-CC) 87%; discharging present: true
        """
        let devices = reader.parseAccessoryPowerOutput(output)
        XCTAssertEqual(devices.count, 1)
        XCTAssertEqual(devices[0].name, "Logitech MX Anywhere 3")
        XCTAssertEqual(devices[0].percent, 87)
    }

    func testIgnoresMissingOrInvalidPercentages() {
        let reader = BatteryReader()
        let output = """
        -Unknown Mouse (id=11) --%; discharging present: true
        -Bad Mouse (id=22) 150%; discharging present: true
        """
        XCTAssertTrue(reader.parseAccessoryPowerOutput(output).isEmpty)
    }

    func testUnknownBatteryRemainsUnknown() {
        let device = BatteryDevice(id: "unknown", name: "Mouse", percent: nil, isCharging: false)
        XCTAssertNil(device.percent)
    }
}
