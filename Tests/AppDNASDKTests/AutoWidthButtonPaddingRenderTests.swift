import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 RENDERED through the real `ContentBlockRendererView`: an `element_width: "auto"` pill (corner radius 26, height 52) has
 room around its label, so the rounded corners never clip it. Read off the pixels: the white label sits at least 12pt
 inside the blue pill on both sides. On the old code the pill was exactly as wide as the label (0pt inside), and the
 corners cut the first and last glyphs. THE CONTROL: a full-width button's label is far inside its pill either way, so
 a harness that could not tell white from blue would fail it.
*/
@MainActor
final class AutoWidthButtonPaddingRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 200)

    private func pixels<V: View>(_ view: V) throws -> (px: [UInt8], w: Int, h: Int, scale: CGFloat) {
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

    private func render(_ raw: [String: Any]) throws -> some View {
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: [raw]))
        return VStack {
            Spacer()
            ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
                .padding(24)
            Spacer()
        }
        .frame(width: size.width, height: size.height).background(Color.white)
    }

    /// Down the button's middle row: the blue run's extent and the white (label) pixels' extent, in points.
    private func row(_ r: (px: [UInt8], w: Int, h: Int, scale: CGFloat)) -> (blue: ClosedRange<CGFloat>, white: ClosedRange<CGFloat>)? {
        var bMin = Int.max, bMax = -1, yMid = -1
        for y in 0..<r.h { for x in 0..<r.w {
            let i = (y * r.w + x) * 4
            if r.px[i] < 40, r.px[i + 1] < 40, r.px[i + 2] > 200 { if yMid < 0 { yMid = y }; bMin = min(bMin, x); bMax = max(bMax, x) }
        } }
        guard bMax >= 0 else { return nil }
        // Scan the blue box's vertical middle for the label's white pixels.
        var topY = Int.max, botY = -1
        for y in 0..<r.h { let i = (y * r.w + (bMin + bMax) / 2) * 4; if r.px[i] < 40, r.px[i + 2] > 200 { topY = min(topY, y); botY = max(botY, y) } }
        let midY = (topY + botY) / 2
        var wMin = Int.max, wMax = -1
        for x in bMin...bMax { let i = (midY * r.w + x) * 4; if r.px[i] > 230, r.px[i + 1] > 230, r.px[i + 2] > 230 { wMin = min(wMin, x); wMax = max(wMax, x) } }
        guard wMax >= 0 else { return nil }
        let s = r.scale
        return (CGFloat(bMin) / s...CGFloat(bMax) / s, CGFloat(wMin) / s...CGFloat(wMax) / s)
    }

    private func button(_ width: String?) -> [String: Any] {
        var b: [String: Any] = [
            "id": "go", "type": "button", "text": "Continue", "action": "next", "variant": "primary",
            "bg_color": "#0000FF", "text_color": "#FFFFFF", "button_corner_radius": 26, "button_height": 52,
            "horizontal_align": "right", "style": ["font_size": 18, "font_weight": 600],
        ]
        if let width { b["element_width"] = width }
        return b
    }

    func testAnAutoWidthPillHasRoomAroundItsLabel() throws {
        let control = try XCTUnwrap(row(try pixels(render(button(nil)))), "harness: a full-width button's label is visible")
        XCTAssertGreaterThan(control.white.lowerBound - control.blue.lowerBound, 40, "control: a full-width label sits far inside")
        let auto = try XCTUnwrap(row(try pixels(render(button("auto")))), "the auto pill and its label are drawn")
        NSLog("[auto-pill] blue=\(auto.blue) white=\(auto.white)")
        XCTAssertGreaterThanOrEqual(auto.white.lowerBound - auto.blue.lowerBound, 12, "room before the label")
        XCTAssertGreaterThanOrEqual(auto.blue.upperBound - auto.white.upperBound, 12, "room after the label")
        XCTAssertLessThan(auto.blue.upperBound - auto.blue.lowerBound, 345 - 40, "control: the pill still hugs, it does not fill")
    }
}
