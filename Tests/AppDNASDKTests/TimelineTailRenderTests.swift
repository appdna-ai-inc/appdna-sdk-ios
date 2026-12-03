import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 #2813 — the icon-disc timeline's rail continues below the last disc (`connector_tail`), RENDERED through the real
 `PaywallRenderer` in a key window and read back as pixels: the rail is a colour nothing else on the page uses (a solid
 #3366CC), so the rows that carry it run from the first disc to the rail's end. Each check runs its CONTROL (the same
 paywall without the key) in the same test. Android `TimelineTailRenderTest` is the same; the rule is pinned by the
 shared fixture `paywall_purchase_elements` (`timeline_tail`). Synthetic content only.
*/
@MainActor
final class TimelineTailRenderTests: XCTestCase {

    private func railBottom(_ extra: String) throws -> CGFloat {
        let json = """
        { "id": "pw_tl_tail", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "t", "type": "timeline", "config": { "marker_style": "icon_disc", "connector_width": 6, "line_color": "#3366CC", \(extra)
              "items": [ { "title": "Today", "icon": "lock", "icon_bg_color": "#FF7D1C" }, { "title": "Day 5", "icon": "bell", "icon_bg_color": "#FF7D1C" },
                         { "title": "Day 7", "icon": "star", "icon_bg_color": "#FF7D1C" } ] } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#FF8800", "text_color": "#FFFFFF" } } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        h.spin(0.8)
        _ = h.wait(HostedStep.lookupTimeout) { h.labels().contains { $0.contains("Continue") } }
        defer { h.close() }
        let size = CGSize(width: 393, height: 852)
        let img = SettledRender.image(of: h.host.view, size: size, minimum: 0.6, timeout: 6)
        guard let cg = img.cgImage else { return 0 }
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        guard let ctx = CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0 }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        var maxY = -1
        for y in 0..<hgt {
            for x in 0..<w {
                let i = (y * w + x) * 4
                // any visibly blue pixel of the rail (the tail fades, so a loose match)
                if Int(buf[i + 2]) > Int(buf[i]) + 40 && Int(buf[i + 2]) > Int(buf[i + 1]) + 20 { maxY = max(maxY, y); break }
            }
        }
        return maxY < 0 ? 0 : CGFloat(maxY) / (CGFloat(hgt) / size.height)
    }

    func testTheRailContinuesBelowTheLastDisc() throws {
        let control = try railBottom("")
        XCTAssertGreaterThan(control, 0, "CONTROL: the rail is drawn between the discs")
        let tailed = try railBottom(#""connector_tail": 60,"#)
        XCTAssertGreaterThan(tailed, control + 25, "a 60pt tail runs well past the last disc: \(tailed) vs \(control)")
    }

    func testResolveClampsAndTakesTheRailsLastColour() throws {
        let none = try JSONDecoder().decode(PaywallSectionData.self, from: Data("{}".utf8))
        XCTAssertEqual(PaywallPurchaseElements.connectorTail(none), 0)
        XCTAssertNil(PaywallPurchaseElements.connectorTailHex(none))
        let d = try JSONDecoder().decode(PaywallSectionData.self, from: Data(##"{"connector_tail":500,"line_color":"#AAAAAA"}"##.utf8))
        XCTAssertEqual(PaywallPurchaseElements.connectorTail(d), 120)
        XCTAssertEqual(PaywallPurchaseElements.connectorTailHex(d), "#AAAAAA")
    }
}
