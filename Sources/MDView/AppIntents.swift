import AppIntents
import AppKit
import MDViewCore
import UniformTypeIdentifiers
@preconcurrency import WebKit

struct OpenMarkdownIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Markdown in MDView"
    static let description = IntentDescription("Open a local Markdown document in MDView.")
    static let openAppWhenRun = true

    @Parameter(title: "Markdown File", supportedContentTypes: [.plainText])
    var file: IntentFile

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let url = file.fileURL else { throw IntentError.missingFile }
        NSWorkspace.shared.open(url)
        return .result()
    }
}

struct RenderMarkdownHTMLIntent: AppIntent {
    static let title: LocalizedStringResource = "Render Markdown as HTML"
    static let description = IntentDescription("Render a Markdown document into a private, self-contained HTML file.")

    @Parameter(title: "Markdown File", supportedContentTypes: [.plainText])
    var file: IntentFile

    func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> {
        guard let url = file.fileURL else { throw IntentError.missingFile }
        let source = try String(contentsOf: url, encoding: .utf8)
        let result = try await RenderPipeline().render(.init(source: source, baseURL: url.deletingLastPathComponent()))
        let output = FileManager.default.temporaryDirectory.appendingPathComponent(url.deletingPathExtension().lastPathComponent + ".html")
        try result.html.write(to: output, atomically: true, encoding: .utf8)
        return .result(value: IntentFile(fileURL: output))
    }
}

struct RenderMarkdownPDFIntent: AppIntent {
    static let title: LocalizedStringResource = "Render Markdown as PDF"
    static let description = IntentDescription("Render a Markdown document into a polished PDF file.")

    @Parameter(title: "Markdown File", supportedContentTypes: [.plainText])
    var file: IntentFile

    func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> {
        guard let url = file.fileURL else { throw IntentError.missingFile }
        let source = try String(contentsOf: url, encoding: .utf8)
        let result = try await RenderPipeline().render(.init(source: source, baseURL: url.deletingLastPathComponent()))
        let data = try await PDFRenderer.render(html: result.html)
        let output = FileManager.default.temporaryDirectory.appendingPathComponent(url.deletingPathExtension().lastPathComponent + ".pdf")
        try data.write(to: output, options: .atomic)
        return .result(value: IntentFile(fileURL: output))
    }
}

struct MDViewShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenMarkdownIntent(), phrases: ["Open Markdown in \(.applicationName)"], shortTitle: "Open Markdown", systemImageName: "doc.text.magnifyingglass")
        AppShortcut(intent: RenderMarkdownHTMLIntent(), phrases: ["Render Markdown as HTML with \(.applicationName)"], shortTitle: "Markdown to HTML", systemImageName: "chevron.left.forwardslash.chevron.right")
        AppShortcut(intent: RenderMarkdownPDFIntent(), phrases: ["Render Markdown as PDF with \(.applicationName)"], shortTitle: "Markdown to PDF", systemImageName: "doc.richtext")
    }
}

private enum IntentError: LocalizedError {
    case missingFile
    var errorDescription: String? { "The Markdown file is unavailable." }
}

@MainActor
private enum PDFRenderer {
    static func render(html: String) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            let renderer = WebPDFRenderer(html: html, continuation: continuation)
            renderer.start()
            RetainedRenderers.shared.insert(renderer)
        }
    }
}

@MainActor
private final class WebPDFRenderer: NSObject, WKNavigationDelegate {
    private let webView: WKWebView
    private let html: String
    private var continuation: CheckedContinuation<Data, Error>?

    init(html: String, continuation: CheckedContinuation<Data, Error>) {
        self.html = html; self.continuation = continuation
        let configuration = WKWebViewConfiguration(); configuration.websiteDataStore = .nonPersistent()
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 900, height: 1200), configuration: configuration)
        super.init(); webView.navigationDelegate = self
    }

    func start() { webView.loadHTMLString(html, baseURL: nil) }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        webView.createPDF(configuration: .init()) { [weak self] result in self?.finish(result) }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finish(.failure(error)) }
    private func finish(_ result: Result<Data, Error>) {
        guard let continuation else { return }
        self.continuation = nil; RetainedRenderers.shared.remove(self); continuation.resume(with: result)
    }
}

@MainActor
private final class RetainedRenderers {
    static let shared = RetainedRenderers()
    private var values: [ObjectIdentifier: WebPDFRenderer] = [:]
    func insert(_ renderer: WebPDFRenderer) { values[ObjectIdentifier(renderer)] = renderer }
    func remove(_ renderer: WebPDFRenderer) { values.removeValue(forKey: ObjectIdentifier(renderer)) }
}
