// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "xxMacPluginKit",
    platforms: [.macOS(.v13)],
    products: [.library(name: "xxMacPluginKit", type: .dynamic, targets: ["xxMacPluginKit"])],
    targets: [.target(name: "xxMacPluginKit")]
)
