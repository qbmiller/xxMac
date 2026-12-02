import SwiftUI

public struct PluginAction {
    public let id: String
    public let title: String
    public let keywords: [String]

    public init(id: String, title: String, keywords: [String] = []) {
        self.id = id
        self.title = title
        self.keywords = keywords
    }
}

@MainActor
public protocol XXMacPlugin: AnyObject {
    var actions: [PluginAction] { get }
    func settingsView() -> AnyView?
    func activate()
    func deactivate()
    func perform(actionID: String)
}

public extension XXMacPlugin {
    var actions: [PluginAction] { [] }
    func settingsView() -> AnyView? { nil }
    func activate() {}
    func deactivate() {}
    func perform(actionID: String) {}
}

@MainActor
public protocol XXMacPluginFactory: AnyObject {
    static func makePlugin() -> any XXMacPlugin
}
