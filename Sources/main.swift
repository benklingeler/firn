import AppKit
import ServiceManagement
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    // Read before `config`, whose loading creates the file.
    private let firstLaunch = !FileManager.default.fileExists(atPath: Config.url.path)
    private var config = Config.load() ?? Config()
    private var configStamp: Date?
    private var fields: [Snowfield] = []
    private var statusItem: NSStatusItem!
    private var locked = false
    private var asleep = false

    func applicationDidFinishLaunching(_: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = Self.menuBarIcon
        statusItem.menu = NSMenu()
        statusItem.menu?.delegate = self

        // Never shown, because the app has no Dock icon, but it gives the windows their shortcuts.
        let shortcuts = NSMenu()
        shortcuts.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        shortcuts.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        NSApp.mainMenu = NSMenu()
        NSApp.mainMenu?.addItem(withTitle: "Firn", action: nil, keyEquivalent: "").submenu = shortcuts
        // A menu bar icon is easy to miss, so the first launch shows a window.
        if firstLaunch { openSettings() }

        configStamp = Self.configModified()
        rebuildWindows()

        let center = NotificationCenter.default
        let workspace = NSWorkspace.shared.notificationCenter
        let distributed = DistributedNotificationCenter.default()
        center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.rebuildWindows()
        }
        center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.updateRunning()
        }
        center.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in self?.updateRunning() }
        workspace.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) {
            [weak self] _ in self?.updateRunning()
        }
        // Each Space can have its own wallpaper.
        workspace.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.fields.forEach { $0.updateGlow() }
        }
        workspace.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.asleep = true; self?.updateRunning()
        }
        workspace.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.asleep = false; self?.updateRunning()
        }
        distributed.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            self?.locked = true; self?.updateRunning()
        }
        distributed.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            self?.locked = false; self?.updateRunning()
        }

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

    /// Why no snow falls although it is switched on; shown in the menu.
    private var pauseReason: String? {
        if config.respectReduceMotion && NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { return "Paused by Reduce Motion" }
        if config.pauseInLowPowerMode && ProcessInfo.processInfo.isLowPowerModeEnabled { return "Paused in Low Power Mode" }
        return nil
    }

    private var snowWanted: Bool { config.enabled && pauseReason == nil }

    private func updateRunning() {
        let show = snowWanted
        statusItem.button?.appearsDisabled = !show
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
            alert.informativeText = "Fix \(Config.url.path) first. Firn did not change it."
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
            // Ember, because selected controls put white text on the tint.
            let ember = Color(cgColor: Brand.color(Brand.ember))
            let content = NSHostingController(rootView: SettingsView(model: settings).tint(ember))
            content.sizingOptions = [.preferredContentSize]
            let window = NSWindow(contentViewController: content)
            window.title = "Firn Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        settings.presets = Config.presetNames()
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    /// Opening the app while it runs (Finder, Spotlight) has nothing else to show.
    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        openSettings()
        return false
    }

    @objc private func showAbout() {
        let centered = NSMutableParagraphStyle()
        centered.alignment = .center
        let credits = NSAttributedString(
            string: "Snow on your desktop, lit by your wallpaper.",
            attributes: [
                .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
                .foregroundColor: NSColor.secondaryLabelColor,
                .paragraphStyle: centered,
            ])
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }

    // MARK: Menu

    /// The crystal as a template image, so the menu bar colours it.
    private static let menuBarIcon: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            // A quarter point off centre puts the 1.5 pt upright arm on whole pixels of a Retina display.
            ctx.translateBy(x: rect.midX + 0.25, y: rect.midY)
            ctx.addPath(Mark.path(radius: 8, branches: Mark.small))
            ctx.setLineWidth(Mark.lineWidth(radius: 8, small: true))
            ctx.setLineCap(.round)
            ctx.strokePath()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Firn"
        return image
    }()

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(item("Snow", #selector(toggleSnow), on: config.enabled))
        if config.enabled, let pauseReason {
            menu.addItem(NSMenuItem(title: pauseReason, action: nil, keyEquivalent: ""))
        }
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
        menu.addItem(item("Settings…", #selector(openSettings), key: ","))
        menu.addItem(item("Open Config File", #selector(openConfig)))
        menu.addItem(item("Launch at Login", #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled))
        menu.addItem(.separator())
        menu.addItem(item("About Firn", #selector(showAbout)))
        menu.addItem(NSMenuItem(title: "Quit Firn", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    private func item(_ title: String, _ action: Selector, on: Bool = false, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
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
            NSLog("Firn: launch at login failed: \(error)")
        }
        if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }
}

if let id = Bundle.main.bundleIdentifier,
    NSRunningApplication.runningApplications(withBundleIdentifier: id).count > 1
{
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
