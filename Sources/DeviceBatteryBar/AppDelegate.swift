
import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let reader = BatteryReader()
    private var timer: Timer?
    private var devices: [BatteryDevice] = []
    private let refreshIntervalKey = "refreshIntervalSeconds"
    private let allowedRefreshIntervals: [TimeInterval] = [15, 60, 300]
    private var refreshInterval: TimeInterval = 60

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.imagePosition = .imageOnly
        statusItem.button?.title = ""
        statusItem.button?.image = NSImage(
            systemSymbolName: "battery.100",
            accessibilityDescription: "Заряд подключённых устройств"
        )
        statusItem.button?.image?.isTemplate = true

        let savedInterval = UserDefaults.standard.double(forKey: refreshIntervalKey)
        if allowedRefreshIntervals.contains(savedInterval) {
            refreshInterval = savedInterval
        }

        refresh()
        startRefreshTimer()
    }

    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
    }

    private func startRefreshTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: refreshInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
        if let timer {
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    private func refreshIntervalTitle(_ interval: TimeInterval) -> String {
        switch interval {
        case 15: return "15 секунд"
        case 60: return "1 минута"
        case 300: return "5 минут"
        default: return "1 минута"
        }
    }

    private func refresh() {
        devices = reader.readDevices()
        rebuildMenu()
    }

    private func rebuildMenu() {
        let menu = NSMenu()
        let header = NSMenuItem(title: "Заряд устройств", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        let sorted = devices.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }

        if sorted.isEmpty {
            let item = NSMenuItem(title: "Нет доступных показаний заряда", action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        } else {
            for device in sorted {
                let percentage = device.percent.map { "\($0)%" } ?? "—"
                let charging = device.isCharging ? "  ⚡" : ""
                let low = (device.percent ?? 100) <= 20 ? "  !" : ""
                let item = NSMenuItem(
                    title: "\(device.name)    \(percentage)\(charging)\(low)",
                    action: nil,
                    keyEquivalent: ""
                )
                item.isEnabled = false
                menu.addItem(item)
            }
        }

        menu.addItem(.separator())
        let intervalMenu = NSMenu()
        for interval in allowedRefreshIntervals {
            let item = NSMenuItem(
                title: refreshIntervalTitle(interval),
                action: #selector(setRefreshInterval(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = NSNumber(value: interval)
            item.state = interval == refreshInterval ? .on : .off
            intervalMenu.addItem(item)
        }

        let intervalItem = NSMenuItem(title: "Частота обновления", action: nil, keyEquivalent: "")
        intervalItem.submenu = intervalMenu
        menu.addItem(intervalItem)

        let refreshItem = NSMenuItem(title: "Обновить сейчас", action: #selector(forceRefresh), keyEquivalent: "r")
        refreshItem.target = self
        menu.addItem(refreshItem)

        let quitItem = NSMenuItem(title: "Выйти", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        statusItem.button?.title = ""
        statusItem.button?.image = NSImage(
            systemSymbolName: "battery.100",
            accessibilityDescription: "Заряд подключённых устройств"
        )
        statusItem.button?.image?.isTemplate = true
    }

    @objc private func forceRefresh() {
        refresh()
    }

    @objc private func quit() {
        NSApplication.shared.terminate(nil)
    }

    @objc private func setRefreshInterval(_ sender: NSMenuItem) {
        guard let number = sender.representedObject as? NSNumber else { return }
        let interval = number.doubleValue
        guard allowedRefreshIntervals.contains(interval) else { return }
        refreshInterval = interval
        UserDefaults.standard.set(interval, forKey: refreshIntervalKey)
        startRefreshTimer()
        rebuildMenu()
    }
}
