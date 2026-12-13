import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// A paywall features row draws the section's `item_font_size` and `item_font_weight` over its text style, as the
/// console preview and Android draw them. Before, iOS read only `item_text_color`, so a row authored at 28 bold drew at
/// the default size. RENDERED through the real `PaywallRenderer`, the row painted green by `item_text_color`; the
/// CONTROL authors the colour alone.
@MainActor
final class FeatureRowItemFontRenderTests: XCTestCase {
    private func render(sized: Bool) throws -> CGRect? {
        let extra = sized ? ##", "item_font_size": 28, "item_font_weight": "bold""## : ""
        let json = """
        { "id": "pw_feature_font", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "f", "type": "features", "config": { "features": ["Feature row"], "item_text_color": "#00C000"\(extra) } },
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

    func testTheRowDrawsItsAuthoredSizeAndWeight() throws {
        let control = try XCTUnwrap(try render(sized: false), "CONTROL: item_text_color paints the row")
        let sized = try XCTUnwrap(try render(sized: true), "the sized row is painted")
        NSLog("[g10-feature-font] control=\(control) sized=\(sized)")
        XCTAssertGreaterThan(sized.height, control.height + 4, "item_font_size 28 draws taller ink than the default (\(sized) vs \(control))")
        XCTAssertGreaterThan(sized.width, control.width * 1.4, "and wider (\(sized) vs \(control))")
    }
}
