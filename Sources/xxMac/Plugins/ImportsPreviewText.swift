import Foundation

enum ImportsPreviewText {
    static func read(from url: URL) throws -> Data {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }

        let limit = 1_048_576
        let data = try file.read(upToCount: limit + 1) ?? Data()
        guard data.count > limit else { return data }

        var text = String(decoding: data.prefix(limit), as: UTF8.self)
        if text.hasSuffix("\u{FFFD}") { text.removeLast() }
        return Data((text + "\n\n[…]\n").utf8)
    }
}
