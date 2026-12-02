import Foundation
import QuickLookUI
import UniformTypeIdentifiers

@objc(ImportsPreviewProvider)
final class ImportsPreviewProvider: QLPreviewProvider, QLPreviewingController {
    func providePreview(for request: QLFilePreviewRequest) async throws -> QLPreviewReply {
        let url = request.fileURL
        let reply = QLPreviewReply(
            dataOfContentType: .plainText,
            contentSize: CGSize(width: 760, height: 560)
        ) { preview in
            preview.stringEncoding = .utf8
            let file = try FileHandle(forReadingFrom: url)
            defer { try? file.close() }
            let limit = 1_048_576
            var data = try file.read(upToCount: limit + 1) ?? Data()
            if data.count > limit {
                data = data.prefix(limit)
                var text = String(decoding: data, as: UTF8.self)
                if text.hasSuffix("\u{FFFD}") { text.removeLast() }
                return Data((text + "\n\n[…]\n").utf8)
            }
            return data
        }
        reply.title = url.lastPathComponent
        return reply
    }
}
