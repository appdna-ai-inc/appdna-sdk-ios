import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 #2750 — RENDERED, through the real `ContentBlockRendererView`: a padded result row of a 32px icon, a `36%` label
 and a `52%` value (the shape a generated summary step writes) stays inside the step. It used to resolve the
 percentages against the step column, so the row was wider than the step and pushed the whole step left: the heading
 above it started off-screen ("lex's plan"). THE CONTROL: the same heading with no row starts at the step's padding,
 so a harness that could not see the heading fails the control, not the assertion.
*/
@MainActor
final class RowPercentFitRenderTests: XCTestCase {
    private let size = CGSize(width: 330, height: 260)

    private func leftmostInk(_ blocks: [[String: Any]]) throws -> CGFloat {
        let decoded = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: blocks))
        let view = ContentBlockRendererView(blocks: decoded, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
            .padding(16).frame(width: size.width, height: size.height, alignment: .top).background(Color.white)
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
        // the heading band: the top 50pt (the heading is the first block)
        let band = Int(50 * scale)
        var minX = cg.width
        for y in 0..<min(band, cg.height) {
            for x in 0..<cg.width {
                let i = (y * cg.width + x) * 4
                if px[i] < 90 && px[i + 1] < 90 && px[i + 2] < 90 { minX = min(minX, x); break }
            }
        }
        return CGFloat(minX) / scale
    }

    private let heading: [String: Any] = ["id": "h", "type": "heading", "text": "Your plan is ready", "style": ["color": "#000000"]]
    private let row: [String: Any] = [
        "id": "r", "type": "row", "row_child_fill": false, "row_distribution": "start",
        "block_style": ["background_color": "#F3F7F5", "border_radius": 16, "padding_top": 16, "padding_bottom": 16, "padding_left": 16, "padding_right": 16],
        "children": [
            ["id": "i", "type": "icon", "icon_ref": ["library": "lucide", "name": "users", "color": "#1E6B4E"], "icon_size": 24, "element_width": "32px"],
            ["id": "l", "type": "text", "text": "Household costs", "element_width": "36%", "style": ["color": "#58655F"]],
            ["id": "v", "type": "text", "text": "Just me, My partner", "element_width": "52%", "style": ["color": "#58655F", "alignment": "right"]],
        ],
    ]

    func testAPercentageRowStaysInsideTheStep() throws {
        let control = try leftmostInk([heading])
        XCTAssertEqual(control, 16, accuracy: 3, "control: the heading alone starts at the step padding (the harness sees it)")
        let withRow = try leftmostInk([heading, row])
        XCTAssertEqual(withRow, control, accuracy: 1.5, "the row pushed the step sideways: heading starts at \(withRow) vs \(control)")
    }

    func testTheSharedRuleShrinksPercentagesThatDoNotFit() {
        // 0.36 + 0.52 of 330 plus 48 reserved does not fit: both shrink by one factor and fill the rest exactly
        let c = rowPercentContainer(inner: 330, reserved: 48, fractionSum: 0.88)
        XCTAssertEqual(0.36 * c + 0.52 * c + 48, 330, accuracy: 0.01)
        XCTAssertEqual(rowPercentContainer(inner: 500, reserved: 48, fractionSum: 0.88), 500)
        XCTAssertEqual(rowPercentContainer(inner: 0, reserved: 48, fractionSum: 0.88), 0)
    }
}
