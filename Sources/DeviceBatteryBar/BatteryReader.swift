import Foundation
import IOKit

final class BatteryReader {
    func readDevices() -> [BatteryDevice] {
        let hidDevices = readHIDDevices()
        let powerManagedDevices = readPowerManagedAccessories()
        let bluetoothDevices = readBluetoothAirPods()
        let devices = merge(merge(hidDevices, powerManagedDevices), bluetoothDevices)
            .filter { !isInternalBattery($0.name) }

        return applyNativeAirPodsAggregate(to: devices)
    }

    private func merge(_ first: [BatteryDevice], _ second: [BatteryDevice]) -> [BatteryDevice] {
        var result = first

        for accessory in second {
            let accessoryName = normalize(accessory.name)
            let existingIndex = result.firstIndex { existing in
                existing.id == accessory.id || normalize(existing.name) == accessoryName
            }

            if let index = existingIndex {
                let existing = result[index]
                result[index] = BatteryDevice(
                    id: existing.id,
                    name: existing.name,
                    percent: existing.percent ?? accessory.percent,
                    isCharging: existing.isCharging || accessory.isCharging
                )
            } else {
                result.append(accessory)
            }
        }

        return result
    }

    private func readHIDDevices() -> [BatteryDevice] {
        let matching = IOServiceMatching("AppleDeviceManagementHIDEventService")
        var iterator: io_iterator_t = 0

        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return []
        }
        defer { IOObjectRelease(iterator) }

        var result: [BatteryDevice] = []
        var service = IOIteratorNext(iterator)

        while service != 0 {
            let percent = firstIntegerProperty(
                service,
                ["BatteryPercent", "BatteryPercentage", "BatteryLevel"]
            )
            let name = stringProperty(service, "Product")
                ?? stringProperty(service, "DeviceName")
                ?? "Bluetooth HID-устройство"
            let address = stringProperty(service, "BD_ADDR")
                ?? stringProperty(service, "DeviceAddress")
                ?? name
            let charging = boolProperty(service, "IsCharging")
                ?? boolProperty(service, "BatteryIsCharging")
                ?? false

            if let percent, (0...100).contains(percent) {
                result.append(
                    BatteryDevice(id: address, name: name, percent: percent, isCharging: charging)
                )
            }

            IOObjectRelease(service)
            service = IOIteratorNext(iterator)
        }

