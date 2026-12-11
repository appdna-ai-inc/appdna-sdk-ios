import XCTest
import SwiftUI
@testable import AppDNASDK

/// `link_underline: false` draws a markdown link with no underline: onboarding text blocks read
/// `field_config.link_underline` (through the REAL block decode and `LinkUnderline.resolve(block:)`), a paywall legal
/// section `config.link_underline` (through the REAL `PaywallSectionData` decode). The string each renderer hands to
/// `Text` is drawn by the same functions these call, and read back run by run.
/// THE CONTROL, in the same test: the same input with the key unset carries the underline, so a reader that cannot see
/// an underline attribute fails instead of passing. Mirrors Android `LinkUnderlineRenderTest`. Synthetic data only.
@MainActor
final class LinkUnderlineRenderTests: XCTestCase {
    private let md = "See the [Terms of Use](https://example.com/terms)"

    @available(iOS 15.0, *)
    private func linkUnderlined(_ s: AttributedString) -> Bool {
        s.runs.contains { $0.link != nil && ($0.swiftUI.underlineStyle != nil || $0.uiKit.underlineStyle != nil) }
    }

    private func block(_ type: String, _ fc: [String: Any]) throws -> ContentBlock {
        let raw: [String: Any] = ["id": "lu", "type": type, "field_config": fc]
        return try JSONDecoder().decode(ContentBlock.self, from: JSONSerialization.data(withJSONObject: raw))
    }

    func testRichTextAndAgreementLinksDropTheirUnderline() throws {
        guard #available(iOS 15.0, *) else { return }
        for type in ["rich_text", "agreement", "heading"] {
            let on = MarkdownText.attributed(md, linkColor: .red, textColor: nil, underlineMarkers: type == "rich_text",
                                             linkUnderline: LinkUnderline.resolve(block: try block(type, [:])))
            let off = MarkdownText.attributed(md, linkColor: .red, textColor: nil, underlineMarkers: type == "rich_text",
                                              linkUnderline: LinkUnderline.resolve(block: try block(type, ["link_underline": false])))
            XCTAssertTrue(linkUnderlined(on), "CONTROL: \(type) unset underlines its link")
            XCTAssertFalse(linkUnderlined(off), "\(type) link_underline false underlines nothing")
            XCTAssertTrue(off.runs.contains { $0.link != nil }, "\(type) the link is still a link")
        }
    }

    func testUnderlineMarkersStillUnderlineWhenLinksDoNot() throws {
        guard #available(iOS 15.0, *) else { return }
        let off = MarkdownText.attributed("++Note++ " + md, linkColor: .red, textColor: nil, underlineMarkers: true, linkUnderline: false)
        XCTAssertFalse(linkUnderlined(off))
        XCTAssertTrue(off.runs.contains { $0.link == nil && $0.swiftUI.underlineStyle != nil }, "++text++ still underlines")
    }

    func testPaywallLegalLinksDropTheirUnderline() throws {
        guard #available(iOS 15.0, *) else { return }
        func drawn(_ cfg: [String: Any]) throws -> AttributedString {
            let data = try JSONDecoder().decode(PaywallSectionData.self, from: JSONSerialization.data(withJSONObject: cfg))
            return legalMarkdownLinks(data.text ?? "", linkColor: .red, linkUnderline: LinkUnderline.resolveValue(data.linkUnderline?.value))
        }
        let text = "**Billed yearly.** " + md
        XCTAssertTrue(linkUnderlined(try drawn(["text": text])), "CONTROL: unset underlines the legal link")
        XCTAssertFalse(linkUnderlined(try drawn(["text": text, "link_underline": false])), "false underlines nothing")
        XCTAssertFalse(linkUnderlined(try drawn(["text": text, "link_underline": "false"])), "the string \"false\" too")
    }
    /// A legal / consent line with links and NO other emphasis takes the plain-link path. Red before the fix: that path
    /// never set an underline, so the unset (underlined) case drew exactly what `false` draws.
    func testPaywallPlainLegalLinksUnderlineUnlessTurnedOff() throws {
        guard #available(iOS 15.0, *) else { return }
        let plain = "I accept the terms of the " + md
        XCTAssertFalse(legalHasEmphasis(plain), "CONTROL: this line takes the plain-link path")
        XCTAssertTrue(linkUnderlined(legalMarkdownLinks(plain, linkColor: .red)), "unset underlines the plain legal link")
        XCTAssertTrue(linkUnderlined(legalMarkdownLinks(plain, linkColor: .red, linkUnderline: true)), "true underlines it")
        XCTAssertFalse(linkUnderlined(legalMarkdownLinks(plain, linkColor: .red, linkUnderline: false)), "false underlines nothing")
        XCTAssertNotNil(legalMarkdownLinks(plain, linkColor: .red).runs.first { $0.link != nil }, "CONTROL: the link is still a link")
    }
}
