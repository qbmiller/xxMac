import Foundation
import AppKit
import HotKey

struct AppLauncherHotKeyPauseState {
    private var tokens = Set<UUID>()

    var isPaused: Bool {
        !tokens.isEmpty
    }

    mutating func pause() -> UUID {
        let token = UUID()
        tokens.insert(token)
        return token
    }

    mutating func resume(_ token: UUID?) {
        guard let token else { return }
        tokens.remove(token)
    }
}

class AppLauncherManager: ObservableObject {
    static let shared = AppLauncherManager()
    
    @Published var shortcuts: [AppShortcut] = [] {
        didSet {
            saveShortcuts()
            refreshHotKeys()
        }
    }
    
    private var hotKeys: [UUID: CarbonHotKeyRegistration] = [:]
    private var registeredShortcutIDs = Set<UUID>()
    private let userDefaultsKey = "AppLauncherShortcuts"
    private let preferencesStore: PreferencesStore
    private let launchApplication: ((String) -> Void)?
    private var lastOpenFallbackAtByBundleID: [String: Date] = [:]
    private var pauseState = AppLauncherHotKeyPauseState()
    private let openFallbackCooldown: TimeInterval = 3
    
    init(preferencesStore: PreferencesStore = .shared, launchApplication: ((String) -> Void)? = nil) {
        self.preferencesStore = preferencesStore
        self.launchApplication = launchApplication
        let savedShortcuts = preferencesStore.data(forKey: userDefaultsKey)
            .flatMap { try? JSONDecoder().decode([AppShortcut].self, from: $0) } ?? []
        let finderPath = AppDefaultSettings.AppLauncher.finderPath
        let hasFinderShortcut = savedShortcuts.contains { $0.appPath == finderPath }
        if hasFinderShortcut {
            _shortcuts = Published(initialValue: savedShortcuts)
        } else {
            let finderShortcut = AppShortcut(
                appName: "Finder",
                appPath: finderPath,
                key: AppDefaultSettings.AppLauncher.finderKey,
                modifiers: [],
                isEnabled: AppDefaultSettings.AppLauncher.finderEnabled
            )
            _shortcuts = Published(initialValue: [finderShortcut] + savedShortcuts)
            saveShortcuts()
        }
        
        refreshHotKeys()
    }

    deinit {
        registeredShortcutIDs.forEach {
            ShortcutRegistryStore.shared.unregister(action: .appLauncher($0))
        }
    }
    
    private func saveShortcuts() {
        if let encoded = try? JSONEncoder().encode(shortcuts) {
            preferencesStore.set(encoded, forKey: userDefaultsKey)
        }
    }
    
    func addShortcut(_ shortcut: AppShortcut) {
        shortcuts.append(shortcut)
    }
    
    func removeShortcut(id: UUID) {
        shortcuts.removeAll { $0.id == id }
    }
    
    @discardableResult
    func toggleShortcut(id: UUID) -> ShortcutConflict? {
        if let index = shortcuts.firstIndex(where: { $0.id == id }) {
            let shortcut = shortcuts[index]
            // We need to create a new struct with toggled enabled state since struct is immutable
            let newShortcut = AppShortcut(
                id: shortcut.id,
                appName: shortcut.appName,
                appPath: shortcut.appPath,
                key: shortcut.key,
                modifiers: shortcut.modifiers,
                isEnabled: !shortcut.isEnabled
            )
            if newShortcut.isEnabled, let conflict = conflict(for: newShortcut) {
                return conflict
            }
            shortcuts[index] = newShortcut
        }
        return nil
    }

    func pauseHotKeys() -> UUID {
        let wasPaused = pauseState.isPaused
        let token = pauseState.pause()
        if !wasPaused {
            deactivateSystemHotKeys()
        }
        return token
    }

    func resumeHotKeys(_ token: UUID?) {
        let wasPaused = pauseState.isPaused
        pauseState.resume(token)
        if wasPaused && !pauseState.isPaused {
            refreshHotKeys()
        }
    }
    
