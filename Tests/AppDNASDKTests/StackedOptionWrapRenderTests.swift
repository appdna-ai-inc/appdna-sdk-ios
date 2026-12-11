import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// A stacked option whose centred title wraps to two lines centres BOTH lines, as the console's `text-align: center`
/// does. The title is magenta on a dark pill and is read back line by line as pixels.
@MainActor
final class StackedOptionWrapRenderTests: G10RenderCase {
    private func select(_ alignment: String) -> [[String: Any]] {
        [[
            "id": "s", "type": "input_select", "field_id": "s", "field_label": "", "required": true,
            "field_options": [
                // A long first line and a short tail, so the two lines' starts differ when both are centred.
                ["id": "a", "label": "Choose this answer when you would like the longer option please ok"],
            ],
            "field_config": [
                "display_style": "stacked", "selection_indicator": "border", "bg_color": "#202020",
                "border_color": "#20202000", "text_color": "#FF00FF", "title_font_size": 15,
                "title_font_weight": "semibold", "text_alignment": alignment, "option_height": 70,
            ],
            "field_style": ["corner_radius": 20, "option_corner_radius": 20],
        ]]
    }

    /// The magenta ink's line bands (rows with ink, split where a row has none), each as its box.
    private func lines(_ r: Pixels) -> [CGRect] {
        var bands: [(Int, Int)] = []; var start = -1
        for y in 0..<r.h {
            var ink = false
            for x in 0..<r.w { let i = (y * r.w + x) * 4; if magenta(r.px[i], r.px[i + 1], r.px[i + 2]) { ink = true; break } }
            if ink && start < 0 { start = y }
            if !ink && start >= 0 { bands.append((start, y)); start = -1 }
        }
        return bands.compactMap { b in
            box(r, within: CGRect(x: 0, y: CGFloat(b.0) / r.scale, width: size.width, height: CGFloat(b.1 - b.0) / r.scale), magenta)
        }.filter { $0.height > 4 }
    }

    func testAWrappedCentredTitleCentresEveryLine() throws {
        let centred = lines(try pixels(render(select("center"))))
        let leading = lines(try pixels(render(select("left"))))
        NSLog("[g10-option-wrap] centred=\(centred) leading=\(leading)")
        // CONTROL: the harness sees two lines, and a leading title starts both at the same x.
        XCTAssertEqual(leading.count, 2, "control: the title wraps to two lines")
        XCTAssertEqual(centred.count, 2, "the centred title wraps to two lines")
        guard leading.count == 2, centred.count == 2 else { return }
        XCTAssertEqual(leading[0].minX, leading[1].minX, accuracy: 3, "control: leading lines share their start")
        XCTAssertGreaterThan(centred[0].width - centred[1].width, 40, "control: the second line is much shorter")
        XCTAssertEqual(centred[1].midX, centred[0].midX, accuracy: 4, "the short second line is centred under the first")
    }
}
