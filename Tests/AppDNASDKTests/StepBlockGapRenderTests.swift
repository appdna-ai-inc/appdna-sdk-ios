import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// A step's column leaves 12pt above each block but none above a spacer or a divider, as the console draws them (owner,
/// 9 Dec). Measured as pixels: magenta text bars around a 20pt spacer, or around a blue 2pt divider with its 16pt margins.
@MainActor
final class StepBlockGapRenderTests: G10RenderCase {
    private let blue: Match = { r, g, b in r < 40 && g < 40 && b > 220 }

    private func bar(_ id: String) -> [String: Any] {
        ["id": id, "type": "text", "text": "Bar", "style": ["font_size": 16, "color": "#FF00FF"], "block_style": ["background_color": "#FF00FF"]]
    }

    /// The magenta bands, top to bottom.
    private func bands(_ blocks: [[String: Any]]) throws -> [CGRect] {
        let r = try pixels(render(blocks))
        var out: [CGRect] = []; var y0: CGFloat = 0
        while let b = box(r, within: CGRect(x: 0, y: y0, width: size.width, height: size.height - y0), magenta) {
            // the band starting at b.minY: grow it while rows keep ink
            var end = b.minY
            while end < size.height, box(r, within: CGRect(x: 0, y: end, width: size.width, height: 1), magenta) != nil { end += 1 / r.scale }
            out.append(CGRect(x: b.minX, y: b.minY, width: b.width, height: end - b.minY)); y0 = end + 1
        }
        return out
    }

    func testASpacerAndADividerTakeNoGapAboveThemselves() throws {
        let plain = try bands([bar("a"), bar("b")])
        let spaced = try bands([bar("a"), ["id": "s", "type": "spacer", "spacer_height": 20], bar("b")])
        let ruled = try pixels(render([bar("a"), ["id": "d", "type": "divider", "divider_color": "#0000FF", "divider_thickness": 2, "divider_margin_y": 16], bar("b")]))
        let first = try XCTUnwrap(box(ruled, within: CGRect(x: 0, y: 0, width: size.width, height: size.height / 2), magenta), "the first bar")
        let line = try XCTUnwrap(box(ruled, blue), "the divider is drawn")
        NSLog("[g10-step-gap] plain=\(plain) spaced=\(spaced) first=\(first) line=\(line)")
        XCTAssertEqual(plain.count, 2, "control: two bars"); XCTAssertEqual(spaced.count, 2, "two bars around the spacer")
        guard plain.count == 2, spaced.count == 2 else { return }
        XCTAssertEqual(plain[1].minY - plain[0].maxY, 12, accuracy: 1.5, "control: 12pt between two blocks")
        XCTAssertEqual(spaced[1].minY - spaced[0].maxY, 32, accuracy: 1.5, "the spacer's 20pt plus the 12 above the next block")
        XCTAssertEqual(line.minY - first.maxY, 16, accuracy: 1.5, "only the divider's own 16pt margin above it")
    }
}
