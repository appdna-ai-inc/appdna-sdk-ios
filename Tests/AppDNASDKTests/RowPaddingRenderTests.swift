import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 `field_config.row_padding` sets a styled row's inner inset and clips its children to the row's corners,
 RENDERED through the real `ContentBlockRendererView` and read back as pixels: a magenta header band (its own
 `block_style.background_color`) inside a bordered card. RED before: a bordered row always inset its children 12pt, so
 the band was 24pt narrower than the card's inside either way. THE CONTROL (same test): the unset card, measured too.
 Mirrors Android `RowPaddingRenderTest`.
*/
@MainActor
final class RowPaddingRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 200)
    private typealias Pixels = (px: [UInt8], w: Int, h: Int, scale: CGFloat)

    private func pixels(_ fc: [String: Any]) throws -> Pixels {
        let raw: [[String: Any]] = [[
            "id": "card", "type": "row", "row_direction": "vertical", "spacing": 0,
            "field_config": (["bg_color": "#FFFFFF", "border_width": 1, "border_color": "#E5E7EB", "corner_radius": 12] as [String: Any])
                .merging(fc) { _, new in new },
            "children": [[
                "id": "band", "type": "row",
                "block_style": ["background_color": "#FF00FF", "padding_top": 10, "padding_bottom": 10, "padding_left": 14, "padding_right": 14],
                "children": [["id": "t", "type": "text", "text": "Band"]],
            ] as [String: Any]],
        ]]
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: raw))
        let view = VStack {
            Spacer()
            ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
                .padding(24)
            Spacer()
        }
        .frame(width: size.width, height: size.height).background(Color.white)
        var image: UIImage?
        let done = expectation(description: "snapshot")
        Snapshotting<AnyView, UIImage>.image(layout: .fixed(width: size.width, height: size.height), traits: .init(userInterfaceStyle: .light))
            .snapshot(AnyView(view)).run { image = $0; done.fulfill() }
        wait(for: [done], timeout: 10)
        let cg = try XCTUnwrap(image?.cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        return (px, cg.width, cg.height, CGFloat(cg.width) / size.width)
    }

    /// The bounding box, in points, of the magenta pixels.
    private func magentaBox(_ r: Pixels) -> CGRect? {
        var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
        for y in 0..<r.h { for x in 0..<r.w {
            let i = (y * r.w + x) * 4
            if r.px[i] > 200 && r.px[i + 1] < 80 && r.px[i + 2] > 200 { minX = min(minX, x); minY = min(minY, y); maxX = max(maxX, x); maxY = max(maxY, y) }
        } }
        guard maxX >= 0 else { return nil }
        return CGRect(x: CGFloat(minX) / r.scale, y: CGFloat(minY) / r.scale,
                      width: CGFloat(maxX - minX + 1) / r.scale, height: CGFloat(maxY - minY + 1) / r.scale)
    }

    func testRowPaddingZeroRunsTheBandToTheCardsEdgeAndTheControlKeepsTwelve() throws {
        let flush = try XCTUnwrap(magentaBox(try pixels(["row_padding": 0])), "the band is drawn")
        let inset = try XCTUnwrap(magentaBox(try pixels([:])), "the control band is drawn")
        XCTAssertEqual(flush.width - inset.width, 24, accuracy: 2, "12pt either side is gone")
        XCTAssertEqual(inset.minX - flush.minX, 12, accuracy: 1.5)
    }

    /// CONTROL, standalone: an unset bordered row and one whose `row_padding` is not a number draw the same band,
    /// inset inside the card (narrower than the card's inside). The `row_padding` path is never taken, so a red on the
    /// test above cannot come from a harness that has stopped seeing the band.
    func testControlUnsetAndUnreadableRowPaddingDrawTheSameInsetBand() throws {
        let unset = try XCTUnwrap(magentaBox(try pixels([:])), "the unset band is drawn")
        let unreadable = try XCTUnwrap(magentaBox(try pixels(["row_padding": "wide"])), "the unreadable band is drawn")
        XCTAssertGreaterThan(unset.width, 200, "harness: the band spans most of the card")
        XCTAssertLessThan(unset.width, 345 - 20, "the unset bordered row insets its children")
        XCTAssertEqual(unreadable.width, unset.width, accuracy: 1, "an unreadable row_padding is the unset look")
        XCTAssertEqual(unreadable.minX, unset.minX, accuracy: 1)
    }
}
