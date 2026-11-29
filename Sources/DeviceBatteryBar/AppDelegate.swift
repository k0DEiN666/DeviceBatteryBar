import AppKit
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem!
    private let reader = BatteryReader()
    private var timer: Timer?
    private var devices: [BatteryDevice] = []
    private let refreshIntervalKey = "refreshIntervalSeconds"
    private let allowedRefreshIntervals: [TimeInterval] = [15, 60, 300]
    private var refreshInterval: TimeInterval = 60
    private var settingsWindow: NSWindow?
    private var languagePopup: NSPopUpButton?
    private var languageLabel: NSTextField?
    private var launchCheckbox: NSButton?
    private var doneButton: NSButton?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.imagePosition = .imageOnly
        statusItem.button?.title = ""
        updateStatusIcon()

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
            Task { @MainActor in self?.refresh() }
        }
        if let timer { RunLoop.main.add(timer, forMode: .common) }
    }

    private func refreshIntervalTitle(_ interval: TimeInterval) -> String {
        switch interval {
        case 15: return L10n.text("seconds15")
        case 60: return L10n.text("minute1")
        case 300: return L10n.text("minutes5")
        default: return L10n.text("minute1")
        }
    }

    private func updateStatusIcon() {
        statusItem.button?.image = NSImage(
            systemSymbolName: "battery.100",
            accessibilityDescription: L10n.text("accessibility")
        )
        statusItem.button?.image?.isTemplate = true
    }

    private func refresh() {
        devices = reader.readDevices()
        rebuildMenu()
    }

    private func rebuildMenu() {
        let menu = NSMenu()
        let headerItem = NSMenuItem()
        let headerView = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: 30))
        let title = NSTextField(labelWithString: L10n.text("header"))
        title.font = .boldSystemFont(ofSize: 13)
        title.frame = NSRect(x: 12, y: 5, width: 175, height: 20)
        let gear = NSButton(
            image: NSImage(systemSymbolName: "gearshape", accessibilityDescription: L10n.text("settings"))!,
            target: self,
            action: #selector(openSettings)
        )
        gear.isBordered = false
        gear.imagePosition = .imageOnly
        gear.frame = NSRect(x: 240, y: 3, width: 25, height: 24)
        gear.toolTip = L10n.text("settings")
        headerView.addSubview(title)
        headerView.addSubview(gear)
        headerItem.view = headerView
        menu.addItem(headerItem)
        menu.addItem(.separator())

        let sorted = devices.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
        if sorted.isEmpty {
            let item = NSMenuItem(title: L10n.text("noDevices"), action: nil, keyEquivalent: "")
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
        let intervalItem = NSMenuItem(title: L10n.text("refreshRate"), action: nil, keyEquivalent: "")
        intervalItem.submenu = intervalMenu
        menu.addItem(intervalItem)

        let refreshItem = NSMenuItem(title: L10n.text("refreshNow"), action: #selector(forceRefresh), keyEquivalent: "r")
        refreshItem.target = self
        menu.addItem(refreshItem)

        let quitItem = NSMenuItem(title: L10n.text("quit"), action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        updateStatusIcon()
    }

    @objc private func openSettings() {
        statusItem.menu?.cancelTracking()
        if settingsWindow == nil { createSettingsWindow() }
        updateSettingsControls()
        NSApp.setActivationPolicy(.regular)
        settingsWindow?.center()
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func createSettingsWindow() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 390, height: 220),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = L10n.text("settings")
        window.isReleasedWhenClosed = false
        window.delegate = self

        let content = NSView(frame: window.contentView?.bounds ?? .zero)
        content.autoresizingMask = [.width, .height]
        window.contentView = content

        let languageLabel = NSTextField(labelWithString: L10n.text("language"))
        languageLabel.frame = NSRect(x: 28, y: 155, width: 150, height: 22)
        content.addSubview(languageLabel)
        self.languageLabel = languageLabel

        let popup = NSPopUpButton(frame: NSRect(x: 190, y: 150, width: 170, height: 30), pullsDown: false)
        popup.addItems(withTitles: [L10n.text("systemLanguage"), L10n.text("russian"), L10n.text("english")])
        popup.target = self
        popup.action = #selector(changeLanguage(_:))
        content.addSubview(popup)
        languagePopup = popup

        let checkbox = NSButton(checkboxWithTitle: L10n.text("launchAtLogin"), target: self, action: #selector(toggleLaunchAtLogin(_:)))
        checkbox.frame = NSRect(x: 28, y: 105, width: 320, height: 24)
        content.addSubview(checkbox)
        launchCheckbox = checkbox

        let done = NSButton(title: L10n.text("close"), target: self, action: #selector(closeSettings))
        done.bezelStyle = .rounded
        done.frame = NSRect(x: 275, y: 22, width: 85, height: 30)
        content.addSubview(done)
        doneButton = done

        settingsWindow = window
    }

    private func updateSettingsControls() {
        settingsWindow?.title = L10n.text("settings")
        if let popup = languagePopup {
            popup.removeAllItems()
            popup.addItems(withTitles: [L10n.text("systemLanguage"), L10n.text("russian"), L10n.text("english")])
            let saved = UserDefaults.standard.string(forKey: "appLanguage") ?? "system"
            popup.selectItem(at: ["system", "ru", "en"].firstIndex(of: saved) ?? 0)
        }
        languageLabel?.stringValue = L10n.text("language")
        launchCheckbox?.title = L10n.text("launchAtLogin")
        doneButton?.title = L10n.text("close")
        launchCheckbox?.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func changeLanguage(_ sender: NSPopUpButton) {
        let values = ["system", "ru", "en"]
        let index = max(0, min(sender.indexOfSelectedItem, values.count - 1))
        UserDefaults.standard.set(values[index], forKey: "appLanguage")
        rebuildMenu()
        updateSettingsControls()
    }

    @objc private func toggleLaunchAtLogin(_ sender: NSButton) {
        do {
            if sender.state == .on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            sender.state = SMAppService.mainApp.status == .enabled ? .on : .off
            let alert = NSAlert()
            alert.messageText = L10n.text("settings")
            alert.informativeText = error.localizedDescription
            alert.alertStyle = .warning
            alert.runModal()
        }
    }

    @objc private func closeSettings() {
        settingsWindow?.close()
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }

    @objc private func forceRefresh() { refresh() }

    @objc private func quit() { NSApplication.shared.terminate(nil) }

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
