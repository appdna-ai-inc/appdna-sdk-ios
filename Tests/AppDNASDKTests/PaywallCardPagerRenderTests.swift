import XCTest
import SwiftUI
@testable import AppDNASDK

/// The `carousel_cards` plan style pages: one card per page, the next card comes on screen when the pager advances,
/// and it opens on the selected plan. A package test cannot synthesise a drag, so the pager is advanced through its
/// page control's accessibility increment (what VoiceOver does); the drag itself is proven by a device walk.
/// The plans sit in the bottom zone: a ScrollView's contents are not published to a package test's accessibility tree.
/// Synthetic plans only.
@MainActor
final class PaywallCardPagerRenderTests: XCTestCase {

    private func paywall(defaultIndex: Int, extra: String = "") throws -> HostedStep {
        let plans = ["One", "Two", "Three"].enumerated().map { i, name in
            "{ \"id\": \"p\(i)\", \"product_id\": \"app.synthetic.\(i)\", \"label\": \"Plan \(name)\", \"price_display\": \"$\(i + 1).99\", "
                + "\"use_store_price\": false, \"is_default\": \(i == defaultIndex) }"
        }.joined(separator: ",")
        let json = """
        { "id": "pw_pager", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "p", "type": "plans", "zone": "bottom", "config": { "plan_display_style": "carousel_cards", \(extra) "plans": [ \(plans) ] } },
            { "id": "c", "type": "cta", "config": {} } ] },
          "cta": { "text": "Continue" } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        h.spin(0.8)
        return h
    }

    private func element(_ h: HostedStep, id: String) -> NSObject? {
        h.elements().first { A11yTree.identifier($0) == id }
    }

    /// Whether the card naming `plan` is on screen (its frame inside the 393pt window).
    private func onScreen(_ h: HostedStep, _ plan: String) -> Bool {
        h.elements().contains { e in
            // The CTA names the selected plan ("Continue — Plan One") and never leaves the screen: it is not a card.
            guard let l = e.accessibilityLabel, l.contains(plan), !l.hasPrefix("Continue") else { return false }
            let f = e.accessibilityFrame
            return f.width > 0 && f.minX >= -1 && f.maxX <= 394
        }
    }

    func testThePagerAdvancesToTheNextCard() throws {
        let h = try paywall(defaultIndex: 0)
        defer { h.close() }
        let pager = try XCTUnwrap(element(h, id: "paywall.plans.card_pager"), "the card pager's page control is found: \(h.labels())")
        XCTAssertEqual(pager.accessibilityValue, "1 of 3")
        XCTAssertTrue(onScreen(h, "Plan One"), "CONTROL: the first card is on screen: \(h.labels())")
        XCTAssertFalse(onScreen(h, "Plan Two"), "CONTROL: the second card starts off screen")
        pager.accessibilityIncrement()
        h.spin(0.6)
        let after = try XCTUnwrap(element(h, id: "paywall.plans.card_pager"))
        XCTAssertEqual(after.accessibilityValue, "2 of 3", "the pager moved one page")
        XCTAssertTrue(onScreen(h, "Plan Two"), "the second card is on screen after paging: \(h.labels())")
        XCTAssertFalse(onScreen(h, "Plan One"), "the first card has moved off screen")
    }

    func testThePagerOpensOnTheSelectedPlan() throws {
        let h = try paywall(defaultIndex: 2)
        defer { h.close() }
        let pager = try XCTUnwrap(element(h, id: "paywall.plans.card_pager"), "\(h.labels())")
        XCTAssertEqual(pager.accessibilityValue, "3 of 3", "it opens on the selected (third) plan, as Android's pager does")
        XCTAssertTrue(onScreen(h, "Plan Three"))
    }

    /// `carousel_card_layout: name_row` pages through the same pager (it was a `TabView`, which did not page from a
    /// drag on a device). RED on the TabView version: there is no page control to find.
    func testANameRowCarouselPagesThroughTheCardPager() throws {
        let h = try paywall(defaultIndex: 0, extra: #""carousel_card_layout": "name_row","#)
        defer { h.close() }
        let pager = try XCTUnwrap(element(h, id: "paywall.plans.card_pager"), "name_row uses the card pager: \(h.labels())")
        XCTAssertEqual(pager.accessibilityValue, "1 of 3")
        XCTAssertTrue(onScreen(h, "Plan One"))
        pager.accessibilityIncrement()
        h.spin(0.6)
        XCTAssertEqual(try XCTUnwrap(element(h, id: "paywall.plans.card_pager")).accessibilityValue, "2 of 3")
        XCTAssertTrue(onScreen(h, "Plan Two"), "\(h.labels())")
    }
}
