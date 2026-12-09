import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// A grid select's `option_height` is the tile's whole height (the console's border-box `min-height`), padding
/// included. iOS drew the tile 20pt taller (the content's minimum plus 10pt padding each side).
@MainActor
final class GridTileHeightRenderTests: G10RenderCase {
    private func grid(_ height: Int) -> [[String: Any]] {
        [[
            "id": "g", "type": "input_select", "field_id": "goals", "multi_select": true,
            "field_config": ["display_style": "grid", "grid_columns": 2, "selection_indicator": "none",
                             "option_height": height, "bg_color": "#FF00FF", "border_color": "#FF00FF",
                             "text_color": "#FF00FF"],
            "field_options": [["id": "a", "label": "Alpha", "value": "a"], ["id": "b", "label": "Beta", "value": "b"]],
        ]]
    }

    func testATileIsAsTallAsItsOptionHeight() throws {
        let tall = try XCTUnwrap(box(try pixels(render(grid(200))), magenta), "control: the tiles are drawn")
        let tile = try XCTUnwrap(box(try pixels(render(grid(150))), magenta), "the tiles are drawn")
        NSLog("[g10-grid-height] h150=\(tile.height) h200=\(tall.height)")
        XCTAssertEqual(tall.height - tile.height, 50, accuracy: 1.5, "control: the harness sees the authored height")
        XCTAssertEqual(tile.height, 150, accuracy: 1.5, "option_height 150 draws a 150pt tile")
    }
}
