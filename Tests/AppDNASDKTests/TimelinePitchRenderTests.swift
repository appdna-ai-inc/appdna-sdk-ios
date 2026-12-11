import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// An icon-disc timeline step is as tall as the console draws it: the subtitle's lines at the body line height (1.5 x
/// 15pt), so with a 40pt disc, a 16pt title and a two-line subtitle the discs sit ~87pt apart (console: 10 + 20 + 2 + 45 +
/// gap 10). Before, the subtitle used the system's ~1.2, ~10pt tighter per step. Discs are magenta, read as pixels.
@MainActor
final class TimelinePitchRenderTests: XCTestCase {
    func testTwoLineStepsArePitchedAsOnTheConsole() throws {
        let json = """
        { "id": "pw_tl", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "t", "type": "timeline", "config": { "marker_style": "icon_disc", "disc_size": 40, "title_font_size": 16,
              "item_subtitle_font_size": 15, "compact": true, "connector_color": "#FFFFFF", "line_color": "#FFFFFF", "items": [
                { "title": "Today", "subtitle": "Line one of the step\\nline two of the step", "icon": "lock", "icon_bg_color": "#FF00FF", "icon_color": "#FF00FF" },
                { "title": "Later", "subtitle": "Line one of the step\\nline two of the step", "icon": "lock", "icon_bg_color": "#FF00FF", "icon_color": "#FF00FF" } ] } },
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
        // rows holding magenta, grouped into bands (one band per disc)
        var bands: [(Int, Int)] = []; var start = -1
        for y in 0..<hgt {
            var hit = false
            for x in 0..<w { let i = (y * w + x) * 4; if buf[i] > 220 && buf[i + 1] < 40 && buf[i + 2] > 220 { hit = true; break } }
            if hit && start < 0 { start = y }; if !hit && start >= 0 { bands.append((start, y)); start = -1 }
        }
        let discs = bands.map { (CGFloat($0.0) / scale, CGFloat($0.1 - $0.0) / scale) }.filter { $0.1 > 30 }
        NSLog("[g10-timeline] discs=\(discs)")
        XCTAssertEqual(discs.count, 2, "control: two 40pt discs are drawn")
        guard discs.count == 2 else { return }
        XCTAssertEqual(discs[1].0 - discs[0].0, 87, accuracy: 3, "two-line steps are pitched as on the console")
    }
}
