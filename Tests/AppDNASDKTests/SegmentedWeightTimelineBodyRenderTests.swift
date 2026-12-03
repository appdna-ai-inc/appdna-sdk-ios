import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 #2834 — RENDERED through the real `PaywallRenderer` in a key window and read back as pixels, each check with its
 CONTROL (the same paywall without the key) in the same test:
   - `segmented_font_weight: bold` draws every plan name bold: the unselected name (medium by default) lays down more ink;
   - `item_subtitle_font_size` sets an icon-disc timeline step's body size: 18 lays down more ink than the 14 default.
 Android `SegmentedWeightTimelineBodyRenderTest` is the same; the rules are pinned by the shared fixture
 `paywall_purchase_elements` (`segmented_weight`, `timeline_subtitle_size`). Synthetic content only.
*/
@MainActor
final class SegmentedWeightTimelineBodyRenderTests: XCTestCase {

    private func darkPixels(_ sections: String) throws -> Int {
        let json = """
        { "id": "pw_2834", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            \(sections),
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#FF8800", "text_color": "#FFFFFF" } } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(0.8)
        _ = h.wait(HostedStep.lookupTimeout) { h.labels().contains { $0.contains("Continue") } }
        let img = SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.6, timeout: 6)
        guard let cg = img.cgImage else { return 0 }
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        guard let ctx = CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0 }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        var n = 0
        for i in stride(from: 0, to: buf.count, by: 4) {
            let r: Int = Int(buf[i]), g: Int = Int(buf[i + 1]), b: Int = Int(buf[i + 2])
            if r < 110, g < 110, b < 110 { n += 1 }
        }
        return n
    }

    private func plans(_ extra: String) -> String {
        """
        { "id": "p", "type": "plans", "config": { "plan_display_style": "segmented_toggle", "segmented_width": "hug",
          "selected_bg_color": "#FFFFFF", "selected_border_color": "#DDDDDD", "selected_text_color": "#3C3A3B",
          "unselected_bg_color": "#F5F0EC" \(extra), "plans": [
            { "id": "y", "product_id": "app.synthetic.year", "label": "Annual", "price_display": "$59.99", "use_store_price": false, "is_default": true },
            { "id": "m", "product_id": "app.synthetic.month", "label": "Monthly", "price_display": "$9.99", "use_store_price": false, "is_default": false } ] } }
        """
    }

    private func timeline(_ extra: String) -> String {
        """
        { "id": "t", "type": "timeline", "config": { "marker_style": "icon_disc", "subtitle_text_color": "#222222", "items": [
          { "title": "Today", "subtitle": "Step body one is a longer synthetic line", "icon": "unlock" },
          { "title": "Later", "subtitle": "Step body two is a longer synthetic line", "icon": "bell" } ] \(extra) } }
        """
    }

    func testSegmentedFontWeightBoldLaysDownMoreInk() throws {
        let control = try darkPixels(plans(""))
        XCTAssertGreaterThan(control, 50, "CONTROL: the names are drawn")
        let bold = try darkPixels(plans(#", "segmented_font_weight": "bold""#))
        XCTAssertGreaterThan(bold, control + control / 20, "bold names: \(bold) vs \(control)")
    }

    func testItemSubtitleFontSizeGrowsTheStepBody() throws {
        let control = try darkPixels(timeline(""))
        XCTAssertGreaterThan(control, 50, "CONTROL: the bodies are drawn")
        let big = try darkPixels(timeline(#", "item_subtitle_font_size": 18"#))
        XCTAssertGreaterThan(big, control + control / 10, "18pt bodies: \(big) vs \(control)")
    }

    func testResolvers() throws {
        let none = try JSONDecoder().decode(PaywallSectionData.self, from: Data("{}".utf8))
        XCTAssertNil(PaywallPurchaseElements.segmentedFontWeight(none))
        XCTAssertEqual(PaywallPurchaseElements.timelineSubtitleSize(none), 14)
        let bold = try JSONDecoder().decode(PaywallSectionData.self, from: Data(#"{"segmented_font_weight":"Bold","item_subtitle_font_size":40}"#.utf8))
        XCTAssertEqual(PaywallPurchaseElements.segmentedFontWeight(bold), 700)
        XCTAssertEqual(PaywallPurchaseElements.timelineSubtitleSize(bold), 24)
    }
}
