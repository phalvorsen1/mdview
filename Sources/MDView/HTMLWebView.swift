import AppKit
import SwiftUI
@preconcurrency import WebKit
import MDViewCore

struct HTMLWebView: NSViewRepresentable {
    let result: RenderResult
    let baseURL: URL?
    @ObservedObject var commands: WebCommandCenter
    let onFindStatus: (String, Int, Int) -> Void
    let onOpenLocalFile: (URL) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(baseURL: baseURL, onFindStatus: onFindStatus, onOpenLocalFile: onOpenLocalFile) }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.userContentController.add(context.coordinator, name: "mdview")
        configuration.setURLSchemeHandler(context.coordinator.resourceHandler, forURLScheme: "mdview-resource")
        configuration.setURLSchemeHandler(context.coordinator.remoteHandler, forURLScheme: "mdview-remote")
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.setValue(false, forKey: "drawsBackground")
        context.coordinator.webView = view
        context.coordinator.load(result: result)
        return view
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.baseURL = baseURL
        context.coordinator.onFindStatus = onFindStatus
        context.coordinator.onOpenLocalFile = onOpenLocalFile
        if context.coordinator.lastHTML != result.html { context.coordinator.load(result: result) }
        if context.coordinator.lastCommandSerial != commands.serial {
            context.coordinator.lastCommandSerial = commands.serial
            if let command = commands.command { context.coordinator.perform(command) }
        }
    }

    static func dismantleNSView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "mdview")
        webView.stopLoading()
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        weak var webView: WKWebView?
        var baseURL: URL?
        var lastHTML = ""
        var lastCommandSerial = -1
        var scrollState: Any?
        var onFindStatus: (String, Int, Int) -> Void
        var onOpenLocalFile: (URL) -> Void
        let resourceHandler = ResourceSchemeHandler(remote: false)
        let remoteHandler = ResourceSchemeHandler(remote: true)

        init(baseURL: URL?, onFindStatus: @escaping (String, Int, Int) -> Void, onOpenLocalFile: @escaping (URL) -> Void) {
            self.baseURL = baseURL
            self.onFindStatus = onFindStatus
            self.onOpenLocalFile = onOpenLocalFile
        }

        func load(result: RenderResult) {
            guard let webView else { return }
            let apply = { [weak self] in
                self?.lastHTML = result.html
                webView.loadHTMLString(result.html, baseURL: nil)
            }
            if lastHTML.isEmpty { apply() }
            else { webView.evaluateJavaScript("window.mdview?.scrollState()") { [weak self] state, _ in self?.scrollState = state; apply() } }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            let css = [ResourceLoader.text(named: "highlight-light", extension: "min.css"), ResourceLoader.text(named: "highlight-dark", extension: "min.css"), ResourceLoader.text(named: "katex", extension: "min.css")].compactMap { $0 }.joined(separator: "\n")
            if !css.isEmpty { webView.evaluateJavaScript("document.head.insertAdjacentHTML('beforeend','<style>'+\(css.jsQuoted)+'</style>')") }
            let scripts = [
                ResourceLoader.text(named: "highlight.min"),
                ResourceLoader.text(named: "katex.min"),
                ResourceLoader.text(named: "mermaid.min"),
                ResourceLoader.text(named: "Enhancements")
            ].compactMap { $0 }.joined(separator: "\n")
            if !scripts.isEmpty { webView.evaluateJavaScript(scripts) }
            if let scrollState, let data = try? JSONSerialization.data(withJSONObject: scrollState), let json = String(data: data, encoding: .utf8) {
                webView.evaluateJavaScript("window.mdview?.restoreScroll(\(json))")
            }
        }

        func perform(_ command: WebCommand) {
            guard let webView else { return }
            switch command {
            case let .scrollTo(id): webView.evaluateJavaScript("window.mdview?.scrollToID(\(id.jsQuoted))")
            case let .find(query): webView.evaluateJavaScript("window.mdview?.find(\(query.jsQuoted))")
            case .findNext: webView.evaluateJavaScript("window.mdview?.findNext()")
            case .findPrevious: webView.evaluateJavaScript("window.mdview?.findPrevious()")
            case .printDocument: printDocument(webView)
            case let .exportPDF(url):
                webView.createPDF(configuration: .init()) { result in if case let .success(data) = result { try? data.write(to: url, options: .atomic) } }
            case .requestSelection: break
            }
        }

        private func printDocument(_ webView: WKWebView) {
            let printInfo = NSPrintInfo.shared.copy() as? NSPrintInfo ?? NSPrintInfo()
            printInfo.horizontalPagination = .fit
            printInfo.verticalPagination = .automatic
            printInfo.isHorizontallyCentered = true
            printInfo.isVerticallyCentered = false
            printInfo.topMargin = 54
            printInfo.bottomMargin = 54
            printInfo.leftMargin = 54
            printInfo.rightMargin = 54

            let operation = webView.printOperation(with: printInfo)
            operation.showsPrintPanel = true
            operation.showsProgressPanel = true
            operation.jobTitle = webView.window?.title ?? "MDView Document"
            operation.run()
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
            if type == "findStatus" {
                let query = body["query"] as? String ?? ""
                onFindStatus(query, Self.integerValue(body["current"]), Self.integerValue(body["count"]))
                return
            }
            guard let value = body["value"] as? String else { return }
            if type == "copy" { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(value, forType: .string); return }
            guard type == "open" else { return }
            if value.hasPrefix("http://") || value.hasPrefix("https://") { if let url = URL(string: value) { NSWorkspace.shared.open(url) }; return }
            if value.hasPrefix("#") { webView?.evaluateJavaScript("window.mdview?.scrollToID(\(String(value.dropFirst()).jsQuoted))"); return }
            if let url = URL(string: value, relativeTo: baseURL)?.standardizedFileURL { onOpenLocalFile(url) }
        }

        private static func integerValue(_ value: Any?) -> Int {
            if let value = value as? Int { return value }
            if let value = value as? Double { return Int(value) }
            if let value = value as? NSNumber { return value.intValue }
            return 0
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            if navigationAction.navigationType == .linkActivated { decisionHandler(.cancel) } else { decisionHandler(.allow) }
        }
    }
}

