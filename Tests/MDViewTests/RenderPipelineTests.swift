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

    func testHeadingSlugsDoNotCollideWithGeneratedSuffixes() {
        for source in ["# Same\n## Same\n### Same-1", "# Same-1\n## Same\n### Same"] {
            let result = RenderPipeline().renderSynchronously(.init(source: source))
            let ids = result.outline.map(\.id)
            XCTAssertEqual(Set(ids).count, 3, source)
            for (item, tag) in zip(result.outline, ["h1", "h2", "h3"]) {
                XCTAssertTrue(result.html.contains("<\(tag) id=\"\(item.id)\">\(item.title)</\(tag)>"))
            }
        }
        let result = RenderPipeline().renderSynchronously(.init(source: "# Same\n## Same-1\n### Same\n#### Same"))
        XCTAssertEqual(result.outline.map(\.id), ["same", "same-1", "same-2", "same-3"])
    }

    func testNestedPunctuationAndNonEnglishHeadingsHaveStableTargets() {
        let source = """
        # Café, déjà vu!
        ## ???
        ### 日本語
        #### Section-1
        ##### ???
        ###### Привет
        """
        let pipeline = RenderPipeline()
        let result = pipeline.renderSynchronously(.init(source: source))
        XCTAssertEqual(result.outline.map(\.id), ["cafe-deja-vu", "section", "section-1", "section-1-1", "section-2", "section-3"])
        XCTAssertEqual(result.outline.map(\.level), [1, 2, 3, 4, 5, 6])
        XCTAssertEqual(result.outline.map(\.line), [1, 2, 3, 4, 5, 6])
        let themed = pipeline.renderSynchronously(.init(source: source, theme: .midnight, textScale: 1.4))
        XCTAssertEqual(result.outline, themed.outline)
        for item in result.outline {
            XCTAssertTrue(result.html.contains("<h\(item.level) id=\"\(item.id)\">\(item.title)</h\(item.level)>"))
        }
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
