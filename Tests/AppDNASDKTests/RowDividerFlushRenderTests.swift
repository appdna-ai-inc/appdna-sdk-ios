import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// A divider that is a row's child sits flush under the child before it, as the console draws it (its row-child wrapper
/// drops every child's top margin, `ROW_CHILD_FLUSH`), and keeps its bottom margin. A step-level divider keeps both.
/// Measured as pixels: a magenta bar, a blue 2pt divider, a magenta bar.
@MainActor
final class RowDividerFlushRenderTests: G10RenderCase {
    private let blue: Match = { r, g, b in r < 40 && g < 40 && b > 220 }

    // a magenta text bar (its own block_style fill): a spacer's container fill draws no box inside a row column
    private var bar: [String: Any] { ["type": "text", "text": "Bar", "style": ["font_size": 16, "color": "#FF00FF"], "block_style": ["background_color": "#FF00FF"]] }
    private var rule: [String: Any] { ["type": "divider", "divider_color": "#0000FF", "divider_thickness": 2] }

    /// (gap above the divider, gap below it), in points.
    private func gaps(_ blocks: [[String: Any]]) throws -> (CGFloat, CGFloat) {
        let r = try pixels(render(blocks))
        let line = try XCTUnwrap(box(r, blue), "the divider is drawn")
        let above = try XCTUnwrap(box(r, within: CGRect(x: 0, y: 0, width: size.width, height: line.minY), magenta), "the bar above")
        let below = try XCTUnwrap(box(r, within: CGRect(x: 0, y: line.maxY, width: size.width, height: size.height - line.maxY), magenta), "the bar below")
        return (line.minY - above.maxY, below.minY - line.maxY)
    }

    func testARowChildDividerSitsFlushUnderTheRowBefore() throws {
        func id(_ b: [String: Any], _ i: String) -> [String: Any] { b.merging(["id": i]) { _, n in n } }
        let step = try gaps([id(bar, "a"), id(rule, "d"), id(bar, "b")])
        let row = try gaps([["id": "r", "type": "row", "row_direction": "vertical", "spacing": 0,
                             "children": [id(bar, "a"), id(rule, "d"), id(bar, "b")]]])
        NSLog("[g10-row-divider] step=\(step) row=\(row)")
        // CONTROL: at step level the divider keeps its 16pt margin on both sides (plus the step's own block gap).
        XCTAssertGreaterThanOrEqual(step.0, 15, "control: a step divider keeps its top margin")
        XCTAssertEqual(row.0, 0, accuracy: 1.5, "a row's divider sits flush under the child before it")
        XCTAssertEqual(row.1, 16, accuracy: 1.5, "and keeps its bottom margin")
    }
}
