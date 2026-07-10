import Foundation
import SwiftUI
import UniformTypeIdentifiers

public extension UTType {
    static let markdownDocument = UTType(importedAs: "net.daringfireball.markdown", conformingTo: .plainText)
}

public struct MarkdownDocument: FileDocument, Sendable {
    public static var readableContentTypes: [UTType] { [.markdownDocument, .plainText] }
    public let source: String

    public init(source: String) { self.source = source }

    public init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw RenderError.invalidEncoding }
        if data.count > 50 * 1_024 * 1_024 { throw RenderError.documentTooLarge(data.count) }
        if let value = String(data: data, encoding: .utf8) {
            source = value
        } else if let value = String(data: data, encoding: .utf16) {
            source = value
        } else if let value = String(data: data, encoding: .isoLatin1) {
            source = value
        } else {
            throw RenderError.invalidEncoding
        }
    }

    public func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(source.utf8))
    }
}

