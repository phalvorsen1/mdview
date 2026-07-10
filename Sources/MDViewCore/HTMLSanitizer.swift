import Foundation

public enum HTMLSanitizer {
    private static let dangerousBlocks = try! NSRegularExpression(
        pattern: #"(?is)<\s*(script|iframe|object|embed|form|textarea|select|meta|link|base)[^>]*>.*?<\s*/\s*\1\s*>|<\s*(script|iframe|object|embed|form|textarea|select|meta|link|base)\b[^>]*?/?>"#
    )
    private static let eventAttributes = try! NSRegularExpression(pattern: #"(?i)\s+on[a-z]+\s*=\s*(?:\"[^\"]*\"|'[^']*'|[^\s>]+)"#)
    private static let unsafeURLs = try! NSRegularExpression(pattern: #"(?i)(href|src)\s*=\s*([\"'])\s*(javascript:|data:text/html)[^\"']*\2"#)
    private static let inlineStyles = try! NSRegularExpression(pattern: #"(?i)\s+style\s*=\s*(?:\"[^\"]*\"|'[^']*')"#)

    public static func sanitize(_ html: String) -> String {
        var value = replace(dangerousBlocks, in: html, with: "")
        value = replace(eventAttributes, in: value, with: "")
        value = replace(unsafeURLs, in: value, with: "$1=\"#blocked\"")
        value = replace(inlineStyles, in: value, with: "")
        return value
    }

    public static func sanitizeCustomCSS(_ css: String) -> String? {
        let lowered = css.lowercased()
        guard !lowered.contains("@import"), !lowered.contains("url("), !lowered.contains("expression("), !lowered.contains("javascript:") else {
            return nil
        }
        return css
    }

    private static func replace(_ regex: NSRegularExpression, in value: String, with template: String) -> String {
        regex.stringByReplacingMatches(in: value, range: NSRange(value.startIndex..., in: value), withTemplate: template)
    }
}
