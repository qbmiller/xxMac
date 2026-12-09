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
            return try ImportsPreviewText.read(from: url)
        }
        reply.title = url.lastPathComponent
        return reply
    }
}
