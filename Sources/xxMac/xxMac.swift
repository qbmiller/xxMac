import SwiftUI
import Combine
import OSLog
import TodoWidgetShared

enum MenuBarVisibilityAction: Equatable {
    case create
    case showExisting
    case hide
    case none
}

enum MenuBarVisibilityPolicy {
    static func action(
        shouldShow: Bool,
        hasStatusItem: Bool
    ) -> MenuBarVisibilityAction {
        if shouldShow {
            return hasStatusItem ? .showExisting : .create
        }

        return hasStatusItem ? .hide : .none
    }
}

enum StatusMenuShortcutSource {
    case window(WindowAction)
    case clipboard
}

enum StatusMenuShortcutPolicy {
    static func configuration(
        for source: StatusMenuShortcutSource,
        windowConfigurations: [WindowAction: HotKeyConfiguration],
        clipboardConfiguration: HotKeyConfiguration?
    ) -> HotKeyConfiguration? {
        switch source {
        case .window(let action):
            return windowConfigurations[action]
        case .clipboard:
            return clipboardConfiguration
        }
    }
}

enum MenuBarStatusItemIdentity {
    static let autosaveName = "xxMac.statusItem"
    static let accessibilityLabel = "xxMac"
    static let accessibilityIdentifier = "xxMac.statusItem"

    static var visibleKey: String {
        "NSStatusItem Visible \(autosaveName)"
    }

    static var controlCenterVisibleKey: String {
        "NSStatusItem VisibleCC \(autosaveName)"
    }
}

extension Notification.Name {
    static let menuBarStatusReaffirmRequested = Notification.Name("MenuBarStatusReaffirmRequested")
}

struct MenuBarStatusSnapshot {
    let shouldShow: Bool
    let hasStatusItem: Bool
    let isVisible: Bool?
    let hasButton: Bool
    let buttonHasWindow: Bool
    let buttonFrame: String
    let accessibilityLabel: String
    let accessibilityIdentifier: String
    let autosaveName: String
    let displayMode: String
    let imageSize: String
    let imageIsTemplate: Bool?
    let imageVisiblePixelRatio: String
    let lastEvent: String
    let updatedAt: Date
    /// 按钮是否落在系统时钟区域（屏幕最右侧 ~60px），如果为 true 说明可能被时钟遮挡。
    let positionRelativeToClockZone: String

    static let initial = MenuBarStatusSnapshot(
        shouldShow: true,
        hasStatusItem: false,
        isVisible: nil,
        hasButton: false,
        buttonHasWindow: false,
        buttonFrame: "nil",
        accessibilityLabel: "nil",
        accessibilityIdentifier: "nil",
        autosaveName: MenuBarStatusItemIdentity.autosaveName,
        displayMode: "nil",
        imageSize: "nil",
        imageIsTemplate: nil,
        imageVisiblePixelRatio: "nil",
        lastEvent: "initial",
        updatedAt: Date(),
        positionRelativeToClockZone: "nil"
    )
}

@MainActor
final class MenuBarStatusDiagnostics: ObservableObject {
    static let shared = MenuBarStatusDiagnostics()

    @Published private(set) var snapshot = MenuBarStatusSnapshot.initial

    func update(_ snapshot: MenuBarStatusSnapshot) {
        self.snapshot = snapshot
    }
}

@main
struct xxMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    var body: some Scene {
        Settings {
            SettingsView()
        }
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button(L10n.t("menu.settings")) {
                    appDelegate.openSettings()
                }
                .keyboardShortcut(",", modifiers: .command)
            }
        }
    }
}

class FloatingPanel: NSPanel {
    var keyDownHandler: ((NSEvent) -> Bool)?

    override var canBecomeKey: Bool {
        return true
    }
    
    override var canBecomeMain: Bool {
        return true
    }
    
    override var acceptsFirstResponder: Bool {
        return true
    }
    
    override func cancelOperation(_ sender: Any?) {
        NotificationCenter.default.post(name: NSNotification.Name("CloseLauncher"), object: nil)
    }
    
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            if (firstResponder as? NSTextView)?.hasMarkedText() == true {
                super.sendEvent(event)
                return
            }
            if let handler = keyDownHandler, handler(event) {
                return
            }
        }
        super.sendEvent(event)
    }
}

enum LauncherPanelFramePolicy {
    static func resizedFrame(
        currentFrame: NSRect,
        newSize: NSSize,
        preserveVisiblePosition: Bool,
        visibleFrame: NSRect? = nil
    ) -> NSRect {
        var frame = NSRect(origin: currentFrame.origin, size: newSize)

        if preserveVisiblePosition {
            frame.origin.x = currentFrame.midX - newSize.width / 2
            frame.origin.y = currentFrame.maxY - newSize.height
        }

        guard let visibleFrame else { return frame }

        if frame.width <= visibleFrame.width {
            frame.origin.x = min(
                max(frame.origin.x, visibleFrame.minX),
                visibleFrame.maxX - frame.width
            )
        } else {
            frame.origin.x = visibleFrame.minX
        }

        if frame.height <= visibleFrame.height {
            frame.origin.y = min(
                max(frame.origin.y, visibleFrame.minY),
                visibleFrame.maxY - frame.height
            )
        } else {
            frame.origin.y = visibleFrame.minY
        }

        return frame
    }
}

