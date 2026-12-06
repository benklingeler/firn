import AppKit
import ServiceManagement
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var config = Config.load() ?? Config()
    private var configStamp: Date?
    private var fields: [Snowfield] = []
    private var statusItem: NSStatusItem!
    private var locked = false
    private var asleep = false

    func applicationDidFinishLaunching(_: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "snowflake", accessibilityDescription: "Snowfall")
        statusItem.menu = NSMenu()
        statusItem.menu?.delegate = self

        configStamp = Self.configModified()
        rebuildWindows()

        let center = NotificationCenter.default
        let workspace = NSWorkspace.shared.notificationCenter
        let distributed = DistributedNotificationCenter.default()
        center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.rebuildWindows() }
        center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: nil, queue: .main) { [weak self] _ in self?.updateRunning() }
        center.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in self?.updateRunning() }
        workspace.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.updateRunning() }
        // Each Space can have its own wallpaper.
        workspace.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.fields.forEach { $0.updateGlow() } }
        workspace.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in self?.asleep = true; self?.updateRunning() }
        workspace.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in self?.asleep = false; self?.updateRunning() }
        distributed.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in self?.locked = true; self?.updateRunning() }
        distributed.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in self?.locked = false; self?.updateRunning() }

        // ponytail: polls the file's date every 2 s; a file watcher would miss editors that save by renaming.
        // The same poll notices a new wallpaper, which macOS does not announce.
        let poll = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.reloadConfigIfChanged()
            self?.fields.forEach { $0.updateGlow() }
        }
        poll.tolerance = 1
        scheduleGust()

        NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .rightMouseDragged]) { [weak self] _ in
            self?.cursorMoved()
        }
    }

    private var lastCursorUpdate = 0.0

    // ponytail: at most 30 updates a second, and only while the mouse moves.
    private func cursorMoved() {
        let now = CACurrentMediaTime()
        guard config.cursorStrength > 0, now - lastCursorUpdate > 1.0 / 30 else { return }
        lastCursorUpdate = now
        let location = NSEvent.mouseLocation
        fields.filter(\.running).forEach { $0.setCursor(location) }
    }

    private func rebuildWindows() {
        fields.forEach { $0.window.orderOut(nil) }
        fields = NSScreen.screens.map(Snowfield.init)
        fields.forEach { $0.apply(config) }
        updateRunning()
    }

    private func scheduleGust() {
        let wait = max(1, Double.random(in: Config.range(config.gustEverySeconds)))
        Timer.scheduledTimer(withTimeInterval: wait, repeats: false) { [weak self] _ in
            guard let self else { return }
            let fx = self.config.effective
            let extra = (fx.wind >= 0 ? 1 : -1) * fx.gust * Double.random(in: 0.6...1)
            let duration = max(0.5, Double.random(in: Config.range(self.config.gustDurationSeconds)))
            self.fields.filter(\.running).forEach { $0.gust(base: fx.wind, extra: extra, duration: duration) }
            self.scheduleGust()
        }
    }

    private var snowWanted: Bool {
        config.enabled
            && !(config.respectReduceMotion && NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
            && !(config.pauseInLowPowerMode && ProcessInfo.processInfo.isLowPowerModeEnabled)
    }

    private func updateRunning() {
        let show = snowWanted
        for field in fields {
            if show && !field.window.isVisible { field.window.orderFrontRegardless() }
            if !show && field.window.isVisible { field.window.orderOut(nil) }
            field.setRunning(show && !locked && !asleep && field.window.occlusionState.contains(.visible))
        }
    }

    // MARK: Config file

    private static func configModified() -> Date? {
        try? FileManager.default.attributesOfItem(atPath: Config.url.path)[.modificationDate] as? Date
    }

    private func reloadConfigIfChanged() {
        let stamp = Self.configModified()
        guard stamp != configStamp else { return }
        configStamp = stamp
        guard let loaded = Config.load(), loaded != config else { return }
        use(loaded)
    }

    private func use(_ new: Config) {
        config = new
        fields.forEach { $0.apply(config) }
        updateRunning()
        settings.config = config
    }

    /// Applies a change made in the menu or the settings window and writes it to the file.
    private func save(_ new: Config) {
        guard new != config else { return }
        if let data = try? Data(contentsOf: Config.url), (try? Config.decode(data)) == nil {
            let alert = NSAlert()
            alert.messageText = "The config file has an error"
            alert.informativeText = "Fix \(Config.url.path) first. Snowfall did not change it."
            alert.runModal()
            settings.config = config
            return
        }
        Config.write(new)
        configStamp = Self.configModified()
        use(new)
    }

    private func change(_ edit: (inout Config) -> Void) {
        var new = config
        edit(&new)
        save(new)
    }

    // MARK: Settings window

    private lazy var settings = SettingsModel(config: config) { [weak self] in self?.save($0) }
    private var settingsWindow: NSWindow?

    @objc private func openSettings() {
        if settingsWindow == nil {
            let content = NSHostingController(rootView: SettingsView(model: settings))
            content.sizingOptions = [.preferredContentSize]
            let window = NSWindow(contentViewController: content)
            window.title = "Snowfall"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        settings.presets = Config.presetNames()
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(item("Snow", #selector(toggleSnow), on: config.enabled))
        menu.addItem(.sectionHeader(title: "Weather"))
        for name in Config.weatherOrder {
            let weather = item(name.capitalized, #selector(chooseWeather(_:)), on: config.weather == name)
            weather.representedObject = name
            menu.addItem(weather)
        }
        let presets = Config.presetNames()
        if !presets.isEmpty { menu.addItem(.sectionHeader(title: "Presets")) }
        for name in presets {
            let preset = item(name, #selector(usePreset(_:)), on: config.applying(presetNamed: name) == config)
            preset.representedObject = name
            menu.addItem(preset)
        }
        menu.addItem(.separator())
        menu.addItem(item("Settings…", #selector(openSettings)))
        menu.addItem(item("Open Config File", #selector(openConfig)))
        menu.addItem(item("Launch at Login", #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Snowfall", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    private func item(_ title: String, _ action: Selector, on: Bool = false) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.state = on ? .on : .off
        return item
    }

    @objc private func toggleSnow() { change { $0.enabled.toggle() } }
    @objc private func chooseWeather(_ sender: NSMenuItem) { change { $0.weather = sender.representedObject as! String } }
    @objc private func usePreset(_ sender: NSMenuItem) {
        change { $0 = $0.applying(presetNamed: sender.representedObject as! String) ?? $0 }
    }
    @objc private func openConfig() { NSWorkspace.shared.open(Config.url) }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            NSLog("Snowfall: launch at login failed: \(error)")
        }
        if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }
}

if let id = Bundle.main.bundleIdentifier,
   NSRunningApplication.runningApplications(withBundleIdentifier: id).count > 1 {
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
