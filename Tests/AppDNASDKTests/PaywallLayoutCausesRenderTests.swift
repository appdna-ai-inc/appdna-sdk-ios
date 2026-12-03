import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 Plan-card and pinned-group layouts found by rebuilding real paywalls, RENDERED through the real `PaywallRenderer` in a
 key window (`HostedStep`) and read back as pixels: the selection circle before the plan (`radio_position: leading`) or
 not at all (`none`) in its authored colours, a badge at the name row's trailing edge inside the card
 (`badge_position: trailing`), a `text_link` dismiss inked for the pinned panel it sits on, and a minimal testimonial's
 author as a pill. Each colour is one nothing else on the page uses, so where its pixels sit says where the element
 was drawn. Android has the same checks (`PaywallLayoutCausesRenderTest`); the decodes are pinned by the shared fixture
 `paywall_purchase_elements`. Each check carries its control. Synthetic content only.
*/
@MainActor
final class PaywallLayoutCausesRenderTests: XCTestCase {

    private func host(_ json: String) throws -> HostedStep {
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        h.spin(0.8)
        _ = h.wait(HostedStep.lookupTimeout) { h.labels().contains { $0.contains("Continue") } }
        return h
    }

    /// A white page with two plan cards in the bottom zone (the harness reads the pinned group) and an orange CTA.
    private func plansPaywall(_ plansConfig: String) throws -> HostedStep {
        try host("""
        { "id": "pw_lc", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "p", "type": "plans", "zone": "bottom", "config": { \(plansConfig) "plans": [
              { "id": "y", "product_id": "app.synthetic.year", "label": "Annual", "price_display": "$59.99",
                "use_store_price": false, "is_default": true, "badge": "SAVE 40%" },
              { "id": "m", "product_id": "app.synthetic.month", "label": "Monthly", "price_display": "$9.99",
                "use_store_price": false, "is_default": false } ] } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#FF8800", "text_color": "#FFFFFF" } } }
        """)
    }

