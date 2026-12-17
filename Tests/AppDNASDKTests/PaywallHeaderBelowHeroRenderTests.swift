import XCTest
import SwiftUI
@testable import AppDNASDK

/// A header below another section (a hero image, a chart) keeps the whole width: the close control floats over the
/// section above it, not beside the title. Only a header that is the FIRST body section reserves the close control's
/// footprint on both sides.
@MainActor
final class PaywallHeaderBelowHeroRenderTests: XCTestCase {
    private let title = "A synthetic headline long enough to wrap across several lines on a phone"

    /// The title's drawn width in points: the horizontal extent of its pixels, drawn in a colour nothing else on the
    /// page uses. (The package-test accessibility tree does not publish the header's static text, so it is measured
    /// from the render instead.)
    private func titleWidth(headerFirst: Bool, fontSize: Int = 28) throws -> CGFloat {
        let header = "{ \"id\": \"h\", \"type\": \"header\", \"config\": { \"title\": \"\(title)\", \"title_style\": { \"color\": \"#FF0000\", \"font_size\": \(fontSize) } } }"
        let above = "{ \"id\": \"s\", \"type\": \"spacer\", \"config\": { \"spacer_height\": 120 } }"
        let sections = headerFirst ? header : "\(above), \(header)"
        let json = """
        { "id": "pw_header_width", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" },
            "sections": [ \(sections), { "id": "c", "type": "cta", "config": {} } ] },
          "plans": [ { "id": "y", "product_id": "app.synthetic.year", "label": "Annually", "price_display": "$59.99",
                       "use_store_price": false, "is_default": true } ],
          "dismiss": { "allowed": true, "style": "x_button" },
          "cta": { "text": "Continue" } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(0.8)
        let img = SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.6, timeout: 6)
        let cg = try XCTUnwrap(img.cgImage)
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        let ctx = try XCTUnwrap(CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        var minX = w, maxX = -1
        for row in 0..<hgt {
            for col in 0..<w {
                let i = (row * w + col) * 4
                if buf[i] > 200 && buf[i + 1] < 60 && buf[i + 2] < 60 { minX = min(minX, col); maxX = max(maxX, col) }
            }
        }
        XCTAssertGreaterThanOrEqual(maxX, 0, "CONTROL: the red title is drawn")
        return CGFloat(max(0, maxX - minX + 1)) * 393 / CGFloat(w)
    }

    func testAHeaderBelowAnotherSectionKeepsTheWholeWidth() throws {
        let first = try titleWidth(headerFirst: true)
        let below = try titleWidth(headerFirst: false)
        // CONTROL: the first-section header reserves the 48pt close footprint on each side (393 - 2*24 - 2*48 = 249).
        XCTAssertLessThanOrEqual(first, 258, "the first header leaves room for the close control: \(first)")
        // Below a section, the title's lines span the page padding only (393 - 2*24 = 345).
        XCTAssertGreaterThan(below, first + 60, "the header below a section is not narrowed: \(below) vs \(first)")
    }

    func testAFirstHeaderNoLongerAddsAnExtraSideMargin() throws {
        // 393 - 2*24 (page) - 2*48 (close) = 249. With the old extra 16pt per side no line could be wider than 217. At 25 pt bold the
        // title's widest line is ~237 wide in 249 and ~187 in 217 (measured with the system font); at 28 pt it is ~210 in both, so
        // the 28 pt title could not tell the two apart once the page padding became 24 (#2850).
        let first = try titleWidth(headerFirst: true, fontSize: 25)
        XCTAssertGreaterThan(first, 222, "only the close control's footprint is reserved, as on Android: \(first)")
    }
}
