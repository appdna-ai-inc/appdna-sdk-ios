import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 The paywall vocabulary's `fire` is an OUTLINE flame on every surface (the console draws lucide `Flame`, Android the
 outlined fire icon): iOS maps it to the `flame` symbol instead of the colour emoji. Rendered through the real
 `PaywallRenderer` as a plan card's bottom-banner badge icon and read back as pixels: the colour emoji inks saturated
 orange / red that nothing else on the page uses. The CONTROL (the emoji typed into the badge text) proves the harness
 sees it. Pinned by the shared fixture `icon_name_resolution` (`lucide:fire|drawn`). Synthetic content only.
*/
@MainActor
final class FireIconOutlineTests: XCTestCase {

    func testFireMapsToTheOutlineFlameSymbol() {
        XCTAssertEqual(IconMapping.lucideToSFSymbol["fire"], "flame")
        XCTAssertNotNil(UIImage(systemName: "flame"))
    }

    private func orangeInk(badge: String, icon: String?) throws -> Int {
        let iconKey = icon.map { #", "badge_icon": "\#($0)""# } ?? ""
        let json = """
        { "id": "pw_fire", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "p", "type": "plans", "config": { "plan_display_style": "vertical_stack", "badge_position": "bottom_banner",
              "badge_text_color": "#111111" \(iconKey), "plans": [
              { "id": "y", "product_id": "app.synthetic.year", "label": "Yearly", "price_display": "$4.00",
                "use_store_price": false, "is_default": true, "badge": "\(badge)" } ] } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#111111", "text_color": "#FFFFFF" } } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        h.spin(0.8)
        _ = h.wait(HostedStep.lookupTimeout) { h.labels().contains { $0.contains("Continue") } }
        defer { h.close() }
        let img = SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.6, timeout: 6)
        guard let cg = img.cgImage else { return 0 }
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        guard let ctx = CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0 }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        var hits = 0
        for i in stride(from: 0, to: buf.count, by: 4) where Int(buf[i]) > 200 && Int(buf[i + 1]) < 170 && Int(buf[i + 2]) < 90 { hits += 1 }
        return hits
    }

    func testTheBadgeFlameDrawsNoColourEmoji() throws {
        XCTAssertGreaterThan(try orangeInk(badge: "\u{1F525} 15% OFF", icon: nil), 20, "CONTROL: the harness sees a colour emoji")
        XCTAssertEqual(try orangeInk(badge: "15% OFF", icon: "fire"), 0, "badge_icon fire draws a monochrome outline flame")
    }
}
