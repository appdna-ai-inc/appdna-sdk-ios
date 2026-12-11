import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 a date wheel's `wheel_selected_font_size` and `wheel_row_scale`, RENDERED through the real `ContentBlockRendererView`
 (`ThemedDateWheel`, a one-column year wheel) and read back as pixels. The band row is green and the other rows blue, so
 the band row's ink height is its size, and a blue row's ink width is its horizontal scale. RED before: the band row was
 drawn at `font_size` whatever was authored, and a curved row shrank on both axes, so the row two below the band was
 narrower than the one next to the band. THE CONTROLS (same file): unset, the band row's ink is the control's height and
 the far row is narrower. Mirrors Android `WheelRowsRenderTest`.
*/
@MainActor
final class WheelRowsRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 360)

    private struct Ink { let bandHeight: CGFloat; let rowWidthsBelow: [CGFloat] }

    private func ink(_ fc: [String: Any]) throws -> Ink {
        let raw: [[String: Any]] = [[
            "id": "yw", "type": "date_wheel_picker", "field_id": "born", "picker_mode": "year",
            "default_date_value": "2000-06-15", "min_date": "1950-01-01", "max_date": "2025-12-31",
            "highlight_color": "#00FF00", "font_size": 19, "wheel_height": 260,
            "field_config": (["picker_variant": "wheel", "wheel_text_color": "#0000FF", "wheel_row_height": 33, "wheel_row_angle": 20] as [String: Any])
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
        func at(_ x: Int, _ y: Int) -> (Int, Int, Int) { let i = (y * cg.width + x) * 4; return (Int(px[i]), Int(px[i + 1]), Int(px[i + 2])) }
        let blue = { (p: (Int, Int, Int)) in p.2 - p.0 > 40 && p.2 - p.1 > 40 }
        // The band row's digits: strongly green ink (the 10% band tint is not).
        let green = { (p: (Int, Int, Int)) in p.1 - p.0 > 120 && p.1 - p.2 > 120 }
        var greenRows = 0
        for y in 0..<cg.height where (0..<cg.width).contains(where: { green(at($0, y)) }) { greenRows += 1 }
        // Each blue row below the band: its ink's horizontal extent.
        var widths: [CGFloat] = []
        var run = -1, lo = Int.max, hi = Int.min
        for y in (cg.height / 2 + Int(20 * scale))..<cg.height {
            var on = false
            for x in 0..<cg.width where blue(at(x, y)) { on = true; lo = min(lo, x); hi = max(hi, x) }
            if on && run < 0 { run = y }
            if !on && run >= 0 { widths.append(CGFloat(hi - lo + 1) / scale); run = -1; lo = .max; hi = .min }
        }
        return Ink(bandHeight: CGFloat(greenRows) / scale, rowWidthsBelow: widths)
    }

    func testTheBandRowTakesTheSelectedFontSize() throws {
        let control = try ink([:]).bandHeight
        let big = try ink(["wheel_selected_font_size": 30]).bandHeight
        XCTAssertGreaterThan(control, 5, "the harness sees the band row's ink")
        XCTAssertEqual(big / control, 30.0 / 19.0, accuracy: 0.15)
    }

    /// Each row's ink width on the curved drum, divided by the SAME row's width on a flat wheel (`wheel_row_angle: 0`).
    /// The rows below the band carry different years, and the system font's digits are proportional ("2001" is narrower
    /// than "2002"), so comparing one row's width with another's measured the digits, not the drum: a vertical-only
    /// squash read 1.10 for a far row drawn at its full width. Normalising each row by its own flat width leaves only the
    /// drum's horizontal scale.
    private func drumScales(_ fc: [String: Any]) throws -> [CGFloat] {
        let curved = try ink(fc).rowWidthsBelow
        let flat = try ink(fc.merging(["wheel_row_angle": 0]) { _, new in new }).rowWidthsBelow
        XCTAssertGreaterThanOrEqual(curved.count, 2, "two rows below the band are drawn")
        XCTAssertGreaterThanOrEqual(flat.count, 2, "harness control: the flat wheel draws two rows below the band")
        return zip(curved, flat).map { $0 / $1 }
    }

    func testVerticalSquashKeepsTheFarRowsWidth() throws {
        let s = try drumScales(["wheel_row_scale": "vertical"])
        XCTAssertEqual(s[0], 1, accuracy: 0.05, "the row next to the band keeps its width")
        XCTAssertEqual(s[1], 1, accuracy: 0.05, "the far row keeps its width")
    }

    func testTheControlUnsetShrinksTheFarRowUniformly() throws {
        let s = try drumScales([:])
        // cos(40°) / cos(20°) = 0.815: the far row is narrower than the near one by the drum's own ratio.
        XCTAssertEqual(s[1] / s[0], 0.815, accuracy: 0.05)
        XCTAssertLessThan(s[1], 0.9, "CONTROL: unset, the far row is squashed horizontally too")
    }
}
