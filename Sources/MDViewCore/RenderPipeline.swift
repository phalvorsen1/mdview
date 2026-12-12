import Foundation
import Markdown

public struct RenderPipeline: Sendable {
    public static let maximumSourceBytes = 50 * 1_024 * 1_024

    public init() {}

    public func render(_ request: RenderRequest) async throws -> RenderResult {
        let byteCount = request.source.utf8.count
        guard byteCount <= Self.maximumSourceBytes else { throw RenderError.documentTooLarge(byteCount) }
        return try await Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            return RenderPipeline().renderSynchronously(request)
        }.value
    }

    public func renderSynchronously(_ request: RenderRequest) -> RenderResult {
        _ = Markdown.Document(parsing: request.source, options: [.parseBlockDirectives, .parseSymbolLinks])
        var renderer = LineRenderer(request: request)
        // User-authored markup is sanitized before it enters the trusted shell so
        // MDView's own navigation and accessibility script remains available.
        let body = HTMLSanitizer.sanitize(renderer.render())
        var css = ThemeCSS.css(for: request.theme, textScale: request.textScale, readingWidth: request.readingWidth)
        if let customCSS = request.customCSS.flatMap(HTMLSanitizer.sanitizeCustomCSS) {
            css += "\n/* User stylesheet (network-free) */\n" + customCSS
        }
        let html = Self.documentHTML(body: body, css: css)
        let words = request.source.split(whereSeparator: { $0.isWhitespace || $0.isPunctuation }).count
        let statistics = DocumentStatistics(
            words: words,
            characters: request.source.count,
            lines: max(1, request.source.components(separatedBy: .newlines).count),
            readingMinutes: max(1, Int(ceil(Double(words) / 225)))
        )
        return RenderResult(
            html: html,
            outline: renderer.outline,
            statistics: statistics,
            links: renderer.links,
            modules: renderer.modules,
            plainText: renderer.plainText
        )
    }

    private static func documentHTML(body: String, css: String) -> String {
        """
        <!doctype html><html><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width,initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src mdview-resource: mdview-remote: data:; media-src mdview-resource: mdview-remote:; style-src 'unsafe-inline'; script-src 'unsafe-inline' mdview-resource:; font-src mdview-resource: data:; connect-src 'none'; frame-src 'none'; object-src 'none'; base-uri 'none'; form-action 'none'">
        <style>\(css)
        mark.mdview-find-match { background: color-mix(in srgb, #ffd60a 55%, transparent); color: inherit; border-radius: 0.18em; box-shadow: 0 0 0 0.08em color-mix(in srgb, #ffd60a 30%, transparent); }
        mark.mdview-find-current { background: color-mix(in srgb, #ff9f0a 72%, transparent); box-shadow: 0 0 0 0.12em color-mix(in srgb, #ff9f0a 42%, transparent); }
        </style></head><body><main id="document" role="document">\(body)</main>
        <script>
        const mdviewFindState = { query: '', marks: [], index: -1 };
        function mdviewPostFindStatus(){
          window.webkit?.messageHandlers?.mdview?.postMessage({type:'findStatus',query:mdviewFindState.query,current:mdviewFindState.marks.length ? mdviewFindState.index + 1 : 0,count:mdviewFindState.marks.length});
        }
        function mdviewClearFind(){
          for (const mark of [...document.querySelectorAll('mark.mdview-find-match')]) {
            mark.replaceWith(document.createTextNode(mark.textContent || ''));
          }
          document.getElementById('document')?.normalize();
          mdviewFindState.marks = [];
          mdviewFindState.index = -1;
        }
        function mdviewTextNodes(){
          const root = document.getElementById('document');
          if (!root) return [];
          const nodes = [];
          const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT, {
            acceptNode(node) {
              const parent = node.parentElement;
              if (!parent || !node.nodeValue || !node.nodeValue.trim()) return NodeFilter.FILTER_REJECT;
              if (parent.closest('script, style, textarea, svg, mark.mdview-find-match')) return NodeFilter.FILTER_REJECT;
              return NodeFilter.FILTER_ACCEPT;
            }
          });
          while (walker.nextNode()) nodes.push(walker.currentNode);
          return nodes;
        }
        function mdviewSelectFindMatch(index){
          if (!mdviewFindState.marks.length) { mdviewPostFindStatus(); return; }
          mdviewFindState.index = ((index % mdviewFindState.marks.length) + mdviewFindState.marks.length) % mdviewFindState.marks.length;
          mdviewFindState.marks.forEach(mark => mark.classList.remove('mdview-find-current'));
          const active = mdviewFindState.marks[mdviewFindState.index];
          active.classList.add('mdview-find-current');
          active.scrollIntoView({block:'center', inline:'nearest', behavior:'smooth'});
          mdviewPostFindStatus();
        }
        function mdviewFind(query){
          mdviewClearFind();
          mdviewFindState.query = query || '';
          const needle = mdviewFindState.query.toLocaleLowerCase();
          if (!needle) { mdviewPostFindStatus(); return; }
          for (const node of mdviewTextNodes()) {
            const text = node.nodeValue || '';
            const lower = text.toLocaleLowerCase();
            let cursor = 0;
            let match = lower.indexOf(needle, cursor);
            if (match === -1) continue;
            const fragment = document.createDocumentFragment();
            while (match !== -1) {
              if (match > cursor) fragment.append(document.createTextNode(text.slice(cursor, match)));
              const mark = document.createElement('mark');
              mark.className = 'mdview-find-match';
              mark.textContent = text.slice(match, match + needle.length);
              fragment.append(mark);
              cursor = match + needle.length;
              match = lower.indexOf(needle, cursor);
            }
            if (cursor < text.length) fragment.append(document.createTextNode(text.slice(cursor)));
            node.parentNode?.replaceChild(fragment, node);
          }
          mdviewFindState.marks = [...document.querySelectorAll('mark.mdview-find-match')];
          mdviewSelectFindMatch(0);
        }
        document.addEventListener('click', event => {
          const button = event.target.closest('.copy-code');
          if (button) { const code = button.parentElement.querySelector('code').textContent; window.webkit?.messageHandlers?.mdview?.postMessage({type:'copy',value:code}); }
          const anchor = event.target.closest('a');
          if (anchor && !anchor.href.startsWith('#')) { event.preventDefault(); window.webkit?.messageHandlers?.mdview?.postMessage({type:'open',value:anchor.getAttribute('href')}); }
        });
        window.mdview = {
          scrollToID(id){ document.getElementById(id)?.scrollIntoView({block:'start'}); },
          find(query){ mdviewFind(query); },
          findNext(){ if(mdviewFindState.marks.length) mdviewSelectFindMatch(mdviewFindState.index + 1); else mdviewPostFindStatus(); },
          findPrevious(){ if(mdviewFindState.marks.length) mdviewSelectFindMatch(mdviewFindState.index - 1); else mdviewPostFindStatus(); },
          scrollState(){ const elements=[...document.querySelectorAll('h1,h2,h3,h4,h5,h6')]; let active=elements[0]?.id||''; for(const e of elements){if(e.getBoundingClientRect().top<100) active=e.id;} return {id:active,y:window.scrollY}; },
          restoreScroll(state){ if(state?.id && document.getElementById(state.id)) document.getElementById(state.id).scrollIntoView(); else if(state) window.scrollTo(0,state.y||0); },
          selection(){ return window.getSelection()?.toString()||''; }
        };
        </script></body></html>
        """
    }
}

