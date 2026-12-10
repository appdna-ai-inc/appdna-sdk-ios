import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// `field_config.grid_cell_vertical_alignment` places a grid Select tile's content up and down a tile taller than
/// it, through the REAL `ContentBlockRendererView`. The tile label is drawn in pure red and the rows of red pixels inside
/// the tile are read back. THE CONTROL, in the same test: unset (centre) and `top` must land in different places, so the
/// pixel read can tell them apart. Mirrors Android `GridCellVerticalAlignmentRenderTest`. Synthetic data only.
@MainActor
final class GridCellVerticalAlignmentRenderTests: XCTestCase {
    /// The red ink's vertical centre as a fraction of the tile's height (0 = top edge, 1 = bottom edge).
    private func inkCentre(_ fc: [String: Any]) throws -> Double {
        var cfg: [String: Any] = ["display_style": "grid", "grid_columns": 2, "option_height": 160,
                                  "bg_color": "#FFFFFF", "text_color": "#FF0000", "selected_text_color": "#FF0000"]
        cfg.merge(fc) { _, new in new }
        let raw: [String: Any] = ["id": "g", "type": "input_select", "field_id": "g",
                                  "field_options": [["id": "a", "label": "Tile A"], ["id": "b", "label": "Tile B"]],
                                  "field_config": cfg]
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: [raw]))
        let h = HostedStep(ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
            .padding(16).background(Color.white).environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(0.6)
        _ = h.wait(HostedStep.lookupTimeout) { h.labels().contains { $0.contains("Tile A") } }
        let tile = try XCTUnwrap(h.elements().first { ($0.accessibilityLabel ?? "").contains("Tile A") }?.accessibilityFrame, "labels: \(h.labels())")
        XCTAssertGreaterThan(tile.height, 120, "the tile takes option_height")
        let image = SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.4, timeout: 4)
        let cg = try XCTUnwrap(image.cgImage)
        var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = bytes.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        let sc = image.scale
        var sum = 0.0, n = 0.0
        for y in max(0, Int(tile.minY * sc))..<min(cg.height, Int(tile.maxY * sc)) {
            for x in max(0, Int(tile.minX * sc))..<min(cg.width, Int(tile.maxX * sc)) {
                let i = (y * cg.width + x) * 4
                if bytes[i] > 200 && bytes[i + 1] < 80 && bytes[i + 2] < 80 { sum += Double(y); n += 1 }
            }
        }
        XCTAssertGreaterThan(n, 20, "the red label drew inside the tile")
        return (sum / n / Double(sc) - Double(tile.minY)) / Double(tile.height)
    }

    func testGridTileContentFollowsItsVerticalAlignment() throws {
        let centre = try inkCentre([:])
        let top = try inkCentre(["grid_cell_vertical_alignment": "top"])
        let bottom = try inkCentre(["grid_cell_vertical_alignment": "bottom"])
        XCTAssertEqual(centre, 0.5, accuracy: 0.1, "unset centres the label in its tile")
        XCTAssertLessThan(top, 0.3, "top puts it near the tile's top")
        XCTAssertGreaterThan(bottom, 0.7, "bottom puts it near the tile's bottom")
        XCTAssertEqual(GridCellVerticalAlignment.resolve(nil), "center")
    }

    /// CONTROL, standalone: unset, and an unknown value, centre the label in its tile, so the pixel read is sound.
    func testControlUnsetAndUnknownAlignmentCentreTheLabel() throws {
        XCTAssertEqual(try inkCentre([:]), 0.5, accuracy: 0.1, "unset centres the label in its tile")
        XCTAssertEqual(try inkCentre(["grid_cell_vertical_alignment": "sideways"]), 0.5, accuracy: 0.1, "an unknown value centres it")
    }
}
