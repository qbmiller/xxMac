import Foundation

enum SystemExtension: String, CaseIterable {
    case finderUnlock = "com.xiaomi318.xxMac.FinderUnlock"
    case importsPreview = "com.xiaomi318.xxMac.ImportsPreview"

    var packageName: String {
        switch self {
        case .finderUnlock: return "FinderUnlock.appex"
        case .importsPreview: return "ImportsPreview.appex"
        }
    }

    var title: String {
        switch self {
        case .finderUnlock: return L10n.t("plugins.finder_unlock.title")
        case .importsPreview: return L10n.t("plugins.imports.title")
        }
    }
}

// Serialize registration and election changes off the settings window's main thread.
actor SystemExtensionRegistry {
    enum State {
        case missing, enabled, disabled
    }

    func state(of plugin: SystemExtension, at url: URL) throws -> State {
        let output = try run(["-m", "-A", "-D", "-v", "-i", plugin.rawValue])
        // Development builds and /Applications may both be registered.
        guard let line = output.split(separator: "\n").first(where: {
            $0.hasSuffix("\t" + url.path) && $0.contains(plugin.rawValue + "(")
        }) else { return .missing }
        switch line.first {
        case "+": return .enabled
        case "-": return .disabled
        default:
            // Quick Look is available by default. Finder Sync requires opt-in.
            return plugin == .importsPreview ? .enabled : .disabled
        }
    }

    func configure(_ plugin: SystemExtension, at url: URL, enabled: Bool, uninstall: Bool) throws {
        if try state(of: plugin, at: url) == .missing {
            if uninstall { return }
            try run(["-a", url.path])
        }
        try run(["-e", enabled ? "use" : "ignore", "-i", plugin.rawValue])
        guard try state(of: plugin, at: url) == (enabled ? .enabled : .disabled) else {
            throw RegistryError()
        }
        if uninstall {
            try run(["-r", url.path])
        }
    }

    private struct RegistryError: LocalizedError {
        var errorDescription: String? { L10n.t("plugins.system_error") }
    }

    @discardableResult
    private func run(_ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pluginkit")
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw RegistryError() }
        return String(decoding: data, as: UTF8.self)
    }
}
