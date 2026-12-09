import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 A `spacer` block's `block_style` box, RENDERED through the real `ContentBlockRendererView` and read back as pixels. In a
 column the spacer had no width, so a border or a fill on it had no box to draw. Controls: an unstyled spacer draws
 nothing, and giving a spacer a border moves none of its neighbours. Synthetic data only.
*/
@MainActor
final class SpacerBlockStyleRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 400)

    private typealias Pixels = (px: [UInt8], w: Int, h: Int, scale: CGFloat)

    private func pixels<V: View>(_ view: V) throws -> Pixels {
        var image: UIImage?
        let done = expectation(description: "snapshot")
        let strategy = Snapshotting<AnyView, UIImage>.image(
            layout: .fixed(width: size.width, height: size.height),
            traits: .init(userInterfaceStyle: .light)
        )
        strategy.snapshot(AnyView(view)).run { image = $0; done.fulfill() }
        wait(for: [done], timeout: 10)
        let cg = try XCTUnwrap(image?.cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            let ctx = CGContext(
                data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8,
                bytesPerRow: cg.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
            ctx?.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        return (px, cg.width, cg.height, CGFloat(cg.width) / size.width)
    }

    private func render(_ raw: [[String: Any]]) throws -> some View {
        let data = try JSONSerialization.data(withJSONObject: raw)
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: data)
        return VStack {
            ContentBlockRendererView(
                blocks: blocks, onAction: { _, _ in },
                toggleValues: .constant([:]), inputValues: .constant([:])
            )
            Spacer()
        }
        .frame(width: size.width, height: size.height)
        .background(Color.white)
    }

    /// The bounding box, in points, of the pixels matching `match` (r, g, b).
    private func box(_ r: Pixels, _ match: (UInt8, UInt8, UInt8) -> Bool) -> CGRect? {
        var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
        for y in 0..<r.h {
            for x in 0..<r.w {
                let i = (y * r.w + x) * 4
                if match(r.px[i], r.px[i + 1], r.px[i + 2]) {
                    minX = min(minX, x); minY = min(minY, y); maxX = max(maxX, x); maxY = max(maxY, y)
                }
            }
        }
        guard maxX >= 0 else { return nil }
        return CGRect(x: CGFloat(minX) / r.scale, y: CGFloat(minY) / r.scale,
                      width: CGFloat(maxX - minX + 1) / r.scale, height: CGFloat(maxY - minY + 1) / r.scale)
    }

    private let magenta: (UInt8, UInt8, UInt8) -> Bool = { r, g, b in r > 220 && g < 50 && b > 220 }
    private let cyan: (UInt8, UInt8, UInt8) -> Bool = { r, g, b in r < 50 && g > 200 && b > 200 }

    private func spacer(_ style: [String: Any]?) -> [String: Any] {
        var b: [String: Any] = ["id": "box", "type": "spacer", "spacer_height": 75]
        if let style { b["block_style"] = style }
        return b
    }

    private let dashed: [String: Any] = ["border_width": 2, "border_style": "dashed", "border_color": "#FF00FF", "border_radius": 3]

    private func bar(_ id: String) -> [String: Any] {
        ["id": id, "type": "stack", "height": 20, "block_style": ["background_color": "#00FFFF"], "stack_children": [[String: Any]]()]
    }

    /// A column: the spacer over a cyan bar.
    private func column(_ style: [String: Any]?) -> [[String: Any]] {
        [["id": "col", "type": "row", "row_direction": "vertical", "spacing": 10, "children": [spacer(style), bar("under")]]]
    }

    func testADashedBorderOnASpacerInAColumnDrawsItsBox() throws {
        let r = try pixels(render(column(dashed)))
        let under = try XCTUnwrap(box(r, cyan), "control: the bar under the spacer is drawn")
        let drawn = try XCTUnwrap(box(r, magenta), "the spacer's border is not drawn")
        XCTAssertEqual(drawn.width, under.width, accuracy: 4, "the box is as wide as the column")
        XCTAssertEqual(drawn.height, 77, accuracy: 3, "the box is the spacer's height plus the stroke")
    }

    func testAFillOnASpacerInAColumnDrawsItsBox() throws {
        let r = try pixels(render(column(["background_color": "#FF00FF"])))
        let under = try XCTUnwrap(box(r, cyan), "control: the bar under the spacer is drawn")
        let drawn = try XCTUnwrap(box(r, magenta), "the spacer's fill is not drawn")
        XCTAssertEqual(drawn.width, under.width, accuracy: 1)
        XCTAssertEqual(drawn.height, 75, accuracy: 1)
    }

    func testControlAnUnstyledSpacerDrawsNothingAndAStyledOneMovesNothing() throws {
        let plain = try pixels(render(column(nil)))
        XCTAssertNil(box(plain, magenta), "an unstyled spacer draws nothing")
        let before = try XCTUnwrap(box(plain, cyan))
        let after = try XCTUnwrap(box(try pixels(render(column(dashed))), cyan))
        XCTAssertEqual(before, after, "the bar under it stays where it was")
    }

    /// Each neighbour on its own (cyan left, green right), so a move or a resize of either one is seen; their shared
    /// outer box would hide it. In a content-sized row, a fill row and a ratio row.
    func testControlInARowABorderOnASpacerMovesNoNeighbour() throws {
        let shapes: [(String, [String: Any])] = [
            ("content-sized", [:]), ("fill", ["row_child_fill": true]), ("ratios", ["column_ratios": "2:1:2"]),
        ]
        let green: (UInt8, UInt8, UInt8) -> Bool = { r, g, b in r < 50 && g > 220 && b < 50 }
        for (name, extra) in shapes {
            func row(_ style: [String: Any]?) -> [[String: Any]] {
                var b = bar("b"); b["block_style"] = ["background_color": "#00FF00"]
                return [["id": "r", "type": "row", "row_direction": "horizontal", "spacing": 10, "children": [bar("a"), spacer(style), b]]
                    .merging(extra) { $1 }]
            }
            let plain = try pixels(render(row(nil))), styled = try pixels(render(row(dashed)))
            let left = try XCTUnwrap(box(plain, cyan), "control: \(name): the left neighbour is drawn")
            let right = try XCTUnwrap(box(plain, green), "control: \(name): the right neighbour is drawn")
            XCTAssertLessThan(left.maxX, right.minX, "control: \(name): the two are told apart")
            XCTAssertEqual(try XCTUnwrap(box(styled, cyan)), left, "\(name): the left neighbour moved or resized")
            XCTAssertEqual(try XCTUnwrap(box(styled, green)), right, "\(name): the right neighbour moved or resized")
        }
    }

    func testAStyleThatPaintsNothingIsNotAPaintedSpacer() throws {
        let margins = try JSONDecoder().decode(BlockStyle.self, from: Data(##"{"margin_top":4,"border_radius":8}"##.utf8))
        XCTAssertFalse(ContentBlockRendererView.styledSpacerPaints(margins))
        XCTAssertFalse(ContentBlockRendererView.styledSpacerPaints(nil))
    }
}
