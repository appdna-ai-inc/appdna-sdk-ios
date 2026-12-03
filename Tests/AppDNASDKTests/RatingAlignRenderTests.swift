import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 a rating's stars sit where its `horizontal_align` says, RENDERED through the real `ContentBlockRendererView` and
 read back as pixels: the stars are drawn pure yellow (`filled_color`) on white under a label wider than them. RED before:
 the rating's VStack centred the stars under the label whatever was authored, so with `horizontal_align: "left"` the block
 moved to the leading edge but its stars sat in the middle of the label. THE CONTROL (same file): unset keeps the stars
 centred on the screen. Mirrors Android `RatingAlignRenderTest`.
*/
@MainActor
final class RatingAlignRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 160)

    /// The leftmost and rightmost yellow pixel, in points.
    private func stars(_ extra: [String: Any]) throws -> (left: CGFloat, right: CGFloat) {
        let raw: [[String: Any]] = [([
            "id": "rt", "type": "rating", "max_stars": 5, "default_rating": 5, "star_size": 20,
            "filled_color": "#FFFF00", "rating_label": "How would you rate this app today",
        ] as [String: Any]).merging(extra) { _, new in new }]
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: raw))
        let view = VStack {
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
        var lo = Int.max, hi = -1
        for y in 0..<cg.height { for x in 0..<cg.width {
            let i = (y * cg.width + x) * 4
            if px[i] > 200 && px[i + 1] > 200 && px[i + 2] < 80 { lo = min(lo, x); hi = max(hi, x) }
        } }
        XCTAssertLessThan(lo, Int.max, "the stars are drawn")
        let scale = CGFloat(cg.width) / size.width
        return (CGFloat(lo) / scale, CGFloat(hi + 1) / scale)
    }

    func testLeftPutsTheStarsAtTheLeadingEdge() throws {
        XCTAssertEqual(try stars(["horizontal_align": "left"]).left, 24, accuracy: 3)
    }

    func testRightPutsThemAtTheTrailingEdge() throws {
        XCTAssertEqual(try stars(["horizontal_align": "right"]).right, size.width - 24, accuracy: 3)
    }

    /// `leading` / `start` are `left`, `trailing` / `end` are `right`: the block itself moves, not only its stars inside it.
    func testLeadingAndStartPutTheBlockAtTheLeadingEdge() throws {
        XCTAssertEqual(try stars(["horizontal_align": "leading"]).left, 24, accuracy: 3)
        XCTAssertEqual(try stars(["horizontal_align": "start"]).left, 24, accuracy: 3)
    }

    func testTrailingAndEndPutTheBlockAtTheTrailingEdge() throws {
        XCTAssertEqual(try stars(["horizontal_align": "trailing"]).right, size.width - 24, accuracy: 3)
        XCTAssertEqual(try stars(["horizontal_align": "end"]).right, size.width - 24, accuracy: 3)
    }

    func testTheControlCenterAndAnUnknownWordStayCentred() throws {
        for word in ["center", "middle"] {
            let s = try stars(["horizontal_align": word])
            XCTAssertEqual((s.left + s.right) / 2, size.width / 2, accuracy: 3)
        }
    }

    func testTheControlUnsetKeepsThemCentred() throws {
        let s = try stars([:])
        XCTAssertEqual((s.left + s.right) / 2, size.width / 2, accuracy: 3)
    }
}
