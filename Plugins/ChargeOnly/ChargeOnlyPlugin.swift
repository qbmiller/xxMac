import AppKit
import SwiftUI
import xxMacPluginKit

final class Factory: NSObject, XXMacPluginFactory {
    static func makePlugin() -> any XXMacPlugin { ChargeOnlyPlugin() }
}

enum ChargeOnlyStrings {
    static func localized(_ key: String, language: String) -> String {
        let pluginBundle = Bundle(for: Factory.self)
        let localization = pluginBundle.url(forResource: language, withExtension: "lproj")
            .flatMap(Bundle.init(url:))
        return (localization ?? pluginBundle).localizedString(forKey: key, value: nil, table: nil)
    }
}

@MainActor
final class ChargeOnlyPlugin: NSObject, XXMacMenuBarPlugin {
    private static let locationKey = "ChargeOnlyPlugin.MenuBarLocation"
    private let display = ChargeOnlyDisplayManager()
    private var language = "en"

    private enum Location: String {
        case rightClick
        case leftClick
    }

    private var location: Location {
        UserDefaults.standard.string(forKey: Self.locationKey)
            .flatMap(Location.init(rawValue:)) ?? .rightClick
    }

    func deactivate() {
        display.setEnabled(false, language: language)
    }

    func menuBarSettings(language: String) -> AnyView? {
        self.language = language
        return AnyView(Settings(language: language))
    }

    func statusMenuItem(language: String) -> NSMenuItem? {
        guard location == .rightClick else { return nil }
        self.language = language
        display.refresh()
        let item = NSMenuItem(
            title: text("display.charge_only", language),
            action: #selector(toggleDisplay),
            keyEquivalent: ""
        )
        item.target = self
        item.image = NSImage(systemSymbolName: "display", accessibilityDescription: nil)
        item.state = display.isEnabled ? .on : .off
        return item
    }

    func statusPopoverView(language: String) -> AnyView? {
        guard location == .leftClick else { return nil }
        return AnyView(ChargeOnlyToggle(display: display, language: language))
    }

    @objc private func toggleDisplay() {
        display.refresh()
        display.setEnabled(!display.isEnabled, language: language)
    }

    private func text(_ key: String, _ language: String) -> String {
        ChargeOnlyStrings.localized(key, language: language)
    }

    private struct Settings: View {
        @AppStorage(ChargeOnlyPlugin.locationKey) private var location: Location = .rightClick
        let language: String

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                Picker(ChargeOnlyStrings.localized("display.charge_only_location", language: language), selection: $location) {
                    Text(ChargeOnlyStrings.localized("display.charge_only_right_click", language: language)).tag(Location.rightClick)
                    Text(ChargeOnlyStrings.localized("display.charge_only_left_click", language: language)).tag(Location.leftClick)
                }
                Text(ChargeOnlyStrings.localized("display.charge_only_help", language: language))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct ChargeOnlyToggle: View {
    @ObservedObject var display: ChargeOnlyDisplayManager
    let language: String

    var body: some View {
        Toggle(
            ChargeOnlyStrings.localized("display.charge_only", language: language),
            isOn: Binding(
                get: { display.isEnabled },
                set: { display.setEnabled($0, language: language) }
            )
        )
        .toggleStyle(.switch)
        .controlSize(.small)
        .onAppear { display.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            display.refresh()
        }
    }
}