private struct LineRenderer {
    let request: RenderRequest
    let lines: [String]
    var index = 0
    var outline: [OutlineItem] = []
    var links: [DocumentLink] = []
    var modules: EnhancementModules = []
    var plainText = ""
    private var slugCounts: [String: Int] = [:]
    private var usedSlugs: Set<String> = []
    private var footnotes: [String: String] = [:]

    init(request: RenderRequest) {
        self.request = request
        self.lines = request.source.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
    }

    mutating func render() -> String {
        var output: [String] = []
        if request.dialect.frontMatter, lines.first?.trimmingCharacters(in: .whitespaces) == "---" {
            index = 1
            while index < lines.count, lines[index].trimmingCharacters(in: .whitespaces) != "---" {
                index += 1
            }
            if index < lines.count { index += 1 }
        }

        while index < lines.count {
            if lines[index].trimmingCharacters(in: .whitespaces).isEmpty { index += 1; continue }
            if captureFootnote() { continue }
            if let block = fencedCode() { output.append(block); continue }
            if let block = heading() { output.append(block); continue }
            if let block = table() { output.append(block); continue }
            if let block = list() { output.append(block); continue }
            if let block = blockquote() { output.append(block); continue }
            if let block = definitionList() { output.append(block); continue }
            let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
            if trimmed.range(of: #"^(?:-{3,}|\*{3,}|_{3,})$"#, options: .regularExpression) != nil {
                output.append("<hr>"); index += 1; continue
            }
            output.append(paragraph())
        }

        if !footnotes.isEmpty {
            let rows = footnotes.keys.sorted().map { key in
                "<li id=\"fn-\(escapeAttribute(key))\">\(inline(footnotes[key] ?? "")) <a href=\"#fnref-\(escapeAttribute(key))\" aria-label=\"Back to reference\">↩</a></li>"
            }.joined()
            output.append("<section class=\"footnotes\" aria-label=\"Footnotes\"><hr><ol>\(rows)</ol></section>")
        }
        return output.joined(separator: "\n")
    }

