import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 A whole paywall document, decoded the way the SDK decodes it, RENDERED through the real `PaywallRenderer` in a key
 window (393 x 852 pt) and read back as an RGBA buffer. Shared by the render tests that read the pinned group's
 pixels (`PaywallCtaLooksRenderTests` pinned fade, `FooterNoteHelpRenderTests`, `ConsentGapRenderTests`).
*/
@MainActor
enum PaywallPagePixels {
    struct Px {
        let w: Int, h: Int, buf: [UInt8]
        /// Pixels per point.
        var scale: Double { Double(h) / 852 }
        func rgb(_ x: Int, _ y: Int) -> (Int, Int, Int) {
            let i = (y * w + x) * 4
            return (Int(buf[i]), Int(buf[i + 1]), Int(buf[i + 2]))
        }
        func matches(_ x: Int, _ y: Int, _ c: (Int, Int, Int), tol: Int = 14) -> Bool {
            let p = rgb(x, y)
            return abs(p.0 - c.0) < tol && abs(p.1 - c.1) < tol && abs(p.2 - c.2) < tol
        }
        func count(_ c: (Int, Int, Int), tol: Int = 14) -> Int {
            var n = 0
            for y in 0..<h { for x in 0..<w where matches(x, y, c, tol: tol) { n += 1 } }
            return n
        }
        /// Pixels for which `test` holds.
        func count(where test: ((Int, Int, Int)) -> Bool) -> Int {
            var n = 0
            for y in 0..<h { for x in 0..<w where test(rgb(x, y)) { n += 1 } }
            return n
        }
        /// The rows (from `from` down) holding at least `minRun` pixels of the colour: (first, last), or nil.
        func rows(_ c: (Int, Int, Int), minRun: Int, from: Int = 0) -> (Int, Int)? {
            var first: Int?, last: Int?
            for y in max(from, 0)..<h {
                var n = 0
                for x in 0..<w where matches(x, y, c) { n += 1 }
                if n >= minRun { if first == nil { first = y }; last = y }
            }
            guard let f = first, let l = last else { return nil }
            return (f, l)
        }
    }

    static func render(_ json: String) throws -> Px {
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(0.8)
        let img = SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.6, timeout: 6)
        guard let cg = img.cgImage else { return Px(w: 0, h: 0, buf: []) }
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        if let ctx = CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                               space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        }
        return Px(w: w, h: hgt, buf: buf)
    }

    /// A white page: one plan in the bottom zone, then a cta section carrying `ctaConfig` (JSON members, no braces),
    /// and a CTA drawn in `ctaHex`. Synthetic content only.
    static func pinnedPaywall(ctaConfig: String, ctaHex: String = "#000000") -> String {
        let extra = ctaConfig.isEmpty ? "" : ", " + ctaConfig
        return """
        { "id": "pw_px", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "p", "type": "plans", "zone": "bottom", "config": { "plans": [
              { "id": "y", "product_id": "app.synthetic.year", "label": "Annual", "price_display": "$59.99", "period": "year",
                "use_store_price": false, "is_default": true } ] } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase"\(extra) } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "\(ctaHex)", "text_color": "#FFFFFF" } } }
        """
    }
}
