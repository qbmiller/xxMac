import AppKit
import SwiftUI

@MainActor
struct PluginSettingsView: View {
    @ObservedObject private var manager = PluginManager.shared
    @ObservedObject private var localization = LocalizationManager.shared
    @State private var error: String?
    @State private var pendingRemoval: String?
    @State private var previewSuffixes = ""
    @State private var previewSuffixError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(L10n.t("tool.plugins")).font(.headline)
                Spacer()
                Button(L10n.t("plugins.install"), action: choosePlugin)
            }

            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    Label(L10n.t("plugins.imports.title"), systemImage: "doc.text.magnifyingglass")
                        .font(.headline)
                    Text(L10n.t(manager.hasImportsPreview ? "plugins.imports.help" : "plugins.imports.missing"))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        TextField(
                            L10n.t("plugins.imports.suffixes"),
                            text: $previewSuffixes,
                            prompt: Text(".conf, .properties, .config.json")
                        )
                        .onSubmit(savePreviewSuffixes)
                        Button(L10n.t("plugins.imports.save"), action: savePreviewSuffixes)
                    }
                    Text(L10n.t("plugins.imports.suffixes_help"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let previewSuffixError {
                        Text(previewSuffixError).foregroundStyle(.red)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }

            ForEach(manager.entries) { entry in
                GroupBox {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Toggle(entry.name, isOn: Binding(
                                get: { manager.entries.first(where: { $0.id == entry.id })?.enabled == true },
                                set: { manager.setEnabled($0, id: entry.id) }
                            ))
                            Spacer()
                            if !entry.isBundled {
                                Button(L10n.t("plugins.remove")) { pendingRemoval = entry.id }
                            }
                        }
                        if let error = entry.error {
                            Text(error).foregroundStyle(.red)
                        }
                        if let settings = manager.settingsView(id: entry.id) {
                            settings
                        }
                    }
                    .padding(4)
                }
            }

            if let error {
                Text(error).foregroundStyle(.red)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            let saved = PreferencesStore.shared.stringArray(forKey: ImportsPreviewSuffixes.preferenceKey) ?? []
            previewSuffixes = saved.map { "." + $0 }.joined(separator: ", ")
        }
        .alert(L10n.t("plugins.remove"), isPresented: Binding(
            get: { pendingRemoval != nil },
            set: { if !$0 { pendingRemoval = nil } }
        ), presenting: pendingRemoval) { id in
            Button(L10n.t("plugins.remove"), role: .destructive) {
                do {
                    try manager.remove(id: id)
                    error = nil
                } catch {
                    self.error = error.localizedDescription
                }
            }
            Button(L10n.t("plugins.cancel"), role: .cancel) {}
        } message: { _ in
            Text(L10n.t("plugins.remove_confirm"))
        }
    }

    private func savePreviewSuffixes() {
        guard let suffixes = ImportsPreviewSuffixes.parse(previewSuffixes) else {
            previewSuffixError = L10n.t("plugins.imports.invalid_suffix")
            return
        }
        let store = PreferencesStore.shared
        store.set(suffixes, forKey: ImportsPreviewSuffixes.preferenceKey)
        do {
            try store.flush()
            previewSuffixes = suffixes.map { "." + $0 }.joined(separator: ", ")
            previewSuffixError = nil
        } catch {
            previewSuffixError = error.localizedDescription
        }
    }

    private func choosePlugin() {
        let panel = NSOpenPanel()
        panel.title = L10n.t("plugins.install")
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.treatsFilePackagesAsDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try manager.install(from: url)
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}
