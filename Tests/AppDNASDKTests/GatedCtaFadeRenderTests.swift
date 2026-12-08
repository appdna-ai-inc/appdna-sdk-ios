import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// #2982: a gated CTA with no inactive colour fades as one picture, so its white label stays white (console: CSS opacity on the button).
@MainActor
final class GatedCtaFadeRenderTests: G10RenderCase {
    // MARK: 1 — a gated CTA's faded label stays white (#2982)

    /// A dark primary button gated on a select nobody has answered: drawn at 40% as ONE picture.
    private func gatedDark() -> [[String: Any]] {
        [
            [
                "id": "s", "type": "input_select", "field_id": "kit",
                "field_config": ["display_style": "stacked", "selection_indicator": "none"],
                "field_options": [["id": "a", "label": "Alpha", "value": "a"]],
            ],
            [
                "id": "go", "type": "button", "text": "WWWWWWWW", "bg_color": "#1C1B20", "text_color": "#FFFFFF",
                "style": ["font_size": 22],
                "field_config": ["cta_dependencies": [["block_id": "s", "condition": "answered"]]],
            ],
        ]
    }

    func testAFadedGatedButtonKeepsItsLabelWhite() throws {
        // The faded face: #1C1B20 at 40% on white is ~(164,164,166).
        let fadedFace: Match = { r, g, b in (150...180).contains(Int(r)) && (150...180).contains(Int(g)) && abs(Int(r) - Int(b)) < 10 }
        let darkFace: Match = { r, g, b in r < 40 && g < 40 && b < 45 }

        // CONTROL: answered, the button is active, and the harness sees its white label on the dark face.
        let active = try pixels(render(gatedDark(), values: ["kit": "a"]))
        let activeFace = try XCTUnwrap(box(active, darkFace), "control: the active face is drawn")
        let activeLabel = count(active, within: activeFace, nearWhite)
        XCTAssertGreaterThan(activeLabel, 150, "control: the harness can see a white label on the face")

        let faded = try pixels(render(gatedDark()))
        let face = try XCTUnwrap(box(faded, fadedFace), "the inactive face is drawn faded")
        let label = count(faded, within: face, nearWhite)
        // The old look blended the label over the faded face: ~(210,210,212), so no near-white pixel inside the face.
        let greyLabel = count(faded, within: face) { r, g, b in (195...235).contains(Int(r)) && (195...235).contains(Int(g)) && (195...235).contains(Int(b)) }
        NSLog("[g10-gated] activeLabel=\(activeLabel) fadedLabel=\(label) greyLabel=\(greyLabel) face=\(face)")
        XCTAssertGreaterThan(label, activeLabel / 2, "the faded label is still white, as the console draws it")
        XCTAssertLessThan(greyLabel, label, "the label is not blended to light grey over the faded face")
    }
}
