import AppKit
import Combine
import CoreGraphics
import Darwin
import OSLog

@MainActor
final class ChargeOnlyDisplayManager: ObservableObject {
    private typealias ConfigureDisplayEnabled = @convention(c) (CGDisplayConfigRef, CGDirectDisplayID, Bool) -> CGError
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "xxMac", category: "ChargeOnlyDisplay")
    private lazy var configureDisplayEnabled: ConfigureDisplayEnabled? = {
        let framework = "/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics"
        guard let handle = dlopen(framework, RTLD_LAZY | RTLD_NOLOAD) else { return nil }
        defer { dlclose(handle) }
        guard let symbol = dlsym(handle, "CGSConfigureDisplayEnabled") else { return nil }
        return unsafeBitCast(symbol, to: ConfigureDisplayEnabled.self)
    }()
    @Published private var disabledDisplayID: CGDirectDisplayID?

    var isEnabled: Bool { disabledDisplayID != nil }

    func refresh() {
        if let disabledDisplayID, CGDisplayIsOnline(disabledDisplayID) != 0 {
            self.disabledDisplayID = nil
        }
    }

    func setEnabled(_ enabled: Bool, language: String) {
        refresh()
        guard enabled != isEnabled else { return }
        guard let configureDisplayEnabled else {
            showError("display.charge_only_unsupported", language: language)
            return
        }
        let target: CGDirectDisplayID
        if let disabledDisplayID {
            target = disabledDisplayID
        } else {
            var displayIDs = [CGDirectDisplayID](repeating: 0, count: 2)
            var count: UInt32 = 0
            guard CGGetActiveDisplayList(0, nil, &count) == .success, count == 2,
                  CGGetActiveDisplayList(2, &displayIDs, &count) == .success, count == 2,
                  displayIDs.contains(where: { CGDisplayIsBuiltin($0) != 0 }),
                  let external = displayIDs.first(where: { CGDisplayIsBuiltin($0) == 0 }) else {
                showError("display.charge_only_requires_displays", language: language)
                return
            }
            target = external
        }

        let result = setDisplayEnabled(!enabled, displayID: target, using: configureDisplayEnabled)
        guard result == .success else {
            logger.error("Display configuration failed with error \(result.rawValue)")
            showError("display.charge_only_failed", language: language)
            return
        }
        disabledDisplayID = enabled ? target : nil
    }

    private func setDisplayEnabled(
        _ enabled: Bool,
        displayID: CGDirectDisplayID,
        using configure: ConfigureDisplayEnabled
    ) -> CGError {
        var configuration: CGDisplayConfigRef?
        let beginResult = CGBeginDisplayConfiguration(&configuration)
        guard beginResult == .success else { return beginResult }
        guard let configuration else { return .failure }

        let configureResult = configure(configuration, displayID, enabled)
        guard configureResult == .success else {
            CGCancelDisplayConfiguration(configuration)
            return configureResult
        }
        // The system restores its display configuration when xxMac exits.
        return CGCompleteDisplayConfiguration(configuration, .forAppOnly)
    }

    private func showError(_ key: String, language: String) {
        let alert = NSAlert()
        alert.messageText = ChargeOnlyStrings.localized("display.charge_only", language: language)
        alert.informativeText = ChargeOnlyStrings.localized(key, language: language)
        alert.runModal()
    }
}
