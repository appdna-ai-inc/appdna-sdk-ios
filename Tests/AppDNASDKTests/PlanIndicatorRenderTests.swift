import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 #2728 — the plan selection indicator's drawn look (`radio_style`, `radio_unselected_style`, `radio_size`), RENDERED
 through the real `PaywallRenderer` in a key window and read back as pixels. Each colour is one nothing else on the page
 uses, so how many pixels carry it says what was drawn. Every check is measured against its CONTROL, the same paywall
 without the new key (today's SF Symbol circle), in the same test. Android `PlanIndicatorRenderTest` is the same; the
 rule is pinned by the shared fixture `paywall_purchase_elements` (`plans_indicator`). Synthetic content only.
*/
@MainActor
final class PlanIndicatorRenderTests: XCTestCase {

    private func host(_ json: String) throws -> HostedStep {
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        h.spin(0.8)
        _ = h.wait(HostedStep.lookupTimeout) { h.labels().contains { $0.contains("Continue") } }
        return h
    }

    /// A white page with two plan cards in the bottom zone (the harness reads the pinned group) and an orange CTA.
    private func plansPaywall(_ plansConfig: String) throws -> HostedStep {
        try host("""
        { "id": "pw_lc", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "p", "type": "plans", "zone": "bottom", "config": { \(plansConfig) "plans": [
              { "id": "y", "product_id": "app.synthetic.year", "label": "Annual", "price_display": "$59.99",
                "use_store_price": false, "is_default": true, "badge": "SAVE 40%" },
              { "id": "m", "product_id": "app.synthetic.month", "label": "Monthly", "price_display": "$9.99",
                "use_store_price": false, "is_default": false } ] } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#FF8800", "text_color": "#FFFFFF" } } }
        """)
    }

    /// Pixels of this colour (within `tol`) in the hosted paywall, and their mean x / y in points.
    private func pixels(in h: HostedStep, hex: UInt32, tol: Int = 10) -> (count: Int, meanX: CGFloat, meanY: CGFloat) {
        let size = CGSize(width: 393, height: 852)
        let img = SettledRender.image(of: h.host.view, size: size, minimum: 0.6, timeout: 6)
        guard let cg = img.cgImage else { return (0, 0, 0) }
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        guard let ctx = CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return (0, 0, 0) }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        let r = Int((hex >> 16) & 0xFF), g = Int((hex >> 8) & 0xFF), b = Int(hex & 0xFF)
        var n = 0, sx = 0, sy = 0
        for y in 0..<hgt {
            for x in 0..<w {
                let i = (y * w + x) * 4
                if abs(Int(buf[i]) - r) <= tol && abs(Int(buf[i + 1]) - g) <= tol && abs(Int(buf[i + 2]) - b) <= tol {
                    n += 1; sx += x; sy += y
                }
            }
        }
        let scaleX = CGFloat(w) / size.width, scaleY = CGFloat(hgt) / size.height
        return n == 0 ? (0, 0, 0) : (n, CGFloat(sx) / CGFloat(n) / scaleX, CGFloat(sy) / CGFloat(n) / scaleY)
    }

    private func count(_ plansConfig: String, _ hex: UInt32) throws -> Int {
        let h = try plansPaywall(plansConfig)
        defer { h.close() }
        return pixels(in: h, hex: hex).count
    }

    private let colours = ##""radio_position": "leading", "radio_color": "#FF2D55", "radio_unselected_color": "#1E40FF","##

    /// `radio_unselected_style: filled` paints the unselected circle as a whole disc; today it is a thin ring.
    func testFilledUnselectedDiscCarriesFarMoreUnselectedInkThanTheRing() throws {
        let filled = try count(colours + ##""radio_style": "dot", "radio_unselected_style": "filled", "radio_size": 28,"##, 0x1E40FF)
        let control = try count(colours, 0x1E40FF)
        XCTAssertGreaterThan(control, 0, "CONTROL: the harness sees today's unselected ring")
        XCTAssertGreaterThan(filled, control * 3, "filled discs (both plans, the selected one under its dot): \(filled) vs ring \(control)")
    }

    /// `radio_style: dot` on a filled disc: the selected colour is only the centre dot, far less than today's filled check disc.
    func testDotDrawsOnlyACentreDotInTheSelectedColour() throws {
        let dot = try count(colours + ##""radio_style": "dot", "radio_unselected_style": "filled", "radio_size": 22,"##, 0xFF2D55)
        let control = try count(colours, 0xFF2D55)
        XCTAssertGreaterThan(dot, 0, "the centre dot is drawn in radio_color")
        XCTAssertLessThan(dot, control / 2, "a dot of half the diameter, not a filled disc: \(dot) vs \(control)")
    }

    /// `radio_size: 40` draws a 40pt check disc; today's is title2 (about 22pt).
    func testRadioSizeGrowsTheCheckDisc() throws {
        let big = try count(colours + ##""radio_size": 40,"##, 0xFF2D55)
        let control = try count(colours, 0xFF2D55)
        XCTAssertGreaterThan(control, 0, "CONTROL: the harness sees today's selected circle")
        XCTAssertGreaterThan(big, control * 2, "a 40pt disc: \(big) vs \(control)")
    }

    /// The decode and the resolver, beside the fixture: unset is nil (today's circle), unknown words are unset.
    func testResolveUnsetIsNil() throws {
        let none = try JSONDecoder().decode(PaywallSectionData.self, from: Data("{}".utf8))
        XCTAssertNil(PaywallPlanIndicator.resolve(none))
        let d = try JSONDecoder().decode(PaywallSectionData.self, from: Data(#"{"radio_style":" DOT ","radio_size":100}"#.utf8))
        let look = try XCTUnwrap(PaywallPlanIndicator.resolve(d))
        XCTAssertEqual(look.style, "dot"); XCTAssertEqual(look.size, 48); XCTAssertEqual(look.ring, 5); XCTAssertEqual(look.dot, 24)
    }
}
