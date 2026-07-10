import Foundation

public enum ReadingAction: String, CaseIterable, Sendable, Identifiable {
    case summarize, explainSelection, extractActions, askDocument
    public var id: String { rawValue }
}

public protocol ReadingAssistant: Sendable {
    func availability() async -> Bool
    func respond(action: ReadingAction, document: String, selection: String?, question: String?) async throws -> String
}

public enum ReadingAssistantError: LocalizedError {
    case unavailable
    case emptySelection
    public var errorDescription: String? {
        switch self {
        case .unavailable: "Apple Intelligence is not available on this Mac."
        case .emptySelection: "Select text to explain first."
        }
    }
}

#if canImport(FoundationModels)
import FoundationModels

public actor SystemReadingAssistant: ReadingAssistant {
    public init() {}

    public func availability() -> Bool {
        switch SystemLanguageModel.default.availability {
        case .available: true
        default: false
        }
    }

    public func respond(action: ReadingAction, document: String, selection: String?, question: String?) async throws -> String {
        guard await availability() else { throw ReadingAssistantError.unavailable }
        let chunks = Self.relevantChunks(document: document, query: question ?? selection ?? "", limit: action == .summarize ? 8 : 5)
        let instructions = """
        You are MDView's private on-device reading assistant. Answer only from the supplied Markdown excerpts. Be concise, preserve technical precision, and cite supporting headings in square brackets. If the document does not support an answer, say so. Never claim to have accessed the network.
        """
        let task: String
        switch action {
        case .summarize: task = "Summarize the document with a short overview and its most important points."
        case .explainSelection:
            guard let selection, !selection.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ReadingAssistantError.emptySelection }
            task = "Explain this selected passage in clear language:\n\(selection)"
        case .extractActions: task = "Extract concrete action items. Return a Markdown task list and omit speculative tasks."
        case .askDocument: task = "Answer this question: \(question ?? "")"
        }
        let context = chunks.map { "[\($0.heading)]\n\($0.text)" }.joined(separator: "\n\n")
        let session = LanguageModelSession(instructions: instructions)
        let response = try await session.respond(to: "\(task)\n\nDOCUMENT EXCERPTS:\n\(context)")
        return response.content
    }

    private static func relevantChunks(document: String, query: String, limit: Int) -> [(heading: String, text: String)] {
        var chunks: [(heading: String, text: String)] = []
        var heading = "Document"
        var body: [String] = []
        for line in document.components(separatedBy: .newlines) {
            if line.hasPrefix("#") {
                if !body.isEmpty { chunks.append((heading, body.joined(separator: "\n"))); body.removeAll(keepingCapacity: true) }
                heading = line.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
            } else { body.append(line) }
        }
        if !body.isEmpty { chunks.append((heading, body.joined(separator: "\n"))) }
        let terms = Set(query.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init))
        return chunks.sorted { lhs, rhs in
            let left = terms.filter { (lhs.heading + " " + lhs.text).lowercased().contains($0) }.count
            let right = terms.filter { (rhs.heading + " " + rhs.text).lowercased().contains($0) }.count
            return left > right
        }.prefix(limit).map { $0 }
    }
}
#else
public actor SystemReadingAssistant: ReadingAssistant {
    public init() {}
    public func availability() -> Bool { false }
    public func respond(action: ReadingAction, document: String, selection: String?, question: String?) async throws -> String { throw ReadingAssistantError.unavailable }
}
#endif

