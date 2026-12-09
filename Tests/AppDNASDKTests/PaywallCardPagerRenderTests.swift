import XCTest
import SwiftUI
@testable import AppDNASDK

/// The `carousel_cards` plan style pages: one card per page, the next card comes on screen when the pager advances,
/// and it opens on the selected plan. Synthetic plans only.
///
/// Two instruments, because the package-test accessibility tree does not publish the contents of a paywall's scroll
/// body on every simulator runtime (on iOS 18.5 and 26.2 a carousel paywall's tree holds only the close button and the
/// pinned CTA). So:
/// - the PAGER is hosted on its own, where the tree is published, and paged through its page control's accessibility
///   increment (what VoiceOver does; a package test cannot synthesise a drag, which a device walk proves);
/// - the PAYWALL is measured from its pixels: only the selected plan's card is filled red, so red on screen means the
///   carousel opened on the selected plan.
@MainActor
final class PaywallCardPagerRenderTests: XCTestCase {

    // MARK: - The pager on its own

    private func pager(initialPage: Int) -> HostedStep {
        let h = HostedStep(
            PaywallCardPager(count: 3, initialPage: initialPage, height: 200, dotHex: "#111111") { i in
                Button { } label: { Text("Card \(i + 1)").frame(maxWidth: .infinity, maxHeight: .infinity) }
            }
            .environment(\.colorScheme, .light))
        h.spin(0.6)
        return h
    }

    /// The page control (the dots), waited for: SwiftUI publishes the tree in parts, and a read returns as soon as it
    /// holds any label, so a single read can miss a control that is drawn. Found as VoiceOver finds it, by its label
    /// and its adjustable trait: the tree's element for it does not carry the view's accessibility identifier.
    private func pageControl(_ h: HostedStep) -> NSObject? {
        let find = { h.elements().first { $0.accessibilityLabel == "Plan" && $0.accessibilityTraits.contains(.adjustable) } }
        h.wait(HostedStep.lookupTimeout) { find() != nil }
        return find()
    }

    /// Whether the card labelled `name` is on screen (its frame inside the 393pt window).
    private func onScreen(_ h: HostedStep, _ name: String) -> Bool {
        h.elements().contains { e in
            guard (e.accessibilityLabel ?? "") == name else { return false }
            let f = e.accessibilityFrame
            return f.width > 0 && f.minX >= -1 && f.maxX <= 394
        }
    }

    func testThePagerAdvancesToTheNextCard() throws {
        let h = pager(initialPage: 0)
        defer { h.close() }
        let control = try XCTUnwrap(pageControl(h), "the page control is found: \(h.labels())")
        XCTAssertEqual(control.accessibilityValue, "1 of 3")
        XCTAssertTrue(onScreen(h, "Card 1"), "CONTROL: the first card is on screen: \(h.labels())")
        XCTAssertFalse(onScreen(h, "Card 2"), "CONTROL: the second card starts off screen")
        control.accessibilityIncrement()
        h.spin(0.6)
        let after = try XCTUnwrap(pageControl(h))
        XCTAssertEqual(after.accessibilityValue, "2 of 3", "the pager moved one page")
        XCTAssertTrue(onScreen(h, "Card 2"), "the second card is on screen after paging: \(h.labels())")
        XCTAssertFalse(onScreen(h, "Card 1"), "the first card has moved off screen")
    }

    func testThePagerOpensOnItsInitialPage() throws {
        let h = pager(initialPage: 2)
        defer { h.close() }
        let control = try XCTUnwrap(pageControl(h), "\(h.labels())")
        XCTAssertEqual(control.accessibilityValue, "3 of 3", "it opens on the initial page")
        XCTAssertTrue(onScreen(h, "Card 3"))
        XCTAssertFalse(onScreen(h, "Card 1"))
    }

    // MARK: - The pager inside a real paywall

    /// Red pixels in a render of a `carousel_cards` paywall whose plan `selectedIndex` is the default.
    /// With `markSelected`, only the selected plan's card is filled red (`selected_bg_color`).
    private func redPixels(selectedIndex: Int, markSelected: Bool) throws -> Int {
        let plans = ["One", "Two", "Three"].enumerated().map { i, name in
            "{ \"id\": \"p\(i)\", \"product_id\": \"app.synthetic.\(i)\", \"label\": \"Plan \(name)\", \"price_display\": \"$\(i + 1).99\", "
                + "\"use_store_price\": false, \"is_default\": \(i == selectedIndex) }"
        }.joined(separator: ",")
        let mark = markSelected ? ", \"selected_bg_color\": \"#FF0000\"" : ""
        let json = """
        { "id": "pw_pager", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "p", "type": "plans", "config": { "plan_display_style": "carousel_cards"\(mark), "plans": [ \(plans) ] } },
            { "id": "c", "type": "cta", "config": {} } ] },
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
        var red = 0
        for i in stride(from: 0, to: buf.count, by: 4) where buf[i] > 200 && buf[i + 1] < 60 && buf[i + 2] < 60 { red += 1 }
        return red
    }

    /// The selected (third) plan is the card on screen: its red fill is drawn. Had the carousel opened on the first
    /// plan, the red card would sit two pages to the right, clipped away.
    func testTheCarouselPaywallOpensOnTheSelectedPlan() throws {
        let unmarked = try redPixels(selectedIndex: 2, markSelected: false)
        XCTAssertEqual(unmarked, 0, "CONTROL: nothing else on this paywall is red")
        let marked = try redPixels(selectedIndex: 2, markSelected: true)
        XCTAssertGreaterThan(marked, 5_000, "the selected (third) plan's red card is on screen: \(marked) red pixels")
    }

    // MARK: - name_row (flows10, merged in from wip/flows10-v10dis 88b712e291)

    private func bottomZonePaywall(defaultIndex: Int, extra: String = "") throws -> HostedStep {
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
    private func planOnScreen(_ h: HostedStep, _ plan: String) -> Bool {
        h.elements().contains { e in
            // The CTA names the selected plan ("Continue — Plan One") and never leaves the screen: it is not a card.
            guard let l = e.accessibilityLabel, l.contains(plan), !l.hasPrefix("Continue") else { return false }
            let f = e.accessibilityFrame
            return f.width > 0 && f.minX >= -1 && f.maxX <= 394
        }
    }


    /// `carousel_card_layout: name_row` pages through the same pager (it was a `TabView`, which did not page from a
    /// drag on a device). RED on the TabView version: there is no page control to find. The plans sit in the bottom
    /// zone: a ScrollView's contents are not published to a package test's accessibility tree.
    func testANameRowCarouselPagesThroughTheCardPager() throws {
        let h = try bottomZonePaywall(defaultIndex: 0, extra: #""carousel_card_layout": "name_row","#)
        defer { h.close() }
        let pager = try XCTUnwrap(element(h, id: "paywall.plans.card_pager"), "name_row uses the card pager: \(h.labels())")
        XCTAssertEqual(pager.accessibilityValue, "1 of 3")
        XCTAssertTrue(planOnScreen(h, "Plan One"))
        pager.accessibilityIncrement()
        h.spin(0.6)
        XCTAssertEqual(try XCTUnwrap(element(h, id: "paywall.plans.card_pager")).accessibilityValue, "2 of 3")
        XCTAssertTrue(planOnScreen(h, "Plan Two"), "\(h.labels())")
    }
}
