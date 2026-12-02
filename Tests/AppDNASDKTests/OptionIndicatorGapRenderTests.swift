import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 #2772 — `field_config.option_indicator_gap` sets the space between a stacked select option's radio and its label,
 RENDERED through the real `ContentBlockRendererView` and read back as pixels: the ring is drawn magenta
 (`radio_border_color`) and the label blue (`text_color`), and the gap is the distance between the two. RED before: the
 row's HStack spacing (12) applied whatever was authored, so the 30pt case measured ~12. THE CONTROL (same file): unset
 keeps ~12. Mirrors Android `OptionIndicatorGapRenderTest`.
*/
@MainActor
final class OptionIndicatorGapRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 160)
    private typealias Pixels = (px: [UInt8], w: Int, h: Int, scale: CGFloat)

    private func pixels(_ fc: [String: Any]) throws -> Pixels {
        let raw: [[String: Any]] = [[
            "id": "sel", "type": "input_select", "field_id": "goal",
            "field_config": (["display_style": "stacked", "selection_indicator": "radio", "radio_position": "left",
                              "radio_size": 24, "radio_stroke_width": 3, "radio_border_color": "#FF00FF",
                              "text_color": "#0000FF", "text_size": 20] as [String: Any])
                .merging(fc) { _, new in new },
            "field_options": [["id": "a", "label": "HHHH"]],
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

    /// The right edge of the magenta ring and the left edge of the blue label, in points.
    private func edges(_ r: Pixels) -> (ringRight: CGFloat, labelLeft: CGFloat)? {
        var ringRight = -1, labelLeft = Int.max
        for y in 0..<r.h { for x in 0..<r.w {
            let i = (y * r.w + x) * 4
            let (red, green, blue) = (r.px[i], r.px[i + 1], r.px[i + 2])
            if red > 200 && green < 80 && blue > 200 { ringRight = max(ringRight, x) }
            if red < 80 && green < 80 && blue > 200 { labelLeft = min(labelLeft, x) }
        } }
        guard ringRight >= 0, labelLeft < Int.max else { return nil }
        return (CGFloat(ringRight + 1) / r.scale, CGFloat(labelLeft) / r.scale)
    }

    func testAnAuthoredGapSpacesTheLabelFromTheRing() throws {
        let e = try XCTUnwrap(edges(try pixels(["option_indicator_gap": 30])), "ring and label are drawn")
        // the glyph's own side bearing adds ~1-2pt
        XCTAssertEqual(e.labelLeft - e.ringRight, 30, accuracy: 3)
    }

    func testTheControlUnsetKeepsTheRowSpacing() throws {
        let e = try XCTUnwrap(edges(try pixels([:])), "ring and label are drawn")
        XCTAssertEqual(e.labelLeft - e.ringRight, 12, accuracy: 3)
    }
}