@MainActor
class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private static let launcherLogger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "xxMac", category: "LauncherPanel")
    private static let menuBarLogger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "xxMac", category: "MenuBar")
    private static let launcherPanelAnchorDefaultsKey = "LauncherPanelAnchor"
    private static let launcherPanelPositionDefaultsKey = "LauncherPanelPosition"

    var statusItem: NSStatusItem?
    var launcherPanel: NSPanel!
    var settingsWindow: NSWindow?
    var calendarMenuBarController: CalendarMenuBarController?
    var launcherViewModel = LauncherViewModel()
    var eventMonitor: Any?
    var launcherMouseMonitor: Any?
    private var toggleLauncherMenuItem: NSMenuItem?
    private var showClipboardHistoryMenuItem: NSMenuItem?
    private var todoMenuItem: NSMenuItem?
    private var lockAIMenuItem: NSMenuItem?
    private var inputSourceMenuItem: NSMenuItem?
    private var inputSourceMenuController: InputSourceMenuController?
    private var pluginStatusMenuItems: [NSMenuItem] = []
    private var settingsMenuItem: NSMenuItem?
    private var quitMenuItem: NSMenuItem?
    private var localizationCancellable: AnyCancellable?
    private var generalSettingsCancellable: AnyCancellable?
    private var clipboardSettingsCancellable: AnyCancellable?
    private var launcherPanelCancellables = Set<AnyCancellable>()
    private var clipboardImagePreviewController: ClipboardImagePreviewPanelController?
    private var isOpeningLauncher = false
    private var pendingLauncherRestore = false
    private var ignoreLauncherResignKeyUntil = Date.distantPast
    private var launcherOpenAttempt = 0
    private var previousFrontmostApp: NSRunningApplication?
    private var lastOpenFallbackAtByBundleID: [String: Date] = [:]
    private let openFallbackCooldown: TimeInterval = 3
    private var restoresAccessoryPolicyAfterSettingsClose = false
    private var isUpdatingLauncherPanelFrame = false
    private var launcherPanelAnchor: NSPoint?
    private var todoWidgetSyncCoordinator: TodoWidgetSyncCoordinator?
    private let launcherRestingLevel: NSWindow.Level = .floating
    private let launcherPresentationLevel: NSWindow.Level = .statusBar

    private var launcherCollectionBehavior: NSWindow.CollectionBehavior {
        [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
    }

    private func appDescriptor(_ app: NSRunningApplication?) -> String {
        guard let app = app else { return "nil" }
        let bundleID = app.bundleIdentifier ?? "unknown.bundle"
        return "\(bundleID)#\(app.processIdentifier)"
    }

    private func logFocusState(_ stage: String) {
        let frontmost = NSWorkspace.shared.frontmostApplication
        NSLog("[ClipboardFocus][%@] frontmost=%@ previous=%@ appActive=%@ appHidden=%@ launcherVisible=%@",
              stage,
              appDescriptor(frontmost),
              appDescriptor(previousFrontmostApp),
              NSApp.isActive.description,
              NSApp.isHidden.description,
              launcherPanel?.isVisible.description ?? "false")
    }

    private var launcherModeDescription: String {
        switch launcherViewModel.mode {
        case .launcher:
            return "launcher"
        case .clipboard:
            return "clipboard"
        case .snippets:
            return "snippets"
        }
    }

    private func launcherStateDescription() -> String {
        guard let launcherPanel else {
            return "panel=nil"
        }

        return [
            "visible=\(launcherPanel.isVisible)",
            "key=\(launcherPanel.isKeyWindow)",
            "miniaturized=\(launcherPanel.isMiniaturized)",
            "level=\(launcherPanel.level.rawValue)",
            "appActive=\(NSApp.isActive)",
            "appHidden=\(NSApp.isHidden)",
            "frontmost=\(appDescriptor(NSWorkspace.shared.frontmostApplication))"
        ].joined(separator: " ")
    }

    private func logLauncherState(_ stage: String) {
        Self.launcherLogger.notice("\(stage, privacy: .public) mode=\(self.launcherModeDescription, privacy: .public) \(self.launcherStateDescription(), privacy: .public)")
    }
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Initialize file-backed configuration before any manager reads settings.
        _ = ConfigDirectoryManager.shared
        PluginManager.shared.start()
        NSApp.servicesProvider = ImportsPreviewService.shared
        _ = PreferencesStore.shared
        _ = GeneralSettingsManager.shared
        _ = UpdateManager.shared
        _ = TodoStore.shared
        let fileStore = TodoWidgetFileStore.shared()
        let coordinator = TodoWidgetSyncCoordinator(taskStore: TodoStore.shared, fileStore: fileStore)
        todoWidgetSyncCoordinator = coordinator
        coordinator.start()
        _ = TodoWindowController.shared
        // Initialize HotKeyManager
        _ = HotKeyManager.shared
        // Initialize AppLauncherManager
        _ = AppLauncherManager.shared
        // Initialize ClipboardManager
        _ = ClipboardManager.shared
        // Initialize SnippetManager
        _ = SnippetManager.shared
        // Initialize Launcher history settings and persisted recent actions.
        _ = LauncherHistoryManager.shared
        // Initialize LockAIManager
        _ = LockAIManager.shared

        // Request accessibility permissions (critical for hotkeys to work)
        _ = AccessibilityManager.shared.checkAccessibilityPermissions()
        _ = KeymapManager.shared
        InputSourceAutomationManager.shared.start()
        // if !hasAccessibility {
        //     let alert = NSAlert()
        //     alert.messageText = "Accessibility Permission Required"
        //     alert.informativeText = "xxMac needs accessibility permission to manage windows and register global hotkeys.\n\n1. Go to System Settings > Privacy & Security > Accessibility\n2. Add 'xxMac' to the allowed apps\n3. Restart the application\n\nWithout this permission, window management and hotkeys won't work."
        //     alert.addButton(withTitle: "Open System Settings")
        //     alert.addButton(withTitle: "Remind Later")

        //     if alert.runModal() == .alertFirstButtonReturn {
        //         // Open System Settings to Accessibility
        //         if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
        //             NSWorkspace.shared.open(url)
        //         }
        //     }
        // }

        // 1. Setup Menu Bar
        syncMenuBarVisibility()
        
        // 2. Setup Launcher Window
        createLauncherPanel()
        UpdateManager.shared.start()
        
        // 3. Setup Global Hotkey
        // Keyboard navigation monitor
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self else { return event }
            if self.launcherPanel.isVisible {
                if self.handleLauncherKeyDown(event) {
                    return nil
                }
            }
            return event
        }

        launcherMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self = self, self.launcherPanel.isVisible else { return }
                self.logLauncherState("globalMouseDown.close")
                self.closeLauncher()
            }
        }
        
        // 4. Observers
        NotificationCenter.default.addObserver(self, selector: #selector(toggleLauncher), name: NSNotification.Name("ToggleLauncher"), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(closeLauncher), name: NSNotification.Name("CloseLauncher"), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(closeLauncherPanelOnly), name: NSNotification.Name("CloseLauncherPanelOnly"), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(showClipboardHistory), name: NSNotification.Name("ShowClipboardHistory"), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(showSnippets), name: NSNotification.Name("ShowSnippets"), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(openSnippetsSettings), name: NSNotification.Name("OpenSnippetsSettings"), object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(reaffirmMenuBarStatusFromNotification), name: .menuBarStatusReaffirmRequested, object: nil)

        localizationCancellable = LocalizationManager.shared.$language.sink { [weak self] _ in
            self?.updateMenuTitles()
        }
        generalSettingsCancellable = GeneralSettingsManager.shared.$showMenuBarItem
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] showMenuBarItem in
                Task { @MainActor in
                    self?.syncMenuBarVisibility()
                }
            }
        clipboardSettingsCancellable = ClipboardManager.shared.$settings
            .dropFirst()
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.updateMenuShortcuts()
                }
            }
        NotificationCenter.default.addObserver(self, selector: #selector(updateMenuShortcuts), name: HotKeyManager.configurationsDidChangeNotification, object: nil)
        updateMenuShortcuts()
        openSettings()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return false
    }

    @MainActor
    private func makeStatusMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self

        let toggleItem = NSMenuItem(title: L10n.t("menu.toggle_launcher"), action: #selector(toggleLauncher), keyEquivalent: "")
        toggleItem.image = statusMenuIcon("square.grid.2x2.fill", color: .systemBlue)
        toggleItem.target = self
        toggleLauncherMenuItem = toggleItem
        menu.addItem(toggleItem)

        let clipboardItem = NSMenuItem(title: L10n.t("menu.clipboard_history"), action: #selector(openClipboardHistoryFromMenu), keyEquivalent: "")
        clipboardItem.image = statusMenuIcon("doc.on.clipboard.fill", color: .systemPurple)
        clipboardItem.target = self
        showClipboardHistoryMenuItem = clipboardItem
        menu.addItem(clipboardItem)

        let todoItem = NSMenuItem(title: L10n.t("menu.todo"), action: #selector(toggleTodoFromMenu), keyEquivalent: "")
        todoItem.image = statusMenuIcon("checkmark.circle.fill", color: .systemGreen)
        todoItem.target = self
        todoMenuItem = todoItem
        menu.addItem(todoItem)

        let lockAIItem = NSMenuItem(title: L10n.t("menu.lock_ai"), action: #selector(lockAI), keyEquivalent: "")
        lockAIItem.image = statusMenuIcon("lock.fill", color: .systemOrange)
        lockAIItem.target = self
        lockAIMenuItem = lockAIItem
        menu.addItem(lockAIItem)

        let inputSourceController = InputSourceMenuController()
        inputSourceMenuController = inputSourceController
        let inputSourceItem = NSMenuItem(title: L10n.t("tool.input_source"), action: nil, keyEquivalent: "")
        inputSourceItem.image = statusMenuIcon("keyboard.fill", color: .systemTeal)
        inputSourceItem.submenu = inputSourceController.menu
        inputSourceMenuItem = inputSourceItem
        menu.addItem(inputSourceItem)

        let settingsItem = NSMenuItem(title: L10n.t("menu.settings"), action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.image = statusMenuIcon("gearshape.fill", color: .systemGray)
        settingsItem.target = self
        settingsMenuItem = settingsItem
        menu.addItem(settingsItem)

        menu.addItem(NSMenuItem.separator())

        let quitItem = NSMenuItem(title: L10n.t("menu.quit"), action: #selector(confirmQuit), keyEquivalent: "q")
        quitItem.image = statusMenuIcon("power", color: .systemRed)
        quitItem.target = self
        quitMenuItem = quitItem
        menu.addItem(quitItem)

        return menu
    }

    private func statusMenuIcon(_ symbol: String, color: NSColor) -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(pointSize: 16, weight: .medium)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        // Menu images must retain their palette instead of becoming monochrome templates.
        image?.isTemplate = false
        image?.size = NSSize(width: 18, height: 18)
        return image
    }

    @MainActor
    private func syncMenuBarVisibility() {
        let shouldShow = GeneralSettingsManager.shared.showMenuBarItem
        let action = MenuBarVisibilityPolicy.action(
            shouldShow: shouldShow,
            hasStatusItem: statusItem != nil
        )

        Self.menuBarLogger.notice("sync requested show=\(shouldShow) hasStatusItem=\(self.statusItem != nil) action=\(String(describing: action), privacy: .public)")

        switch action {
        case .create, .showExisting:
            ensureMenuBarItem()
        case .hide:
            removeMenuBarItem()
        case .none:
            break
        }
    }

    @objc private func reaffirmMenuBarStatusFromNotification() {
        reaffirmMenuBarItemIfNeeded(trigger: "diagnostics")
    }

    @MainActor
    private func updateMenuBarDiagnostics(event: String) {
        let item = statusItem
        let button = item?.button
        let frameDescription = button.map { NSStringFromRect($0.frame) } ?? "nil"
        let label = button?.accessibilityLabel() ?? "nil"
        let identifier = button?.accessibilityIdentifier() ?? button?.identifier?.rawValue ?? "nil"
        let autosaveName = item.map { String(describing: $0.autosaveName) } ?? "nil"
        let imageSize = button?.image.map { NSStringFromSize($0.size) } ?? "nil"
        let imageIsTemplate = button?.image?.isTemplate
        let imageVisiblePixelRatio = Self.visiblePixelRatioDescription(for: button?.image)
        let clockZoneStatus = Self.evaluateClockZoneOverlap(for: button)

        MenuBarStatusDiagnostics.shared.update(
            MenuBarStatusSnapshot(
                shouldShow: GeneralSettingsManager.shared.showMenuBarItem,
                hasStatusItem: item != nil,
                isVisible: item?.isVisible,
                hasButton: button != nil,
                buttonHasWindow: button?.window != nil,
                buttonFrame: frameDescription,
                accessibilityLabel: label,
                accessibilityIdentifier: identifier,
                autosaveName: autosaveName,
                displayMode: CalendarPreferencesStore.shared.menuBarDisplayMode.rawValue,
                imageSize: imageSize,
                imageIsTemplate: imageIsTemplate,
                imageVisiblePixelRatio: imageVisiblePixelRatio,
                lastEvent: event,
                updatedAt: Date(),
                positionRelativeToClockZone: clockZoneStatus
            )
        )
    }

    /// - Returns: 描述按钮与系统时钟区域位置关系的字符串。
    ///   - `overlappingClock`：按钮至少部分与时钟区重叠。
    ///   - `leftOfClock`：按钮在时钟区左侧。
    ///   - `rightOfClock`：按钮在时钟区右侧（少见，可能是多显示器）。
    ///   - `malpositioned`：按钮位置明显异常（x < 100 或超出可见区域）。
    ///   - `noButton` / `noScreen` / `unknown`：无法判断。
    private static func evaluateClockZoneOverlap(for button: NSStatusBarButton?) -> String {
        guard let button else { return "noButton" }
        let frame = button.window?.frame ?? button.frame
        guard !frame.isEmpty, !frame.isNull, !frame.isInfinite else {
            return "unknown"
        }
        let screen = button.window?.screen ?? NSScreen.main
        guard let screen else { return "noScreen" }

        // 检测明显异常的位置（例如 x < 100，说明在屏幕最左侧）
        if frame.minX < 100 {
            return "malpositioned"
        }

        // 检测是否超出屏幕可见区域（考虑到刘海屏等）
        let visibleFrame = screen.visibleFrame
        if frame.minX >= visibleFrame.maxX {
            return "malpositioned"
        }

        let clockZoneMaxX = screen.frame.maxX
        let clockZoneMinX = clockZoneMaxX - 60
        if frame.maxX >= clockZoneMinX && frame.minX <= clockZoneMaxX {
            return "overlappingClock"
        }
        if frame.maxX < clockZoneMinX {
            return "leftOfClock"
        }
        return "rightOfClock"
    }

    private static func visiblePixelRatioDescription(for image: NSImage?) -> String {
        guard let image,
              let data = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: data) else {
            return "nil"
        }

        let width = bitmap.pixelsWide
        let height = bitmap.pixelsHigh
        guard width > 0, height > 0 else { return "nil" }

        var visiblePixels = 0
        for y in 0..<height {
            for x in 0..<width where (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.01 {
                visiblePixels += 1
            }
        }

        let ratio = Double(visiblePixels) / Double(width * height)
        return String(format: "%.3f", ratio)
    }

    @MainActor
    private func configureMenuBarStatusItemIdentity(_ statusItem: NSStatusItem) {
        statusItem.autosaveName = NSStatusItem.AutosaveName(MenuBarStatusItemIdentity.autosaveName)
        guard let button = statusItem.button else { return }
        button.identifier = NSUserInterfaceItemIdentifier(MenuBarStatusItemIdentity.accessibilityIdentifier)
        button.setAccessibilityLabel(MenuBarStatusItemIdentity.accessibilityLabel)
        button.setAccessibilityIdentifier(MenuBarStatusItemIdentity.accessibilityIdentifier)
    }

    private func prepareMenuBarStatusItemDefaults() {
        let defaults = UserDefaults.standard
        defaults.set(true, forKey: MenuBarStatusItemIdentity.visibleKey)
        defaults.set(true, forKey: MenuBarStatusItemIdentity.controlCenterVisibleKey)
    }

    @MainActor
    private func reaffirmMenuBarItemIfNeeded(trigger: String) {
        guard GeneralSettingsManager.shared.showMenuBarItem else { return }

        guard let existingStatusItem = statusItem else {
            ensureMenuBarItem()
            updateMenuBarDiagnostics(event: "reaffirm-create:\(trigger)")
            return
        }

        existingStatusItem.isVisible = true
        configureMenuBarStatusItemIdentity(existingStatusItem)
        calendarMenuBarController?.refreshStatusItem()
        updateMenuBarDiagnostics(event: "reaffirm-existing:\(trigger)")
    }

    @MainActor
    private func ensureMenuBarItem() {
        guard statusItem == nil else {
            statusItem?.isVisible = true
            if let statusItem {
                configureMenuBarStatusItemIdentity(statusItem)
            }
            calendarMenuBarController?.refreshStatusItem()
            updateMenuTitles()
            updateMenuShortcuts()
            updateMenuBarDiagnostics(event: "show-existing")
            Self.menuBarLogger.notice("status item shown existing")
            return
        }

        prepareMenuBarStatusItemDefaults()
        let initialLength = CalendarPreferencesStore.shared.menuBarDisplayMode == .appIcon
            ? NSStatusItem.squareLength
            : 28
        let newStatusItem = NSStatusBar.system.statusItem(withLength: initialLength)
        configureMenuBarStatusItemIdentity(newStatusItem)
        statusItem = newStatusItem
        calendarMenuBarController = CalendarMenuBarController(statusItem: newStatusItem, contextMenu: makeStatusMenu())
        updateMenuTitles()
        updateMenuShortcuts()
        newStatusItem.isVisible = true
        updateMenuBarDiagnostics(event: "create")
        Self.menuBarLogger.notice("status item created with final display length")
    }

    @MainActor
    private func removeMenuBarItem() {
        guard let existingStatusItem = statusItem else {
            Self.menuBarLogger.notice("hide skipped: no status item")
            return
        }

        calendarMenuBarController?.closeTransientUI()
        existingStatusItem.isVisible = false
        updateMenuBarDiagnostics(event: "hide")
        Self.menuBarLogger.notice("status item hidden without recreation")
    }

    @MainActor
    func menuWillOpen(_ menu: NSMenu) {
        ClipboardManager.shared.captureCurrentFrontmostApp()
        InputSourceAutomationManager.shared.captureForMenu()
    }

    @MainActor
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard let settingsMenuItem, settingsMenuItem.menu === menu else { return }
        for item in pluginStatusMenuItems where item.menu === menu {
            menu.removeItem(item)
        }
        pluginStatusMenuItems = PluginManager.shared.statusMenuItems()
        if let index = menu.items.firstIndex(of: settingsMenuItem) {
            for (offset, item) in pluginStatusMenuItems.enumerated() {
                menu.insertItem(item, at: index + offset)
            }
        }
    }
    
    func createLauncherPanel() {
        let contentView = LauncherView(viewModel: launcherViewModel)
        
        launcherPanel = FloatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 400),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        
        launcherPanel.contentView = NSHostingView(rootView: contentView)
        launcherPanel.backgroundColor = .clear
        launcherPanel.isOpaque = false
        launcherPanel.hasShadow = true
        launcherPanel.level = launcherRestingLevel
        let restoredLegacyFrame = launcherPanel.setFrameUsingName("LauncherPanel")
        if !restoredLegacyFrame {
            launcherPanel.center()
        }
        launcherPanelAnchor = loadLauncherPanelAnchor()
        if launcherPanelAnchor == nil, restoredLegacyFrame {
            launcherPanelAnchor = launcherPanelAnchor(for: launcherPanel.frame)
        }
        launcherPanel.isMovable = true
        launcherPanel.isMovableByWindowBackground = true
        launcherPanel.becomesKeyOnlyIfNeeded = false
        launcherPanel.hidesOnDeactivate = false
        launcherPanel.isReleasedWhenClosed = false
        // .canJoinAllSpaces and .moveToActiveSpace are mutually exclusive for NSPanel.
        launcherPanel.collectionBehavior = launcherCollectionBehavior
        launcherPanel.delegate = self

        clipboardImagePreviewController = ClipboardImagePreviewPanelController { [weak self] in
            self?.dismissClipboardImagePreview(refocusLauncher: true)
        }
        
        (launcherPanel as? FloatingPanel)?.keyDownHandler = { [weak self] event in
            guard let self = self else { return false }
            return self.handleLauncherKeyDown(event)
        }

        bindLauncherPanelSizing()
        updateLauncherPanelFrame(preserveVisiblePosition: false)
    }

    private func loadLauncherPanelAnchor() -> NSPoint? {
        let defaults = UserDefaults.standard
        if let anchor = point(from: defaults.object(forKey: Self.launcherPanelAnchorDefaultsKey)) {
            return anchor
        }

        if let position = point(from: defaults.object(forKey: Self.launcherPanelPositionDefaultsKey)) {
            let legacyFrame = launcherPanel?.frame ?? .zero
            return NSPoint(
                x: position.x + legacyFrame.width / 2,
                y: position.y + legacyFrame.height
            )
        }

        return nil
    }

    private func point(from value: Any?) -> NSPoint? {
        guard let values = value as? [NSNumber], values.count >= 2 else {
            return nil
        }
        return NSPoint(x: CGFloat(values[0].doubleValue), y: CGFloat(values[1].doubleValue))
    }

    private func launcherPanelAnchor(for frame: NSRect) -> NSPoint {
        NSPoint(x: frame.midX, y: frame.maxY)
    }

    private func saveLauncherPanelAnchor(_ anchor: NSPoint) {
        UserDefaults.standard.set([anchor.x, anchor.y], forKey: Self.launcherPanelAnchorDefaultsKey)
    }

    private func launcherVisibleFrame() -> NSRect? {
        if let screen = launcherPanel.screen {
            return screen.visibleFrame
        }

        if let anchor = launcherPanelAnchor,
           let screen = NSScreen.screens.first(where: { $0.frame.contains(anchor) }) {
            return screen.visibleFrame
        }

        return NSScreen.main?.visibleFrame
    }

    private func bindLauncherPanelSizing() {
        let appearance = LauncherAppearanceManager.shared
        let updates: [AnyPublisher<Void, Never>] = [
            launcherViewModel.$query.map { _ in () }.eraseToAnyPublisher(),
            launcherViewModel.$results.map { _ in () }.eraseToAnyPublisher(),
            launcherViewModel.$mode.map { _ in () }.eraseToAnyPublisher(),
            AppSearchManager.shared.$isIndexing.map { _ in () }.eraseToAnyPublisher(),
            appearance.$launcherWidth.map { _ in () }.eraseToAnyPublisher(),
            appearance.$launcherHeight.map { _ in () }.eraseToAnyPublisher(),
            appearance.$sizeScale.map { _ in () }.eraseToAnyPublisher(),
            appearance.$textScale.map { _ in () }.eraseToAnyPublisher()
        ]

        Publishers.MergeMany(updates)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateLauncherPanelFrame(preserveVisiblePosition: self?.launcherPanel.isVisible == true)
            }
            .store(in: &launcherPanelCancellables)
    }

    private func updateLauncherPanelFrame(preserveVisiblePosition: Bool) {
        guard launcherPanel != nil else { return }

        let appearance = LauncherAppearanceManager.shared
        let scale = appearance.sizeScale
        let searchRowHeight = 86 * scale
        let resultRowHeight = 86 * scale
        let dividerHeight = 1.0
        let indexingHeight = 31 * scale
        let clipboardTabHeight = 62 * scale
        let hasQuery = !launcherViewModel.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        let width: CGFloat
        let height: CGFloat

        switch launcherViewModel.mode {
        case .clipboard:
            width = CGFloat(max(appearance.launcherWidth, 920))
            height = CGFloat(searchRowHeight + dividerHeight + clipboardTabHeight + dividerHeight + appearance.launcherHeight)
        case .snippets:
            width = CGFloat(max(appearance.launcherWidth, 920))
            let resultHeight = min(Double(max(launcherViewModel.results.count, 1)) * resultRowHeight, appearance.launcherHeight)
            height = CGFloat(searchRowHeight + dividerHeight + resultHeight)
        case .launcher:
            width = CGFloat(appearance.launcherWidth)
            var contentHeight = searchRowHeight

            if hasQuery && AppSearchManager.shared.isIndexing {
                contentHeight += dividerHeight + indexingHeight
            }

            if !launcherViewModel.results.isEmpty {
                let resultHeight = min(Double(launcherViewModel.results.count) * resultRowHeight, appearance.launcherHeight)
                contentHeight += dividerHeight + resultHeight
            }

            height = CGFloat(contentHeight)
        }

        let currentFrame: NSRect
        if let anchor = launcherPanelAnchor {
            currentFrame = NSRect(
                x: anchor.x - width / 2,
                y: anchor.y - height,
                width: width,
                height: height
            )
        } else {
            currentFrame = launcherPanel.frame
        }

        let newFrame = LauncherPanelFramePolicy.resizedFrame(
            currentFrame: currentFrame,
            newSize: NSSize(width: width, height: height),
            preserveVisiblePosition: launcherPanelAnchor != nil || preserveVisiblePosition,
            visibleFrame: launcherVisibleFrame()
        )
        isUpdatingLauncherPanelFrame = true
        launcherPanel.setFrame(newFrame, display: true)
        isUpdatingLauncherPanelFrame = false
        let newAnchor = launcherPanelAnchor(for: newFrame)
        launcherPanelAnchor = newAnchor
        saveLauncherPanelAnchor(newAnchor)
    }

    private func handleLauncherKeyDown(_ event: NSEvent) -> Bool {
        if clipboardImagePreviewController?.isVisible == true {
            if event.keyCode == 53 {
                dismissClipboardImagePreview(refocusLauncher: true)
                return true
            }

            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard event.keyCode == 49, modifiers == [.command] else { return false }
            dismissClipboardImagePreview(refocusLauncher: true)
            return true
        }

        switch event.keyCode {
        case 49: // Space
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let hasMarkedText = (launcherPanel.firstResponder as? NSTextView)?.hasMarkedText() == true
            guard LauncherSpaceKeyPolicy.shouldOpenImagePreview(
                modifiers: modifiers,
                hasMarkedText: hasMarkedText
            ) else {
                return false
            }
            return showSelectedClipboardImagePreview()
        case 125: // Arrow Down
            launcherViewModel.selectNext()
            return true
        case 126: // Arrow Up
            launcherViewModel.selectPrevious()
            return true
        case 121: // Page Down
            launcherViewModel.selectNextPage()
            return true
        case 116: // Page Up
            launcherViewModel.selectPreviousPage()
            return true
        case 48: // Tab
            guard launcherViewModel.mode == .clipboard else { return false }
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if modifiers.contains(.shift) {
                launcherViewModel.selectPreviousClipboardTab()
            } else {
                launcherViewModel.selectNextClipboardTab()
            }
            return true
        case 36: // Enter
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            launcherViewModel.executeSelection(
                revealInFinder: modifiers.contains(.command),
                copyName: modifiers.contains(.option) && !modifiers.contains(.command)
            )
            return true
        case 51, 117: // Delete / Forward Delete
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard modifiers.contains(.command) else {
                return false
            }
            return launcherViewModel.deleteSelectedClipboardItem()
        case 53: // ESC
            if launcherViewModel.previewImageFilename != nil {
                dismissClipboardImagePreview(refocusLauncher: true)
                return true
            }
            closeLauncher()
            return true
        default:
            return false
        }
    }

    private func showSelectedClipboardImagePreview() -> Bool {
        guard launcherViewModel.openSelectedClipboardImagePreview(),
              let filename = launcherViewModel.previewImageFilename else {
            return false
        }

        let imageURL = ClipboardStorageManager.shared.getImagePath(filename: filename)
        guard clipboardImagePreviewController?.showImage(
            at: imageURL,
            relativeTo: launcherPanel
        ) == true else {
            launcherViewModel.closeClipboardImagePreview()
            return true
        }
        return true
    }

    private func dismissClipboardImagePreview(refocusLauncher: Bool) {
        clipboardImagePreviewController?.dismiss()
        launcherViewModel.closeClipboardImagePreview()

        guard refocusLauncher, launcherPanel.isVisible else { return }
        launcherPanel.makeKeyAndOrderFront(nil)
        launcherPanel.orderFrontRegardless()
        NotificationCenter.default.post(
            name: NSNotification.Name("FocusLauncherSearch"),
            object: nil
        )
    }
    
    @objc func showClipboardHistory() {
        openLauncher()
    }

    @objc func showSnippets() {
        openLauncher()
    }

    @objc func openClipboardHistoryFromMenu() {
        ClipboardManager.shared.showClipboardHistory()
    }
    
    @MainActor
    @objc func toggleTodoFromMenu() {
        TodoWindowController.shared.toggle()
    }

    @objc func toggleLauncher() {
        NSLog("=== toggleLauncher === isVisible:%@ isMiniaturized:%@ isKeyWindow:%@ appActive:%@",
              launcherPanel.isVisible.description,
              launcherPanel.isMiniaturized.description,
              launcherPanel.isKeyWindow.description,
              NSApp.isActive.description)

        let isLauncherFrontmost = launcherPanel.isVisible &&
            launcherPanel.isKeyWindow &&
            NSApp.isActive &&
            !launcherPanel.isMiniaturized

        if isLauncherFrontmost {
            closeLauncher()
        } else {
            // Reset to launcher mode when opening normally
            launcherViewModel.onToggleLauncher()
            openLauncher()
        }
    }
    
    @objc func openSettings() {
        openSettingsWindow(initialTool: nil)
    }

    @objc func openSnippetsSettings() {
        openSettingsWindow(initialTool: .snippets)
    }

    private func openSettingsWindow(initialTool: ToolType?) {
        dismissLauncherBeforeOpeningSettings()

        // LSUIElement keeps xxMac as a menu-bar-only app. Temporarily use a
        // regular activation policy while Settings is visible so macOS builds
        // the standard application menu next to the Apple menu.
        if NSApp.activationPolicy() != .regular {
            restoresAccessoryPolicyAfterSettingsClose = true
            NSApp.setActivationPolicy(.regular)
        }

        if settingsWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 1180, height: 720),
                styleMask: [.titled, .closable, .resizable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.center()
            window.title = L10n.t("window.settings")
            window.contentView = NSHostingView(rootView: SettingsView(initialTool: initialTool))
            configureSettingsWindow(window)
            window.delegate = self
            window.setFrameAutosaveName("SettingsWindow")
            window.isReleasedWhenClosed = false
            settingsWindow = window
        }

        if let settingsWindow {
            configureSettingsWindow(settingsWindow)
        }
        
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)

        if let initialTool {
            NotificationCenter.default.post(
                name: NSNotification.Name("SelectSettingsTool"),
                object: nil,
                userInfo: ["toolType": initialTool.rawValue]
            )
        }
    }

    private func configureSettingsWindow(_ window: NSWindow) {
        SettingsWindowConfiguration.apply(to: window)
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === settingsWindow else { return }
        guard restoresAccessoryPolicyAfterSettingsClose else { return }

        restoresAccessoryPolicyAfterSettingsClose = false
        // Defer until AppKit finishes removing the window, otherwise the menu
        // can briefly disappear before the close animation completes.
        DispatchQueue.main.async {
            NSApp.setActivationPolicy(.accessory)
        }
    }

    @objc func lockAI() {
        LockAIManager.shared.lock()
    }

    @objc func confirmQuit() {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.t("menu.quit_confirm_title")
        alert.informativeText = L10n.t("menu.quit_confirm_message")
        let cancelButton = alert.addButton(withTitle: L10n.t("general.cancel"))
        let quitButton = alert.addButton(withTitle: L10n.t("menu.quit"))
        cancelButton.keyEquivalent = "\r"
        quitButton.keyEquivalent = ""

        if let window = NSApp.keyWindow {
            var escapeMonitor: Any?
            escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                guard event.keyCode == 53 else { return event }
                window.endSheet(alert.window, returnCode: .alertFirstButtonReturn)
                return nil
            }
            alert.beginSheetModal(for: window) { response in
                if let escapeMonitor {
                    NSEvent.removeMonitor(escapeMonitor)
                }
                if response == .alertSecondButtonReturn {
                    NSApp.terminate(nil)
                }
            }
        } else {
            var escapeMonitor: Any?
            escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                guard event.keyCode == 53 else { return event }
                NSApp.stopModal(withCode: .alertFirstButtonReturn)
                alert.window.orderOut(nil)
                return nil
            }
            let response = alert.runModal()
            if let escapeMonitor {
                NSEvent.removeMonitor(escapeMonitor)
            }
            if response == .alertSecondButtonReturn {
                NSApp.terminate(nil)
            }
        }
    }

    @MainActor
    @objc func openCalendar() {
        calendarMenuBarController?.showCalendarWindow()
    }

    @MainActor
    private func updateMenuTitles() {
        toggleLauncherMenuItem?.title = L10n.t("menu.toggle_launcher")
        showClipboardHistoryMenuItem?.title = L10n.t("menu.clipboard_history")
        todoMenuItem?.title = L10n.t("menu.todo")
        lockAIMenuItem?.title = L10n.t("menu.lock_ai")
        inputSourceMenuItem?.title = L10n.t("tool.input_source")
        settingsMenuItem?.title = L10n.t("menu.settings")
        quitMenuItem?.title = L10n.t("menu.quit")
        settingsWindow?.title = L10n.t("window.settings")
        calendarMenuBarController?.refreshStatusItem()
    }

    @MainActor
    @objc private func updateMenuShortcuts() {
        applyMenuShortcut(for: .window(.toggleLauncher), to: toggleLauncherMenuItem)
        applyMenuShortcut(for: .clipboard, to: showClipboardHistoryMenuItem)
        applyMenuShortcut(for: .window(.toggleTodo), to: todoMenuItem)
        applyMenuShortcut(for: .window(.lockAI), to: lockAIMenuItem)
    }

    private func applyMenuShortcut(for source: StatusMenuShortcutSource, to menuItem: NSMenuItem?) {
        guard let menuItem else { return }

        let configuration = StatusMenuShortcutPolicy.configuration(
            for: source,
            windowConfigurations: HotKeyManager.shared.configurations,
            clipboardConfiguration: ClipboardManager.shared.settings.hotKey
        )

        if let configuration,
           !configuration.menuKeyEquivalent.isEmpty {
            menuItem.keyEquivalent = configuration.menuKeyEquivalent
            menuItem.keyEquivalentModifierMask = configuration.modifiers.intersection(.deviceIndependentFlagsMask)
        } else {
            menuItem.keyEquivalent = ""
            menuItem.keyEquivalentModifierMask = []
        }
    }
    
    func openLauncher() {
        InputSourceAutomationManager.shared.launcherWillOpen()
        if LocalizationManager.shared.launcherDefaultsToEnglishInput {
            InputSourceManager.selectEnglishInputSource()
        }

        launcherOpenAttempt += 1
        let openAttempt = launcherOpenAttempt
        isOpeningLauncher = true
        pendingLauncherRestore = true
        ignoreLauncherResignKeyUntil = Date().addingTimeInterval(0.8)
        capturePreviousFrontmostApp(force: false)
        logFocusState("openLauncher.begin")
        logLauncherState("openLauncher.begin attempt=\(openAttempt)")

        NSLog("=== openLauncher === isHidden:%@ isMiniaturized:%@ isVisible:%@",
              NSApp.isHidden.description,
              launcherPanel.isMiniaturized.description,
              launcherPanel.isVisible.description)
        
        // 1. Restore all miniaturized windows except launcherPanel which is handled below
        for window in NSApp.windows {
            if window.isMiniaturized && window != launcherPanel {
                window.deminiaturize(nil)
                window.makeKeyAndOrderFront(nil)
            }
        }

        if launcherPanel.isMiniaturized {
            launcherPanel.deminiaturize(nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                self.bringLauncherToFront()
                self.finishOpenLauncher(openAttempt: openAttempt)
            }
        } else if NSApp.isHidden {
            NSApp.unhide(nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                self.bringLauncherToFront()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self.bringLauncherToFront()
                self.finishOpenLauncher(openAttempt: openAttempt)
            }
        } else {
            bringLauncherToFront()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                self.bringLauncherToFront()
            }
            finishOpenLauncher(openAttempt: openAttempt)
        }
    }

    private func capturePreviousFrontmostApp(force: Bool = false) {
        if !force, previousFrontmostApp != nil {
            return
        }
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        guard app.bundleIdentifier != Bundle.main.bundleIdentifier else { return }
        previousFrontmostApp = app
        logFocusState(force ? "capturePrevious.force" : "capturePrevious.normal")
    }

    func capturePreviousFrontmostAppForClipboard() {
        capturePreviousFrontmostApp(force: true)
    }

    func activatePreviousFrontmostApp() {
        guard let app = previousFrontmostApp else { return }
        app.activate(options: [.activateIgnoringOtherApps, .activateAllWindows])
    }

    @discardableResult
    func restoreFocusToPreviousAppForClipboard() -> Bool {
        guard let app = previousFrontmostApp else { return false }
        logFocusState("restore.begin")

        if app.isHidden {
            app.unhide()
        }

        let activated = app.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
        let reopened = sendReopenAndActivateAppleScript(to: app)

        if !activated && !reopened,
           let bundleURL = app.bundleURL,
           shouldOpenApplicationFallback(for: app, bundleURL: bundleURL) {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: bundleURL, configuration: config) { _, _ in }
            logFocusState("restore.openApplicationFallback")
        }

        let otherVisibleWindows = NSApp.windows.filter { window in
            window.isVisible && window != launcherPanel
        }
        if otherVisibleWindows.isEmpty {
            NSRunningApplication.current.hide()
            logFocusState("restore.hideSelf")
        }

        logFocusState("restore.end activated=\(activated) reopened=\(reopened)")
        return activated || reopened
    }

    private func shouldOpenApplicationFallback(for app: NSRunningApplication, bundleURL: URL) -> Bool {
        guard app.isTerminated == false else { return false }
        guard bundleURL.isFileURL, bundleURL.pathExtension == "app" else { return false }
        guard FileManager.default.fileExists(atPath: bundleURL.path) else { return false }
        guard let bundleID = app.bundleIdentifier else { return false }

        let now = Date()
        if let lastTime = lastOpenFallbackAtByBundleID[bundleID],
           now.timeIntervalSince(lastTime) < openFallbackCooldown {
            return false
        }

        lastOpenFallbackAtByBundleID[bundleID] = now
        return true
    }

    func isPreviousFrontmostAppActive() -> Bool {
        guard let app = previousFrontmostApp else { return true }
        return NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier
    }

    func clearPreviousFrontmostApp() {
        logFocusState("clearPrevious.before")
        previousFrontmostApp = nil
        logFocusState("clearPrevious.after")
    }

    func relinquishFocusForClipboardPaste() {
        _ = restoreFocusToPreviousAppForClipboard()
    }

    func closeLauncherForClipboardPaste() {
        logFocusState("closeLauncherForPaste.before")
        dismissClipboardImagePreview(refocusLauncher: false)
        launcherPanel.orderOut(nil)
        InputSourceAutomationManager.shared.launcherDidClose()
        resetLauncherPanelPresentation()
        isOpeningLauncher = false
        pendingLauncherRestore = false
        launcherViewModel.onCloseLauncher()
        logFocusState("closeLauncherForPaste.after")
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

    private func finishOpenLauncher(openAttempt: Int) {
        verifyLauncherPresentation(openAttempt: openAttempt, pass: 0)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            guard self.launcherOpenAttempt == openAttempt else { return }
            NotificationCenter.default.post(name: NSNotification.Name("FocusLauncherSearch"), object: nil)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            guard self.launcherOpenAttempt == openAttempt else { return }
            self.verifyLauncherPresentation(openAttempt: openAttempt, pass: 3)
            NotificationCenter.default.post(name: NSNotification.Name("FocusLauncherSearch"), object: nil)
            self.isOpeningLauncher = false
            self.pendingLauncherRestore = false
            self.logLauncherState("openLauncher.finish attempt=\(openAttempt)")
        }
    }

    private func bringLauncherToFront() {
        NSLog("=== bringLauncherToFront === isHidden:%@ isVisible:%@",
              NSApp.isHidden.description,
              launcherPanel.isVisible.description)
        logLauncherState("bringLauncherToFront.before")
        prepareLauncherPanelForPresentation()
        updateLauncherPanelFrame(preserveVisiblePosition: launcherPanel.isVisible)
        launcherPanel.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        launcherPanel.makeKeyAndOrderFront(nil)
        launcherPanel.orderFrontRegardless()
        NotificationCenter.default.post(name: NSNotification.Name("FocusLauncherSearch"), object: nil)
        logLauncherState("bringLauncherToFront.after")
    }

    private func prepareLauncherPanelForPresentation() {
        launcherPanel.hidesOnDeactivate = false
        launcherPanel.level = launcherPresentationLevel
        launcherPanel.collectionBehavior = launcherCollectionBehavior
    }

    private func resetLauncherPanelPresentation() {
        guard launcherPanel != nil else { return }
        launcherPanel.level = launcherRestingLevel
        launcherPanel.collectionBehavior = launcherCollectionBehavior
    }

    private func verifyLauncherPresentation(openAttempt: Int, pass: Int) {
        guard launcherOpenAttempt == openAttempt else { return }
        logLauncherState("launcherPresentation.verify attempt=\(openAttempt) pass=\(pass)")

        if !launcherPanel.isVisible {
            prepareLauncherPanelForPresentation()
            launcherPanel.orderFrontRegardless()
        }

        if !launcherPanel.isKeyWindow {
            NSApp.activate(ignoringOtherApps: true)
            launcherPanel.makeKeyAndOrderFront(nil)
            launcherPanel.orderFrontRegardless()
        }

        guard pass < 2, (!launcherPanel.isVisible || !launcherPanel.isKeyWindow) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            self.verifyLauncherPresentation(openAttempt: openAttempt, pass: pass + 1)
        }
    }

    private func restoreLauncherWindow() {
        bringLauncherToFront()
    }

    private func dismissLauncherBeforeOpeningSettings() {
        isOpeningLauncher = false
        pendingLauncherRestore = false
        dismissClipboardImagePreview(refocusLauncher: false)

        guard launcherPanel != nil, launcherPanel.isVisible else { return }
        ignoreLauncherResignKeyUntil = Date().addingTimeInterval(0.5)
        launcherPanel.orderOut(nil)
        InputSourceAutomationManager.shared.launcherDidClose()
        resetLauncherPanelPresentation()
        launcherViewModel.onCloseLauncher()
    }
    
    @objc func closeLauncher() {
        dismissClipboardImagePreview(refocusLauncher: false)

        if launcherViewModel.mode == .clipboard {
            ClipboardManager.shared.cancelClipboardHistory()
            return
        }

        launcherViewModel.recordCurrentBrowserSearch()

        launcherPanel.orderOut(nil)
        InputSourceAutomationManager.shared.launcherDidClose()
        resetLauncherPanelPresentation()
        AccessibilityManager.shared.restoreSuspendedTextInputFocus()
        
        // Check if there are other visible windows (like Settings)
        let otherVisibleWindows = NSApp.windows.filter { window in
            return window.isVisible && window != launcherPanel
        }
        
        if otherVisibleWindows.isEmpty {
            NSApp.hide(nil) // Return focus to previous app
        }
    }

    @objc func closeLauncherPanelOnly() {
        dismissClipboardImagePreview(refocusLauncher: false)
        launcherPanel.orderOut(nil)
        InputSourceAutomationManager.shared.launcherDidClose()
        resetLauncherPanelPresentation()
    }
    
    func windowDidResignKey(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window == launcherPanel else {
            return
        }

        if clipboardImagePreviewController?.isVisible == true {
            logLauncherState("windowDidResignKey.ignored imagePreview")
            return
        }

        if isOpeningLauncher {
            logLauncherState("windowDidResignKey.ignored opening")
            return
        }

        if Date() < ignoreLauncherResignKeyUntil {
            logLauncherState("windowDidResignKey.ignored grace")
            return
        }

        logLauncherState("windowDidResignKey.close")
        closeLauncher()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        if let window = notification.object as? NSWindow, window == launcherPanel {
            logLauncherState("windowDidBecomeKey")
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: NSNotification.Name("FocusLauncherSearch"), object: nil)
            }
        }
    }

    func windowDidMove(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              window == launcherPanel,
              !isUpdatingLauncherPanelFrame,
              !isOpeningLauncher else {
            return
        }

        let anchor = launcherPanelAnchor(for: window.frame)
        launcherPanelAnchor = anchor
        saveLauncherPanelAnchor(anchor)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where url.host == "finder-unlock" {
            handleFinderUnlock(url)
        }
        guard urls.contains(where: { TodoDeepLink.route(for: $0) == .todo }) else {
            return
        }
        TodoWindowController.shared.show()
    }

    private func handleFinderUnlock(_ url: URL) {
        var failures: [String] = []
        do {
            let targets = try FinderUnlockRequest.consume(url)
            for target in targets {
                do {
                    try target.unlock()
                } catch {
                    failures.append("\(target.url.lastPathComponent) — \(error.localizedDescription)")
                }
            }
        } catch {
            failures.append(error.localizedDescription)
        }
        guard !failures.isEmpty else { return }
        let alert = NSAlert()
        alert.messageText = L10n.t("plugins.finder_unlock.failure")
        alert.informativeText = failures.joined(separator: "\n")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        todoWidgetSyncCoordinator?.synchronize()
        NSLog("=== applicationDidBecomeActive === pendingRestore:%@",
              pendingLauncherRestore.description)
        logLauncherState("applicationDidBecomeActive pendingRestore=\(pendingLauncherRestore)")
        reaffirmMenuBarItemIfNeeded(trigger: "appActive")
        if pendingLauncherRestore {
            restoreLauncherWindow()
        }
        Task {
            await UpdateManager.shared.checkIfNeeded()
        }
    }
}
