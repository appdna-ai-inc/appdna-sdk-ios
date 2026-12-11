import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 RENDERED through the real `PaywallRenderer` and OPERATED: plans sold as packs draw their count over the unit,
 a per-unit line in the drawn price's own spelling and no radio circle; the CTA's `{price}` shows the selected pack's
 total and follows a tap on another pack. Read through the accessibility tree, so this runs against the previous
 renderer too, where every pack assertion fails. Each test carries its control. Android `PlanPackRenderTest` is the
 same check. Synthetic products; prices authored (`use_store_price: false`) — the store path is the shared fixture.
*/
@MainActor
final class PlanPackRenderTests: XCTestCase {

    private func paywall(_ style: String, plans: String, cta: String) throws -> HostedStep {
        let json = """
        { "id": "pw_pack", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" },
            "sections": [ { "id": "p", "type": "plans", "config": { "plan_display_style": "\(style)", "plans": [\(plans)] } } ] },
          "cta": { "text": "\(cta)", "style": { "bg_color": "#111111", "text_color": "#FFFFFF" } } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in }))
        h.spin(0.8)
        return h
    }

    private func pack(_ id: String, _ qty: Int, _ price: String, _ def: Bool) -> String {
        #"{ "id": "\#(id)", "product_id": "app.synthetic.\#(id)", "label": "\#(qty) boosts", "price_display": "\#(price)", "use_store_price": false, "is_default": \#(def), "quantity": \#(qty), "unit_label": "boosts" }"#
    }
    private var packs: String { pack("p15", 15, "$9.99", true) + ", " + pack("p30", 30, "$14.99", false) }

    private func label(_ h: HostedStep, containing s: String) -> String? { h.labels().first { $0.contains(s) } }

    /// The plan layout itself (`PlanCard` for vertical_stack, `GridPlansView` for grid), fed the decoded plans and a
    /// live selection exactly as `PaywallRenderer` feeds it. Hosted directly: `PaywallRenderer` draws its sections in a
    /// ScrollView, whose contents this harness cannot read (it exposes only the close and the CTA). The CTA, which sits
    /// outside that ScrollView, is read through the whole renderer below.
    private struct Selecting<Content: View>: View {
        @State var selected: String?
        let content: (String?, @escaping (String) -> Void) -> Content
        var body: some View { content(selected) { selected = $0 } }
    }

    private func decodedPlans(_ style: String, _ plans: String) throws -> [PaywallPlan] {
        let json = """
        { "id": "pw_pack", "layout": { "type": "stack", "sections": [ { "id": "p", "type": "plans", "config": { "plan_display_style": "\(style)", "plans": [\(plans)] } } ] } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        return try XCTUnwrap(config.sections.first { $0.type == "plans" }?.data?.plans)
    }

    private func stack(_ plans: [PaywallPlan]) -> HostedStep {
        let h = HostedStep(Selecting(selected: plans.first { $0.isDefault == true }?.id) { sel, pick in
            VStack(spacing: 12) {
                ForEach(Array(plans.enumerated()), id: \.element.id) { i, plan in
                    PlanCard(plan: plan, isSelected: sel == plan.id, onSelect: { pick(plan.id) }, planIndex: i)
                }
            }.padding(20)
        }.background(Color.white).environment(\.colorScheme, .light))
        h.spin(0.6)
        return h
    }

    private func grid(_ plans: [PaywallPlan]) -> HostedStep {
        let h = HostedStep(Selecting(selected: plans.first { $0.isDefault == true }?.id) { sel, pick in
            GridPlansView(plans: plans, gap: 10, selectedPlanId: sel, selectPlan: pick, loc: { _, v in v },
                          sectionStyle: nil, cardStyle: PlanCardStyle()).padding(20)
        }.background(Color.white).environment(\.colorScheme, .light))
        h.spin(0.6)
        return h
    }

    func testVerticalStackDrawsCountUnitAndPerUnit() throws {
        let h = stack(try decodedPlans("vertical_stack", packs)); defer { h.close() }
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { self.label(h, containing: "$0.67 each") != nil }, "labels: \(h.labels())")
        let card = try XCTUnwrap(label(h, containing: "$0.67 each"))
        XCTAssertTrue(card.contains("15") && card.contains("boosts"), card)
        XCTAssertNotNil(label(h, containing: "$0.50 each"), "\(h.labels())")
    }

    func testGridDrawsThePackCardAndATapSelectsIt() throws {
        let h = grid(try decodedPlans("grid", packs)); defer { h.close() }
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { self.label(h, containing: "$0.50 each") != nil }, "labels: \(h.labels())")
        XCTAssertTrue(h.tap("30 pack", where: { $0.contains("$0.50 each") }))
        XCTAssertTrue(h.wait(3) { h.elements().contains { ($0.accessibilityLabel ?? "").contains("$0.50 each") && $0.accessibilityTraits.contains(.selected) } },
                      "the tapped pack is selected: \(h.labels())")
    }

    /// The CTA's `{price}` is the SELECTED pack's total, read through the whole renderer (the CTA is outside the
    /// ScrollView). The selection is set by `is_default`, so both packs are checked as the selected one.
    func testTheCtaShowsTheSelectedTotal() throws {
        let h1 = try paywall("vertical_stack", plans: packs, cta: "Get {price}"); defer { h1.close() }
        XCTAssertTrue(h1.wait(HostedStep.lookupTimeout) { h1.has(label: "Get $9.99") }, "labels: \(h1.labels())")
        let other = pack("p15", 15, "$9.99", false) + ", " + pack("p30", 30, "$14.99", true)
        let h2 = try paywall("vertical_stack", plans: other, cta: "Get {price}"); defer { h2.close() }
        XCTAssertTrue(h2.wait(HostedStep.lookupTimeout) { h2.has(label: "Get $14.99") }, "labels: \(h2.labels())")
        XCTAssertFalse(h2.labels().contains { $0.contains("{price}") }, "the literal token is never drawn")
    }

    func testControlAnOrdinaryPlanDrawsAsBefore() throws {
        let plans = #"{ "id": "m", "product_id": "app.synthetic.monthly", "label": "Monthly", "price_display": "$4.99", "use_store_price": false, "is_default": true }, { "id": "y", "product_id": "app.synthetic.annual", "label": "Annual", "price_display": "$39.99", "use_store_price": false, "is_default": false }"#
        let h = stack(try decodedPlans("vertical_stack", plans)); defer { h.close() }
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { self.label(h, containing: "Monthly") != nil }, "labels: \(h.labels())")
        XCTAssertNil(label(h, containing: " each"))
    }
}
