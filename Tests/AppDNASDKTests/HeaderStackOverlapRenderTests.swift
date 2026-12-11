import XCTest
import SwiftUI
@testable import AppDNASDK

/**
 A header right under another header never draws its title on the one above, whatever margins the two carry.

 The REAL `PaywallRenderer`, drawn to pixels (the scroll body is invisible to the accessibility reader), the first title in
 red and the second in blue; the gap is the blue ink's top minus the red ink's bottom, in points (minus = text on text).
 Four shapes, each with a short, a longer and a wrapping pair of titles:
 - g1: the second header's `-40` top margin cancels its 40 (the shape most published paywalls use);
 - g2: a `-60` bottom margin under the first, a `52` top margin on the second;
 - g3: a `-60` bottom margin under the first and nothing on the second: overlapped before this change;
 - g4: no margins, `layout.spacing` `-60`: overlapped before this change.
 CONTROLS: the harness sees both titles, red above blue; and g3 is lowered only as far as g1 sits (both compose to 0), not more.
 Android `HeaderStackOverlapRenderTest`; console `PaywallPreview.header-stack-overlap`. Synthetic copy.
 */
@MainActor
final class HeaderStackOverlapRenderTests: XCTestCase {
    private static let titles: [(String, String)] = [
        ("Plan ahead", "Go further"),
        ("Plan your week ahead", "Go much further now"),
        ("Plan your whole week ahead with every list in one place", "Go much further with every list and every note together"),
    ]