    private mutating func captureFootnote() -> Bool {
        guard request.dialect.footnotes else { return false }
        let pattern = #"^\[\^([^\]]+)\]:\s*(.*)$"#
        guard let captures = lines[index].captures(pattern), captures.count == 2 else { return false }
        footnotes[captures[0]] = captures[1]
        index += 1
        return true
    }

    private mutating func fencedCode() -> String? {
        let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") else { return nil }
        let marker = String(trimmed.prefix(3))
        let language = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
        index += 1
        var content: [String] = []
        while index < lines.count, !lines[index].trimmingCharacters(in: .whitespaces).hasPrefix(marker) {
            content.append(lines[index]); index += 1
        }
        if index < lines.count { index += 1 }
        let source = content.joined(separator: "\n")
        plainText += source + "\n"
        if request.dialect.mermaid, language.lowercased() == "mermaid" {
            modules.insert(.mermaid)
            return "<div class=\"mermaid\" data-source=\"\(escapeAttribute(source))\"><pre><code>\(escape(source))</code></pre></div>"
        }
        if request.dialect.math, ["math", "latex", "tex"].contains(language.lowercased()) {
            modules.insert(.math)
            return "<div class=\"math-display\" data-tex=\"\(escapeAttribute(source))\">\(escape(source))</div>"
        }
        modules.insert(.syntaxHighlighting)
        let languageClass = language.isEmpty ? "" : " language-\(escapeAttribute(language))"
        return "<pre><span class=\"code-language\">\(escape(language.isEmpty ? "code" : language))</span><button class=\"copy-code\" aria-label=\"Copy code\">Copy</button><code class=\"\(languageClass)\">\(escape(source))</code></pre>"
    }

