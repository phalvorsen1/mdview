import AppKit
@preconcurrency import QuickLookUI
import WebKit
import MDViewCore

final class PreviewViewController: NSViewController, @preconcurrency QLPreviewingController, WKNavigationDelegate {
    private var webView: WKWebView!

    override func loadView() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = self
        webView.setValue(false, forKey: "drawsBackground")
        view = webView
    }

    func preparePreviewOfFile(at url: URL, completionHandler handler: @escaping (Error?) -> Void) {
        let completion = PreviewCompletion(handler)
        Task.detached(priority: .userInitiated) { [weak self] in
            do {
                let data = try Data(contentsOf: url, options: .mappedIfSafe)
                guard let source = String(data: data, encoding: .utf8) else { throw RenderError.invalidEncoding }
                let result = RenderPipeline().renderSynchronously(.init(source: source, baseURL: url.deletingLastPathComponent(), theme: .system, resourcePolicy: .blocked))
                await MainActor.run { self?.webView.loadHTMLString(result.html, baseURL: nil); completion.call(nil) }
            } catch { await MainActor.run { completion.call(error) } }
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let css = [ResourceLoader.text(named: "highlight-light", extension: "min.css"), ResourceLoader.text(named: "highlight-dark", extension: "min.css"), ResourceLoader.text(named: "katex", extension: "min.css")].compactMap { $0 }.joined(separator: "\n")
        if !css.isEmpty, let data = try? JSONEncoder().encode(css), let quoted = String(data: data, encoding: .utf8) {
            webView.evaluateJavaScript("document.head.insertAdjacentHTML('beforeend','<style>'+\(quoted)+'</style>')")
        }
        let scripts = [ResourceLoader.text(named: "highlight.min"), ResourceLoader.text(named: "katex.min"), ResourceLoader.text(named: "mermaid.min"), ResourceLoader.text(named: "Enhancements")].compactMap { $0 }.joined(separator: "\n")
        if !scripts.isEmpty { webView.evaluateJavaScript(scripts) }
    }
}

private final class PreviewCompletion: @unchecked Sendable {
    private let handler: (Error?) -> Void
    init(_ handler: @escaping (Error?) -> Void) { self.handler = handler }
    func call(_ error: Error?) { handler(error) }
}
