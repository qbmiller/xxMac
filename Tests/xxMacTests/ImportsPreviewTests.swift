import Foundation
import XCTest
@testable import xxMac

final class ImportsPreviewTests: XCTestCase {
    func testCustomSuffixesNormalizeAndMatchFileNames() {
        let suffixes = ImportsPreviewSuffixes.parse(".CONF, properties，.config.json .conf IMPORTS")
        XCTAssertEqual(suffixes, ["conf", "properties", "config.json"])
        XCTAssertEqual(ImportsPreviewSuffixes.parse(" \n "), [])
        XCTAssertNil(ImportsPreviewSuffixes.parse(".conf ../txt"))

        let custom = suffixes ?? []
        for name in ["settings.CONF", "app.properties", "app.CONFIG.JSON", "AutoConfiguration.imports"] {
            XCTAssertTrue(ImportsPreviewSuffixes.matches(URL(fileURLWithPath: name), custom: custom))
        }
        for name in ["conf", ".conf", "app.config.json.bak", "app.json"] {
            XCTAssertFalse(ImportsPreviewSuffixes.matches(URL(fileURLWithPath: name), custom: custom))
        }
    }

    func testPreviewBoundsReadAndHandlesSplitUTF8() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }

        let sample = Data("预览".utf8)
        try sample.write(to: url)
        XCTAssertEqual(try ImportsPreviewText.read(from: url), sample)

        let prefix = Data(repeating: 65, count: 1_048_575)
        try (prefix + sample).write(to: url)
        XCTAssertEqual(try ImportsPreviewText.read(from: url), prefix + Data("\n\n[…]\n".utf8))
    }
}
