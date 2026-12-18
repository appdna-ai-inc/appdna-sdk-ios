import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 A plans section with `more_plans_label`, OPERATED in a key window (`HostedStep`; activate = a VoiceOver double-tap):
 the collapsed view the renderer draws (`PaywallMorePlansCollapsed`, fed exactly as `PaywallRenderer.plansSection`
 feeds it) shows ONE plan as a plain summary under the link; activating the link reveals every plan (here the real
 `PlanCard`s, as the vertical stack draws them) and the link is gone. Hosted directly: `PaywallRenderer` draws its body
 in a ScrollView, whose contents this harness cannot read. The decode and the resolver are pinned by the shared
 fixture `paywall_more_plans`. This file composes its own copy of the section, so it does NOT see the renderer's dispatch:
 `SingleHeroOperateTests` operates the real `PaywallRenderer`. Controls: a blank label
 is no collapse; without a label every plan is drawn. Synthetic products.
*/
@MainActor
final class MorePlansRenderTests: XCTestCase {

    private func plans(label: String?) throws -> (String?, [PaywallPlan]) {
        let l = label.map { #", "more_plans_label": "\#($0)""# } ?? ""
        let json = """
        { "id": "pw", "layout": { "type": "stack", "sections": [ { "id": "p", "type": "plans", "config": {
          "plan_display_style": "vertical_stack"\(l), "plans": [
            { "id": "month", "product_id": "app.synthetic.month", "label": "Monthly", "price_display": "$9.99", "use_store_price": false },
            { "id": "year", "product_id": "app.synthetic.year", "label": "$49.99 a year", "description": "Share with up to 5 people",
              "price_display": "$49.99", "use_store_price": false, "is_default": true } ] } } ] } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let d = try XCTUnwrap(config.sections.first?.data)
        return (PaywallMorePlans.label(d.morePlansLabel), d.plans ?? [])
    }

    /// The plans section as `plansSection` composes it: collapsed until revealed, then the vertical stack of cards.
    private struct Section: View {
        let label: String?
        let plans: [PaywallPlan]
        @State var revealed = false
        @State var selected: String?
        var body: some View {
            let summaryId = PaywallMorePlans.summaryId(plans.map { ($0.id, $0.isDefault == true) }, selectedId: selected)
            let idx = plans.firstIndex(where: { $0.id == summaryId }) ?? 0
            VStack(spacing: 12) {
                if let label, !revealed {
                    PaywallMorePlansCollapsed(label: label, plan: plans.indices.contains(idx) ? plans[idx] : nil, planIndex: idx,
                                              ink: .black, loc: { _, v in v }, onReveal: { revealed = true })
                } else {
                    ForEach(Array(plans.enumerated()), id: \.element.id) { i, p in
                        PlanCard(plan: p, isSelected: selected == p.id, onSelect: { selected = p.id }, planIndex: i)
                    }
                }
            }
            .padding(20)
        }
    }

    private func host(_ label: String?) throws -> HostedStep {
        let (l, p) = try plans(label: label)
        let h = HostedStep(Section(label: l, plans: p).background(Color.white).environment(\.colorScheme, .light))
        h.spin(0.6)
        return h
    }

    private func shown(_ h: HostedStep, _ s: String) -> Bool { h.labels().contains { $0.contains(s) } }

    func testOnePlanAsASummaryUnderTheLinkAndActivatingItRevealsEveryPlan() throws {
        let h = try host("Show other plans"); defer { h.close() }
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { h.has(label: "Show other plans") }, "the link: \(h.labels())")
        XCTAssertTrue(shown(h, "$49.99 a year"), "the default plan is the summary: \(h.labels())")
        XCTAssertTrue(shown(h, "Share with up to 5 people"), "with its description: \(h.labels())")
        XCTAssertFalse(shown(h, "Monthly"), "the other plan waits behind the link")
        XCTAssertTrue(h.tap("the link") { $0 == "Show other plans" })
        XCTAssertTrue(h.wait(3) { self.shown(h, "Monthly") }, "every plan after the reveal: \(h.labels())")
        XCTAssertFalse(h.has(label: "Show other plans"), "the link is gone")
    }

    func testControlABlankLabelIsNoCollapse() throws {
        let h = try host("   "); defer { h.close() }
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { self.shown(h, "Monthly") }, "\(h.labels())")
        XCTAssertFalse(h.has(label: "Show other plans"))
    }

    func testControlWithoutALabelEveryPlanIsDrawn() throws {
        let h = try host(nil); defer { h.close() }
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { self.shown(h, "Monthly") && self.shown(h, "$49.99 a year") }, "\(h.labels())")
    }
    // MARK: - through the whole renderer: the pinned bottom zone (outside the ScrollView, so readable)

    private func pinned(defaultYear: Bool) throws -> HostedStep {
        let json = """
        { "id": "pw_pin", "layout": { "type": "stack", "background": { "type": "color", "value": "#E5E7EB" }, "sections": [
            { "id": "h", "type": "header", "config": { "title": "Go further" } },
            { "id": "p", "type": "plans", "zone": "bottom", "config": { "plan_display_style": "vertical_stack", "more_plans_label": "Show other plans", "plans": [
              { "id": "month", "product_id": "app.synthetic.month", "label": "Monthly", "price_display": "$9.99", "use_store_price": false },
              { "id": "year", "product_id": "app.synthetic.year", "label": "$49.99 a year", "description": "Share with up to 5 people",
                "price_display": "$49.99", "use_store_price": false, "is_default": \(defaultYear) } ] } },
            { "id": "c", "type": "cta", "zone": "bottom", "config": {} } ] },
          "cta": { "text": "Get {price}", "style": { "bg_color": "#111111", "text_color": "#FFFFFF" } } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        h.spin(1.0)
        return h
    }

    /// What you see is what you buy: the summary is the plan the CTA would purchase (its `{price}`), default or not.
    func testTheSummaryIsThePlanTheCtaBuys() throws {
        let h = try pinned(defaultYear: true); defer { h.close() }
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { h.has(label: "Get $49.99") }, "the CTA: \(h.labels())")
        XCTAssertTrue(shown(h, "$49.99 a year"), "the summary is the plan the CTA buys: \(h.labels())")
        XCTAssertFalse(shown(h, "Monthly"))
    }

    func testWithNoDefaultTheSummaryIsTheFirstPlanWhichIsWhatTheCtaBuys() throws {
        let h = try pinned(defaultYear: false); defer { h.close() }
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { h.has(label: "Get $9.99") }, "the CTA: \(h.labels())")
        XCTAssertTrue(shown(h, "Monthly"), "the summary: \(h.labels())")
    }
}
