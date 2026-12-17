import XCTest
import SwiftUI
@testable import AppDNASDK

/*
 OPERATES the real `PaywallRenderer` with a `single_hero` plans section pinned in the bottom zone (outside the body's
 ScrollView, whose contents this harness cannot read). The section's own dispatch is under test, not a copy of it:
 with a more-plans label one tap shows every plan with no second toggle; with no label the DEFAULT plan is the hero and
 "More options" reveals the others. Control: `vertical_stack` with a label shows every plan after the same tap.
 Synthetic products.
*/
@MainActor
final class SingleHeroOperateTests: XCTestCase {
    private func host(_ style: String, label: String?) throws -> HostedStep {
        let l = label.map { #", "more_plans_label": "\#($0)""# } ?? ""
        let json = """
        { "id": "pw", "layout": { "type": "stack", "sections": [
          { "id": "h", "type": "header", "config": { "title": "Synthetic" } },
          { "id": "p", "type": "plans", "zone": "bottom", "config": { "plan_display_style": "\(style)"\(l), "plans": [
            { "id": "month", "product_id": "app.synthetic.month", "label": "Monthly", "price_display": "$9.99", "use_store_price": false },
            { "id": "year", "product_id": "app.synthetic.year", "label": "Yearly", "price_display": "$49.99", "use_store_price": false, "is_default": true } ] } } ] } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in }))
        h.spin(1)
        return h
    }
    private func shown(_ h: HostedStep, _ s: String) -> Bool { h.labels().contains { $0.contains(s) } }

    func testOneTapOnTheLinkShowsEveryPlanWithNoSecondToggle() throws {
        let h = try host("single_hero", label: "Show other plans"); defer { h.close() }
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { h.has(label: "Show other plans") }, "the link: \(h.labels())")
        XCTAssertFalse(shown(h, "Monthly"), "the other plan waits: \(h.labels())")
        XCTAssertTrue(h.tap("the link") { $0 == "Show other plans" })
        XCTAssertTrue(h.wait(3) { self.shown(h, "Monthly") && self.shown(h, "Yearly") }, "every plan: \(h.labels())")
        XCTAssertFalse(shown(h, "More options"), "no second toggle: \(h.labels())")
    }
    func testWithNoLabelTheDefaultPlanIsTheHeroAndTheToggleShowsTheOther() throws {
        let h = try host("single_hero", label: nil); defer { h.close() }
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { self.shown(h, "Yearly") }, "the default plan is the hero: \(h.labels())")
        XCTAssertFalse(shown(h, "Monthly"), "the other plan waits behind the toggle: \(h.labels())")
        XCTAssertTrue(h.tap("the toggle") { $0 == "More options" })
        XCTAssertTrue(h.wait(3) { self.shown(h, "Monthly") }, "the other plan: \(h.labels())")
        XCTAssertTrue(shown(h, "Hide options"), "\(h.labels())")
    }
    func testControlAVerticalStackWithALabelShowsEveryPlanAfterTheSameTap() throws {
        let h = try host("vertical_stack", label: "Show other plans"); defer { h.close() }
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { h.has(label: "Show other plans") }, "\(h.labels())")
        XCTAssertTrue(h.tap("the link") { $0 == "Show other plans" })
        XCTAssertTrue(h.wait(3) { self.shown(h, "Monthly") && self.shown(h, "Yearly") }, "\(h.labels())")
    }
}