    /// Pixels of this colour (within `tol`) in the hosted paywall, and their mean x / y in points.
    private func pixels(in h: HostedStep, hex: UInt32, tol: Int = 10) -> (count: Int, meanX: CGFloat, meanY: CGFloat) {
        let size = CGSize(width: 393, height: 852)
        let img = SettledRender.image(of: h.host.view, size: size, minimum: 0.6, timeout: 6)
        guard let cg = img.cgImage else { return (0, 0, 0) }
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        guard let ctx = CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return (0, 0, 0) }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        let r = Int((hex >> 16) & 0xFF), g = Int((hex >> 8) & 0xFF), b = Int(hex & 0xFF)
        var n = 0, sx = 0, sy = 0
        for y in 0..<hgt {
            for x in 0..<w {
                let i = (y * w + x) * 4
                if abs(Int(buf[i]) - r) <= tol && abs(Int(buf[i + 1]) - g) <= tol && abs(Int(buf[i + 2]) - b) <= tol {
                    n += 1; sx += x; sy += y
                }
            }
        }
        let scaleX = CGFloat(w) / size.width, scaleY = CGFloat(hgt) / size.height
        return n == 0 ? (0, 0, 0) : (n, CGFloat(sx) / CGFloat(n) / scaleX, CGFloat(sy) / CGFloat(n) / scaleY)
    }

    // MARK: radio_position

    func testRadioPositionLeadingDrawsTheCirclesOnTheLeftInTheirAuthoredColours() throws {
        let h = try plansPaywall(##""radio_position": "leading", "radio_color": "#1E40FF", "radio_unselected_color": "#FF2D55","##)
        defer { h.close() }
        let sel = pixels(in: h, hex: 0x1E40FF), unsel = pixels(in: h, hex: 0xFF2D55)
        XCTAssertGreaterThan(sel.count, 40, "the selected circle is drawn in radio_color")
        XCTAssertGreaterThan(unsel.count, 20, "the unselected ring is drawn in radio_unselected_color")
        XCTAssertLessThan(sel.meanX, 393 / 3, "the selected circle sits at the card's leading edge: x \(sel.meanX)")
        XCTAssertLessThan(unsel.meanX, 393 / 3, "and so does the ring: x \(unsel.meanX)")
    }

    func testControlTrailingRadioDrawsTheCircleOnTheRight() throws {
        let h = try plansPaywall(##""radio_color": "#1E40FF","##)
        defer { h.close() }
        let sel = pixels(in: h, hex: 0x1E40FF)
        XCTAssertGreaterThan(sel.count, 40)
        XCTAssertGreaterThan(sel.meanX, 393 * 2 / 3, "CONTROL: unset radio_position trails: x \(sel.meanX)")
    }

    func testRadioPositionNoneDrawsNoCircle() throws {
        let h = try plansPaywall(##""radio_position": "none", "radio_color": "#1E40FF", "radio_unselected_color": "#FF2D55","##)
        defer { h.close() }
        XCTAssertLessThan(pixels(in: h, hex: 0x1E40FF).count, 10)
        XCTAssertLessThan(pixels(in: h, hex: 0xFF2D55).count, 10)
        XCTAssertTrue(h.labels().contains { $0.contains("Monthly") }, "the plans still draw: \(h.labels())")
    }

    func testAGroupedListWithLeadingRadioDrawsTheRowCircleOnTheLeft() throws {
        let h = try plansPaywall(##""plan_display_style": "grouped_list", "radio_position": "leading", "radio_color": "#1E40FF","##)
        defer { h.close() }
        let sel = pixels(in: h, hex: 0x1E40FF)
        XCTAssertGreaterThan(sel.count, 40)
        XCTAssertLessThan(sel.meanX, 393 / 3, "x \(sel.meanX)")
    }

    func testControlAGroupedListKeepsTheCircleAfterThePrice() throws {
        let h = try plansPaywall(##""plan_display_style": "grouped_list", "radio_color": "#1E40FF","##)
        defer { h.close() }
        XCTAssertGreaterThan(pixels(in: h, hex: 0x1E40FF).meanX, 393 * 2 / 3)
    }

    // MARK: badge_position: trailing

    func testATrailingBadgeSitsInsideTheCardAtTheTrailingEdge() throws {
        let h = try plansPaywall(##""radio_position": "leading", "badge_position": "trailing", "badge_bg_color": "#00C853", "radio_color": "#1E40FF","##)
        defer { h.close() }
        let badge = pixels(in: h, hex: 0x00C853), circle = pixels(in: h, hex: 0x1E40FF)
        XCTAssertGreaterThan(badge.count, 100, "the badge is drawn")
        XCTAssertGreaterThan(badge.meanX, 393 * 0.6, "at the trailing edge: x \(badge.meanX)")
        XCTAssertGreaterThan(badge.meanY, circle.meanY - 30, "inside the first card, not straddling above it: badge y \(badge.meanY), circle y \(circle.meanY)")
    }

    func testControlAnInlineBadgeSitsBesideTheName() throws {
        let h = try plansPaywall(##""radio_position": "leading", "badge_position": "inline", "badge_bg_color": "#00C853","##)
        defer { h.close() }
        XCTAssertLessThan(pixels(in: h, hex: 0x00C853).meanX, 393 * 0.55)
    }

    // MARK: text_link dismiss ink

    /// A purple page, the plans in the body (white ink on purple), and a white panel behind the pinned CTA group, so the
    /// only dark pixels anywhere are the text_link's.
    private func panelPaywall(dismissColor: String?) throws -> HostedStep {
        let colour = dismissColor.map { ##", "color": "\##($0)""## } ?? ""
        return try host("""
        { "id": "pw_dl", "dismiss": { "allowed": true, "style": "text_link"\(colour) },
          "layout": { "type": "stack", "background": { "type": "color", "value": "#6A2CFF" }, "sections": [
            { "id": "h", "type": "header", "config": { "title": "A synthetic title" } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase", "pinned_panel_color": "#FFFFFF", "pinned_panel_radius": 0 } } ] },
          "plans": [ { "id": "y", "product_id": "app.synthetic.year", "label": "Annual", "price_display": "$59.99",
                       "use_store_price": false, "is_default": true } ],
          "cta": { "text": "Continue", "style": { "bg_color": "#FF8800", "text_color": "#FFFFFF" } } }
        """)
    }

    func testOnAWhitePinnedPanelTheTextLinkIsInkedDark() throws {
        let h = try panelPaywall(dismissColor: nil)
        defer { h.close() }
        // The ink is #111827 at 0.7 on white, (88, 93, 104): tol 120, as Android's twin test; the page's white ink is far outside it.
        XCTAssertGreaterThan(pixels(in: h, hex: 0x000000, tol: 120).count, 30, "dark glyphs on the white panel")
    }

    func testAnAuthoredDismissColourInksTheTextLink() throws {
        let h = try panelPaywall(dismissColor: "#1E40FF")
        defer { h.close() }
        XCTAssertGreaterThan(pixels(in: h, hex: 0x1E40FF, tol: 40).count, 30)
    }

    // MARK: testimonial author pill

    private func testimonial(_ extra: String) throws -> HostedStep {
        try host("""
        { "id": "pw_tm", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "t", "type": "testimonial", "zone": "bottom", "config": { "layout": "minimal", "quote": "A synthetic quote about the product.",
              "author_name": "reader_01" \(extra) } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "plans": [ { "id": "y", "product_id": "app.synthetic.year", "label": "Annual", "price_display": "$59.99",
                       "use_store_price": false, "is_default": true } ],
          "cta": { "text": "Continue", "style": { "bg_color": "#FF8800", "text_color": "#FFFFFF" } } }
        """)
    }

    func testAuthorBgColorDrawsTheAuthorAsAPillWithoutTheDash() throws {
        let h = try testimonial(##", "author_bg_color": "#00C2A8""##)
        defer { h.close() }
        XCTAssertGreaterThan(pixels(in: h, hex: 0x00C2A8).count, 300, "the capsule is filled")
        XCTAssertFalse(h.labels().contains { $0.contains("— reader_01") }, "no dash: \(h.labels())")
    }

    func testControlWithoutAuthorBgColorTheAuthorIsTheDashCaption() throws {
        let h = try testimonial("")
        defer { h.close() }
        XCTAssertLessThan(pixels(in: h, hex: 0x00C2A8).count, 10)
    }

    // MARK: carousel_cards name_row

    func testANameRowCarouselCardDrawsTheNameWithoutAPrice() throws {
        let h = try plansPaywall(##""plan_display_style": "carousel_cards", "carousel_card_layout": "name_row", "selected_border_color": "#1E40FF","##)
        defer { h.close() }
        XCTAssertTrue(h.labels().contains { $0.contains("Annual") }, "\(h.labels())")
        XCTAssertFalse(h.labels().contains { $0.contains("$59.99") && !$0.contains("Continue") }, "no price on the card: \(h.labels())")
        XCTAssertGreaterThan(pixels(in: h, hex: 0x1E40FF).count, 200, "the selected card's border is drawn")
    }

    func testControlACarouselCardKeepsItsPrice() throws {
        let h = try plansPaywall(##""plan_display_style": "carousel_cards","##)
        defer { h.close() }
        XCTAssertTrue(h.labels().contains { $0.contains("$59.99") }, "\(h.labels())")
    }

    func testATextLinkDrawsItsAuthoredWords() throws {
        let h = try host("""
        { "id": "pw_dt", "dismiss": { "allowed": true, "style": "text_link", "text": "NO THANKS" },
          "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "plans": [ { "id": "y", "product_id": "app.synthetic.year", "label": "Annual", "price_display": "$59.99",
                       "use_store_price": false, "is_default": true } ],
          "cta": { "text": "Continue", "style": { "bg_color": "#FF8800", "text_color": "#FFFFFF" } } }
        """)
        defer { h.close() }
        XCTAssertTrue(h.labels().contains("NO THANKS"), "\(h.labels())")
    }

    // MARK: header top inset

    func testTheHeaderTopInsetIsFortyOnlyAsTheFirstSection() {
        XCTAssertEqual(PaywallHeaderInset.topInset(isFirstSection: true), 40)
        XCTAssertEqual(PaywallHeaderInset.topInset(isFirstSection: false), 0)
    }

    // MARK: balanced header wrap

    func testATwoLineHeaderTitleWrapsBalancedNarrowerThanTheColumn() throws {
        let h = try host(##"""
        { "id": "pw_bw", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "h", "type": "header", "zone": "bottom", "config": { "title": "Take control of every dollar", "text_wrap": "balance" } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "plans": [ { "id": "y", "product_id": "app.synthetic.year", "label": "Annual", "price_display": "$59.99",
                       "use_store_price": false, "is_default": true } ],
          "cta": { "text": "Continue", "style": { "bg_color": "#FF8800", "text_color": "#FFFFFF" } } }
        """##)
        defer { h.close() }
        let title = try XCTUnwrap(h.elements().first { ($0.accessibilityLabel ?? "").contains("Take control") }, "\(h.labels())")
        let f = title.accessibilityFrame
        XCTAssertGreaterThan(f.height, 50, "two lines of a 28pt title: \(f)")
        XCTAssertLessThan(f.width, 393 * 0.75, "balanced: the block is narrower than the full column: \(f)")
    }
}
