import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 #2797 — a stacked select's unselected disc (`radio_unselected_fill_color`) takes the authored `radio_size`, RENDERED
 through the real `ContentBlockRendererView` and read back as pixels: the disc is pure magenta and its width is measured.
 RED before: the disc branch ran before the ring look and drew a fixed 22pt. THE CONTROL: unset radio_size keeps 22.
 Mirrors Android `RadioDiscSizeRenderTest`.
*/
@MainActor
final class RadioDiscSizeRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 120)

    private func discWidth(_ fc: [String: Any]) throws -> CGFloat {
        let raw: [[String: Any]] = [[
            "id": "sel", "type": "input_select", "field_id": "goal",
            "field_config": (["display_style": "stacked", "selection_indicator": "radio", "radio_unselected_fill_color": "#FF00FF"] as [String: Any])
                .merging(fc) { _, new in new },
            "field_options": [["id": "a", "label": "Alpha"]],
        ]]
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
            if px[i] > 200 && px[i + 1] < 80 && px[i + 2] > 200 { lo = min(lo, x); hi = max(hi, x) }
        } }
        XCTAssertLessThan(lo, Int.max, "the disc is drawn")
        return CGFloat(hi - lo + 1) / (CGFloat(cg.width) / size.width)
    }

    func testAnAuthoredRadioSizeSizesTheDisc() throws { XCTAssertEqual(try discWidth(["radio_size": 32]), 32, accuracy: 1.5) }

    func testTheControlUnsetKeeps22() throws { XCTAssertEqual(try discWidth([:]), 22, accuracy: 1.5) }
}
