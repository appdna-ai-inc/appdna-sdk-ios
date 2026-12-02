import XCTest
import SwiftUI
@testable import AppDNASDK

/// #2789 — an `input_select` with `display_style: "wheel"` through the REAL `ContentBlockRendererView`, OPERATED through
/// its adjustable accessibility element: it opens on its placeholder row with nothing stored, and each increment moves
/// one row on and records that option. THE CONTROL, in the same test: the same block as a dropdown draws no wheel.
/// Mirrors Android `SelectTextWheelRenderTest`. Synthetic data only.
@MainActor
final class SelectTextWheelRenderTests: XCTestCase {
    private final class Box { var values: [String: Any] = [:] }

    private func host(_ fc: [String: Any], _ box: Box) throws -> HostedStep {
        let raw: [String: Any] = ["id": "w", "type": "input_select", "field_id": "w", "field_placeholder": "Select",
                                  "field_options": [["id": "none", "label": "None"], ["id": "pill", "label": "A daily pill"],
                                                    ["id": "ring", "label": "A ring"]],
                                  "field_config": fc]
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: [raw]))
        let binding = Binding<[String: Any]>(get: { box.values }, set: { box.values = $0 })
        let h = HostedStep(ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: binding)
            .padding(16).background(Color.white).environment(\.colorScheme, .light))
        h.spin(0.6)
        return h
    }

    private func wheel(_ h: HostedStep) -> NSObject? {
        h.elements().first { ($0 as? UIAccessibilityIdentification)?.accessibilityIdentifier == "select_wheel" }
    }

    func testAWheelOpensOnItsPlaceholderAndRecordsEachStep() throws {
        let dropdownBox = Box()
        let dropdown = try host(["display_style": "dropdown"], dropdownBox)
        XCTAssertNil(wheel(dropdown), "CONTROL: a dropdown draws no wheel")
        dropdown.close()

        let box = Box()
        let h = try host(["display_style": "wheel"], box)
        defer { h.close() }
        _ = h.wait(HostedStep.lookupTimeout) { self.wheel(h) != nil }
        let w = try XCTUnwrap(wheel(h), "labels: \(h.labels())")
        XCTAssertEqual(w.accessibilityValue, "Select", "opens on the placeholder row")
        XCTAssertTrue(((box.values["w"] as? String) ?? "").isEmpty, "nothing stored yet")

        w.accessibilityIncrement()
        h.spin(0.4)
        XCTAssertEqual(box.values["w"] as? String, "none", "one row on records the first option")
        w.accessibilityIncrement()
        h.spin(0.4)
        XCTAssertEqual(box.values["w"] as? String, "pill")
        XCTAssertEqual(wheel(h)?.accessibilityValue, "A daily pill")
        XCTAssertEqual(SelectWheelLook.rowStyle(0).opacity, 1)
    }
}
