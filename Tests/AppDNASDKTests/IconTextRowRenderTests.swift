import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 #3147: a `row` of an `icon` with a px `element_width` and a text with a `%` width (the generated "icon + text" info
 row). On Android the icon filled the row and the text drew empty. This checks iOS draws the text beside the icon.

 RENDERED through the real `ContentBlockRendererView`: black text in a row after a 48 px icon. Measured: the black ink
 to the right of the icon column. THE CONTROL: the same text alone in the frame (the harness can see black text).
*/
@MainActor
final class IconTextRowRenderTests: XCTestCase {
    private func blackInk(_ blocks: [[String: Any]]) throws -> (count: Int, minX: Int) {
        let decoded = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: blocks))
        let view = ContentBlockRendererView(blocks: decoded, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
            .frame(width: 393, height: 200, alignment: .top).background(Color.white)
        var out: UIImage?
        let done = expectation(description: "snapshot")
        Snapshotting<AnyView, UIImage>.image(layout: .fixed(width: 393, height: 200), traits: .init(userInterfaceStyle: .light))
            .snapshot(AnyView(view)).run { out = $0; done.fulfill() }
        wait(for: [done], timeout: 10)
        let cg = try XCTUnwrap(out?.cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        let scale = max(cg.width / 393, 1)
        var count = 0, minX = Int.max
        for y in 0..<cg.height { for x in 0..<cg.width {
            let i = (y * cg.width + x) * 4
            if px[i] < 40 && px[i + 1] < 40 && px[i + 2] < 40 { count += 1; minX = min(minX, x / scale) }
        } }
        return (count, minX == Int.max ? -1 : minX)
    }

    private let text: [String: Any] = ["id": "t", "type": "text", "element_width": "78%", "text": "Small steady synthetic payments add up.",
                                       "style": ["color": "#000000", "font_size": 17]]

    func testIconRowDrawsTheTextBesideTheIcon() throws {
        let icon: [String: Any] = ["id": "i", "type": "icon", "icon_ref": ["library": "lucide", "name": "flag", "color": "#1E6B4E"],
                                   "icon_size": 24, "element_width": "48px", "icon_alignment": "center",
                                   "block_style": ["padding_top": 12, "padding_left": 12, "padding_right": 12, "padding_bottom": 12, "background_color": "#E6F0EB"]]
        let row: [String: Any] = ["id": "r", "type": "row", "row_child_fill": false, "vertical_align": "center", "horizontal_align": "left",
                                  "children": [icon, text], "block_style": ["padding_left": 16, "padding_right": 16, "background_color": "#F3F7F5"]]
        let inRow = try blackInk([row])
        let alone = try blackInk([text])
        NSLog("[icon-text-row] row black=\(inRow.count) minX=\(inRow.minX); alone black=\(alone.count)")
        XCTAssertGreaterThan(alone.count, 200, "control: the harness sees black text")
        XCTAssertGreaterThan(inRow.count, alone.count / 2, "the text beside a 48px icon must be drawn")
        XCTAssertGreaterThan(inRow.minX, 48, "the text starts right of the icon")
    }
}
