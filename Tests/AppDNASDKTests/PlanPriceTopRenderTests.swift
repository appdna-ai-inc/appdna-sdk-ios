import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// A `price_layout: trailing_stacked` price tops out with its plan's name, as the console (`items-start`) and Android
/// (`Alignment.Top`) draw it, rather than centring against a two-line name. RENDERED through the real `PaywallRenderer`:
/// the name is blue, the price magenta; their ink tops are compared on the first card.
@MainActor
final class PlanPriceTopRenderTests: XCTestCase {
    private func ink(_ layout: String) throws -> (name: CGRect?, price: CGRect?) {
        let json = """
        { "id": "pw_price_top", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "p", "type": "plans", "config": { "plan_display_style": "vertical_stack", "show_plan_subtitles": true \(layout), "plans": [
              { "id": "y", "product_id": "app.synthetic.year", "label": "Yearly plan", "description": "12 months, billed once",
                "price_display": "$5.00 / mo", "use_store_price": false, "is_default": true, "price_color": "#FF00FF" },
              { "id": "m", "product_id": "app.synthetic.month", "label": "Monthly", "price_display": "$9.00",
                "use_store_price": false, "is_default": false } ] },
              "style": { "elements": { "label": { "text_style": { "font_size": 19, "font_weight": 700, "color": "#0000FF" } } } } },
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
        let img = SettledRender.image(of: h.host.view, size: size, minimum: 0.6, timeout: 6)
        let cg = try XCTUnwrap(img.cgImage)
        let w = cg.width, hgt = cg.height, scale = CGFloat(w) / size.width
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        let ctx = try XCTUnwrap(CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        func box(_ m: (UInt8, UInt8, UInt8) -> Bool) -> CGRect? {
            var x0 = Int.max, y0 = Int.max, x1 = -1, y1 = -1
            for y in 0..<hgt { for x in 0..<w { let i = (y * w + x) * 4
                if m(buf[i], buf[i + 1], buf[i + 2]) { x0 = min(x0, x); y0 = min(y0, y); x1 = max(x1, x); y1 = max(y1, y) } } }
            guard x1 >= 0 else { return nil }
            return CGRect(x: CGFloat(x0) / scale, y: CGFloat(y0) / scale, width: CGFloat(x1 - x0 + 1) / scale, height: CGFloat(y1 - y0 + 1) / scale)
        }
        return (box { r, g, b in r < 60 && g < 60 && b > 200 }, box { r, g, b in r > 200 && g < 60 && b > 200 })
    }

    func testATrailingStackedPriceTopsOutWithThePlanName() throws {
        let stacked = try ink(#", "price_layout": "trailing_stacked""#)
        NSLog("[g10-price-top] name=\(String(describing: stacked.name)) price=\(String(describing: stacked.price))")
        let name = try XCTUnwrap(stacked.name, "control: the plan name is drawn in its colour")
        let price = try XCTUnwrap(stacked.price, "control: the price is drawn in its colour")
        XCTAssertGreaterThan(price.minX, name.maxX, "control: the price sits at the trailing edge")
        XCTAssertEqual(price.minY, name.minY, accuracy: 5, "the price's top is the name's top, not centred on the name and subtitle")
    }
}
