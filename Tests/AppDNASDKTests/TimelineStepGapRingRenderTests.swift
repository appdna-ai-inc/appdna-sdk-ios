import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 RENDERED through the real `PaywallRenderer` in a key window and read back as pixels: an icon-disc timeline item's
 `icon_border_color` draws a red ring inside that white disc (no ring unset, the CONTROL), wider with
 `disc_border_width`; `step_gap` lengthens the timeline by the added space under each step, which moves the blue
 heading under it down. Android `TimelineStepGapRingRenderTest` is the same; the rules are pinned by the shared fixture
 `paywall_purchase_elements` (`timeline_step_gap`, `timeline_disc_ring`). Synthetic content only.
*/
@MainActor
final class TimelineStepGapRingRenderTests: XCTestCase {

    /// (red pixel count, the top row of the blue heading under the timeline) of the rendered paywall.
    private func render(_ extra: String, ring: String?) throws -> (red: Int, blueTop: Int, scale: CGFloat) {
        let r = ring.map { #", "icon_border_color": "\#($0)""# } ?? ""
        let json = """
        { "id": "pw_gap", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "t", "type": "timeline", "config": { "marker_style": "icon_disc", "disc_size": 40,
              "title_text_color": "#CCCCCC", "subtitle_text_color": "#CCCCCC", "items": [
              { "title": "Today", "subtitle": "Step one", "icon_bg_color": "#FFFFFF" },
              { "title": "Later", "subtitle": "Step two", "icon_bg_color": "#FFFFFF"\(r) },
              { "title": "Last", "subtitle": "Step three", "icon_bg_color": "#FFFFFF" } ] \(extra) } },
            { "id": "n", "type": "header", "config": { "title": "Next", "title_style": { "color": "#0044FF", "font_size": 28 } } },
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
        guard let cg = img.cgImage else { return (0, 0, 1) }
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        guard let ctx = CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return (0, 0, 1) }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        var red = 0, blueTop = Int.max
        for y in 0..<hgt { for x in 0..<w {
            let i = (y * w + x) * 4
            let rr = Int(buf[i]), gg = Int(buf[i + 1]), bb = Int(buf[i + 2])
            if rr > 200, gg < 60, bb < 60 { red += 1 }
            if rr < 40, gg < 110, bb > 200, y < blueTop { blueTop = y }
        } }
        return (red, blueTop, CGFloat(w) / 393)
    }

    func testIconBorderColorRingsItsDisc() throws {
        let plain = try render("", ring: nil)
        XCTAssertEqual(plain.red, 0, "CONTROL: no ring, no red")
        let thin = try render("", ring: "#FF0000")
        XCTAssertGreaterThan(thin.red, 60, "the second disc is ringed")
        let thick = try render(#", "disc_border_width": 4"#, ring: "#FF0000")
        XCTAssertGreaterThan(thick.red, thin.red * 2, "a 4 pt ring: \(thick.red) vs 1 pt \(thin.red)")
    }

    func testStepGapMovesTheContentBelowDown() throws {
        let base = try render("", ring: nil)
        XCTAssertLessThan(base.blueTop, Int.max, "CONTROL: the heading under the timeline is drawn")
        let wide = try render(#", "step_gap": 40"#, ring: nil)
        // two gaps of (40 - 18) pt = 44 pt lower, at the render's scale.
        let moved = CGFloat(wide.blueTop - base.blueTop) / base.scale
        XCTAssertEqual(moved, 44, accuracy: 3, "heading moved \(moved) pt")
        let compact = try render(#", "compact": true"#, ring: nil)
        XCTAssertEqual(CGFloat(compact.blueTop - base.blueTop) / base.scale, -16, accuracy: 3, "CONTROL: compact keeps 10 pt")
    }

    func testResolvers() throws {
        let none = try JSONDecoder().decode(PaywallSectionData.self, from: Data("{}".utf8))
        XCTAssertEqual(PaywallPurchaseElements.timelineStepGap(none), 18)
        let compact = try JSONDecoder().decode(PaywallSectionData.self, from: Data(#"{"compact":true}"#.utf8))
        XCTAssertEqual(PaywallPurchaseElements.timelineStepGap(compact), 10)
        let gap = try JSONDecoder().decode(PaywallSectionData.self, from: Data(#"{"step_gap":80,"compact":true}"#.utf8))
        XCTAssertEqual(PaywallPurchaseElements.timelineStepGap(gap), 48)
        let ringed = try JSONDecoder().decode(PaywallSectionData.self,
            from: Data(#"{"disc_border_width":0.2,"items":[{"icon_border_color":" #D4D4D8 "}]}"#.utf8))
        let r = PaywallPurchaseElements.discRing(ringed.items![0], ringed)
        XCTAssertEqual(r?.hex, "#D4D4D8")
        XCTAssertEqual(r?.width, 0.5)
    }
}
