import AppKit
import FinderSync
import SwiftUI

extension PluginManager.Entry {
    var icon: String {
        switch systemExtension {
        case .finderUnlock: return "lock.open.fill"
        case .importsPreview: return "doc.text.magnifyingglass"
        case nil: return id == PluginManager.chargeOnlyID ? "bolt.fill" : "puzzlepiece.extension.fill"
        }
    }

    var tint: Color {
        switch systemExtension {
        case .finderUnlock: return .blue
        case .importsPreview: return .indigo
        case nil: return id == PluginManager.chargeOnlyID ? .green : .purple
        }
    }

    var summary: String {
        switch systemExtension {
        case .finderUnlock: return L10n.t("plugins.finder_unlock.summary")
        case .importsPreview: return L10n.t("plugins.imports.summary")
        case nil: return id == PluginManager.chargeOnlyID ? L10n.t("plugins.charge.summary") : id
        }
    }
}

struct PluginSidebar: View {
    @Binding var selection: String?
    @ObservedObject private var manager = PluginManager.shared

    var body: some View {
        VStack(spacing: 0) {
            Button {
                selection = nil
            } label: {
                Label(L10n.t("function.plugins.general"), systemImage: "square.grid.2x2")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .foregroundStyle(selection == nil ? Color.white : .primary)
                    .background(selection == nil ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 6))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(10)

            List(selection: $selection) {
                Section(L10n.t("plugins.installed")) {
                    ForEach(manager.installedEntries) { entry in
                        HStack {
                            Label(entry.title, systemImage: entry.icon)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                            if !entry.enabled {
                                Image(systemName: "pause.circle")
                                    .foregroundStyle(.secondary)
                                    .help(L10n.t("plugins.disabled"))
                            }
                        }
                        .padding(.vertical, 4)
                        .tag(entry.id)
                    }
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
        }
    }
}

struct PluginSettingsView: View {
    @Binding var selection: String?
    @ObservedObject private var manager = PluginManager.shared
    @AppStorage("PluginCenterListLayout") private var listLayout = false
    @State private var query = ""
    @State private var error: String?
    @State private var pendingRemoval: PluginManager.Entry?

    private var selected: PluginManager.Entry? {
        manager.installedEntries.first { $0.id == selection }
    }

    private var results: [PluginManager.Entry] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return manager.entries.filter { entry in
            text.isEmpty || [entry.title, entry.summary, entry.id].contains { $0.localizedCaseInsensitiveContains(text) }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(selected?.title ?? L10n.t("function.plugins.general"))
                    .font(.title2.weight(.semibold))
                Spacer()
                if selected == nil {
                    Button(L10n.t("plugins.install"), action: choosePlugin)
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 48)
            .background(Color(nsColor: .controlBackgroundColor))
            Divider()
            if let selected {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        card(selected, compact: true, detail: true)
                        configuration(selected)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                }
                .id(selected.id)
            } else {
                center
            }
        }
        .task { await manager.refreshSystemExtensions() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await manager.refreshSystemExtensions() }
        }
        .onChange(of: manager.installedEntries.map(\.id)) { ids in
            if let selection, !ids.contains(selection) { self.selection = nil }
        }
        .alert(L10n.t("plugins.remove"), isPresented: Binding(
            get: { pendingRemoval != nil },
            set: { if !$0 { pendingRemoval = nil } }
        ), presenting: pendingRemoval) { entry in
            Button(L10n.t("plugins.remove"), role: .destructive) {
                Task { await manager.perform(.uninstall, id: entry.id) }
            }
            Button(L10n.t("plugins.cancel"), role: .cancel) {}
        } message: { entry in
            Text(L10n.f(entry.isBundled ? "plugins.remove_bundled" : "plugins.remove_confirm", entry.title))
        }
        .alert(L10n.t("plugins.install"), isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } }
        )) {
            Button("OK") { error = nil }
        } message: { Text(error ?? "") }
    }

    private var center: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField(L10n.t("plugins.search"), text: $query)
                        .textFieldStyle(.plain)
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 9)
                .frame(height: 28)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 7))
                Picker("", selection: $listLayout) {
                    Label(L10n.t("plugins.grid"), systemImage: "square.grid.2x2").tag(false)
                    Label(L10n.t("plugins.list"), systemImage: "list.bullet").tag(true)
                }
                .labelsHidden()
                .labelStyle(.iconOnly)
                .pickerStyle(.segmented)
                .fixedSize()
            }
            .padding()
            ScrollView {
                if results.isEmpty {
                    Text(L10n.t("plugins.no_results")).foregroundStyle(.secondary).padding(.top, 56)
                } else {
                    LazyVGrid(columns: [GridItem(listLayout ? .flexible() : .adaptive(minimum: 290), spacing: 12)], spacing: 12) {
                        ForEach(results) { entry in
                            card(entry, compact: listLayout, detail: false)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom)
                }
            }
        }
    }

    private func card(_ entry: PluginManager.Entry, compact: Bool, detail: Bool) -> some View {
        let layout = compact ? AnyLayout(HStackLayout(spacing: 14)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
        return VStack(alignment: .leading, spacing: 8) {
            layout {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: entry.icon)
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(entry.tint.gradient, in: RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.title).font(.headline)
                        Text(entry.summary)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(3, reservesSpace: !compact)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
                .onTapGesture { if entry.installed { selection = entry.id } }

                HStack(spacing: 10) {
                    if entry.installed {
                        Toggle(L10n.t(entry.enabled ? "plugins.enabled" : "plugins.disabled"), isOn: Binding(
                            get: { entry.enabled },
                            set: { enabled in
                                Task { await manager.perform(enabled ? .enable : .disable, id: entry.id) }
                            }
                        ))
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .fixedSize()
                        if !compact { Spacer(minLength: 0) }
                        if !detail {
                            Button(L10n.t("plugins.configure")) { selection = entry.id }
                        }
                        Button(L10n.t("plugins.remove"), role: .destructive) { pendingRemoval = entry }
                    } else {
                        Button(L10n.t("plugins.add")) {
                            Task { await manager.perform(.install, id: entry.id) }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .disabled(manager.busyIDs.contains(entry.id))
                .layoutPriority(1)
            }
            if let error = entry.error {
                Text(error).font(.callout).foregroundStyle(.red)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(.quaternary))
    }

    @ViewBuilder
    private func configuration(_ entry: PluginManager.Entry) -> some View {
        switch entry.systemExtension {
        case .importsPreview:
            ImportsPreviewSettings()
        case .finderUnlock:
            Text(L10n.t("plugins.finder_unlock.help")).foregroundStyle(.secondary)
            Button(L10n.t("plugins.manage_system")) {
                FIFinderSyncController.showExtensionManagementInterface()
            }
        case nil:
            if let settings = manager.settingsView(id: entry.id) {
                settings
            } else if !entry.enabled {
                Text(L10n.t("plugins.enable_settings")).foregroundStyle(.secondary)
            }
        }
    }

    private func choosePlugin() {
        let panel = NSOpenPanel()
        panel.title = L10n.t("plugins.install")
        panel.canChooseDirectories = true
        panel.treatsFilePackagesAsDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try manager.install(from: url)
            query = ""
        } catch {
            self.error = error.localizedDescription
        }
    }
}

private struct ImportsPreviewSettings: View {
    @State private var suffixes = ""
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.t("plugins.imports.help")).foregroundStyle(.secondary)
            Text(L10n.t("plugins.imports.suffixes")).font(.headline)
            HStack {
                TextField(".conf, .properties, .config.json", text: $suffixes)
                    .onSubmit(save)
                Button(L10n.t("plugins.imports.save"), action: save)
            }
            Text(L10n.t("plugins.imports.suffixes_help")).font(.caption).foregroundStyle(.secondary)
            if let error { Text(error).foregroundStyle(.red) }
        }
        .onAppear {
            let saved = PreferencesStore.shared.stringArray(forKey: ImportsPreviewSuffixes.preferenceKey) ?? []
            suffixes = saved.map { "." + $0 }.joined(separator: ", ")
        }
    }

    private func save() {
        guard let parsed = ImportsPreviewSuffixes.parse(suffixes) else {
            error = L10n.t("plugins.imports.invalid_suffix")
            return
        }
        let store = PreferencesStore.shared
        store.set(parsed, forKey: ImportsPreviewSuffixes.preferenceKey)
        do {
            try store.flush()
            suffixes = parsed.map { "." + $0 }.joined(separator: ", ")
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}
