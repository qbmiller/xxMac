import AppKit

enum ImportsPreviewSuffixes {
    static let preferenceKey = "ImportsPreviewSuffixes"
    static let builtIn = "imports"

    static func parse(_ input: String) -> [String]? {
        let separators = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ",，、"))
        var seen: Set<String> = [builtIn]
        var suffixes: [String] = []
        for token in input.components(separatedBy: separators) where !token.isEmpty {
            let normalized = token.lowercased().precomposedStringWithCanonicalMapping
            let suffix = normalized.hasPrefix(".") ? String(normalized.dropFirst()) : normalized
            let components = suffix.split(separator: ".", omittingEmptySubsequences: false)
            let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-+"))
            guard !components.isEmpty, components.allSatisfy({
                !$0.isEmpty && $0.unicodeScalars.allSatisfy { allowed.contains($0) }
            }) else { return nil }
            if seen.insert(suffix).inserted {
                suffixes.append(suffix)
            }
        }
        return suffixes
    }

    static func matches(_ url: URL, custom: [String]) -> Bool {
        let name = url.lastPathComponent.lowercased().precomposedStringWithCanonicalMapping
        return ([builtIn] + custom).contains { suffix in
            name.count > suffix.count + 1 && name.hasSuffix("." + suffix)
        }
    }
}

@MainActor
final class ImportsPreviewService: NSObject {
    static let shared = ImportsPreviewService()
    private var previewWindow: NSWindow?

    @objc(previewImports:userData:error:)
    func previewImports(
        _ pasteboard: NSPasteboard,
        userData: String?,
        error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        guard PluginManager.shared.installedEntries.contains(where: {
            $0.systemExtension == .importsPreview && $0.enabled
        }) else {
            error.pointee = L10n.t("plugins.preview_disabled") as NSString
            return
        }
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        let fileURLs = pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
        let paths = pasteboard.propertyList(forType: NSPasteboard.PasteboardType("NSFilenamesPboardType")) as? [String]
        let urls = fileURLs.isEmpty ? (paths ?? []).map { URL(fileURLWithPath: $0) } : fileURLs
        guard urls.count == 1, let url = urls.first, url.isFileURL else {
            error.pointee = L10n.t("plugins.imports.select_one") as NSString
            return
        }

        let suffixes = PreferencesStore.shared.stringArray(forKey: ImportsPreviewSuffixes.preferenceKey) ?? []
        guard ImportsPreviewSuffixes.matches(url, custom: suffixes) else {
            error.pointee = L10n.t("plugins.imports.unmatched") as NSString
            return
        }

        do {
            guard try url.resolvingSymlinksInPath().resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                throw CocoaError(.fileReadUnsupportedScheme)
            }
            let data = try ImportsPreviewText.read(from: url)
            showPreview(String(decoding: data, as: UTF8.self), title: url.lastPathComponent)
        } catch let readError {
            error.pointee = readError.localizedDescription as NSString
        }
    }

    private func showPreview(_ text: String, title: String) {
        let window = previewWindow ?? makePreviewWindow()
        guard let scrollView = window.contentView as? NSScrollView,
              let textView = scrollView.documentView as? NSTextView else { return }
        window.title = title
        textView.string = text
        textView.setSelectedRange(NSRange(location: 0, length: 0))
        textView.scrollRangeToVisible(NSRange(location: 0, length: 0))
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func makePreviewWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 560),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        let scrollView = NSTextView.scrollableTextView()
        if let textView = scrollView.documentView as? NSTextView {
            textView.isEditable = false
            textView.isRichText = false
            textView.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
            textView.textContainerInset = NSSize(width: 12, height: 12)
        }
        window.contentView = scrollView
        window.isReleasedWhenClosed = false
        window.center()
        previewWindow = window
        return window
    }
}
