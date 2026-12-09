import XCTest
import SwiftUI
@testable import AppDNASDK

/**
 Every paywall header keeps 40pt above its title, below another section too. Two headers pinned to the bottom zone (a scroll
 body is invisible to the accessibility reader), measured between their titles through the REAL `PaywallRenderer`.
 CONTROL: an authored `top_inset` of 0 is honoured. Android `HeaderTopInsetRenderTest`. Synthetic copy.
 */
@MainActor
final class HeaderTopInsetRenderTests: XCTestCase {
    private func gap(_ second: String) throws -> CGFloat {
        let json = """
        { "id": "hdr", "name": "Headers", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
          { "id": "s", "type": "spacer", "config": { "height": 10 } },
          { "id": "h1", "type": "header", "zone": "bottom", "config": { "title": "First title" } },
          { "id": "h2", "type": "header", "zone": "bottom", "config": { "title": "Second title"\(second) } },
          { "id": "c", "type": "cta", "config": {} } ] },
          "plans": [ { "id": "a", "product_id": "a", "label": "Yearly", "price_display": "$10/year", "is_default": true, "sort_order": 0 } ],
          "cta": { "text": "Continue" } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in }))
        defer { h.close() }
        let find = { (label: String) in h.elements().first { $0.accessibilityLabel == label } }
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { find("First title") != nil && find("Second title") != nil }, "\(h.labels())")
        let a = try XCTUnwrap(find("First title")).accessibilityFrame, b = try XCTUnwrap(find("Second title")).accessibilityFrame
        XCTAssertGreaterThan(b.minY, a.minY, "CONTROL: in order")
        return b.minY - a.maxY
    }

    func testASecondHeaderKeepsFortyAboveItsTitle() throws {
        XCTAssertEqual(try gap("") - gap(", \"top_inset\": 0"), 40, accuracy: 1)
    }

    func testControlAnAuthoredInsetIsHonoured() throws {
        XCTAssertEqual(try gap(", \"top_inset\": 25") - gap(", \"top_inset\": 0"), 25, accuracy: 1)
    }
}
