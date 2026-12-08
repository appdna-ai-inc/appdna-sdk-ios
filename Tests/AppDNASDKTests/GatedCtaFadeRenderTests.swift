import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// A gated CTA with no inactive colour fades as one picture, so its white label stays white (console: CSS opacity on the button).
@MainActor
final class GatedCtaFadeRenderTests: G10RenderCase {
    // MARK: 1 — a gated CTA's faded label stays white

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

    /// The button's own box: the rows where `face` covers most of the width (a select row above is not one of them).
    private func faceRows(_ r: Pixels, _ face: Match) -> CGRect? {
        var top = -1, bottom = -1
        for y in 0..<r.h {
            var n = 0
            for x in 0..<r.w {
                let i = (y * r.w + x) * 4
                if face(r.px[i], r.px[i + 1], r.px[i + 2]) { n += 1 }
            }
            if n > r.w / 3 { if top < 0 { top = y }; bottom = y }
        }
        guard top >= 0 else { return nil }
        return CGRect(x: 0, y: CGFloat(top) / r.scale, width: CGFloat(r.w) / r.scale, height: CGFloat(bottom - top + 1) / r.scale)
    }

    func testAFadedGatedButtonKeepsItsLabelWhite() throws {
        // The faded face: #1C1B20 at 40% on white is ~(164,164,166).
        let fadedFace: Match = { r, g, b in (150...180).contains(Int(r)) && (150...180).contains(Int(g)) && abs(Int(r) - Int(b)) < 10 }
        let darkFace: Match = { r, g, b in r < 40 && g < 40 && b < 45 }
        // The old look: the label blended over the faded face, ~(210,210,212).
        let greyInk: Match = { r, g, b in (198...228).contains(Int(r)) && (198...228).contains(Int(g)) && (198...228).contains(Int(b)) }

        // CONTROL: answered, the button is active, and the harness sees its white label on the dark face.
        let active = try pixels(render(gatedDark(), values: ["kit": "a"]))
        let activeRows = try XCTUnwrap(faceRows(active, darkFace), "control: the active face is drawn")
        let activeFace = try XCTUnwrap(box(active, within: activeRows, darkFace), "control: the active face's extent")
        let activeLabel = count(active, within: activeFace.insetBy(dx: 12, dy: 4), nearWhite)
        XCTAssertGreaterThan(activeLabel, 150, "control: the harness can see a white label on the face")

        let faded = try pixels(render(gatedDark()))
        let rows = try XCTUnwrap(faceRows(faded, fadedFace), "the inactive face is drawn faded")
        let face = try XCTUnwrap(box(faded, within: rows, fadedFace), "the faded face's extent")
        let inner = face.insetBy(dx: 12, dy: 4)
        let label = count(faded, within: inner, nearWhite)
        let grey = count(faded, within: inner, greyInk)
        NSLog("[g10-gated] activeLabel=\(activeLabel) fadedLabel=\(label) grey=\(grey) rows=\(rows)")
        // Inside the face (inset past its rounded ends) the only white is the label.
        XCTAssertGreaterThan(label, activeLabel / 2, "the faded label is still white, as the console draws it")
        XCTAssertLessThan(grey, activeLabel / 4, "the label is not blended to light grey over the faded face")
    }
}
