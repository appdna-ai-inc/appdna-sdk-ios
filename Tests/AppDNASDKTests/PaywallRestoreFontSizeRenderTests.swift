import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// A Restore line under the CTA with no size authored draws at 12 (the console's text-xs), RENDERED through the real
/// `PaywallRenderer` and read back as the height of its red ink: unset matches an authored 12 and is shorter than an
/// authored 24 (CONTROL: the harness sees a size change). Red before the fix: unset drew at 15 (`.subheadline`).
/// Synthetic data only. Fixture `dto_parsing/paywall_restore_font_size`.
@MainActor
final class PaywallRestoreFontSizeRenderTests: XCTestCase {
    private func inkHeight(_ size: Int?) throws -> CGFloat {
        let sizeKey = size.map { ", \"restore_font_size\": \($0)" } ?? ""
        let json = ##"""
        { "id": "pw_restore_size", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "h", "type": "header", "config": { "title": "Plans" } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase", "show_restore": true, "restore_position": "below", "restore_text": "HHHH", "restore_text_color": "#FF0000"\##(sizeKey) } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#0000FF", "text_color": "#FFFFFF" } } }
        """##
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
        var y0 = Int.max, y1 = -1
        for y in 0..<hgt { for x in 0..<w { let i = (y * w + x) * 4
            if buf[i] > 200 && buf[i + 1] < 70 && buf[i + 2] < 70 { y0 = min(y0, y); y1 = max(y1, y) } } }
        XCTAssertGreaterThanOrEqual(y1, 0, "harness: the red Restore line is drawn")
        return CGFloat(y1 - y0 + 1) / scale
    }

    func testAnUnsetRestoreLineIsTwelve() throws {
        let unset = try inkHeight(nil)
        let twelve = try inkHeight(12)
        let big = try inkHeight(24)
        NSLog("[g10-restore-size] cap ink unset=\(unset) 12=\(twelve) 24=\(big)")
        XCTAssertGreaterThan(big, twelve + 4, "CONTROL: an authored 24 draws taller caps than 12")
        XCTAssertEqual(unset, twelve, accuracy: 0.5, "an unset Restore line draws at 12, as an authored 12")
    }
}
