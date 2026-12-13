import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 an unauthored savings line reads at WCAG AA on the card it sits on, RENDERED through the real `PaywallRenderer`
 in a key window and read back as pixels. A plans section with no `savings_text_color`, on a white page, drew the
 unselected plan's "Save 53%" in #22C55E, 2.3:1 on white. Now the ladder (`PlanOfferColours`) gives #166534 there.

 Each check counts the pixels within a few levels of #22C55E (the shipped green) and of #166534 (the readable one), and
 runs its CONTROL in the same test: the same paywall with `savings_text_color: "#22C55E"` authored, which proves the
 harness can SEE the shipped green, so "no green pixels" is not an empty frame. On a dark page the default stays
 #22C55E. Android `PlanSavingsDefaultContrastRenderTest` is the same; the rule is pinned by the shared fixture
 `dto_parsing/plan_offer_colours`. Synthetic content only.
*/
@MainActor
final class PlanSavingsDefaultContrastRenderTests: XCTestCase {

    private func host(style: String, page: String, savingsColor: String?) throws -> HostedStep {
        let colour = savingsColor.map { #", "savings_text_color": "\#($0)""# } ?? ""
        let json = """
        { "id": "pw_savings_contrast", "layout": { "type": "stack", "background": { "type": "color", "value": "\(page)" }, "sections": [
            { "id": "p", "type": "plans", "config": { "plan_display_style": "\(style)", "show_savings": true \(colour), "plans": [
              { "id": "y", "product_id": "app.synthetic.year", "label": "Yearly", "price_display": "$39.99/year",
                "use_store_price": false, "is_default": false, "savings_text": "Save 53%" },
              { "id": "m", "product_id": "app.synthetic.month", "label": "Monthly", "price_display": "$6.99/month",
                "use_store_price": false, "is_default": true } ] } },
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

    /// Pixels within a few levels of #22C55E and of #166534.
    private func greens(style: String, page: String, savingsColor: String?) throws -> (shipped: Int, readable: Int) {
        let h = try host(style: style, page: page, savingsColor: savingsColor)
        defer { h.close() }
        let img = SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.6, timeout: 6)
        guard let cg = img.cgImage else { return (0, 0) }
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        guard let ctx = CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return (0, 0) }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        func near(_ i: Int, _ r: Int, _ g: Int, _ b: Int) -> Bool {
            let dr: Int = abs(Int(buf[i]) - r)
            let dg: Int = abs(Int(buf[i + 1]) - g)
            let db: Int = abs(Int(buf[i + 2]) - b)
            return dr <= 10 && dg <= 10 && db <= 10
        }
        var shipped = 0, readable = 0
        for i in stride(from: 0, to: buf.count, by: 4) {
            if near(i, 0x22, 0xC5, 0x5E) { shipped += 1 }
            if near(i, 0x16, 0x65, 0x34) { readable += 1 }
        }
        return (shipped, readable)
    }

    private func checkLightPage(_ style: String) throws {
        let control = try greens(style: style, page: "#FFFFFF", savingsColor: "#22C55E")
        XCTAssertGreaterThan(control.shipped, 20, "CONTROL: the harness sees an authored #22C55E savings line (\(style)): \(control)")
        let unset = try greens(style: style, page: "#FFFFFF", savingsColor: nil)
        XCTAssertLessThan(unset.shipped, 5, "the unauthored savings line must not be the 2.3:1 #22C55E on white (\(style)): \(unset)")
        XCTAssertGreaterThan(unset.readable, 20, "the unauthored savings line must be the readable #166534 (\(style)): \(unset)")
    }

    func testVerticalStackUnselectedSavingsReadsOnWhite() throws { try checkLightPage("vertical_stack") }

    func testRadioListUnselectedSavingsReadsOnWhite() throws { try checkLightPage("radio_list") }

    func testDarkPageKeepsTheShippedGreen() throws {
        let unset = try greens(style: "vertical_stack", page: "#111827", savingsColor: nil)
        XCTAssertGreaterThan(unset.shipped, 20, "a dark card keeps the #22C55E that already read there: \(unset)")
        XCTAssertLessThan(unset.readable, 5, "and does not switch to the dark green: \(unset)")
    }

    func testResolverLadder() {
        XCTAssertEqual(PlanOfferColours.resolve(trialTextColor: nil, savingsTextColor: nil, accent: "#6366F1", tile: "#FFFFFF").savings, "#166534")
        XCTAssertEqual(PlanOfferColours.resolve(trialTextColor: nil, savingsTextColor: nil, accent: "#1E40AF", tile: "#FFFFFF").savings, "#1E40AF")
        XCTAssertEqual(PlanOfferColours.resolve(trialTextColor: nil, savingsTextColor: nil, accent: "#6366F1", tile: "#111827").savings, "#22C55E")
        XCTAssertEqual(PlanOfferColours.resolve(trialTextColor: nil, savingsTextColor: nil, accent: "#6366F1", tile: nil).savings, "#22C55E")
        XCTAssertEqual(PlanCard.offerTileHex(selected: false, selectedBg: nil, unselectedBg: "#ABCDEF", pageBackground: "#FFFFFF"), "#ABCDEF")
    }
}
