import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// A badge nudged past its stack's top edge draws whole when the row around the stack has a margins-only `block_style`,
/// as the console draws it (a box without a corner radius does not clip). The badge is magenta, read back as pixels.
@MainActor
final class OverhangBadgeRenderTests: G10RenderCase {
    private func group(_ style: [String: Any]?) -> [[String: Any]] {
        var row: [String: Any] = ["id": "r", "type": "row", "row_direction": "vertical", "spacing": 0, "children": [[
            "id": "s", "type": "stack", "height": 80, "alignment": "top_center", "stack_children": [
                ["id": "tile", "type": "spacer", "spacer_height": 80, "field_config": ["container_bg_color": "#202020"]],
                ["id": "b", "type": "badge", "badge_text": "Chip", "badge_bg_color": "#FF00FF", "badge_text_color": "#FF00FF",
                 "field_config": ["stack_align": "top_center", "stack_offset_y": -14]],
            ],
        ]]]
        if let style { row["block_style"] = style }
        return [["id": "sp", "type": "spacer", "spacer_height": 40], row]
    }

    private let tile: Match = { r, g, b in r < 40 && g < 40 && b < 40 }

    /// How far the badge's top sits above the tile's top, in points (0 when it is cut at the tile edge).
    private func overhang(_ style: [String: Any]?) throws -> CGFloat {
        let r = try pixels(render(group(style)))
        let t = try XCTUnwrap(box(r, tile), "the tile is drawn")
        let b = try XCTUnwrap(box(r, magenta), "the badge is drawn")
        return t.minY - b.minY
    }

    func testAMarginsOnlyRowDoesNotCutAnOverhangingBadge() throws {
        let bare = try overhang(nil)
        let margins = try overhang(["margin_left": 22, "margin_right": 22])
        let rounded = try overhang(["margin_left": 22, "margin_right": 22, "border_radius": 12])
        NSLog("[g10-overhang] bare=\(bare) margins=\(margins) rounded=\(rounded)")
        XCTAssertGreaterThan(bare, 10, "control: with no style the badge overhangs the tile")
        XCTAssertLessThan(rounded, 2, "control: a rounded box still clips to its corners")
        XCTAssertEqual(margins, bare, accuracy: 1.5, "a margins-only box lets the badge overhang as with no style")
    }
}
