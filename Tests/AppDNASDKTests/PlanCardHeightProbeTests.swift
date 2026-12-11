import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// PROBE, asserting Android's measured heights for the same synthetic plan list (Robolectric, 390dp column, 9 Dec): a
/// leading 20pt dot radio, a trailing-stacked price, a 20pt bold name and a 14pt subtitle, default padding. Monthly
/// (selected) measured 16 + 23.5 + 5.5 + 14 + 16 = 75.5; Annual (a struck price inline before the subtitle and a bottom
/// banner) 115.5. SPEC-569 (owner, 10 Dec: "phones adopt console") then put both texts on the console's lines, on both
/// platforms (Android PaywallActivity `plan.name@...` / `plan.subtitle`): the name 20 x 20/14 = 28.6 (was 23.5) and the
/// subtitle 14 x 1.5 = 21 (was 14), so Monthly is 87.6 and Annual 127.6. RED before SPEC-569: iOS drew 77 / 117.7.
/// RENDERED through the real `PaywallRenderer`; the selected card is magenta, the other blue, and their fills are measured.
@MainActor
final class PlanCardHeightProbeTests: XCTestCase {
    func testPlanCardHeightsMatchTheMeasuredAndroidCards() throws {
        let json = """
        { "id": "pw_card_h", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "pl", "type": "plans", "config": { "plan_display_style": "vertical_stack", "show_radio": true,
              "selected_bg_color": "#FF00FF", "selected_text_color": "#FFFFFF", "unselected_bg_color": "#0000FF",
              "selected_border_color": "#FF00FF", "unselected_border_color": "#0000FF", "card_corner_radius": 6, "card_gap": 14,
              "show_plan_subtitles": true, "badge_position": "bottom_banner", "badge_style": "rectangle", "badge_bg_color": "#0000FF",
              "badge_text_color": "#FFFFFF", "radio_position": "leading", "price_layout": "trailing_stacked", "radio_style": "dot",
              "radio_size": 20, "strikethrough_position": "before_subtitle", "plans": [
                { "id": "a", "product_id": "app.synthetic.year", "label": "Annual", "price_display": "$12.75/mo", "badge": "SAVE 15%",
                  "is_default": false, "description": "$152.99 billed yearly", "original_price_display": "$179.99", "subtitle_font_size": 14,
                  "use_store_price": false },
                { "id": "m", "product_id": "app.synthetic.month", "label": "Monthly", "price_display": "$29.99/mo", "is_default": true,
                  "description": "$29.99 billed monthly", "subtitle_font_size": 14, "use_store_price": false } ] },
              "style": { "elements": { "label": { "text_style": { "font_size": 20, "font_weight": 700 } },
                                       "price": { "text_style": { "font_size": 16, "font_weight": 600 } } } } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#FF8800", "text_color": "#FFFFFF" } } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(0.8)
        _ = h.wait(HostedStep.lookupTimeout) { h.labels().contains { $0.contains("Continue") } }
        let size = CGSize(width: 393, height: 852)
        let cg = try XCTUnwrap(SettledRender.image(of: h.host.view, size: size, minimum: 0.6, timeout: 6).cgImage)
        let w = cg.width, hgt = cg.height, scale = CGFloat(w) / size.width
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        let ctx = try XCTUnwrap(CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        // the fill along a column 6pt inside the card left edge, clear of the radio (the card starts at the 20pt page inset)
        let x = Int(26 * scale)
        func extent(_ m: (UInt8, UInt8, UInt8) -> Bool) -> (CGFloat, CGFloat)? {
            var y0 = -1, y1 = -1
            for y in 0..<hgt { let i = (y * w + x) * 4; if m(buf[i], buf[i + 1], buf[i + 2]) { if y0 < 0 { y0 = y }; y1 = y } }
            return y0 < 0 ? nil : (CGFloat(y0) / scale, CGFloat(y1 - y0 + 1) / scale)
        }
        let monthly = try XCTUnwrap(extent { r, g, b in r > 220 && g < 40 && b > 220 }, "the selected card is drawn")
        let annual = try XCTUnwrap(extent { r, g, b in r < 40 && g < 40 && b > 220 }, "the other card is drawn")
        NSLog("[g10-plan-card] monthly=\(monthly) annual=\(annual)")
        // SPEC-569's growth over Android's measured card: the name line 20 x 20/14 (was 23.5), the subtitle 14 x 1.5 (was 14)
        let nameGrowth: CGFloat = 20.0 * 20.0 / 14.0 - 23.5
        let subtitleGrowth: CGFloat = 14.0 * 1.5 - 14.0
        let growth: CGFloat = nameGrowth + subtitleGrowth
        XCTAssertEqual(monthly.1, 75.5 + growth, accuracy: 3,
                       "the monthly card is Android's measured card with its name and subtitle on SPEC-569's lines")
        XCTAssertEqual(annual.1, 115.5 + growth, accuracy: 4,
                       "the annual card (struck price + banner) is Android's with its name and subtitle on SPEC-569's lines")
    }
}