    private func refreshHotKeys() {
        deactivateSystemHotKeys()
        registeredShortcutIDs.forEach {
            ShortcutRegistryStore.shared.unregister(action: .appLauncher($0))
        }
        registeredShortcutIDs.removeAll()
        
        // Register new hotkeys
        for shortcut in shortcuts where shortcut.isEnabled {
            let configuration = HotKeyConfiguration(key: shortcut.key, modifiers: shortcut.modifiers)
            guard ShortcutRegistryStore.shared.register(
                action: .appLauncher(shortcut.id),
                trigger: .keyboard(configuration)
            ) == nil else {
                continue
            }
            registeredShortcutIDs.insert(shortcut.id)

            guard !pauseState.isPaused else { continue }
            let hotKey = CarbonHotKeyRegistration(
                configuration: configuration,
                name: "appLauncher.\(shortcut.appName)",
                consumesKeyDown: true
            ) { [weak self] in
                self?.launchOrActivateApp(path: shortcut.appPath)
            }
            hotKeys[shortcut.id] = hotKey
        }
    }

    private func deactivateSystemHotKeys() {
        hotKeys.removeAll()
    }

    func conflict(for shortcut: AppShortcut) -> ShortcutConflict? {
        ShortcutRegistryStore.shared.conflict(
            for: .appLauncher(shortcut.id),
            trigger: .keyboard(HotKeyConfiguration(key: shortcut.key, modifiers: shortcut.modifiers))
        )
    }

    @discardableResult
    func updateShortcut(id: UUID, key: Key, modifiers: NSEvent.ModifierFlags) -> ShortcutConflict? {
        guard let index = shortcuts.firstIndex(where: { $0.id == id }) else { return nil }
        let current = shortcuts[index]
        let updated = AppShortcut(
            id: current.id,
            appName: current.appName,
            appPath: current.appPath,
            key: key,
            modifiers: modifiers,
            isEnabled: true
        )
        if let conflict = conflict(for: updated) { return conflict }
        shortcuts[index] = updated
        return nil
    }
    
    private func launchOrActivateApp(path: String) {
        if let launchApplication {
            launchApplication(path)
            return
        }
        let url = URL(fileURLWithPath: path)
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        
        // Check if app is running
        let runningApps = NSWorkspace.shared.runningApplications
        if let app = runningApps.first(where: { $0.bundleURL?.path == path }) {
            // App is running
            if app.isActive {
                app.hide()
            } else {
                activateRunningApp(app, fallbackURL: url, config: config)
            }
        } else {
            // App is not running, launch it
            NSWorkspace.shared.openApplication(at: url, configuration: config) { _, error in
                if let error = error {
                    print("Failed to launch app: \(error.localizedDescription)")
                }
            }
        }
    }

    // Reopen + activate covers:
    // 1) hidden apps
    // 2) apps with only miniaturized windows
    // 3) apps still running but all windows closed
    private func activateRunningApp(_ app: NSRunningApplication, fallbackURL: URL, config: NSWorkspace.OpenConfiguration) {
        if app.isHidden {
            app.unhide()
        }

        // First try native activation to switch Space and bring all windows.
        let activated = app.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])

        // Then send "reopen" to recover closed/minimized-window scenarios for document apps.
        let reopenSucceeded = sendReopenAndActivateAppleScript(to: app)

        if !activated && !reopenSucceeded && shouldOpenApplicationFallback(for: app, fallbackURL: fallbackURL) {
            NSWorkspace.shared.openApplication(at: fallbackURL, configuration: config) { _, error in
                if let error = error {
                    print("Failed to activate app: \(error.localizedDescription)")
                }
            }
        }
    }

    private func shouldOpenApplicationFallback(for app: NSRunningApplication, fallbackURL: URL) -> Bool {
        guard app.isTerminated == false else { return false }
        guard fallbackURL.isFileURL, fallbackURL.pathExtension == "app" else { return false }
        guard FileManager.default.fileExists(atPath: fallbackURL.path) else { return false }
        guard let bundleID = app.bundleIdentifier else { return false }

        let now = Date()
        if let lastTime = lastOpenFallbackAtByBundleID[bundleID],
           now.timeIntervalSince(lastTime) < openFallbackCooldown {
            return false
        }

        lastOpenFallbackAtByBundleID[bundleID] = now
        return true
    }

    private func sendReopenAndActivateAppleScript(to app: NSRunningApplication) -> Bool {
        guard let bundleIdentifier = app.bundleIdentifier else { return false }
        let safeBundleIdentifier = bundleIdentifier.replacingOccurrences(of: "\"", with: "\\\"")
        let scriptSource = """
        tell application id "\(safeBundleIdentifier)"
            reopen
            activate
        end tell
        """

        guard let script = NSAppleScript(source: scriptSource) else { return false }
        var error: NSDictionary?
        script.executeAndReturnError(&error)
        return error == nil
    }
}
