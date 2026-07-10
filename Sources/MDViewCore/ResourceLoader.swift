import Foundation

private final class BundleMarker {}

public enum ResourceLoader {
    public static let bundle = Bundle(for: BundleMarker.self)

    public static func text(named name: String, extension fileExtension: String = "js") -> String? {
        guard let url = bundle.url(forResource: name, withExtension: fileExtension) else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }
}

