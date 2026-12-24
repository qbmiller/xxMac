import Foundation
import SwiftUI
import xxMacPluginKit

@MainActor
final class PluginManager: ObservableObject {
    static let shared = PluginManager()
    nonisolated static let entriesDidChange = Notification.Name("NativePluginEntriesDidChange")
    nonisolated static let chargeOnlyID = "com.xiaomi318.xxMac.ChargeOnly"

    struct Entry: Identifiable {
        let id: String
        var name: String
        let url: URL
        var enabled: Bool
        var error: String?
        var isBundled = false
        var installed = true

        var systemExtension: SystemExtension? { SystemExtension(rawValue: id) }
        var title: String { systemExtension?.title ?? name }
    }

    @Published private(set) var entries: [Entry] = []
    private let folder = ConfigDirectoryManager.shared.defaultDirectory
        .appendingPathComponent("Plugins", isDirectory: true)
    private let enabledKey = "EnabledNativePluginIDs"
    private var instances: [String: any XXMacPlugin] = [:]
    private var removedIDs: Set<String> = []
    private var started = false

    private let registry = SystemExtensionRegistry()
    private let uninstalledKey = "UninstalledBundledPluginIDs"
    @Published private(set) var busyIDs = Set<String>()

    private var uninstalled: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: uninstalledKey) ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: uninstalledKey) }
    }

    var installedEntries: [Entry] { entries.filter(\.installed) }

    func start() {
        guard !started else { return }
        started = true
        let enabled = Set(UserDefaults.standard.stringArray(forKey: enabledKey) ?? [])
        if let plugins = Bundle.main.builtInPlugInsURL {
            for plugin in SystemExtension.allCases {
                let url = plugins.appendingPathComponent(plugin.packageName)
                guard FileManager.default.fileExists(atPath: url.path) else { continue }
                entries.append(Entry(
                    id: plugin.rawValue, name: plugin.title, url: url,
                    enabled: plugin == .importsPreview && !uninstalled.contains(plugin.rawValue),
                    isBundled: true, installed: !uninstalled.contains(plugin.rawValue)
                ))
            }
        }
        let bundledURLs = Bundle.main.builtInPlugInsURL.map(packages(in:)) ?? []
        for url in bundledURLs + packages(in: folder) {
            let id = url.deletingPathExtension().lastPathComponent
            guard SystemExtension(rawValue: id) == nil, !entries.contains(where: { $0.id == id }) else { continue }
            var entry = Entry(id: id, name: id, url: url, enabled: false, isBundled: bundledURLs.contains(url))
            entry.installed = !entry.isBundled || !uninstalled.contains(id)
            do {
                let (bundle, metadata) = try validatedPackage(at: url)
                guard metadata.id == id else { throw PluginPackageError.invalidPackage }
                entry.name = metadata.name
                if entry.installed && enabled.contains(id) {
                    try activate(bundle: bundle, metadata: metadata)
                    entry.enabled = true
                }
            } catch {
                entry.error = error.localizedDescription
            }
            entries.append(entry)
        }
        Task { await refreshSystemExtensions() }
    }

    private func packages(in directory: URL) -> [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil, options: .skipsHiddenFiles
        )) ?? []
        return urls.filter { $0.pathExtension == "xxmacplugin" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    func install(from source: URL) throws {
        guard source.pathExtension == "xxmacplugin",
              try source.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]).isDirectory == true,
              try source.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else {
            throw PluginPackageError.invalidPackage
        }
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let staging = folder.appendingPathComponent(".\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: staging, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? files.removeItem(at: staging) }
        let copy = staging.appendingPathComponent(source.lastPathComponent, isDirectory: true)
        try files.copyItem(at: source, to: copy)
        let (_, metadata) = try validatedPackage(at: copy)
        guard !removedIDs.contains(metadata.id) else { throw PluginPackageError.restartRequired }
        let destination = folder.appendingPathComponent("\(metadata.id).xxmacplugin", isDirectory: true)
        guard !entries.contains(where: { $0.id == metadata.id }),
              !files.fileExists(atPath: destination.path) else { throw PluginPackageError.alreadyInstalled }
        try files.moveItem(at: copy, to: destination)
        entries.append(Entry(id: metadata.id, name: metadata.name, url: destination, enabled: false))
        saveEnabledIDs()
    }

    func refreshSystemExtensions() async {
        for plugin in SystemExtension.allCases {
            guard let entry = installedEntries.first(where: { $0.systemExtension == plugin }),
                  busyIDs.insert(entry.id).inserted else { continue }
            defer { busyIDs.remove(entry.id) }
            do {
                let state = try await registry.state(of: plugin, at: entry.url)
                guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { continue }
                entries[index].enabled = state == .enabled
                entries[index].error = state == .missing ? L10n.t("plugins.not_registered") : nil
            } catch {
                recordError(error, id: entry.id)
            }
        }
    }

    enum Operation {
        case install, uninstall, enable, disable
    }

    func perform(_ operation: Operation, id: String) async {
        guard let entry = entries.first(where: { $0.id == id }),
              entry.installed == (operation != .install),
              busyIDs.insert(id).inserted else { return }
        defer { busyIDs.remove(id) }
        do {
            if let plugin = entry.systemExtension {
                try await registry.configure(plugin, at: entry.url, enabled: operation == .enable,
                                             uninstall: operation == .uninstall)
            } else if operation == .enable || operation == .install {
                let (bundle, metadata) = try validatedPackage(at: entry.url)
                guard metadata.id == id else { throw PluginPackageError.invalidPackage }
                if operation == .enable {
                    try activate(bundle: bundle, metadata: metadata)
                }
            } else {
                if operation == .uninstall && !entry.isBundled {
                    try FileManager.default.removeItem(at: entry.url)
                }
                if entry.enabled { instances[id]?.deactivate() }
            }

            guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
            if operation == .uninstall && !entry.isBundled {
                if instances.removeValue(forKey: id) != nil { removedIDs.insert(id) }
                entries.remove(at: index)
            } else {
                if operation == .uninstall { uninstalled.insert(id) }
                if operation == .install { uninstalled.remove(id) }
                var updated = entry
                updated.installed = operation != .uninstall
                updated.enabled = operation == .enable
                updated.error = nil
                entries[index] = updated
            }
            saveEnabledIDs()
        } catch {
            if let plugin = entry.systemExtension,
               let state = try? await registry.state(of: plugin, at: entry.url),
               let index = entries.firstIndex(where: { $0.id == id }) {
                entries[index].enabled = state == .enabled
            }
            recordError(error, id: id)
        }
    }

    private func recordError(_ error: Error, id: String) {
        if let index = entries.firstIndex(where: { $0.id == id }) {
            entries[index].error = error.localizedDescription
        }
    }

    func settingsView(id: String) -> AnyView? {
        guard entries.contains(where: { $0.id == id && $0.enabled }) else { return nil }
        if let plugin = instances[id] as? any XXMacMenuBarPlugin {
            return plugin.menuBarSettings(language: menuBarLanguage)
        }
        return instances[id]?.settingsView()
    }

    func statusMenuItems() -> [NSMenuItem] {
        menuBarPlugins.compactMap { $0.statusMenuItem(language: menuBarLanguage) }
    }

    func statusPopoverView(id: String) -> AnyView? {
        guard entries.contains(where: { $0.id == id && $0.enabled }),
              let plugin = instances[id] as? any XXMacMenuBarPlugin else { return nil }
        return plugin.statusPopoverView(language: menuBarLanguage)
    }

    private var menuBarPlugins: [any XXMacMenuBarPlugin] {
        entries.filter(\.enabled).compactMap { instances[$0.id] as? any XXMacMenuBarPlugin }
    }

    private var menuBarLanguage: String {
        LocalizationManager.shared.language.rawValue
    }

    func search(_ query: String) -> [SearchItem] {
        entries.filter(\.enabled).flatMap { entry in
            var seen = Set<String>()
            return (instances[entry.id]?.actions ?? []).compactMap { action -> SearchItem? in
                guard ([action.title, entry.name] + action.keywords)
                    .contains(where: { $0.localizedCaseInsensitiveContains(query) }),
                      seen.insert(action.id).inserted else { return nil }
                return SearchItem(
                    id: "plugin/\(entry.id)/\(action.id)", title: action.title,
                    subtitle: entry.name, iconName: "puzzlepiece.extension", type: .plugin
                ) { [weak self] in
                    guard let self, self.entries.contains(where: { $0.id == entry.id && $0.enabled }) else { return }
                    self.instances[entry.id]?.perform(actionID: action.id)
                }
            }
        }
    }

    private func activate(bundle: Bundle, metadata: PluginPackageMetadata) throws {
        if let instance = instances[metadata.id] {
            instance.activate()
            return
        }
        try bundle.loadAndReturnError()
        guard let factory = bundle.classNamed(metadata.factoryClass) as? XXMacPluginFactory.Type else {
            removedIDs.insert(metadata.id)
            throw PluginPackageError.missingFactory
        }
        let instance = factory.makePlugin()
        instances[metadata.id] = instance
        instance.activate()
    }

    private func validatedPackage(at url: URL) throws -> (Bundle, PluginPackageMetadata) {
        let values = try url.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey])
        guard values.isDirectory == true, values.isSymbolicLink != true,
              let bundle = Bundle(url: url), let info = bundle.infoDictionary,
              bundle.executableURL != nil else { throw PluginPackageError.invalidPackage }
        let metadata = try PluginPackageMetadata(info: info)
        guard SystemExtension(rawValue: metadata.id) == nil else { throw PluginPackageError.invalidPackage }
        try PluginSignature.validate(plugin: url, host: Bundle.main.bundleURL)
        return (bundle, metadata)
    }

    private func saveEnabledIDs() {
        let enabled = entries.filter { $0.enabled && $0.systemExtension == nil }
        UserDefaults.standard.set(enabled.map(\.id), forKey: enabledKey)
        NotificationCenter.default.post(name: Self.entriesDidChange, object: self)
    }
}