        return result
    }

    private func readPowerManagedAccessories() -> [BatteryDevice] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["-g", "accps"]

        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0,
                  let text = String(data: data, encoding: .utf8) else {
                return []
            }
            return parseAccessoryPowerOutput(text)
        } catch {
            return []
        }
    }


    private func readBluetoothAirPods() -> [BatteryDevice] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["SPBluetoothDataType"]

        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0,
                  let text = String(data: data, encoding: .utf8) else {
                return []
            }
            return parseBluetoothAirPodsOutput(text)
        } catch {
            return []
        }
    }

    private func applyNativeAirPodsAggregate(to devices: [BatteryDevice]) -> [BatteryDevice] {
        let airPods = devices.filter {
            $0.name.localizedCaseInsensitiveContains("AirPods")
                && !$0.name.localizedCaseInsensitiveContains("Case")
                && !$0.name.localizedCaseInsensitiveContains("Футляр")
        }

        let baseNames = Set(airPods.map { airPodsBaseName(from: $0.name) })
        guard baseNames.count == 1, let baseName = baseNames.first,
              let aggregatePercent = readNativeAirPodsAggregate(),
              (0...100).contains(aggregatePercent) else {
            return devices
        }

        let filtered = devices.filter { device in
            let name = device.name
            let isComponent = name.localizedCaseInsensitiveContains("AirPods")
                && (name.localizedCaseInsensitiveContains("Left")
                    || name.localizedCaseInsensitiveContains("Right")
                    || name.localizedCaseInsensitiveContains("Левый")
                    || name.localizedCaseInsensitiveContains("Правый"))
            return !isComponent
        }

        let aggregate = BatteryDevice(
            id: "native-airpods-aggregate-\(baseName)",
            name: baseName,
            percent: aggregatePercent,
            isCharging: false
        )

        return merge(filtered, [aggregate])
    }

    private func airPodsBaseName(from name: String) -> String {
        let suffixes = [" — Left", " — Right", " — Case", " — Левый", " — Правый"]
        for suffix in suffixes where name.lowercased().hasSuffix(suffix.lowercased()) {
            return String(name.dropLast(suffix.count))
        }
        return name
    }

    private func readNativeAirPodsAggregate() -> Int? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        process.arguments = [
            "show",
            "--last", "2m",
            "--style", "compact",
            "--predicate", "eventMessage CONTAINS[c] \"BCBatteryDevice\""
        ]

        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0,
                  let text = String(data: data, encoding: .utf8) else {
                return nil
            }

            let pattern = #"parts\s*=\s*left-right.*?percentCharge\s*=\s*(\d{1,3})"#
            guard let regex = try? NSRegularExpression(
                pattern: pattern,
                options: [.caseInsensitive, .dotMatchesLineSeparators]
            ) else {
                return nil
            }

            let nsText = text as NSString
            let matches = regex.matches(
                in: text,
                range: NSRange(location: 0, length: nsText.length)
            )

            for match in matches.reversed() where match.numberOfRanges > 1 {
                guard let range = Range(match.range(at: 1), in: text),
                      let percent = Int(text[range]),
                      (0...100).contains(percent) else {
                    continue
                }
                return percent
            }
            return nil
        } catch {
            return nil
        }
    }

    private func parseBluetoothAirPodsOutput(_ text: String) -> [BatteryDevice] {
        var inConnectedSection = false
        var connectedIndentation: Int?
        var currentName: String?
        var currentAddress: String?
        var componentLevels: [String: Int] = [:]
        var result: [BatteryDevice] = []

        func appendCurrentDevice() {
            defer { componentLevels.removeAll() }

            guard let name = currentName,
                  name.localizedCaseInsensitiveContains("AirPods") else {
                return
            }

            let baseID = currentAddress ?? name
            for component in ["Case", "Left", "Right"] {
                guard let percent = componentLevels[component], (0...100).contains(percent) else {
                    continue
                }

                result.append(
                    BatteryDevice(
                        id: "\(baseID)-\(component.lowercased())",
                        name: "\(name) — \(component)",
                        percent: percent,
                        isCharging: false
                    )
                )
            }
        }

        for line in text.components(separatedBy: .newlines) {
            let indentation = line.prefix(while: { $0 == " " }).count
            let value = line.trimmingCharacters(in: .whitespacesAndNewlines)

            if value == "Connected:" {
                appendCurrentDevice()
                inConnectedSection = true
                connectedIndentation = indentation
                currentName = nil
                currentAddress = nil
                continue
            }

            if value == "Not Connected:" {
                appendCurrentDevice()
                inConnectedSection = false
                connectedIndentation = nil
                currentName = nil
                currentAddress = nil
                continue
            }

            guard inConnectedSection, let sectionIndentation = connectedIndentation else {
                continue
            }

            if indentation == sectionIndentation + 4, value.hasSuffix(":"),
               !value.hasPrefix("Address:") {
                appendCurrentDevice()
                currentName = String(value.dropLast())
                currentAddress = nil
                continue
            }

            guard indentation == sectionIndentation + 8 else {
                continue
            }

            if value.hasPrefix("Address:") {
                currentAddress = String(value.dropFirst("Address:".count))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                continue
            }

            for (label, key) in [
                ("Case Battery Level:", "Case"),
                ("Left Battery Level:", "Left"),
                ("Right Battery Level:", "Right")
            ] where value.hasPrefix(label) {
                let rawValue = String(value.dropFirst(label.count))
                let digits = rawValue.filter(\.isNumber)
                if let percent = Int(digits), (0...100).contains(percent) {
                    componentLevels[key] = percent
                }
            }
        }

        appendCurrentDevice()
        return result
    }

    private func parseAccessoryPowerOutput(_ text: String) -> [BatteryDevice] {
        let pattern = #"^\s*[-•]\s*(.*?)\s*\(id=([^)]+)\)\s*(\d{1,3})%\s*(.*)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines]) else {
            return []
        }

        let nsText = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))

        return matches.compactMap { match in
            guard match.numberOfRanges >= 5 else { return nil }
            let name = nsText.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespaces)
            let identifier = nsText.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespaces)
            guard let percent = Int(nsText.substring(with: match.range(at: 3))),
                  (0...100).contains(percent),
                  !name.isEmpty else { return nil }
            guard !isInternalBattery(name) else { return nil }

            let tail = nsText.substring(with: match.range(at: 4)).lowercased()
            let charging = tail.contains("charging: true") || tail.contains("charging present: true")
            return BatteryDevice(
                id: identifier.isEmpty ? name : identifier,
                name: name,
                percent: percent,
                isCharging: charging
            )
        }
    }

    private func isInternalBattery(_ name: String) -> Bool {
        let value = normalize(name)
        return value.contains("internalbattery")
            || value.contains("internal battery")
            || value.contains("built-in battery")
            || value.contains("built in battery")
            || value == "battery"
    }

    private func firstIntegerProperty(_ entry: io_registry_entry_t, _ keys: [String]) -> Int? {
        for key in keys {
            if let value = integerProperty(entry, key) {
                return value
            }
        }
        return nil
    }

    private func normalize(_ value: String) -> String {
        value.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
        guard let unmanaged = IORegistryEntryCreateCFProperty(
            entry, key as CFString, kCFAllocatorDefault, 0
        ) else {
            return nil
        }
        return unmanaged.takeRetainedValue()
    }

    private func integerProperty(_ entry: io_registry_entry_t, _ key: String) -> Int? {
        (property(entry, key) as? NSNumber)?.intValue
    }

    private func stringProperty(_ entry: io_registry_entry_t, _ key: String) -> String? {
        property(entry, key) as? String
    }

    private func boolProperty(_ entry: io_registry_entry_t, _ key: String) -> Bool? {
        (property(entry, key) as? NSNumber)?.boolValue
    }
}
