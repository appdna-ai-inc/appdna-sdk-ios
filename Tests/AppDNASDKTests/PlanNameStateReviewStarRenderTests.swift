import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 RENDERED through the real `PaywallRenderer` in a key window and read back as pixels, each check beside its
 CONTROL in the same test:
  - the plan name per selection state (`selected_name_*` / `unselected_name_*`): each name is drawn in its state's colour
    (colours nothing else on the page uses, so the rows that carry one are that name's glyph height), and the look
    follows the selection (the other plan selected by default draws the selected look);
  - the review stars' `star_size` / `star_style: outline` on a `social_proof` app rating and a `reviews_carousel`, and the
    social proof's `star_color`, which this renderer drew as a fixed amber.
 Android `PlanNameStateReviewStarRenderTest` is the same; the rules are pinned by `paywall_purchase_elements`
 (`plan_name_state`, `review_stars`). Synthetic content only.
*/
@MainActor
final class PlanNameStateReviewStarRenderTests: XCTestCase {

    private func render(_ sections: String) throws -> CGImage {
        let json = """
        { "id": "pw_2792", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            \(sections),
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#222222", "text_color": "#FFFFFF" } } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(0.8)
        _ = h.wait(HostedStep.lookupTimeout) { h.labels().contains { $0.contains("Continue") } }
        let img = SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.6, timeout: 6)
        return try XCTUnwrap(img.cgImage)
    }

    /// (pixel count, row span in points) of the colour `rgb` (within `tol`).
    private func measure(_ cg: CGImage, _ rgb: UInt32, tol: Int = 24) -> (count: Int, rows: CGFloat) {
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        guard let ctx = CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return (0, 0) }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        let r = Int((rgb >> 16) & 0xFF), g = Int((rgb >> 8) & 0xFF), b = Int(rgb & 0xFF)
        var n = 0, minY = Int.max, maxY = -1
        for y in 0..<hgt {
            var hits = 0
            for x in 0..<w {
                let i = (y * w + x) * 4
                if abs(Int(buf[i]) - r) <= tol && abs(Int(buf[i + 1]) - g) <= tol && abs(Int(buf[i + 2]) - b) <= tol { hits += 1 }
            }
            n += hits
            if hits > 2 { minY = min(minY, y); maxY = max(maxY, y) }
        }
        return (n, maxY < 0 ? 0 : CGFloat(maxY - minY + 1) / (CGFloat(hgt) / 852))
    }

    private func plans(_ extra: String, yearlyDefault: Bool = true) -> String {
        """
        { "id": "p", "type": "plans", "config": { "plan_display_style": "vertical_stack" \(extra), "plans": [
          { "id": "y", "product_id": "app.synthetic.year", "label": "Yearly", "price_display": "$4.00", "use_store_price": false, "is_default": \(yearlyDefault) },
          { "id": "m", "product_id": "app.synthetic.month", "label": "Monthly", "price_display": "$9.00", "use_store_price": false, "is_default": \(!yearlyDefault) } ] } }
        """
    }

    private let state = ##", "selected_name_color": "#C0157A", "selected_name_font_size": 30, "unselected_name_color": "#1E88E5", "unselected_name_font_size": 12"##

    func testThePlanNameTakesTheSelectedAndUnselectedLook() throws {
        let control = try render(plans(""))
        XCTAssertEqual(measure(control, 0xC0157A).count, 0, "CONTROL: nothing is #C0157A without the keys")
        XCTAssertEqual(measure(control, 0x1E88E5).count, 0, "CONTROL: nothing is #1E88E5 without the keys")

        let img = try render(plans(state))
        let sel = measure(img, 0xC0157A), unsel = measure(img, 0x1E88E5)
        XCTAssertGreaterThan(sel.count, 40, "the selected name is drawn in #C0157A")
        XCTAssertGreaterThan(unsel.count, 10, "the unselected name is drawn in #1E88E5")
        XCTAssertGreaterThan(sel.rows, unsel.rows * 1.8, "a 30pt selected name over a 12pt unselected one: \(sel.rows) vs \(unsel.rows)")

        // The look belongs to the selection, not the plan: with Monthly selected, the selected colour moves to it.
        let swapped = try render(plans(state, yearlyDefault: false))
        let s2 = measure(swapped, 0xC0157A), u2 = measure(swapped, 0x1E88E5)
        XCTAssertGreaterThan(s2.count, 40); XCTAssertGreaterThan(u2.count, 10)
        XCTAssertNotEqual(sel.count, s2.count, "a different word ('Monthly' vs 'Yearly') carries the selected colour")
    }

    func testAPlansOwnLabelColourStillWins() throws {
        let img = try render(plans(state).replacingOccurrences(of: ##""label": "Yearly","##, with: ##""label": "Yearly", "label_color": "#2E7D32","##))
        XCTAssertGreaterThan(measure(img, 0x2E7D32).count, 40, "the plan's own label_color draws its name")
        XCTAssertEqual(measure(img, 0xC0157A).count, 0, "…so the selected colour is not drawn on it")
    }

    private func socialProof(_ extra: String) -> String {
        ##"{ "id": "s", "type": "social_proof", "config": { "sub_type": "app_rating", "rating": 5, "star_color": "#E53935" "## + extra + " } }"
    }

    func testSocialProofStarsTakeColourSizeAndOutline() throws {
        let filled = measure(try render(socialProof("")), 0xE53935)
        XCTAssertGreaterThan(filled.count, 300, "star_color draws the stars red (it was a fixed amber): \(filled.count)")
        XCTAssertLessThan(filled.rows, 24, "CONTROL: today's .body star")
        let big = measure(try render(socialProof(##", "star_size": 36"##)), 0xE53935)
        XCTAssertGreaterThan(big.rows, filled.rows * 1.6, "star_size 36 draws taller stars: \(big.rows) vs \(filled.rows)")
        let outline = measure(try render(socialProof(##", "star_style": "outline""##)), 0xE53935)
        XCTAssertGreaterThan(outline.count, 0, "outline stars are drawn")
        XCTAssertLessThan(outline.count, filled.count * 6 / 10, "an outline star has far fewer coloured pixels: \(outline.count) vs \(filled.count)")
    }

    private func carousel(_ extra: String) -> String {
        ##"{ "id": "r", "type": "reviews_carousel", "config": { "reviews": [ { "text": "A synthetic review", "author": "A. Tester", "rating": 5 } ], "star_color": "#E53935", "auto_scroll": false "## + extra + " } }"
    }

    func testCarouselStarsTakeSizeAndOutline() throws {
        let filled = measure(try render(carousel("")), 0xE53935)
        XCTAssertGreaterThan(filled.count, 60, "CONTROL: filled red stars")
        let big = measure(try render(carousel(##", "star_size": 32"##)), 0xE53935)
        XCTAssertGreaterThan(big.rows, filled.rows * 1.6, "star_size 32 draws taller stars: \(big.rows) vs \(filled.rows)")
        let outline = measure(try render(carousel(##", "star_style": "outline""##)), 0xE53935)
        XCTAssertGreaterThan(outline.count, 0)
        XCTAssertLessThan(outline.count, filled.count * 7 / 10, "an outline star has fewer coloured pixels: \(outline.count) vs \(filled.count)")
    }

    func testResolveClampsAndUnsetIsToday() throws {
        func data(_ cfg: String) throws -> PaywallSectionData? {
            try JSONDecoder().decode(PaywallConfig.self, from: Data(##"{"id":"p","layout":{"type":"stack","sections":[{"id":"s","type":"plans","config":{"## .appending(cfg).appending("}}]}}").utf8)).sections.first?.data
        }
        let none = PaywallPurchaseElements.planNameState(try data(""), selected: true)
        XCTAssertNil(none.color); XCTAssertNil(none.size)
        let s = PaywallPurchaseElements.planNameState(try data(##""selected_name_font_size":99,"selected_name_color":" #00AA00 ""##), selected: true)
        XCTAssertEqual(s.color, "#00AA00"); XCTAssertEqual(s.size, 48)
        XCTAssertEqual(PaywallPurchaseElements.reviewStarLook(try data(##""star_size":2,"star_style":"Outline ""##)).size, 8)
        XCTAssertTrue(PaywallPurchaseElements.reviewStarLook(try data(##""star_style":"Outline ""##)).outline)
        XCTAssertFalse(PaywallPurchaseElements.reviewStarLook(try data("")).outline)
    }
}