    private mutating func heading() -> String? {
        guard let captures = lines[index].captures(#"^(#{1,6})\s+(.+?)\s*#*$"#), captures.count == 2 else { return nil }
        let level = captures[0].count
        let title = stripInline(captures[1])
        let id = uniqueSlug(title)
        outline.append(.init(id: id, title: title, level: level, line: index + 1))
        plainText += title + "\n"
        index += 1
        return "<h\(level) id=\"\(escapeAttribute(id))\">\(inline(captures[1]))</h\(level)>"
    }

    private mutating func table() -> String? {
        guard index + 1 < lines.count, lines[index].contains("|"), lines[index + 1].range(of: #"^\s*\|?\s*:?-{3,}"#, options: .regularExpression) != nil else { return nil }
        let header = splitTableRow(lines[index])
        index += 2
        var rows: [[String]] = []
        while index < lines.count, lines[index].contains("|"), !lines[index].trimmingCharacters(in: .whitespaces).isEmpty {
            rows.append(splitTableRow(lines[index])); index += 1
        }
        let head = header.map { "<th>\(inline($0))</th>" }.joined()
        let body = rows.map { row in "<tr>" + row.map { "<td>\(inline($0))</td>" }.joined() + "</tr>" }.joined()
        return "<div class=\"table-wrap\"><table><thead><tr>\(head)</tr></thead><tbody>\(body)</tbody></table></div>"
    }

    private mutating func list() -> String? {
        let line = lines[index]
        let unordered = line.captures(#"^\s*[-+*]\s+(.+)$"#)
        let ordered = line.captures(#"^\s*\d+[.)]\s+(.+)$"#)
        guard unordered != nil || ordered != nil else { return nil }
        let tag = unordered != nil ? "ul" : "ol"
        var items: [String] = []
        while index < lines.count {
            let captures = lines[index].captures(unordered != nil ? #"^\s*[-+*]\s+(.+)$"# : #"^\s*\d+[.)]\s+(.+)$"#)
            guard let value = captures?.first else { break }
            var content = value
            var taskPrefix = ""
            var itemClass = ""
            if let task = content.captures(#"^\[([ xX])\]\s+(.+)$"#), task.count == 2 {
                taskPrefix = "<input type=\"checkbox\" disabled \(task[0].lowercased() == "x" ? "checked" : "") aria-label=\"Task\"> "
                content = task[1]; itemClass = " class=\"task\""
            }
            items.append("<li\(itemClass)>\(taskPrefix)\(inline(content))</li>")
            plainText += stripInline(content) + "\n"
            index += 1
        }
        return "<\(tag)>\(items.joined())</\(tag)>"
    }

    private mutating func blockquote() -> String? {
        guard lines[index].trimmingCharacters(in: .whitespaces).hasPrefix(">") else { return nil }
        var quoted: [String] = []
        while index < lines.count, lines[index].trimmingCharacters(in: .whitespaces).hasPrefix(">") {
            var value = lines[index].trimmingCharacters(in: .whitespaces)
            value.removeFirst()
            quoted.append(value.trimmingCharacters(in: .whitespaces)); index += 1
        }
        if request.dialect.callouts, let callout = quoted.first?.captures(#"^\[!([A-Za-z]+)\][+-]?\s*(.*)$"#), callout.count == 2 {
            let title = callout[1].isEmpty ? callout[0] : callout[1]
            let rest = ([String(callout[1].isEmpty ? "" : callout[1])] + Array(quoted.dropFirst())).filter { !$0.isEmpty }.joined(separator: " ")
            return "<aside class=\"callout callout-\(escapeAttribute(callout[0].lowercased()))\"><div class=\"callout-title\">\(escape(title))</div><div>\(inline(rest))</div></aside>"
        }
        return "<blockquote>\(quoted.map { "<p>\(inline($0))</p>" }.joined())</blockquote>"
    }

    private mutating func definitionList() -> String? {
        guard index + 1 < lines.count, lines[index + 1].trimmingCharacters(in: .whitespaces).hasPrefix(": ") else { return nil }
        let term = lines[index]
        index += 1
        var definitions: [String] = []
        while index < lines.count, lines[index].trimmingCharacters(in: .whitespaces).hasPrefix(": ") {
            definitions.append(String(lines[index].trimmingCharacters(in: .whitespaces).dropFirst(2))); index += 1
        }
        return "<dl><dt>\(inline(term))</dt>\(definitions.map { "<dd>\(inline($0))</dd>" }.joined())</dl>"
    }

    private mutating func paragraph() -> String {
        var values: [String] = []
        while index < lines.count {
            let value = lines[index]
            if value.trimmingCharacters(in: .whitespaces).isEmpty { break }
            if !values.isEmpty, isBlockStart(value, next: index + 1 < lines.count ? lines[index + 1] : nil) { break }
            values.append(value); index += 1
        }
        let joined = values.joined(separator: "\n")
        plainText += stripInline(joined) + "\n"
        return "<p>\(inline(joined).replacingOccurrences(of: "\n", with: "<br>"))</p>"
    }

    private func isBlockStart(_ line: String, next: String?) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed.hasPrefix("#") || trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") || trimmed.hasPrefix(">") || line.captures(#"^\s*[-+*]\s+"#) != nil || line.captures(#"^\s*\d+[.)]\s+"#) != nil || (line.contains("|") && next?.contains("---") == true)
    }

    private mutating func inline(_ source: String) -> String {
        var value = escape(source)
        var tokens: [String: String] = [:]
        value = tokenize(#"`([^`]+)`"#, in: value, tokens: &tokens) { "<code>\($0)</code>" }
        value = tokenize(#"!\[([^\]]*)\]\(([^)]+)\)"#, in: value, tokens: &tokens) { groups in
            let alt = groups[safe: 0] ?? ""
            let destination = decodeEntities(groups[safe: 1] ?? "")
            let resolved = resolvedResource(destination)
            return "<img src=\"\(escapeAttribute(resolved))\" alt=\"\(escapeAttribute(decodeEntities(alt)))\" loading=\"lazy\">"
        }
        value = tokenize(#"\[([^\]]+)\]\(([^)]+)\)"#, in: value, tokens: &tokens) { groups in
            let label = decodeEntities(groups[safe: 0] ?? "")
            let destination = decodeEntities(groups[safe: 1] ?? "")
            links.append(.init(label: label, destination: destination, isWikiLink: false))
            return "<a href=\"\(escapeAttribute(destination))\">\(escape(label))</a>"
        }
        if request.dialect.wikiLinks {
            value = tokenize(#"\[\[([^\]|]+)(?:\|([^\]]+))?\]\]"#, in: value, tokens: &tokens) { groups in
                let destination = decodeEntities(groups[safe: 0] ?? "")
                let label = decodeEntities(groups[safe: 1]?.isEmpty == false ? groups[1] : groups[0])
                links.append(.init(label: label, destination: destination, isWikiLink: true))
                return "<a class=\"wikilink\" href=\"\(escapeAttribute(destination)).md\">\(escape(label))</a>"
            }
        }
        if request.dialect.math {
            value = tokenize(#"(?<!\\)\$([^$\n]+)\$"#, in: value, tokens: &tokens) { groups in
                modules.insert(.math)
                let tex = decodeEntities(groups.first ?? "")
                return "<span class=\"math-inline\" data-tex=\"\(escapeAttribute(tex))\">\(escape(tex))</span>"
            }
        }
        value = replacing(#"\*\*([^*]+)\*\*|__([^_]+)__"#, in: value, template: "<strong>$1$2</strong>")
        value = replacing(#"~~([^~]+)~~"#, in: value, template: "<del>$1</del>")
        value = replacing(#"==([^=]+)=="#, in: value, template: "<mark>$1</mark>")
        value = replacing(#"(?<!\*)\*([^*\n]+)\*(?!\*)|(?<!_)_([^_\n]+)_(?!_)"#, in: value, template: "<em>$1$2</em>")
        if request.dialect.criticMarkup {
            value = replacing(#"\{\+\+(.+?)\+\+\}"#, in: value, template: "<ins>$1</ins>")
            value = replacing(#"\{--(.+?)--\}"#, in: value, template: "<del>$1</del>")
        }
        if request.dialect.footnotes {
            value = replacing(#"\[\^([^\]]+)\]"#, in: value, template: "<sup id=\"fnref-$1\"><a href=\"#fn-$1\">$1</a></sup>")
        }
        for (key, token) in tokens { value = value.replacingOccurrences(of: key, with: token) }
        return value
    }

    private func resolvedResource(_ destination: String) -> String {
        guard let url = URL(string: destination, relativeTo: request.baseURL)?.absoluteURL else { return "#blocked" }
        if url.isFileURL {
            return request.resourcePolicy.permits(url) ? "mdview-resource://local?path=\(url.path.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")" : "#blocked-local"
        }
        return request.resourcePolicy.permits(url) ? "mdview-remote://fetch?url=\(url.absoluteString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")" : "#blocked-remote"
    }

    private mutating func uniqueSlug(_ title: String) -> String {
        let base = title.lowercased().folding(options: .diacriticInsensitive, locale: .current)
            .replacingOccurrences(of: #"[^a-z0-9\s-]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"[\s-]+"#, with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        let safe = base.isEmpty ? "section" : base
        var count = slugCounts[safe, default: 0]
        var candidate = count == 0 ? safe : "\(safe)-\(count)"
        // A literal heading such as "Same-1" can occupy a duplicate's suffix.
        while usedSlugs.contains(candidate) {
            count += 1
            candidate = "\(safe)-\(count)"
        }
        slugCounts[safe] = count + 1
        usedSlugs.insert(candidate)
        return candidate
    }

    private func splitTableRow(_ value: String) -> [String] {
        value.trimmingCharacters(in: CharacterSet(charactersIn: " |"))
            .split(separator: "|", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private func stripInline(_ value: String) -> String {
        value.replacingOccurrences(of: #"[*_~=`#\[\]{}]"#, with: "", options: .regularExpression)
    }
}

private func escape(_ value: String) -> String {
    value.replacingOccurrences(of: "&", with: "&amp;")
        .replacingOccurrences(of: "<", with: "&lt;")
        .replacingOccurrences(of: ">", with: "&gt;")
        .replacingOccurrences(of: "\"", with: "&quot;")
}

private func escapeAttribute(_ value: String) -> String { escape(value).replacingOccurrences(of: "'", with: "&#39;") }
private func decodeEntities(_ value: String) -> String { value.replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&quot;", with: "\"") }

private func replacing(_ pattern: String, in value: String, template: String) -> String {
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return value }
    return regex.stringByReplacingMatches(in: value, range: NSRange(value.startIndex..., in: value), withTemplate: template)
}

private func tokenize(_ pattern: String, in value: String, tokens: inout [String: String], transform: ([String]) -> String) -> String {
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return value }
    var output = value
    let matches = regex.matches(in: value, range: NSRange(value.startIndex..., in: value)).reversed()
    for match in matches {
        guard let range = Range(match.range, in: value) else { continue }
        var groups: [String] = []
        if match.numberOfRanges > 1 {
            for i in 1..<match.numberOfRanges {
                if let groupRange = Range(match.range(at: i), in: value) { groups.append(String(value[groupRange])) } else { groups.append("") }
            }
        }
        let key = "MDVIEWTOKEN\(UUID().uuidString.replacingOccurrences(of: "-", with: ""))"
        tokens[key] = transform(groups)
        output.replaceSubrange(range, with: key)
    }
    return output
}

private extension String {
    func captures(_ pattern: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern), let match = regex.firstMatch(in: self, range: NSRange(startIndex..., in: self)) else { return nil }
        var values: [String] = []
        for index in 1..<match.numberOfRanges {
            if let range = Range(match.range(at: index), in: self) { values.append(String(self[range])) } else { values.append("") }
        }
        return values
    }
}

private extension Collection {
    subscript(safe index: Index) -> Element? { indices.contains(index) ? self[index] : nil }
}
