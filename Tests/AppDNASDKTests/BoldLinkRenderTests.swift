import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// #2984: `[**Label**](url)` in rich_text and an agreement's consent draws its label BOLD, as Android and the console
/// do. Read as the magenta ink of the link label: bold strokes carry more ink than regular ones.
@MainActor
final class BoldLinkRenderTests: G10RenderCase {
    private func richText(_ md: String) -> [[String: Any]] {
        [["id": "rt", "type": "rich_text", "markdown_content": md, "link_color": "#FF00FF",
          "field_config": ["link_underline": false],
          "base_style": ["font_size": 22, "color": "#FF00FF"]]]
    }

    private func agreement(_ md: String) -> [[String: Any]] {
        [["id": "ag", "type": "agreement", "field_id": "ok",
          "field_config": ["link_underline": false, "agreement_font_size": 22, "agreement_text": md,
                           "link_color": "#FF00FF", "text_color": "#FFFFFF"]]]
    }

    func testABoldLinkLabelIsDrawnBoldInRichText() throws {
        // CONTROL: plain bold text (same magenta) has visibly more ink than regular, so the harness can see weight.
        let boldPlain = count(try pixels(render(richText("**WWWWWWWW**"))), magenta)
        let regularPlain = count(try pixels(render(richText("WWWWWWWW"))), magenta)
        XCTAssertGreaterThan(Double(boldPlain), Double(regularPlain) * 1.15, "control: the harness sees bold")

        let boldLink = count(try pixels(render(richText("[**WWWWWWWW**](https://example.com/a)"))), magenta)
        let regularLink = count(try pixels(render(richText("[WWWWWWWW](https://example.com/a)"))), magenta)
        NSLog("[g10-boldlink rich] boldPlain=\(boldPlain) regularPlain=\(regularPlain) boldLink=\(boldLink) regularLink=\(regularLink)")
        XCTAssertGreaterThan(regularLink, 100, "control: the link label is drawn in the link colour")
        XCTAssertGreaterThan(Double(boldLink), Double(regularLink) * 1.15, "a **bold** link label is bold")
    }

    func testABoldLinkLabelIsDrawnBoldInAnAgreement() throws {
        let boldLink = count(try pixels(render(agreement("[**WWWWWWWW**](https://example.com/a)"))), magenta)
        let regularLink = count(try pixels(render(agreement("[WWWWWWWW](https://example.com/a)"))), magenta)
        NSLog("[g10-boldlink agreement] boldLink=\(boldLink) regularLink=\(regularLink)")
        XCTAssertGreaterThan(regularLink, 100, "control: the consent's link label is drawn in the link colour")
        XCTAssertGreaterThan(Double(boldLink), Double(regularLink) * 1.15, "a **bold** link label is bold")
    }
}
