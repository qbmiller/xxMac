import SwiftUI
import HotKey
import AppKit

// MARK: - HotKey Configuration

struct HotKeyConfiguration: Codable {
    let key: Key
    let modifiers: NSEvent.ModifierFlags

    var menuKeyEquivalent: String {
        key.menuKeyEquivalent
    }
}

// Extend Key and ModifierFlags to be Codable
extension Key: @retroactive Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(UInt32.self)
        guard let key = Key(carbonKeyCode: rawValue) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid carbonKeyCode for Key")
        }
        self = key
    }
    
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(self.carbonKeyCode)
    }
    
    var displayString: String {
        switch self {
        case .leftArrow: return "←"
        case .rightArrow: return "→"
        case .upArrow: return "↑"
        case .downArrow: return "↓"
        case .space: return L10n.t("key.space")
        case .return: return "↵"
        case .escape: return "⎋"
        case .delete: return "⌫"
        default: return String(describing: self).uppercased()
        }
    }

    var menuKeyEquivalent: String {
        switch self {
        case .zero, .keypad0:
            return "0"
        case .one, .keypad1:
            return "1"
        case .two, .keypad2:
            return "2"
        case .three, .keypad3:
            return "3"
        case .four, .keypad4:
            return "4"
        case .five, .keypad5:
            return "5"
        case .six, .keypad6:
            return "6"
        case .seven, .keypad7:
            return "7"
        case .eight, .keypad8:
            return "8"
        case .nine, .keypad9:
            return "9"
        case .period, .keypadDecimal:
            return "."
        case .quote:
            return "\""
        case .rightBracket:
            return "]"
        case .semicolon:
            return ";"
        case .slash, .keypadDivide:
            return "/"
        case .backslash:
            return "\\"
        case .comma:
            return ","
        case .equal, .keypadEquals:
            return "="
        case .grave:
            return "`"
        case .leftBracket:
            return "["
        case .minus, .keypadMinus:
            return "-"
        case .space:
            return " "
        case .tab:
            return "\t"
        case .return, .keypadEnter:
            return "\r"
        default:
            let value = String(describing: self)
            return value.count == 1 ? value : ""
        }
    }
}

extension NSEvent.ModifierFlags: @retroactive Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(UInt.self)
        self.init(rawValue: rawValue)
    }
    
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(self.rawValue)
    }
    
    var displayString: String {
        var str = ""
        if contains(.control) { str += "⌃" }
        if contains(.option) { str += "⌥" }
        if contains(.shift) { str += "⇧" }
        if contains(.command) { str += "⌘" }
        return str
    }
}

// MARK: - Tool Types

enum ToolType: String, CaseIterable, Identifiable {
    case recommendations = "tool.recommendations"
    case common = "tool.common"
    case search = "tool.search"
    case window = "tool.window"
    case shortcutDetective = "tool.shortcut_detective"
    case inputSource = "tool.input_source"
    case clipboard = "tool.clipboard"
    case snippets = "tool.snippets"
    case quickShortcut = "tool.quick_shortcut"
    case launcher = "tool.launcher"
    case todo = "tool.todo"
    case calendar = "tool.calendar"
    case lockAI = "tool.lock_ai"
    case plugins = "tool.plugins"
    case about = "tool.about"
    
    var id: String { rawValue }

    var displayName: String { L10n.t(rawValue) }
    
    var icon: String {
        switch self {
        case .recommendations: return "star"
        case .common: return "gearshape.2"
        case .search: return "magnifyingglass"
        case .window: return "macwindow"
        case .shortcutDetective: return "keyboard"
        case .inputSource: return "globe"
        case .clipboard: return "doc.on.clipboard"
        case .snippets: return "text.quote"
        case .quickShortcut: return "bolt.circle"
        case .launcher: return "command"
        case .todo: return "checklist"
        case .calendar: return "calendar"
        case .lockAI: return "lock.shield"
        case .plugins: return "puzzlepiece.extension"
        case .about: return "info.circle"
        }
    }
}

// MARK: - Function Types

enum FunctionType: String, CaseIterable, Identifiable {
    // Common
    case commonConfig = "function.configuration"
    case commonPermissions = "function.common.permissions"
    case commonShortcuts = "function.common.shortcuts"
    case commonLanguage = "function.language"
    case launcherAppearance = "function.launcher.appearance"

    // Search
    case searchGeneral = "function.search.general"
    case browserSearch = "function.search.browser"
    case searchPaths = "function.search.paths"
    case searchExcluded = "function.search.excluded"
    
    // Window Management
    case wmShortcuts = "function.window.shortcuts"
    case wmSnapZones = "function.window.snap_zones"
    case wmGeneral = "function.window.behavior"

    // Shortcut Detective
    case shortcutDetectiveGeneral = "function.shortcut.detective"
    case keymap = "function.shortcut.keymap"
    
    // Input Source
    case inputSourceGeneral = "function.input_source.general"
    case inputSourceApps = "function.input_source.apps"
    case inputSourceWebsites = "function.input_source.websites"
    case inputSourceIndicator = "function.input_source.indicator"
    case inputSourceShortcuts = "function.input_source.shortcuts"

