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

    /// #2822 — `reveal_icon_size` draws the eye in a box of that many points; CONTROL in the same test: unset keeps the
    /// body-size symbol (narrower than the authored 36pt box). Mirrors Android `aPasswordEyeTakesItsAuthoredColourAndSize`.
    func testTheEyeTakesAnAuthoredSize() throws {
        func eyeWidth(_ fc: [String: Any]) throws -> CGFloat {
            let raw: [String: Any] = ["id": "pw", "type": "input_password", "field_id": "pw",
                                      "field_placeholder": "A synthetic placeholder", "field_config": fc]
            let blocks = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: [raw]))
            let h = HostedStep(ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:])).padding(16))
            defer { h.close() }
            h.spin(0.5)
            let eye = try XCTUnwrap(h.elements().first { ($0 as? UIAccessibilityIdentification)?.accessibilityIdentifier == "onboarding.password.reveal" })
            return eye.accessibilityFrame.width
        }
        let unset = try eyeWidth([:])
        XCTAssertLessThan(unset, 30, "CONTROL: unset is the body-size symbol")
        XCTAssertEqual(try eyeWidth(["reveal_icon_size": 36, "reveal_icon_color": "#FF00FF"]), 36, accuracy: 1, "authored 36pt box")
        XCTAssertEqual(PasswordRevealIconLook.resolve(["reveal_icon_size": 90]).size, 40)
    }
}

