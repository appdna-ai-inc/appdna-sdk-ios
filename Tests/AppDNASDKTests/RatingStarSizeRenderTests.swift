import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// A rating's stars are `star_size` squares 4pt apart, drawn as the console's 24-unit star polygon (stroke 2/24), so five
/// 22pt stars span ~124pt of ink, as the console's do. And a `leading` rating inside a row column starts at the column's
/// edge. The stars are pure yellow on white, read back as pixels.
@MainActor
final class RatingStarSizeRenderTests: G10RenderCase {
    private let yellow: Match = { r, g, b in r > 200 && g > 200 && b < 80 }

    private func rating(_ size: Int, align: String? = nil) -> [String: Any] {
        var b: [String: Any] = ["id": "rt", "type": "rating", "max_stars": 5, "default_rating": 5, "star_size": size,
                                "filled_color": "#FFFF00", "empty_color": "#FFFF00"]
        if let align { b["horizontal_align"] = align }
        return b
    }

    func testFiveStarsSpanTheirBoxesAsOnTheConsole() throws {
        let small = try XCTUnwrap(box(try pixels(render([rating(22)])), yellow), "the stars are drawn")
        let big = try XCTUnwrap(box(try pixels(render([rating(44)])), yellow), "control: larger stars are drawn")
        NSLog("[g10-rating-size] s22=\(small) s44=\(big)")
        // Console: 5 x 22 + 4 x 4 = 126 box, ink from 1/24 to 23/24 of the end stars = ~124.2 wide, ~19.4 tall.
        XCTAssertGreaterThan(big.width, small.width * 1.6, "control: the harness sees the size change")
        XCTAssertEqual(small.width, 124.2, accuracy: 3, "five 22pt stars span the console's width")
        XCTAssertEqual(small.height, 19.4, accuracy: 2.5, "a 22pt star is as tall as the console's")
    }

    func testALeadingRatingInARowColumnStartsAtTheColumnEdge() throws {
        func left(_ align: String) throws -> CGFloat {
            let row: [String: Any] = ["id": "r", "type": "row", "column_ratios": "3:2", "children": [
                rating(17, align: align),
                ["id": "u", "type": "text", "text": "name", "style": ["font_size": 12, "color": "#000000", "alignment": "right"]],
            ]]
            return try XCTUnwrap(box(try pixels(render([row])), yellow), "the stars are drawn").minX
        }
        let centre = try left("center")
        let leading = try left("leading")
        NSLog("[g10-rating-leading] centre=\(centre) leading=\(leading)")
        XCTAssertGreaterThan(centre, 40, "control: a centred rating sits inside its column")
        XCTAssertEqual(leading, 24 + 17.0 / 24, accuracy: 3, "a leading rating starts at the column edge (24pt padding)")
    }
}
