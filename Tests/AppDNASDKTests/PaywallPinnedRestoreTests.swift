import XCTest
import SwiftUI
@testable import AppDNASDK

/**
 A Restore Purchases link in a `legal` section pinned to the bottom zone restores, placed ABOVE the CTA section (the
 bottom-zone group draws it) and, as the control, BELOW it (the pinned-legal group). The REAL `PaywallRenderer` in a key
 window, pressed through accessibility. Android `PaywallPinnedRestoreTest` asserts the same. Synthetic content only.
 */
@MainActor
final class PaywallPinnedRestoreTests: XCTestCase {
    private final class Count { var n = 0 }

    private func restores(aboveCta: Bool) throws -> Int {
        let legal = #"{ "id": "l", "type": "legal", "zone": "bottom", "config": { "text": "Renews until you cancel.", "links": [ { "label": "Restore Purchases", "action": "restore" } ] } }"#
        let cta = #"{ "id": "c", "type": "cta", "zone": "bottom", "config": {} }"#
        let json = """
        {
          "id": "pinned_restore", "name": "Pinned restore",
          "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "h", "type": "header", "config": { "title": "Pitch" } },
            { "id": "p", "type": "plans", "zone": "bottom", "config": { "plan_display_style": "radio_list" } },
            \(aboveCta ? legal + "," + cta : cta + "," + legal)
          ] },
          "plans": [ { "id": "a", "product_id": "a", "label": "Yearly", "price_display": "$10/year", "is_default": true, "sort_order": 0 } ],
          "cta": { "text": "Continue" }
        }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let count = Count()
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: { count.n += 1 }, onDismiss: { _ in }))
        defer { h.close() }
        let link = { h.elements().first { $0.accessibilityLabel == "Restore Purchases" } }
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { link() != nil }, "the link is on screen: \(h.labels())")
        _ = link()?.accessibilityActivate()
        h.spin(0.4)
        return count.n
    }

    func testPinnedAboveTheCtaRestores() throws { XCTAssertEqual(try restores(aboveCta: true), 1) }

    func testControlPinnedBelowTheCtaRestores() throws { XCTAssertEqual(try restores(aboveCta: false), 1) }
}
