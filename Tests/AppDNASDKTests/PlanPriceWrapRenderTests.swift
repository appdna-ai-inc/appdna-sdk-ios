// PlanPriceWrapRenderTests.swift
//
// #2388 — A PRICE NEVER BREAKS INSIDE THE NUMBER. Rendered through the real `PaywallRenderer`, read
// back as pixels.
//
// The defect: in a side-by-side (`horizontal_scroll`) plan card, the price and its period sat in a
// bare HStack. When the store's price was longer than the authored one, SwiftUI compressed both
// texts and the price wrapped mid-number — "$14.9 /month" with a stray "9" on the line below.
//
// The instrument: the price is painted pure red (`price_color`), and nothing else on the page is. A
// price drawn on one line is ONE horizontal band of red rows; a price that wrapped is TWO. The
// negative control in the same test draws a price that is two lines by construction and requires
// the counter to see two bands — otherwise "one band" could mean a blank render.
import XCTest
import SwiftUI
import UIKit
import CryptoKit
@testable import AppDNASDK

@MainActor
final class PlanPriceWrapRenderTests: XCTestCase {

    private func render(_ json: String, width: CGFloat) throws -> CGImage {
        let size = CGSize(width: width, height: 852)
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let view = PaywallRenderer(
            config: config,
            onPlanSelected: { _, _ in },
            onRestore: {},
            onDismiss: { _ in }
        ).frame(width: size.width, height: size.height)
        let host = UIHostingController(rootView: view)
        host.view.bounds = CGRect(origin: .zero, size: size)
        host.view.backgroundColor = .white
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        let image = SettledRender.image(of: host.view, size: size, minimum: 0.8)
        return try XCTUnwrap(image.cgImage)
    }

    private func rgba(_ cg: CGImage) -> (bytes: [UInt8], w: Int, h: Int) {
        let w = cg.width, h = cg.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        bytes.withUnsafeMutableBytes { buf in
            let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            ctx?.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        return (bytes, w, h)
    }

    /// Runs of rows holding red ink — one per drawn line of the price. A gap of a couple of rows
    /// inside a glyph (anti-aliasing) does not split a band; a line break does.
    private func redBands(_ cg: CGImage) -> (bands: Int, ink: Int) {
        let (b, w, h) = rgba(cg)
        var rows: [Int] = []
        var ink = 0
        for y in 0..<h {
            var hit = false
            for x in 0..<w {
                let i = (y * w + x) * 4
                if b[i] > 200 && b[i + 1] < 80 && b[i + 2] < 80 { hit = true; ink += 1 }
            }
            if hit { rows.append(y) }
        }
        var bands = rows.isEmpty ? 0 : 1
        for k in 1..<max(rows.count, 1) where rows[k] - rows[k - 1] > 3 { bands += 1 }
        return (bands, ink)
    }

    /// The issue's shape: two side-by-side cards, `card_height` 100, a long first price with its period.
    private func paywall(price: String, period: String = "/month") -> String {
        """
        {
          "id": "render_price_wrap",
          "layout": {
            "type": "stack",
            "background": { "type": "color", "value": "#FFFFFF" },
            "sections": [
              { "id": "p", "type": "plans", "config": { "plan_display_style": "horizontal_scroll", "card_height": 100,
                "plans": [
                  { "id": "m", "product_id": "app.synthetic.monthly", "label": "Monthly", "price_display": "\(price)",
                    "period": "\(period)", "price_color": "#FF0000", "is_default": true },
                  { "id": "y", "product_id": "app.synthetic.annual", "label": "Annual", "price_display": "$79.99",
                    "period": "/year", "is_default": false }
                ] } }
            ]
          },
          "cta": { "text": "Continue", "style": { "bg_color": "#111111", "text_color": "#FFFFFF" } }
        }
        """
    }

    /// Negative control: a price that is two lines BY CONSTRUCTION must count as two bands, or a
    /// single band below proves nothing.
    func testTheHarnessSeesAPriceOnTwoLines() throws {
        let cg = try render(paywall(price: "$14.9\\n9"), width: 393)
        let r = redBands(cg)
        print("[price-wrap] ios control bands=\(r.bands) ink=\(r.ink)")
        XCTAssertEqual(r.bands, 2, "the control price is two lines; the counter must see two")
    }

    /// The defect: a long price in a narrow side-by-side card stays on ONE line.
    func testALongPriceInANarrowCardNeverWrapsInsideTheNumber() throws {
        let prices = ["$14.99", "CHF 149.90", "R$ 1.249,90", "14,99 €"]
        for width in [320.0, 375.0, 393.0, 402.0] {
            for price in prices {
                let r = redBands(try render(paywall(price: price), width: CGFloat(width)))
                print("[price-wrap] ios width=\(Int(width)) price=\(price) bands=\(r.bands) ink=\(r.ink)")
                XCTAssertGreaterThan(r.ink, 20, "\(price) at \(Int(width))pt drew no price at all")
                XCTAssertEqual(r.bands, 1, "\(price) at \(Int(width))pt wrapped inside the number (\(r.bands) lines)")
            }
        }
    }

    /// A price that already fitted is drawn as before: one line, beside its period. The hash is
    /// printed so a before/after run can compare the frame byte for byte.
    func testAShortPriceStillSitsBesideItsPeriod() throws {
        let cg = try render(paywall(price: "$3,99"), width: 393)
        let r = redBands(cg)
        let png = try XCTUnwrap(UIImage(cgImage: cg).pngData())
        let hash = SHA256.hash(data: png).map { String(format: "%02x", $0) }.joined().prefix(16)
        print("[price-wrap] ios short bands=\(r.bands) ink=\(r.ink) sha=\(hash)")
        XCTAssertEqual(r.bands, 1)
    }
}
