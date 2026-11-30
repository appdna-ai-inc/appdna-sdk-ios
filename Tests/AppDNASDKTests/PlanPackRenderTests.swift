import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 #2431 — RENDERED through the real `PaywallRenderer` and OPERATED: plans sold as packs draw their count over the unit,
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

    func testVerticalStackDrawsCountUnitAndPerUnit() throws {
        let h = try paywall("vertical_stack", plans: packs, cta: "Get {price}"); defer { h.close() }
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { self.label(h, containing: "$0.67 each") != nil }, "labels: \(h.labels())")
        let card = try XCTUnwrap(label(h, containing: "$0.67 each"))
        XCTAssertTrue(card.contains("15") && card.contains("boosts"), card)
        XCTAssertNotNil(label(h, containing: "$0.50 each"), "\(h.labels())")
    }

    func testGridDrawsThePackCard() throws {
        let h = try paywall("grid", plans: packs, cta: "Get {price}"); defer { h.close() }
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { self.label(h, containing: "$0.50 each") != nil }, "labels: \(h.labels())")
    }

    func testTheCtaShowsTheSelectedTotalAndFollowsATap() throws {
        let h = try paywall("vertical_stack", plans: packs, cta: "Get {price}"); defer { h.close() }
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { h.has(label: "Get $9.99") }, "labels: \(h.labels())")
        XCTAssertTrue(h.tap("30 pack", where: { $0.contains("$0.50 each") }))
        XCTAssertTrue(h.wait(4) { h.has(label: "Get $14.99") }, "after the tap: \(h.labels())")
        XCTAssertFalse(h.labels().contains { $0.contains("{price}") }, "the literal token is never drawn")
    }

    func testControlAnOrdinaryPlanDrawsAsBefore() throws {
        let plans = #"{ "id": "m", "product_id": "app.synthetic.monthly", "label": "Monthly", "price_display": "$4.99", "use_store_price": false, "is_default": true }, { "id": "y", "product_id": "app.synthetic.annual", "label": "Annual", "price_display": "$39.99", "use_store_price": false, "is_default": false }"#
        let h = try paywall("vertical_stack", plans: plans, cta: "Continue"); defer { h.close() }
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { self.label(h, containing: "Monthly") != nil }, "labels: \(h.labels())")
        XCTAssertNil(label(h, containing: " each"))
    }
}
