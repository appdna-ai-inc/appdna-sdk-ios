import XCTest
@testable import AppDNASDK

/// `guarantee_layout: inline` — a guarantee drawn as ONE row (the icon, then the text at `font_size`), resolved through
/// the REAL section decode. Android `GuaranteeLookRenderTest` / console same; pinned by `paywall_purchase_elements`
/// (`guarantee_look`). Synthetic copy.
final class GuaranteeLookTests: XCTestCase {
    private func section(_ cfg: String) throws -> PaywallSection {
        try JSONDecoder().decode(PaywallSection.self, from: Data(#"{"type":"guarantee","id":"g","config":\#(cfg)}"#.utf8))
    }

    func testInlineResolvesTheRow() throws {
        let g = PaywallPurchaseElements.guaranteeLook(try section(##"{"text":"x","guarantee_layout":" Inline ","icon":"shield-check","icon_color":"#3CC46B","text_color":"#FFFFFF","font_size":14}"##).data)
        XCTAssertTrue(g.inline)
        XCTAssertEqual(g.symbol, "checkmark.shield.fill")
        XCTAssertEqual(g.iconSize, 18)
        XCTAssertEqual(g.iconHex, "#3CC46B")
        XCTAssertEqual(g.textHex, "#FFFFFF")
    }

    func testControlUnsetIsStacked() throws {
        let g = PaywallPurchaseElements.guaranteeLook(try section(#"{"text":"x","font_size":14}"#).data)
        XCTAssertFalse(g.inline)
        XCTAssertEqual(g.iconSize, 28)
    }
}
