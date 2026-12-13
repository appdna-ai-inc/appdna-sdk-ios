import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// A stacked plan card's subtitle takes the plans section's `description` element (its size, weight and colour), under
/// the plan's own size and colour, as the console's subtitle and Android draw it. Before, iOS drew every subtitle as a
/// grey caption and ignored the element. RENDERED through the real `PaywallRenderer`: the element paints the subtitle
/// green at 22 bold; the CONTROL paints it green through the plan's own `subtitle_color` alone, so it stays a caption.
@MainActor
final class PlanSubtitleDescriptionRenderTests: XCTestCase {
    private func render(element: Bool) throws -> CGRect? {
        let elements = element
            ? ##""elements": { "description": { "text_style": { "font_size": 22, "font_weight": 700, "color": "#00C000" } } }"##
            : #""elements": {}"#
        let own = element ? "" : ##", "subtitle_color": "#00C000""##
        let json = """
        { "id": "pw_subtitle", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "pl", "type": "plans", "config": { "plan_display_style": "vertical_stack", "show_plan_subtitles": true,
              "selected_bg_color": "#FFFFFF", "unselected_bg_color": "#FFFFFF", "plans": [
                { "id": "m", "product_id": "app.synthetic.month", "label": "Monthly", "price_display": "$9.99",
                  "is_default": true, "description": "Billed monthly", "use_store_price": false\(own) } ] },
              "style": { \(elements) } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#0000FF", "text_color": "#FFFFFF" } } }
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
        var x0 = Int.max, y0 = Int.max, x1 = -1, y1 = -1
        for y in 0..<hgt { for x in 0..<w {
            let i = (y * w + x) * 4
            if buf[i] < 90, buf[i + 1] > 140, buf[i + 2] < 90 { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y) }
        } }
        guard x1 >= 0 else { return nil }
        return CGRect(x: CGFloat(x0) / scale, y: CGFloat(y0) / scale, width: CGFloat(x1 - x0 + 1) / scale, height: CGFloat(y1 - y0 + 1) / scale)
    }

    func testTheDescriptionElementStylesTheSubtitle() throws {
        let control = try XCTUnwrap(try render(element: false), "CONTROL: the plan's own subtitle_color paints the subtitle")
        let styled = try XCTUnwrap(try render(element: true), "the description element paints the subtitle")
        NSLog("[g10-plan-subtitle] control=\(control) element=\(styled)")
        XCTAssertGreaterThan(styled.height, control.height + 4, "the element's 22 size draws taller ink than the caption (\(styled) vs \(control))")
        XCTAssertGreaterThan(styled.width, control.width * 1.4, "and wider (\(styled) vs \(control))")
    }
}
