import XCTest
import SwiftUI
@testable import AppDNASDK

/// On an image or a video page nothing opaque sits behind the pinned CTA group, so the scroll body must end above it.
/// Before, the body scrolled under the pinned group and its rows were drawn through the gaps around the CTA.
@MainActor
final class PaywallPinnedZoneBodyRenderTests: XCTestCase {

    /// A tall body of solid red blocks over a page background of `background`, with a pinned dark CTA.
    private func paywall(background: String) throws -> PaywallConfig {
        let block = ##"{ "type": "header", "config": { "title": "Block" }, "style": { "container": { "background": { "type": "color", "color": "#FF0000" }, "padding": { "top": 90, "bottom": 90 } } } }"##
        let blocks = (0..<6).map { i in block.replacingOccurrences(of: #""type": "header""#, with: #""id": "b\#(i)", "type": "header""#) }
        let json = """
        { "id": "pw_pinned_body", "layout": { "type": "stack", "background": \(background),
            "sections": [ \(blocks.joined(separator: ",")), { "id": "c", "type": "cta", "config": {} } ] },
          "plans": [ { "id": "y", "product_id": "app.synthetic.year", "label": "Annually", "price_display": "$59.99",
                       "use_store_price": false, "is_default": true } ],
          "cta": { "text": "Continue", "style": { "bg_color": "#111111", "text_color": "#FFFFFF" } } }
        """
        return try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
    }

    /// Red pixels from the pinned CTA's top edge (the first row of its #111111 fill) down, and above it.
    private func redPixels(_ config: PaywallConfig) -> (inBand: Int, above: Int) {
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(0.8)
        let size = CGSize(width: 393, height: 852)
        let img = SettledRender.image(of: h.host.view, size: size, minimum: 0.6, timeout: 6)
        guard let cg = img.cgImage else { return (0, 0) }
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        guard let ctx = CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return (0, 0) }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        func px(_ row: Int, _ col: Int) -> (Int, Int, Int) {
            let i = (row * w + col) * 4
            return (Int(buf[i]), Int(buf[i + 1]), Int(buf[i + 2]))
        }
        // The pinned CTA's top edge: scanning up from the bottom, the last row of the first run where the dark fill spans half the width.
        var bandTop = hgt
        for row in stride(from: hgt - 1, through: 0, by: -1) {
            var dark = 0
            for col in 0..<w { let (r, g, b) = px(row, col); if abs(r - 0x11) < 8 && abs(g - 0x11) < 8 && abs(b - 0x11) < 8 { dark += 1 } }
            if dark > w / 2 { bandTop = row } else if bandTop < hgt { break }
        }
        XCTAssertLessThan(bandTop, hgt, "CONTROL: the pinned CTA's dark fill is found")
        var inBand = 0, above = 0
        for row in 0..<hgt {
            for col in 0..<w {
                let i = (row * w + col) * 4
                guard buf[i] > 230, buf[i + 1] < 30, buf[i + 2] < 30 else { continue }
                if row >= bandTop { inBand += 1 } else { above += 1 }
            }
        }
        return (inBand, above)
    }

    func testOnAnImagePageTheBodyIsNotDrawnUnderThePinnedCta() throws {
        let r = redPixels(try paywall(background: #"{ "type": "image", "image_url": "" }"#))
        XCTAssertGreaterThan(r.above, 10_000, "CONTROL: the red body is drawn above the pinned zone")
        XCTAssertLessThan(r.inBand, 50, "the body must end above the pinned CTA, not show around it: \(r)")
    }

    func testOnAVideoPageTheBodyIsNotDrawnUnderThePinnedCta() throws {
        let r = redPixels(try paywall(background: #"{ "type": "video", "video_url": "" }"#))
        XCTAssertGreaterThan(r.above, 10_000, "CONTROL: the red body is drawn above the pinned zone")
        XCTAssertLessThan(r.inBand, 50, "the body must end above the pinned CTA, not show around it: \(r)")
    }

    /// A colour page keeps today's look: the opaque backdrop hides the body under the pinned group, and the
    /// body still scrolls the full height (the clip applies only where there is no backdrop).
    func testControlAColourPageKeepsItsOpaqueBackdrop() throws {
        let r = redPixels(try paywall(background: ##"{ "type": "color", "value": "#FFFFFF" }"##))
        XCTAssertGreaterThan(r.above, 10_000, "CONTROL: the red body is drawn")
        XCTAssertLessThan(r.inBand, 50, "the backdrop hides the body under the pinned CTA: \(r)")
    }
}
