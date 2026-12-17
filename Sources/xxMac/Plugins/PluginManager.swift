import Foundation
import SwiftUI
import xxMacPluginKit

@MainActor
final class PluginManager: ObservableObject {
    static let shared = PluginManager()
    static let entriesDidChange = Notification.Name("NativePluginEntriesDidChange")
    static let importsPreviewID = "com.xiaomi318.xxMac.ImportsPreview"

    struct Entry: Identifiable {
        let id: String
        var name: String
        let url: URL
        var enabled: Bool
        var error: String?
        var isBundled = false
    }

    @Published private(set) var entries: [Entry] = []
    private let folder = ConfigDirectoryManager.shared.defaultDirectory
        .appendingPathComponent("Plugins", isDirectory: true)
    private let enabledKey = "EnabledNativePluginIDs"
    private var instances: [String: any XXMacPlugin] = [:]
    private var removedIDs: Set<String> = []
    private var started = false

    var hasImportsPreview: Bool {
        guard let plugins = Bundle.main.builtInPlugInsURL else { return false }
        return FileManager.default.fileExists(atPath: plugins.appendingPathComponent("ImportsPreview.appex").path)
    }

    func start() {
        guard !started else { return }
        started = true
        let enabled = Set(UserDefaults.standard.stringArray(forKey: enabledKey) ?? [])
        let bundledURLs = Bundle.main.builtInPlugInsURL.map(packages(in:)) ?? []
        for url in bundledURLs + packages(in: folder) {
            let id = url.deletingPathExtension().lastPathComponent
            guard !entries.contains(where: { $0.id == id }) else { continue }
            var entry = Entry(id: id, name: id, url: url, enabled: false, isBundled: bundledURLs.contains(url))
            do {
                let (bundle, metadata) = try validatedPackage(at: url)
                guard metadata.id == id else { throw PluginPackageError.invalidPackage }
                entry.name = metadata.name
                if enabled.contains(id) {
                    try activate(bundle: bundle, metadata: metadata)
                    entry.enabled = true
                }
            } catch {
                entry.error = error.localizedDescription
            }
            entries.append(entry)
        }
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

    func setEnabled(_ enabled: Bool, id: String) {
        guard let index = entries.firstIndex(where: { $0.id == id }),
              entries[index].enabled != enabled else { return }
        do {
            if enabled {
                let (bundle, metadata) = try validatedPackage(at: entries[index].url)
                guard metadata.id == id else { throw PluginPackageError.invalidPackage }
                try activate(bundle: bundle, metadata: metadata)
            } else {
                instances[id]?.deactivate()
            }
            entries[index].enabled = enabled
            entries[index].error = nil
        } catch {
            entries[index].error = error.localizedDescription
        }
        saveEnabledIDs()
    }

    func remove(id: String) throws {
        guard let index = entries.firstIndex(where: { $0.id == id && !$0.isBundled }) else { return }
        try FileManager.default.removeItem(at: entries[index].url)
        if entries[index].enabled { instances[id]?.deactivate() }
        if instances.removeValue(forKey: id) != nil { removedIDs.insert(id) }
        entries.remove(at: index)
        saveEnabledIDs()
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
        guard metadata.id != Self.importsPreviewID else { throw PluginPackageError.invalidPackage }
        try PluginSignature.validate(plugin: url, host: Bundle.main.bundleURL)
        return (bundle, metadata)
    }

    private func saveEnabledIDs() {
        UserDefaults.standard.set(entries.filter(\.enabled).map(\.id), forKey: enabledKey)
        NotificationCenter.default.post(name: Self.entriesDidChange, object: self)
    }
}
