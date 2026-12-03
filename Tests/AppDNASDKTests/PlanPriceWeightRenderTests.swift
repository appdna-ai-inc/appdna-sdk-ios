import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 a plan's own price weight (`price_font_weight`) on its `vertical_stack` card, RENDERED through the real
 `PaywallRenderer` in a key window and read back as pixels: the price is drawn in a colour nothing else on the page uses
 (`price_color`), so the count of pixels in it is the ink of the price's glyphs — a bold run inks more than a regular one
 of the same text. Each check runs its CONTROL (the same paywall without the key) in the same test, inline and
 `trailing_stacked`. Android `PlanPriceWeightRenderTest` is the same; the rule is pinned by the shared fixture
 `paywall_purchase_elements` (`plan_price_weight`). Synthetic content only.
*/
@MainActor
final class PlanPriceWeightRenderTests: XCTestCase {

    private func host(_ layout: String, _ extra: String) throws -> HostedStep {
        let json = """
        { "id": "pw_price_weight", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "p", "type": "plans", "config": { "plan_display_style": "vertical_stack" \(layout), "plans": [
              { "id": "y", "product_id": "app.synthetic.year", "label": "Yearly", "price_display": "$12.75/mo",
                "use_store_price": false, "is_default": false, "price_color": "#7C3C70" \(extra) },
              { "id": "m", "product_id": "app.synthetic.month", "label": "Monthly", "price_display": "$9.00",
                "use_store_price": false, "is_default": true } ] },
              "style": { "elements": { "price": { "text_style": { "font_size": 16, "font_weight": 600 } } } } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#FF8800", "text_color": "#FFFFFF" } } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        h.spin(0.8)
        _ = h.wait(HostedStep.lookupTimeout) { h.labels().contains { $0.contains("Continue") } }
        return h
    }

    /// The number of pixels within a few levels of #7C3C70 (the price's ink).
    private func purpleInk(_ layout: String, _ extra: String) throws -> Int {
        let h = try host(layout, extra)
        defer { h.close() }
        let img = SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.6, timeout: 6)
        guard let cg = img.cgImage else { return 0 }
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        guard let ctx = CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0 }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        var hits = 0
        for i in stride(from: 0, to: buf.count, by: 4)
        where abs(Int(buf[i]) - 0x7C) <= 10 && abs(Int(buf[i + 1]) - 0x3C) <= 10 && abs(Int(buf[i + 2]) - 0x70) <= 10 { hits += 1 }
        return hits
    }

    private func check(_ layout: String) throws {
        let control = try purpleInk(layout, "")
        XCTAssertGreaterThan(control, 20, "CONTROL: the price is drawn in its own colour (\(layout)): \(control)")
        let regular = try purpleInk(layout, #", "price_font_weight": "regular""#)
        let bold = try purpleInk(layout, #", "price_font_weight": "bold""#)
        XCTAssertLessThan(regular, control, "a regular price inks less than the section's semibold one (\(layout)): \(regular) vs \(control)")
        XCTAssertGreaterThan(bold, control, "a bold price inks more than the section's semibold one (\(layout)): \(bold) vs \(control)")
    }

    func testInlinePriceTakesThePlanWeight() throws { try check("") }

    func testTrailingStackedPriceTakesThePlanWeight() throws { try check(#", "price_layout": "trailing_stacked""#) }

    func testResolveMapsTheFourNamesAndIgnoresTheRest() throws {
        func plan(_ extra: String) throws -> PaywallPlan {
            try JSONDecoder().decode(PaywallPlan.self, from: Data(#"{"id":"a","product_id":"a","label":"A","price_display":"$1","is_default":true"#.appending(extra).appending("}").utf8))
        }
        XCTAssertNil(PaywallPurchaseElements.planPriceWeight(try plan("")))
        XCTAssertNil(PaywallPurchaseElements.planPriceWeight(try plan(#","price_font_weight":"heavy""#)))
        XCTAssertEqual(PaywallPurchaseElements.planPriceWeight(try plan(#","price_font_weight":"Regular""#)), 400)
        XCTAssertEqual(PaywallPurchaseElements.planPriceWeight(try plan(#","price_font_weight":"bold""#)), 700)
    }
}
