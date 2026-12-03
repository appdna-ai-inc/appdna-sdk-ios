import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 #2811 — a plan's own name type (`label_color`, `label_font_size`, `label_font_weight`) on its `vertical_stack` card,
 RENDERED through the real `PaywallRenderer` in a key window and read back as pixels: the name's colour is one nothing
 else on the page uses, so the rows that carry it are its glyph height. Each check runs its CONTROL (the same paywall
 without the keys) in the same test. Android `PlanLabelTypeRenderTest` is the same; the rule is pinned by the shared
 fixture `paywall_purchase_elements` (`plan_label`). Synthetic content only.
*/
@MainActor
final class PlanLabelTypeRenderTests: XCTestCase {

    private func host(_ yearlyExtra: String) throws -> HostedStep {
        let json = """
        { "id": "pw_plan_label", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "p", "type": "plans", "config": { "plan_display_style": "vertical_stack", "plans": [
              { "id": "y", "product_id": "app.synthetic.year", "label": "Yearly", "price_display": "$4.00",
                "use_store_price": false, "is_default": true \(yearlyExtra) },
              { "id": "m", "product_id": "app.synthetic.month", "label": "Monthly", "price_display": "$9.00",
                "use_store_price": false, "is_default": false } ] } },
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

    /// The height in points of the rows holding the colour #7C3C70 (0 when absent).
    private func purpleRows(_ extra: String) throws -> CGFloat {
        let h = try host(extra)
        defer { h.close() }
        let size = CGSize(width: 393, height: 852)
        let img = SettledRender.image(of: h.host.view, size: size, minimum: 0.6, timeout: 6)
        guard let cg = img.cgImage else { return 0 }
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        guard let ctx = CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0 }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        var minY = Int.max, maxY = -1
        for y in 0..<hgt {
            var hits = 0
            for x in 0..<w {
                let i = (y * w + x) * 4
                if abs(Int(buf[i]) - 0x7C) <= 8 && abs(Int(buf[i + 1]) - 0x3C) <= 8 && abs(Int(buf[i + 2]) - 0x70) <= 8 { hits += 1 }
            }
            if hits > 2 { minY = min(minY, y); maxY = max(maxY, y) }
        }
        return maxY < 0 ? 0 : CGFloat(maxY - minY + 1) / (CGFloat(hgt) / size.height)
    }

    func testAPlanNameTakesItsOwnColourAndSize() throws {
        XCTAssertEqual(try purpleRows(""), 0, "CONTROL: nothing on the page is #7C3C70 without the key")
        let small = try purpleRows(##", "label_color": "#7C3C70", "label_font_size": 14"##)
        let large = try purpleRows(##", "label_color": "#7C3C70", "label_font_size": 30, "label_font_weight": "bold""##)
        XCTAssertGreaterThan(small, 6, "the name is drawn in its own colour: \(small)")
        XCTAssertGreaterThan(large, small * 1.6, "a 30pt name is taller than a 14pt one: \(large) vs \(small)")
    }

    func testResolveClampsAndUnsetIsNil() throws {
        func plan(_ extra: String) throws -> PaywallPlan {
            try JSONDecoder().decode(PaywallPlan.self, from: Data(#"{"id":"a","product_id":"a","label":"A","price_display":"$1","is_default":true"#.appending(extra).appending("}").utf8))
        }
        XCTAssertNil(PaywallPurchaseElements.planLabelLook(try plan("")))
        XCTAssertNil(PaywallPurchaseElements.planLabelLook(try plan(#","label_font_weight":"heavy""#)))
        let lk = PaywallPurchaseElements.planLabelLook(try plan(#","label_color":" #555555 ","label_font_size":99,"label_font_weight":"Medium""#))
        XCTAssertEqual(lk?.color, "#555555"); XCTAssertEqual(lk?.size, 48); XCTAssertEqual(lk?.weight, 500)
    }
}