    private static let shapes: [String: (spacing: Int, padding: Int, h1: String, h2: String)] = [
        "g1": (16, 20, #""margin": { "top": 32, "bottom": 0, "left": 20, "right": 20 }"#, #""margin": { "top": -40, "bottom": 0, "left": 20, "right": 20 }"#),
        "g2": (16, 20, #""margin": { "top": 0, "bottom": -60, "left": 0, "right": 0 }"#, #""margin": { "top": 52, "bottom": 0, "left": 0, "right": 0 }"#),
        "g3": (24, 32, #""margin": { "top": 0, "bottom": -60, "left": 0, "right": 0 }"#, #""margin": { "top": 0, "bottom": 52, "left": 0 }"#),
        "g4": (-60, 20, "", ""),
    ]

    /// (red bottom, blue top) in points, or nil when a colour is missing.
    private func gap(_ shape: String, _ titles: (String, String), firstIsLegal: Bool = false, firstOverride: String? = nil, secondExtra: String = "", needsRed: Bool = true) throws -> (gap: CGFloat, redBottom: CGFloat, blueTop: CGFloat) {
        let s = try XCTUnwrap(Self.shapes[shape])
        let first = firstOverride ?? (firstIsLegal
            ? ##"{ "id": "h1", "type": "legal", "config": { "text": "\##(titles.0)", "color": "#D00000" }, "style": { \##(s.h1) } }"##
            : ##"{ "id": "h1", "type": "header", "config": { "title": "\##(titles.0)", "title_style": { "alignment": "center", "font_size": 28, "font_weight": 700, "color": "#D00000" } }, "style": { \##(s.h1) } }"##)
        let json = """
        { "id": "stk", "name": "Stack", "layout": { "type": "stack", "spacing": \(s.spacing), "padding": \(s.padding),
            "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
          \(first),
          { "id": "h2", "type": "header", "config": { "title": "\(titles.1)"\(secondExtra),
            "title_style": { "alignment": "center", "font_size": 32, "font_weight": 700, "color": "#0000D0" },
            "subtitle": "Keep every list and note together in one place",
            "subtitle_style": { "alignment": "center", "font_size": 14, "font_weight": 400, "color": "#008000" } }, "style": { \(s.h2) } },
          { "id": "f", "type": "features", "config": { "items": [ { "title": "First row" }, { "title": "Second row" } ] } },
          { "id": "c", "type": "cta", "config": {} } ] },
          "plans": [ { "id": "a", "product_id": "app.synthetic.a", "label": "Yearly", "price_display": "$10/year", "is_default": true, "sort_order": 0 } ],
          "cta": { "text": "Continue", "style": { "bg_color": "#1E6B4E", "text_color": "#FFFFFF" } },
          "dismiss": { "type": "x_button", "allowed": true } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in }))
        defer { h.close() }
        let image = SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.8)
        let cg = try XCTUnwrap(image.cgImage)
        let w = cg.width, hh = cg.height
        var b = [UInt8](repeating: 0, count: w * hh * 4)
        b.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: w, height: hh, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hh))
        }
        var redBottom = -1, blueTop = Int.max
        // The top half: both titles sit there, and nothing else on this page is red or blue.
        for y in 0..<(hh / 2) { for x in 0..<w {
            let i = (y * w + x) * 4
            let r = Int(b[i]), g = Int(b[i + 1]), bl = Int(b[i + 2])
            if r > g + 90 && r > bl + 90 { redBottom = max(redBottom, y) }
            if bl > r + 110 && bl > g + 110 && g < 90 { blueTop = min(blueTop, y) }
        } }
        let scale = CGFloat(hh) / 852
        if needsRed { XCTAssertGreaterThanOrEqual(redBottom, 0, "CONTROL: the harness sees the first (red) title, \(shape)") }
        XCTAssertLessThan(blueTop, Int.max, "CONTROL: the harness sees the second (blue) title, \(shape)")
        let rb = CGFloat(redBottom + 1) / scale, bt = CGFloat(blueTop) / scale
        return (bt - rb, rb, bt)
    }

    func testNoHeaderTitleDrawsOnTheHeaderAboveInAnyShapeOrLength() throws {
        var failures: [String] = []
        for shape in ["g1", "g2", "g3", "g4"] {
            for (n, t) in Self.titles.enumerated() {
                let m = try gap(shape, t)
                print("[header-stack] ios \(shape) t\(n) gap=\(m.gap) redBottom=\(m.redBottom) blueTop=\(m.blueTop)")
                if m.gap < 0 { failures.append("\(shape) t\(n): \(m.gap)") }
            }
        }
        XCTAssertTrue(failures.isEmpty, "text on text (gap below 0): \(failures)")
    }

    func testControlTheLiftIsOnlyAsMuchAsTheOverlapNeeds() throws {
        // g1 composes to exactly 0 (the 40 cancelled), and g3 is lifted to 0: the same title pair sits the same distance apart.
        let g1 = try gap("g1", Self.titles[0]).gap, g3 = try gap("g3", Self.titles[0]).gap
        XCTAssertEqual(g3, g1, accuracy: 1, "g3 lowered to where g1 sits, not further")
        // and a shape that already clears (g2) is not moved: its second title keeps its authored 52 + 40 - 60 = 32 above the gap g1 has.
        XCTAssertEqual(try gap("g2", Self.titles[0]).gap - g1, 32, accuracy: 1)
    }

    /// Measured on 0a591c2996 (8 Dec): a red legal line with g3's `-60` bottom margin over a header draws +37.0 / +35.0 clear,
    /// because the header's own 40 covers it. Kept as a print, beside the asserting shape below.
    func testMeasureALegalLineWithANegativeMarginOverAHeader() throws {
        for (n, t) in Self.titles.prefix(2).enumerated() {
            let m = try gap("g3", t, firstIsLegal: true)
            print("[header-stack] ios legal-over-header g3 t\(n) gap=\(m.gap) redBottom=\(m.redBottom) blueTop=\(m.blueTop)")
        }
    }

    /// Text never draws on text under ANY text section. A legal line with a `-90` bottom margin over a header whose
    /// `top_inset` is 0 (the shape is manufactured: the default 40 hides it). Overlapped before this rule.
    func testAHeaderUnderALegalLineWithANegativeMarginNeverDrawsOnIt() throws {
        var failures: [String] = []
        for (n, t) in Self.titles.prefix(2).enumerated() {
            let legal = ##"{ "id": "h1", "type": "legal", "config": { "text": "\##(t.0)", "color": "#D00000" }, "style": { "margin": { "top": 0, "bottom": -90, "left": 0, "right": 0 } } }"##
            let m = try gap("g3", t, firstOverride: legal, secondExtra: #", "top_inset": 0"#)
            print("[header-stack] ios legal-90-over-header-inset0 t\(n) gap=\(m.gap)")
            if m.gap < 0 { failures.append("t\(n): \(m.gap)") }
        }
        XCTAssertTrue(failures.isEmpty, "text on text under a legal line: \(failures)")
    }

    /// CONTROL: a negative margin still pulls a title over a hero image (media). The header's title rises by exactly the
    /// margin difference, 60, as authored: no lift. (The image does not load on the test host; only the title is measured.)
    func testControlATitleIsStillPulledOverAHeroImage() throws {
        func blueTop(_ bottom: Int) throws -> CGFloat {
            let hero = ##"{ "id": "h1", "type": "image", "config": { "image_url": "https://example.invalid/hero.png", "height": 200 }, "style": { "margin": { "top": 0, "bottom": \##(bottom), "left": 0, "right": 0 } } }"##
            return try gap("g3", Self.titles[0], firstOverride: hero, needsRed: false).blueTop
        }
        // -10 and -70, not 0 and -60: an all-zero margin is "no margin" and takes `layout.spacing` instead.
        let flush = try blueTop(-10), pulled = try blueTop(-70)
        print("[header-stack] ios hero bottom-10 blueTop=\(flush) bottom-70 blueTop=\(pulled)")
        XCTAssertEqual(flush - pulled, 60, accuracy: 1, "the title rises 60 over the hero, as authored")
    }
}
