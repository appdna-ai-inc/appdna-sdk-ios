import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 #2736 — the segmented capsule control's size (`segmented_height`, `segmented_font_size`), RENDERED through the real
 `PaywallRenderer` in a key window and read back as pixels: the selected pill is a colour nothing else on the page uses,
 so the rows that carry it are its height. Each check runs its CONTROL (the same paywall without the key) in the same
 test. Android `SegmentedSizeRenderTest` is the same; the rule is pinned by the shared fixture `paywall_purchase_elements`
 (`segmented_size`). Synthetic content only.
*/
@MainActor
final class SegmentedSizeRenderTests: XCTestCase {

    private func host(_ extra: String) throws -> HostedStep {
        let json = """
        { "id": "pw_seg", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "p", "type": "plans", "config": { "plan_display_style": "segmented_toggle", "segmented_width": "hug",
              "selected_bg_color": "#3C3A3B", "selected_border_color": "#3C3A3B", "selected_text_color": "#FFFFFF",
              "unselected_bg_color": "#F5F0EC", \(extra) "plans": [
              { "id": "y", "product_id": "app.synthetic.year", "label": "Annual", "price_display": "$59.99",
                "use_store_price": false, "is_default": true },
              { "id": "m", "product_id": "app.synthetic.month", "label": "Monthly", "price_display": "$9.99",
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

    /// The selected pill's height in points: the rows holding its colour (#3C3A3B).
    private func pillHeight(_ extra: String) throws -> CGFloat {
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
                if abs(Int(buf[i]) - 0x3C) <= 6 && abs(Int(buf[i + 1]) - 0x3A) <= 6 && abs(Int(buf[i + 2]) - 0x3B) <= 6 { hits += 1 }
            }
            if hits > 8 { minY = min(minY, y); maxY = max(maxY, y) }
        }
        return maxY < 0 ? 0 : CGFloat(maxY - minY + 1) / (CGFloat(hgt) / size.height)
    }

    func testSegmentedHeightSetsThePillHeight() throws {
        let control = try pillHeight("")
        XCTAssertGreaterThan(control, 30, "CONTROL: today's pill (9pt above and below a subheadline name): \(control)")
        let sized = try pillHeight(##""segmented_height": 34, "segmented_font_size": 13,"##)
        XCTAssertEqual(sized, 28, accuracy: 2, "a 34pt control holds a 28pt pill inside its 3pt inset: \(sized) vs \(control)")
        XCTAssertLessThan(sized, control - 4)
    }

    func testResolveClampsAndUnsetIsNil() throws {
        let none = try JSONDecoder().decode(PaywallSectionData.self, from: Data("{}".utf8))
        XCTAssertNil(PaywallPurchaseElements.segmentedSize(none).height)
        let d = try JSONDecoder().decode(PaywallSectionData.self, from: Data(#"{"segmented_height":10,"segmented_font_size":40}"#.utf8))
        XCTAssertEqual(PaywallPurchaseElements.segmentedSize(d).height, 24)
        XCTAssertEqual(PaywallPurchaseElements.segmentedSize(d).fontSize, 24)
    }
}
