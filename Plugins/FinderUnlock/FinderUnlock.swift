import AppKit
import FinderSync
import OSLog

@objc(FinderUnlock)
final class FinderUnlock: FIFinderSync {
    private let controller = FIFinderSyncController.default()
    private let logger = Logger(subsystem: "com.xiaomi318.xxMac.FinderUnlock", category: "Unlock")

    override init() {
        super.init()
        controller.directoryURLs = [URL(fileURLWithPath: "/", isDirectory: true)]
    }

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        guard menuKind == .contextualMenuForItems,
              controller.selectedItemURLs()?.contains(where: { FinderUnlockTarget($0) != nil }) == true else {
            return nil
        }

        let title = localized("unlock.title")
        let item = NSMenuItem(title: title, action: #selector(unlockSelection(_:)), keyEquivalent: "")
        item.target = self
        let configuration = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
            .applying(.init(paletteColors: [.systemGreen]))
        let icon = NSImage(systemSymbolName: "lock.open.fill", accessibilityDescription: title)?
            .withSymbolConfiguration(configuration)
        icon?.isTemplate = false
        item.image = icon

        let menu = NSMenu()
        menu.addItem(item)
        return menu
    }

    @objc private func unlockSelection(_ sender: Any?) {
        let targets = controller.selectedItemURLs()?.compactMap(FinderUnlockTarget.init) ?? []
        guard !targets.isEmpty else { return }
        do {
            let request = try FinderUnlockRequest(targets: targets).submit()
            let host = Bundle(for: Self.self).bundleURL
                .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = false
            NSWorkspace.shared.open([request], withApplicationAt: host, configuration: configuration) { _, error in
                if let error {
                    _ = try? FinderUnlockRequest.consume(request)
                    DispatchQueue.main.async { self.showError(error) }
                }
            }
        } catch {
            showError(error)
        }
    }

    private func showError(_ error: Error) {
        logger.error("Could not send unlock request: \(error)")
        let alert = NSAlert()
        alert.messageText = localized("unlock.failure")
        alert.informativeText = error.localizedDescription
        alert.alertStyle = .warning
        NSRunningApplication.current.activate(options: [])
        alert.runModal()
    }

    private func localized(_ key: String) -> String {
        Bundle(for: Self.self).localizedString(forKey: key, value: nil, table: nil)
    }
}
