import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 #2784 — a date wheel's band row takes `field_config.wheel_selected_font_weight`, RENDERED through the real
 `ContentBlockRendererView` (`ThemedDateWheel`) and read back as pixels. The band row is drawn green (`highlight_color`)
 and the other rows blue (`wheel_text_color`), so the band row's ink can be weighed on its own. RED before: the band row
 took the bold trait whatever was authored, so the 400 case carried as much ink as bold. THE CONTROL (same file): an
 authored 700 carries the same ink as unset, which proves the reader measures weight. Mirrors Android
 `DateWheelWeightRenderTest`.
*/
@MainActor
final class DateWheelWeightRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 320)

    /// The green (band row) ink, summed over the image.
    private func bandInk(_ fc: [String: Any]) throws -> Int {
        let raw: [[String: Any]] = [[
            "id": "dw", "type": "date_wheel_picker", "field_id": "born", "picker_mode": "date",
            "default_date_value": "2000-01-15", "min_date": "1950-01-01", "max_date": "2025-12-31",
            "highlight_color": "#00FF00", "font_size": 18, "wheel_height": 200,
            "field_config": (["picker_variant": "wheel", "wheel_text_color": "#0000FF", "wheel_column_order": "dmy"] as [String: Any])
                .merging(fc) { _, new in new },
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
        var mass = 0
        for i in stride(from: 0, to: px.count, by: 4) {
            let (r, g, b) = (Int(px[i]), Int(px[i + 1]), Int(px[i + 2]))
            if g - r > 60 && g - b > 60 { mass += g - max(r, b) }
        }
        return mass
    }

    func testAnAuthoredRegularWeightCarriesLessInkThanBold() throws {
        let bold = try bandInk([:])
        let regular = try bandInk(["wheel_selected_font_weight": 400])
        XCTAssertGreaterThan(bold, 1000, "harness control: the band row is drawn")
        XCTAssertLessThan(Double(regular), Double(bold) * 0.85, "a 400 band row carries clearly less ink than bold")
    }

    func testTheControlAnAuthoredBoldIsTheBoldItAlwaysWas() throws {
        let bold = try bandInk([:])
        let authored = try bandInk(["wheel_selected_font_weight": 700])
        XCTAssertEqual(Double(authored) / Double(bold), 1, accuracy: 0.05)
    }
}
