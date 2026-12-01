// PlanCardUnselectedInkTests.swift
//
// #2613 — an UNSELECTED plan's name and price are read off the tile it sits on. An authored `unselected_bg_color`
// is that tile, drawn opaque, whatever the page behind it is.
//
// 🔴 RED before the fix: over a page with no flat colour (a gradient or an image, `pageBackground: nil`) the
// authored tile was composited over nil, `composite` returned nil, and `readable(on: nil)` is white — white text on
// a light cream tile. Android (`readable(unselectedTileHex)`) and the console read the authored tile directly.
import XCTest
@testable import AppDNASDK

final class PlanCardUnselectedInkTests: XCTestCase {

    func testLightAuthoredTileOverAGradientPageIsDarkInk() {
        XCTAssertEqual(PlanCard.unselectedTextHex(unselectedBg: "#F6F2EA", pageBackground: nil), PaywallTextDefaults.dark)
    }

    func testDarkAuthoredTileOverAGradientPageIsLightInk() {
        XCTAssertEqual(PlanCard.unselectedTextHex(unselectedBg: "#1F2937", pageBackground: nil), PaywallTextDefaults.light)
    }

    func testAuthoredTileWinsOverAFlatPage() {
        // Unchanged: a light tile on a dark flat page has always been dark ink.
        XCTAssertEqual(PlanCard.unselectedTextHex(unselectedBg: "#F3F4F6", pageBackground: "#0B0620"), PaywallTextDefaults.dark)
    }

    func testNoAuthoredTileKeepsTheWhiteWashRule() {
        // Control: no authored tile → white at 10% over the page, as before.
        XCTAssertEqual(PlanCard.unselectedTextHex(unselectedBg: nil, pageBackground: "#0B0620"), PaywallTextDefaults.light)
        XCTAssertEqual(PlanCard.unselectedTextHex(unselectedBg: nil, pageBackground: "#FFFFFF"), PaywallTextDefaults.dark)
        XCTAssertEqual(PlanCard.unselectedTextHex(unselectedBg: nil, pageBackground: nil), PaywallTextDefaults.light)
    }
}
