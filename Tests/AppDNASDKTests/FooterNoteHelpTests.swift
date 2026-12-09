import XCTest
import UIKit
@testable import AppDNASDK

/*
 A cta section's help glyph after the footer note chip (`footer_note_help_icon`, `footer_note_help_color`,
 `footer_note_help_url`). Android `FooterNoteHelpRenderTest` lays it out and taps it; the rule is pinned by the shared
 fixture `paywall_purchase_elements` (`footer_note_help`). Synthetic content only.
*/
final class FooterNoteHelpTests: XCTestCase {
    private func data(_ json: String) throws -> PaywallSectionData {
        try JSONDecoder().decode(PaywallSectionData.self, from: Data(json.utf8))
    }

    func testResolver() throws {
        XCTAssertNil(PaywallPurchaseElements.footerNoteHelp(try data("{}")))
        let h = PaywallPurchaseElements.footerNoteHelp(try data(#"{"footer_note_help_icon":" help-circle ","footer_note_help_url":"https://example.com/help"}"#))
        XCTAssertEqual(h?.icon, "help-circle")
        XCTAssertNil(h?.colorHex)
        XCTAssertEqual(h?.url, "https://example.com/help")
        XCTAssertNil(PaywallPurchaseElements.footerNoteHelp(try data(#"{"footer_note_help_icon":"  "}"#)))
    }

    func testHelpCircleIsADrawableSymbolBothWays() {
        let sf = IconMapping.lucideToSFSymbol["help-circle"]
        XCTAssertEqual(sf, "questionmark.circle.fill")
        XCTAssertNotNil(UIImage(systemName: sf!))
        XCTAssertNotNil(UIImage(systemName: IconMapping.outlineSymbolName(sf!)))
    }
}
