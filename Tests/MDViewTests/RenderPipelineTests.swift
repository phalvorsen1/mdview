import XCTest
@testable import MDViewCore

final class RenderPipelineTests: XCTestCase {
    func testRendersCoreGFMAndOutline() {
        let source = """
        # Hello

        | Name | Value |
        | --- | ---: |
        | Speed | Fast |

        - [x] Native
        - [ ] Private
        """
        let result = RenderPipeline().renderSynchronously(.init(source: source))
        XCTAssertEqual(result.outline.map(\.title), ["Hello"])
        XCTAssertTrue(result.html.contains("<table>"))
        XCTAssertTrue(result.html.contains("<input type=\"checkbox\" disabled"))
        XCTAssertGreaterThanOrEqual(result.statistics.words, 10)
    }

    func testBroadExtensions() {
        let source = """
        ---
        title: Example
        ---
        > [!NOTE] Local only
        Link to [[Guide|the guide]], ==highlight==, ~~old~~, and $x^2$.

        ```mermaid
        graph TD; A-->B
        ```
        """
        let result = RenderPipeline().renderSynchronously(.init(source: source))
        XCTAssertFalse(result.html.contains("Document metadata"))
        XCTAssertFalse(result.html.contains("title: Example"))
        XCTAssertTrue(result.html.contains("callout-note"))
        XCTAssertTrue(result.html.contains("<mark>highlight</mark>"))
        XCTAssertTrue(result.modules.contains(.math))
        XCTAssertTrue(result.modules.contains(.mermaid))
        XCTAssertEqual(result.links.first?.destination, "Guide")
    }

    func testSanitizerBlocksActiveContent() {
        let malicious = #"<p onclick="steal()">safe</p><script>alert(1)</script><img src="javascript:bad">"#
        let clean = HTMLSanitizer.sanitize(malicious)
        XCTAssertFalse(clean.localizedCaseInsensitiveContains("onclick"))
        XCTAssertFalse(clean.localizedCaseInsensitiveContains("<script"))
        XCTAssertFalse(clean.localizedCaseInsensitiveContains("javascript:"))
        XCTAssertTrue(clean.contains("safe"))
    }

    func testRemoteResourcesAreBlockedByDefault() {
        let result = RenderPipeline().renderSynchronously(.init(source: "![tracking](https://example.com/pixel.png)"))
        XCTAssertTrue(result.html.contains("#blocked-remote"))
        XCTAssertFalse(result.html.contains("src=\"https://"))
    }

    func testDuplicateHeadingSlugsAreStable() {
        let result = RenderPipeline().renderSynchronously(.init(source: "# Same\n# Same"))
        XCTAssertEqual(result.outline.map(\.id), ["same", "same-1"])
    }

    func testCSSSanitization() {
        XCTAssertNotNil(HTMLSanitizer.sanitizeCustomCSS("p { color: red; }"))
        XCTAssertNil(HTMLSanitizer.sanitizeCustomCSS("@import url(https://evil.example/x.css);"))
    }

    func testTrustedShellScriptSurvivesBodySanitization() {
        let result = RenderPipeline().renderSynchronously(.init(source: "# Safe\n\n<script>alert('no')</script>"))
        XCTAssertTrue(result.html.contains("window.mdview ="))
        XCTAssertFalse(result.html.contains("<script>alert('no')</script>"))
    }

    func testTrustedCodeControlsSurviveSanitization() {
        let result = RenderPipeline().renderSynchronously(.init(source: "```swift\nlet value = 1\n```"))
        XCTAssertTrue(result.html.contains("class=\"copy-code\""))
    }

    func testLargeDocumentFails() async {
        let source = String(repeating: "x", count: RenderPipeline.maximumSourceBytes + 1)
        do { _ = try await RenderPipeline().render(.init(source: source)); XCTFail("Expected failure") }
        catch { XCTAssertTrue(error is RenderError) }
    }
}