    // Clipboard
    case clipboardPasteOperations = "function.clipboard.paste_operations"
    case clipboardGeneral = "function.clipboard.general"
    case clipboardHistory = "function.clipboard.history"
    case clipboardIgnored = "function.clipboard.ignored"

    // Snippets
    case snippetsLibrary = "function.snippets.library"

    // Quick Shortcut
    case quickShortcutLibrary = "function.quick_shortcut.library"
    
    // App Launcher
    case launcherApps = "function.launcher.applications"

    // Todo
    case todoGeneral = "function.todo.general"
    case todoWidget = "function.todo.widget"

    // Calendar
    case calendarGeneral = "function.calendar.general"
    case calendarAlmanac = "calendar.almanac.title"

    // LockJob
    case lockAIGeneral = "function.lock_ai.general"
    case lockAIScreen = "function.lock_ai.screen"
    
    // About
    case pluginsGeneral = "function.plugins.general"
    case aboutInfo = "function.about.info"
    
    var id: String { rawValue }

    var displayName: String { L10n.t(rawValue) }
    
    var icon: String {
        switch self {
        case .commonConfig: return "slider.horizontal.3"
        case .commonPermissions: return "hand.raised"
        case .commonShortcuts: return "keyboard"
        case .commonLanguage: return "globe"
        case .launcherAppearance: return "paintpalette"
        case .searchPaths: return "folder"
        case .browserSearch: return "safari"
        case .wmShortcuts: return "keyboard"
        case .shortcutDetectiveGeneral: return "eye"
        case .keymap: return "command.square"
        case .clipboardPasteOperations: return "doc.on.doc"
        case .clipboardHistory: return "clock"
        case .snippetsLibrary: return "text.quote"
        case .quickShortcutLibrary: return "bolt.circle"
        case .launcherApps: return "command.square"
        case .todoGeneral: return "checklist"
        case .todoWidget: return "rectangle.grid.1x2"
        case .calendarGeneral: return "calendar"
        case .calendarAlmanac: return "book.closed"
        case .lockAIGeneral: return "lock.shield"
        case .lockAIScreen: return "display"
        case .pluginsGeneral: return "puzzlepiece.extension"
        case .aboutInfo: return "info.circle"
        default: return "gear"
        }
    }
}

// MARK: - Data Models

struct ToolFunction: Identifiable, Hashable {
    let type: FunctionType
    
    var id: String { type.rawValue }
    var name: String { type.displayName }
    var icon: String { type.icon }
}

struct ToolOption: Identifiable, Hashable {
    let type: ToolType
    let functions: [ToolFunction]
    
    var id: String { type.rawValue }
    
    static let allTools: [ToolOption] = [
        ToolOption(type: .recommendations, functions: []),
        ToolOption(type: .common, functions: [
            ToolFunction(type: .commonConfig),
            ToolFunction(type: .commonPermissions),
            ToolFunction(type: .commonShortcuts),
            ToolFunction(type: .commonLanguage),
            ToolFunction(type: .launcherAppearance)
        ]),
        ToolOption(type: .search, functions: [
            ToolFunction(type: .searchGeneral),
            ToolFunction(type: .browserSearch),
            ToolFunction(type: .searchPaths),
            ToolFunction(type: .searchExcluded)
        ]),
        ToolOption(type: .window, functions: [
            ToolFunction(type: .wmShortcuts),
            ToolFunction(type: .wmSnapZones),
            ToolFunction(type: .wmGeneral)
        ]),
        ToolOption(type: .shortcutDetective, functions: [
            ToolFunction(type: .shortcutDetectiveGeneral),
            ToolFunction(type: .keymap)
        ]),
        ToolOption(type: .inputSource, functions: [
            ToolFunction(type: .inputSourceGeneral),
            ToolFunction(type: .inputSourceApps),
            ToolFunction(type: .inputSourceWebsites),
            ToolFunction(type: .inputSourceIndicator),
            ToolFunction(type: .inputSourceShortcuts)
        ]),
        ToolOption(type: .clipboard, functions: [
            ToolFunction(type: .clipboardPasteOperations),
            ToolFunction(type: .clipboardGeneral),
            ToolFunction(type: .clipboardHistory),
            ToolFunction(type: .clipboardIgnored)
        ]),
        ToolOption(type: .snippets, functions: [
            ToolFunction(type: .snippetsLibrary)
        ]),
        ToolOption(type: .quickShortcut, functions: [
            ToolFunction(type: .quickShortcutLibrary)
        ]),
        ToolOption(type: .launcher, functions: [
            ToolFunction(type: .launcherApps)
        ]),
        ToolOption(type: .todo, functions: [
            ToolFunction(type: .todoGeneral),
            ToolFunction(type: .todoWidget)
        ]),
        ToolOption(type: .calendar, functions: [
            ToolFunction(type: .calendarGeneral),
            ToolFunction(type: .calendarAlmanac)
        ]),
        ToolOption(type: .lockAI, functions: [
            ToolFunction(type: .lockAIGeneral),
            ToolFunction(type: .lockAIScreen)
        ]),
        ToolOption(type: .plugins, functions: [ToolFunction(type: .pluginsGeneral)]),
        ToolOption(type: .about, functions: [
            ToolFunction(type: .aboutInfo)
        ])
    ]
}
