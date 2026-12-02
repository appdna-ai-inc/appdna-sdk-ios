import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 #2738 — `field_config.radio_size` / `radio_stroke_width` draw a select option's round radio as an authored ring in
 `radio_border_color`, RENDERED through the real `ContentBlockRendererView` and read back as pixels. RED before: the
 radio was the SF Symbol circle in grey whatever was authored, so no magenta ring was drawn. THE CONTROL (same test
 file): `radio_border_color` alone still draws no magenta, so the harness can tell the two apart. Mirrors Android
 `RadioRingRenderTest`.
*/
@MainActor
final class RadioRingRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 200)
    private typealias Pixels = (px: [UInt8], w: Int, h: Int, scale: CGFloat)

    private func pixels(_ fc: [String: Any]) throws -> Pixels {
        let raw: [[String: Any]] = [[
            "id": "sel", "type": "input_select", "field_id": "goal",
            "field_config": (["display_style": "stacked", "selection_indicator": "radio", "radio_position": "left"] as [String: Any])
                .merging(fc) { _, new in new },
            "field_options": [["id": "a", "label": "Alpha"]],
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

    func testAnAuthoredRingIsDrawnAtItsSizeInItsColour() throws {
        let ring = try XCTUnwrap(magentaBox(try pixels(["radio_size": 30, "radio_stroke_width": 3, "radio_border_color": "#FF00FF"])),
                                 "the ring is drawn in radio_border_color")
        XCTAssertEqual(ring.width, 30, accuracy: 1.5)
        XCTAssertEqual(ring.height, 30, accuracy: 1.5)
    }

    func testTheControlAColourAloneKeepsTheGreyRadio() throws {
        XCTAssertNil(magentaBox(try pixels(["radio_border_color": "#FF00FF"])), "radio_border_color alone outlines only a checkbox box")
    }
}
