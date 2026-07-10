import XCTest
@testable import MDViewCore

final class PerformanceTests: XCTestCase {
    func testHundredKilobyteRenderPerformance() {
        let paragraph = "## Heading\nA paragraph with **strong text**, [a link](https://example.com), and `code`.\n\n"
        let source = String(repeating: paragraph, count: 1_400)
        measure(metrics: [XCTClockMetric(), XCTMemoryMetric()]) {
            _ = RenderPipeline().renderSynchronously(.init(source: source))
        }
    }
}

