import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// A `text` button in a row sits right after the text beside it (the row's own gap), as the console draws it: no pill
/// padding around a bare label. The text is magenta and the button's label blue, read as pixels.
@MainActor
final class TextButtonBesideTextRenderTests: G10RenderCase {
    private func row(_ variant: String) -> [[String: Any]] {
        [[
            "id": "r", "type": "row", "row_direction": "horizontal", "spacing": 6, "row_distribution": "center",
            "align_items": "center", "row_child_fill": false,
            "children": [
                ["id": "t", "type": "text", "text": "Prefer later?", "style": ["font_size": 16, "color": "#FF00FF", "alignment": "right"]],
                ["id": "b", "type": "button", "text": "Skip", "action": "next", "variant": variant, "bg_color": "#FFFFFF",
                 "text_color": "#0000FF", "button_height": 20, "element_width": "auto", "style": ["font_size": 16, "font_weight": 700]],
            ],
        ]]
    }

    private let blue: Match = { r, g, b in r < 60 && g < 60 && b > 200 }

    private func gap(_ variant: String) throws -> CGFloat {
        let r = try pixels(render(row(variant)))
        let text = try XCTUnwrap(box(r, magenta), "the text is drawn")
        let label = try XCTUnwrap(box(r, blue), "the button label is drawn")
        return label.minX - text.maxX
    }

    func testATextButtonSitsRightAfterTheText() throws {
        // CONTROL: a filled pill keeps its 20pt side padding, so its label sits ~26pt after the text.
        let pill = try gap("primary")
        let text = try gap("text")
        NSLog("[g10-text-button] pillGap=\(pill) textGap=\(text)")
        XCTAssertGreaterThan(pill, 20, "control: the pill's label sits its padding away")
        XCTAssertLessThan(text, 12, "a text button's label sits right after the text (the row's 6pt gap)")
    }
}
