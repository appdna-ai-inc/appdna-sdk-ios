import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 #2798 — a date wheel's `wheel_row_height` and `wheel_row_angle`, RENDERED through the real `ContentBlockRendererView`
 (`ThemedDateWheel`) and read back as pixels. Below the band the rows are blue; each row's digits form one band of ink,
 whose height is the row's scale. RED before: the rows were a flat 38pt whatever was authored, so the second row below the
 band was as tall as the first. THE CONTROL (same file): unset, the two rows are the same height. Mirrors Android
 `WheelCurveRenderTest`.
*/
@MainActor
final class WheelCurveRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 360)

    /// The heights (pt) of the bands of blue ink below the middle of the image, nearest first.
    private func rowHeightsBelow(_ fc: [String: Any]) throws -> [CGFloat] {
        let raw: [[String: Any]] = [[
            "id": "dw", "type": "date_wheel_picker", "field_id": "born", "picker_mode": "date",
            "default_date_value": "2000-01-15", "min_date": "1950-01-01", "max_date": "2025-12-31",
            "highlight_color": "#00FF00", "font_size": 19, "wheel_height": 260,
            "field_config": (["picker_variant": "wheel", "wheel_text_color": "#0000FF", "wheel_column_order": "dmy"] as [String: Any])
                .merging(fc) { _, new in new },
        ]]
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: raw))
        let view = VStack {
            Spacer()
            ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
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
        let start = cg.height / 2 + Int(20 * scale)
        var out: [CGFloat] = []
        var run = -1
        for y in start..<cg.height {
            var on = false
            for x in 0..<cg.width {
                let i = (y * cg.width + x) * 4
                if Int(px[i + 2]) - Int(px[i]) > 40 && Int(px[i + 2]) - Int(px[i + 1]) > 40 { on = true; break }
            }
            if on && run < 0 { run = y }
            if !on && run >= 0 { out.append(CGFloat(y - run) / scale); run = -1 }
        }
        return out
    }

    func testACurvedWheelShrinksTheRowsAwayFromTheBand() throws {
        let rows = try rowHeightsBelow(["wheel_row_height": 33, "wheel_row_angle": 20])
        XCTAssertGreaterThanOrEqual(rows.count, 2, "two rows below the band are drawn")
        XCTAssertEqual(rows[1] / rows[0], 0.815, accuracy: 0.08)
    }

    func testTheControlUnsetKeepsFlatRows() throws {
        let rows = try rowHeightsBelow([:])
        XCTAssertGreaterThanOrEqual(rows.count, 2, "two rows below the band are drawn")
        XCTAssertEqual(rows[1] / rows[0], 1, accuracy: 0.08)
    }
}
