import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 A row keeps its authored `spacing` under `center` and `end`, RENDERED through the real `ContentBlockRendererView` and read
 back as pixels: a red badge and a blue badge on white. iOS has always kept it; this is the reference the Android
 `RowSpacingDistributionRenderTest` is held to (30 between the badges). THE CONTROL: spacing 0 draws them together, so the
 harness can see the gap.
*/
@MainActor
final class RowSpacingDistributionRenderTests: XCTestCase {
    private let size = CGSize(width: 400, height: 200)

    /// The red and the blue badge's boxes, in points.
    private func boxes(_ row: [String: Any]) throws -> (red: CGRect, blue: CGRect) {
        func badge(_ id: String, _ hex: String) -> [String: Any] {
            ["id": id, "type": "badge", "badge_text": " ", "badge_bg_color": hex, "badge_corner_radius": 0]
        }
        let raw: [[String: Any]] = [(["id": "r", "type": "row", "row_child_fill": false,
                                      "stack_children": [badge("a", "#FF0000"), badge("b", "#0000FF")]] as [String: Any]).merging(row) { _, new in new }]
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
        let scale = CGFloat(cg.width) / size.width
        func box(_ hit: (UInt8, UInt8, UInt8) -> Bool) throws -> CGRect {
            var x0 = Int.max, x1 = -1, y0 = Int.max, y1 = -1
            for y in 0..<cg.height { for x in 0..<cg.width {
                let i = (y * cg.width + x) * 4
                if hit(px[i], px[i + 1], px[i + 2]) { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y) }
            } }
            XCTAssertGreaterThanOrEqual(x1, 0, "the badge is drawn")
            guard x1 >= 0 else { throw XCTSkip("no badge") }
            let left: CGFloat = CGFloat(x0) / scale
            let top: CGFloat = CGFloat(y0) / scale
            let wide: CGFloat = CGFloat(x1 - x0 + 1) / scale
            let tall: CGFloat = CGFloat(y1 - y0 + 1) / scale
            return CGRect(x: left, y: top, width: wide, height: tall)
        }
        return (try box { $0 > 180 && $1 < 90 && $2 < 90 }, try box { $2 > 180 && $0 < 90 && $1 < 90 })
    }

    func testACentredRowKeepsItsSpacing() throws {
        let b = try boxes(["row_distribution": "center", "spacing": 30])
        XCTAssertEqual(b.blue.minX - b.red.maxX, 30, accuracy: 1.5)
        XCTAssertEqual((b.red.minX + b.blue.maxX) / 2, size.width / 2, accuracy: 2)
    }

    func testAnEndRowKeepsItsSpacing() throws {
        let b = try boxes(["row_distribution": "end", "spacing": 30])
        XCTAssertEqual(b.blue.minX - b.red.maxX, 30, accuracy: 1.5)
        XCTAssertEqual(b.blue.maxX, size.width - 24, accuracy: 2)
    }

    func testACentredVerticalRowKeepsItsSpacing() throws {
        let b = try boxes(["row_direction": "vertical", "row_distribution": "center", "spacing": 30])
        XCTAssertEqual(b.blue.minY - b.red.maxY, 30, accuracy: 1.5)
    }

    func testTheControlNoSpacingDrawsThemTogether() throws {
        let b = try boxes(["row_distribution": "center", "spacing": 0])
        XCTAssertEqual(b.blue.minX - b.red.maxX, 0, accuracy: 1.5)
    }
}
