import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// #3110 (iOS half): a form field label takes an AUTHORED `field_style.label_font_weight`; unset keeps medium (the
/// default is parked for the owner). Read as the magenta ink of the label.
@MainActor
final class FieldLabelWeightRenderTests: G10RenderCase {
    private func field(_ weight: String?) -> [[String: Any]] {
        var style: [String: Any] = ["label_color": "#FF00FF", "label_font_size": 22]
        if let weight { style["label_font_weight"] = weight }
        return [["id": "f", "type": "input_text", "field_id": "name", "field_label": "WWWWWWWW", "field_style": style]]
    }

    func testAnAuthoredLabelWeightIsDrawn() throws {
        let regular = count(try pixels(render(field("regular"))), magenta)
        let unset = count(try pixels(render(field(nil))), magenta)
        let bold = count(try pixels(render(field("bold"))), magenta)
        NSLog("[g10-label-weight] regular=\(regular) unset=\(unset) bold=\(bold)")
        XCTAssertGreaterThan(unset, 100, "control: the label is drawn in its colour")
        XCTAssertLessThan(Double(regular), Double(unset) * 0.95, "an authored regular is lighter than the medium default")
        XCTAssertGreaterThan(Double(bold), Double(unset) * 1.05, "an authored bold is heavier than the medium default")
    }
}
