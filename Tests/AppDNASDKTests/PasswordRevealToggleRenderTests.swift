import XCTest
import SwiftUI
@testable import AppDNASDK

/// flows10 v10 — `field_config.show_reveal_toggle: false` draws no show / hide eye on an `input_password` block, through
/// the REAL `ContentBlockRendererView`. THE CONTROL, in the same test: the same block unset draws the eye, so the
/// hierarchy read can see it. Mirrors Android `Flows10V9nRenderTest.aPasswordFieldWithTheRevealToggleOffDrawsNoEye`.
/// Synthetic data only.
@MainActor
final class PasswordRevealToggleRenderTests: XCTestCase {
    private func revealCount(_ fc: [String: Any]) throws -> Int {
        let raw: [String: Any] = ["id": "pw", "type": "input_password", "field_id": "pw",
                                  "field_placeholder": "A synthetic placeholder", "field_config": fc]
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: [raw]))
        let h = HostedStep(ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:])).padding(16))
        defer { h.close() }
        h.spin(0.5)
        return h.elements().filter { ($0 as? UIAccessibilityIdentification)?.accessibilityIdentifier == "onboarding.password.reveal" }.count
    }

    func testARevealToggleOffDrawsNoEye() throws {
        XCTAssertEqual(try revealCount([:]), 1, "CONTROL: unset draws the eye")
        XCTAssertEqual(try revealCount(["show_reveal_toggle": false]), 0, "false draws no eye")
        XCTAssertTrue(PasswordRevealToggle.resolve(nil))
    }
}
