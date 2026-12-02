import Foundation
import XCTest
@testable import xxMac

final class PluginPackageTests: XCTestCase {
    func testManifestRejectsIncompatibleAPIAndInvalidIdentifier() throws {
        let valid: [String: Any] = [
            "CFBundleIdentifier": "com.example.tool",
            "CFBundleName": "Example",
            "NSPrincipalClass": "Example.Factory",
            "XXMacPluginAPIVersion": 1
        ]
        XCTAssertEqual(try PluginPackageMetadata(info: valid).id, "com.example.tool")
        XCTAssertThrowsError(try PluginPackageMetadata(info: valid.merging(
            ["XXMacPluginAPIVersion": 2], uniquingKeysWith: { _, new in new }
        )))
        XCTAssertThrowsError(try PluginPackageMetadata(info: valid.merging(
            ["CFBundleIdentifier": "../tool"], uniquingKeysWith: { _, new in new }
        )))
    }

    func testAdHocPluginIsRejectedEvenWithIdenticalHostCode() throws {
        let url = Bundle.main.executableURL!
        XCTAssertThrowsError(try PluginSignature.validate(plugin: url, host: url))
    }
}
