import XCTest
import SwiftUI
@testable import AppDNASDK

/// A header below another section (a hero image, a chart) keeps the whole width: the close control floats over the
/// section above it, not beside the title. Only a header that is the FIRST body section reserves the close control's
/// footprint on both sides.
@MainActor
final class PaywallHeaderBelowHeroRenderTests: XCTestCase {
    private let title = "A synthetic headline long enough to wrap across several lines on a phone"

    private func titleFrame(headerFirst: Bool) throws -> CGRect {
        let header = "{ \"id\": \"h\", \"type\": \"header\", \"config\": { \"title\": \"\(title)\" } }"
        let above = "{ \"id\": \"s\", \"type\": \"spacer\", \"config\": { \"spacer_height\": 120 } }"
        let sections = headerFirst ? header : "\(above), \(header)"
        let json = """
        { "id": "pw_header_width", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" },
            "sections": [ \(sections), { "id": "c", "type": "cta", "config": {} } ] },
          "plans": [ { "id": "y", "product_id": "app.synthetic.year", "label": "Annually", "price_display": "$59.99",
                       "use_store_price": false, "is_default": true } ],
          "dismiss": { "allowed": true, "style": "x_button" },
          "cta": { "text": "Continue" } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        defer { h.close() }
        _ = h.wait(HostedStep.lookupTimeout) { h.labels().contains(self.title) }
        let el = try XCTUnwrap(h.elements().first { $0.accessibilityLabel == self.title }, "\(h.labels())")
        return el.accessibilityFrame
    }

    func testAHeaderBelowAnotherSectionKeepsTheWholeWidth() throws {
        let first = try titleFrame(headerFirst: true)
        let below = try titleFrame(headerFirst: false)
        // CONTROL: the first-section header reserves the 48pt close footprint on each side (393 - 2*20 - 2*48 = 257).
        XCTAssertLessThanOrEqual(first.width, 258, "the first header leaves room for the close control: \(first)")
        // Below a section, the title's lines span the page padding only (393 - 2*20 = 353).
        XCTAssertGreaterThan(below.width, first.width + 60, "the header below a section is not narrowed: \(below) vs \(first)")
    }

    func testAFirstHeaderNoLongerAddsAnExtraSideMargin() throws {
        // 393 - 2*20 (page) - 2*48 (close) = 257. With the old extra 16pt per side it was at most 225.
        let first = try titleFrame(headerFirst: true)
        XCTAssertGreaterThan(first.width, 235, "only the close control's footprint is reserved, as on Android: \(first)")
    }
}
