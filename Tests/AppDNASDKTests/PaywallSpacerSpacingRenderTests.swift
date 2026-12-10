import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// A paywall spacer is the whole gap, as the console draws it: no `layout.spacing` below it, nor below the section right
/// above it (fixture `paywall_spacer_spacing`). RENDERED through the real `PaywallRenderer`: two magenta "H" lines with a
/// 30pt spacer between them, against the control of the same two lines with none. The old spacing drew 16 + 30 + 16.
@MainActor
final class PaywallSpacerSpacingRenderTests: XCTestCase {
    private func inkTops(_ middle: String) throws -> [CGFloat] {
        let line = ##"{ "type": "legal", "config": { "text": "H", "alignment": "center", "font_size": 20, "color": "#FF00FF", "text_color": "#FF00FF" } }"##
        let json = """
        { "id": "pw_spacer", "dismiss": { "allowed": false }, "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "a", \(line.dropFirst(2)), \(middle)
            { "id": "b", \(line.dropFirst(2)),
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
        var tops: [CGFloat] = []
        var inBand = false
        for y in 0..<hgt {
            var on = false
            for x in 0..<w { let i = (y * w + x) * 4
                if buf[i] > 200 && buf[i + 1] < 60 && buf[i + 2] > 200 { on = true; break } }
            if on && !inBand { tops.append(CGFloat(y) / scale) }
            inBand = on
        }
        return tops
    }

    func testASpacerIsTheWholeGapBetweenTwoSections() throws {
        let control = try inkTops("")
        let spaced = try inkTops(#"{ "id": "s", "type": "spacer", "config": { "height": 30 } },"#)
        NSLog("[g10-pw-spacer] control=\(control) spaced=\(spaced)")
        XCTAssertEqual(control.count, 2, "control: two magenta lines are drawn")
        XCTAssertEqual(spaced.count, 2, "two magenta lines around the spacer are drawn")
        guard control.count == 2, spaced.count == 2 else { return }
        let extra = (spaced[1] - spaced[0]) - (control[1] - control[0])
        // SPEC-569: sections stack edge to edge; a spacer's box is its height (30 / 0), and the two legal lines keep their
        // own 8 / 8 boxes either way, so the spacer adds exactly 30 (#3212's 14 was the old layout.spacing model).
        XCTAssertEqual(extra, 30, accuracy: 1.5, "a 30 spacer adds its height and nothing else between two sections")
    }
}
