import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// A `swipe_down` paywall draws its grab handle at the top centre unless `show_grab_handle` is authored `false` (owner
/// decision: a setting, default on). RENDERED through the real `PaywallRenderer` on a black page; the handle is the only
/// light ink in the top 40pt of the centre column.
@MainActor
final class PaywallGrabHandleRenderTests: XCTestCase {
    private func lightInkAtTop(_ dismissExtra: String) throws -> Int {
        let json = """
        { "id": "pw_grab", "dismiss": { "allowed": true, "style": "swipe_down" \(dismissExtra) },
          "layout": { "type": "stack", "background": { "type": "color", "value": "#000000" }, "sections": [
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#FF8800", "text_color": "#FFFFFF" } } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .dark))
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
        var n = 0
        // the handle sits under the status bar of the hosting window (hold 5b: none found in the top 40pt).
        let x0 = Int(176 * scale), x1 = Int(217 * scale), y1 = Int(120 * scale)
        for y in 0..<y1 { for x in x0..<x1 { let i = (y * w + x) * 4; if buf[i] > 90 && buf[i + 1] > 90 && buf[i + 2] > 90 { n += 1 } } }
        // harness diagnostics (hold 7: 0 with the setting unset): where ANY light ink is in the upper half, and the
        // colour at the window's top centre.
        var bx0 = Int.max, by0 = Int.max, bx1 = -1, by1 = -1
        for y in 0..<(hgt / 2) { for x in 0..<w { let i = (y * w + x) * 4
            if buf[i] > 90 && buf[i + 1] > 90 && buf[i + 2] > 90 { bx0 = min(bx0, x); by0 = min(by0, y); bx1 = max(bx1, x); by1 = max(by1, y) } } }
        let c = (Int(20 * scale) * w + w / 2) * 4
        NSLog("[g10-grab-harness] \(dismissExtra.isEmpty ? "unset" : "off") image \(w)x\(hgt) light bbox upper half (pt) "
              + (bx1 < 0 ? "none" : "\(CGFloat(bx0) / scale),\(CGFloat(by0) / scale) - \(CGFloat(bx1) / scale),\(CGFloat(by1) / scale)")
              + " topCentre rgb \(buf[c]),\(buf[c + 1]),\(buf[c + 2]) safeTop \(h.host.view.safeAreaInsets.top)")
        return n
    }

    func testTheGrabHandleIsASettingThatDefaultsOn() throws {
        let unset = try lightInkAtTop("")
        let off = try lightInkAtTop(#", "show_grab_handle": false"#)
        NSLog("[g10-grab] unset=\(unset) off=\(off)")
        XCTAssertGreaterThan(unset, 40, "control: an unset setting draws the handle")
        XCTAssertEqual(off, 0, "show_grab_handle: false draws no handle")
    }
}
