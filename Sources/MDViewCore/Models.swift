import Foundation

public enum ResourcePolicy: Sendable, Equatable, Codable {
    case blocked
    case trustedHosts(Set<String>)
    case trustedFolder(URL)

    public func permits(_ url: URL) -> Bool {
        if url.isFileURL {
            guard case let .trustedFolder(folder) = self else { return false }
            return url.standardizedFileURL.path.hasPrefix(folder.standardizedFileURL.path + "/")
        }
        guard url.scheme?.lowercased() == "https" else { return false }
        guard case let .trustedHosts(hosts) = self, let host = url.host?.lowercased() else { return false }
        return hosts.contains(host)
    }
}

public enum ThemeID: String, CaseIterable, Sendable, Codable, Identifiable {
    case system, paper, linen, graphite, midnight, nord, highContrast
    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: "System"
        case .paper: "Paper"
        case .linen: "Linen"
        case .graphite: "Graphite"
        case .midnight: "Midnight"
        case .nord: "Nord"
        case .highContrast: "High Contrast"
        }
    }
}

public struct DialectOptions: Sendable, Equatable, Codable {
    public var frontMatter = true
    public var footnotes = true
    public var math = true
    public var mermaid = true
    public var callouts = true
    public var wikiLinks = true
    public var criticMarkup = true
    public init() {}
}

public struct RenderRequest: Sendable {
    public var source: String
    public var baseURL: URL?
    public var theme: ThemeID
    public var dialect: DialectOptions
    public var resourcePolicy: ResourcePolicy
    public var textScale: Double
    public var readingWidth: Double
    public var customCSS: String?

    public init(
        source: String,
        baseURL: URL? = nil,
        theme: ThemeID = .system,
        dialect: DialectOptions = .init(),
        resourcePolicy: ResourcePolicy = .blocked,
        textScale: Double = 1,
        readingWidth: Double = 760,
        customCSS: String? = nil
    ) {
        self.source = source
        self.baseURL = baseURL
        self.theme = theme
        self.dialect = dialect
        self.resourcePolicy = resourcePolicy
        self.textScale = textScale
        self.readingWidth = readingWidth
        self.customCSS = customCSS
    }
}

public struct OutlineItem: Identifiable, Sendable, Equatable, Codable {
    public let id: String
    public let title: String
    public let level: Int
    public let line: Int
}

public struct DocumentStatistics: Sendable, Equatable, Codable {
    public let words: Int
    public let characters: Int
    public let lines: Int
    public let readingMinutes: Int
}

public struct DocumentLink: Sendable, Equatable, Codable {
    public let label: String
    public let destination: String
    public let isWikiLink: Bool
}

public struct EnhancementModules: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let syntaxHighlighting = Self(rawValue: 1 << 0)
    public static let math = Self(rawValue: 1 << 1)
    public static let mermaid = Self(rawValue: 1 << 2)
}

public struct RenderResult: Sendable {
    public let html: String
    public let outline: [OutlineItem]
    public let statistics: DocumentStatistics
    public let links: [DocumentLink]
    public let modules: EnhancementModules
    public let plainText: String
}

public enum RenderError: LocalizedError {
    case documentTooLarge(Int)
    case invalidEncoding

    public var errorDescription: String? {
        switch self {
        case let .documentTooLarge(bytes): "This document is too large to render safely (\(bytes) bytes)."
        case .invalidEncoding: "The document could not be decoded as text."
        }
    }
}
