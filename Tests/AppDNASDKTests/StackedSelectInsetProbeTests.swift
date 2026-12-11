import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/// PROBE (G10 round E: a stacked select with block_style margin 12 left/right drew its rows ~8pt narrower on each side
/// than the console). The block alone in a 393pt column, rows filled magenta: logs the row ink's left / right edges,
/// with and without the authored margin, and with and without field_style. Synthetic data only.
@MainActor
final class StackedSelectInsetProbeTests: XCTestCase {
    private func rowEdges(margin: Bool, fieldStyle: Bool) throws -> (CGFloat, CGFloat) {
        var b: [String: Any] = ["id": "sel", "type": "input_select", "field_id": "p", "field_label": "", "field_required": true,
            "field_options": [["id": "a", "label": "Option A"], ["id": "b", "label": "Option B"]],
            "field_config": ["display_style": "stacked", "selection_indicator": "radio", "radio_position": "right",
                             "bg_color": "#FF00FF", "selected_bg_color": "#FF00FF", "border_color": "#FF00FF", "selected_border_color": "#FF00FF",
                             "text_color": "#000000", "option_height": 60, "option_spacing": 6, "corner_radius": 14, "radio_size": 32]]
        if margin { b["block_style"] = ["margin_left": 12, "margin_right": 12] }
        if fieldStyle { b["field_style"] = ["fill_color": "#F59A3A", "border_color": "#3E3D45"] }
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: [b]))
        let size = CGSize(width: 393, height: 300)
        let view = VStack(spacing: 0) {
            ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
            Spacer(minLength: 0)
        }.frame(width: size.width, height: size.height, alignment: .top).background(Color.white)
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
        var x0 = Int.max, x1 = -1
        for i in stride(from: 0, to: px.count, by: 4) where px[i] > 220 && px[i + 1] < 40 && px[i + 2] > 220 {
            let x = (i / 4) % cg.width; x0 = min(x0, x); x1 = max(x1, x)
        }
        let s = CGFloat(cg.width) / size.width
        return (CGFloat(x0) / s, CGFloat(x1 + 1) / s)
    }

    func testProbeStackedRowInset() throws {
        for (m, fs) in [(false, false), (true, false), (true, true)] {
            let e = try rowEdges(margin: m, fieldStyle: fs)
            NSLog("[g10-select-inset] margin=\(m) fieldStyle=\(fs) left=\(e.0) right=\(e.1) width=\(e.1 - e.0)")
        }
        let e = try rowEdges(margin: true, fieldStyle: true)
        XCTAssertGreaterThan(e.1, e.0, "harness: rows drawn")
    }
}