final class ResourceSchemeHandler: NSObject, WKURLSchemeHandler, @unchecked Sendable {
    private let remote: Bool
    init(remote: Bool) { self.remote = remote }

    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        guard let requestURL = urlSchemeTask.request.url else { urlSchemeTask.didFailWithError(URLError(.badURL)); return }
        let components = URLComponents(url: requestURL, resolvingAgainstBaseURL: false)
        let key = remote ? "url" : (requestURL.host == "bundle" ? "name" : "path")
        guard let encoded = components?.queryItems?.first(where: { $0.name == key })?.value,
              let target = remote ? URL(string: encoded) : Self.localURL(value: encoded, bundleResource: requestURL.host == "bundle"),
              (!remote || target.scheme == "https") else { urlSchemeTask.didFailWithError(URLError(.unsupportedURL)); return }
        if remote {
            let task = SendableSchemeTask(urlSchemeTask)
            let configuration = URLSessionConfiguration.ephemeral
            configuration.httpCookieStorage = nil; configuration.urlCache = nil; configuration.timeoutIntervalForResource = 20
            URLSession(configuration: configuration).dataTask(with: target) { data, response, error in
                if let error { task.value.didFailWithError(error); return }
                guard let data, let response else { task.value.didFailWithError(URLError(.badServerResponse)); return }
                task.value.didReceive(response); task.value.didReceive(data); task.value.didFinish()
            }.resume()
        } else {
            do {
                let data = try Data(contentsOf: target, options: .mappedIfSafe)
                let response = URLResponse(url: requestURL, mimeType: Self.mimeType(for: target), expectedContentLength: data.count, textEncodingName: nil)
                urlSchemeTask.didReceive(response); urlSchemeTask.didReceive(data); urlSchemeTask.didFinish()
            } catch { urlSchemeTask.didFailWithError(error) }
        }
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {}
    private static func localURL(value: String, bundleResource: Bool) -> URL? {
        guard bundleResource else { return URL(fileURLWithPath: value) }
        let path = value as NSString
        return ResourceLoader.bundle.url(forResource: path.lastPathComponent, withExtension: nil, subdirectory: path.deletingLastPathComponent.isEmpty ? nil : path.deletingLastPathComponent)
    }
    private static func mimeType(for url: URL) -> String { switch url.pathExtension.lowercased() { case "png": "image/png"; case "jpg", "jpeg": "image/jpeg"; case "gif": "image/gif"; case "svg": "image/svg+xml"; case "webp": "image/webp"; case "mp4": "video/mp4"; default: "application/octet-stream" } }
}

private final class SendableSchemeTask: @unchecked Sendable {
    let value: any WKURLSchemeTask
    init(_ value: any WKURLSchemeTask) { self.value = value }
}

private extension String {
    var jsQuoted: String { String(data: try! JSONEncoder().encode(self), encoding: .utf8)! }
}
