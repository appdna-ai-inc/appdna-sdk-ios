import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 a date wheel's `wheel_band_shape` and `wheel_column_layout`, RENDERED through the real `ContentBlockRendererView`
 (`ThemedDateWheel`) and read back as pixels. The rows off the band are blue; the band is the green highlight at 10%.
 RED before: the band was always radius 8 (its corner, 4pt in and 2pt down, was tinted) and the columns always spread
 evenly across the wheel. THE CONTROL (same file): unset keeps the tinted corner and the wide spread. Mirrors Android
 `WheelLayoutRenderTest`.
*/
@MainActor
final class WheelLayoutRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 360)
    private let rowHeight: CGFloat = 36

    private struct Shot { let px: [UInt8]; let width: Int; let height: Int; let scale: CGFloat }

    private func render(_ fc: [String: Any]) throws -> Shot {
        let raw: [[String: Any]] = [[
            "id": "tw", "type": "date_wheel_picker", "field_id": "at", "picker_mode": "time", "time_format": "12h",
            "highlight_color": "#00FF00", "font_size": 19, "wheel_height": 252,
            "field_config": (["wheel_text_color": "#0000FF", "wheel_row_height": 36, "wheel_selected_font_weight": 400] as [String: Any])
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
        return Shot(px: px, width: cg.width, height: cg.height, scale: CGFloat(cg.width) / size.width)
    }

    private func rgb(_ s: Shot, _ x: Int, _ y: Int) -> (Int, Int, Int) {
        let i = (y * s.width + x) * 4
        return (Int(s.px[i]), Int(s.px[i + 1]), Int(s.px[i + 2]))
    }
    private func isBlue(_ c: (Int, Int, Int)) -> Bool { c.2 - c.0 > 40 && c.2 - c.1 > 40 }
    /// The band's 10% green over white: green clearly above red and blue, and light.
    private func isBand(_ c: (Int, Int, Int)) -> Bool { c.1 - c.0 > 8 && c.1 - c.2 > 8 && c.0 > 150 }

    /// The centres (pt) of the clusters of blue ink on the rows either side of the band: one per column. Both rows, because
    /// the wheel opens on the current time: in the afternoon the AM/PM column has nothing below PM, in the morning nothing above AM.
    private func columnCentres(_ s: Shot) -> [CGFloat] {
        let near = Int(rowHeight * 0.6 * s.scale), far = Int(rowHeight * 1.4 * s.scale), mid = s.height / 2
        let ys = Array(mid - far..<mid - near) + Array(mid + near..<mid + far)
        var on = [Bool](repeating: false, count: s.width)
        for x in 0..<s.width { for y in ys where isBlue(rgb(s, x, y)) { on[x] = true; break } }
        var centres: [CGFloat] = []
        var start = -1, lastOn = -100
        for x in 0..<s.width {
            if on[x] {
                if start < 0 { start = x } else if x - lastOn > Int(12 * s.scale) { centres.append(CGFloat(start + lastOn) / 2 / s.scale); start = x }
                lastOn = x
            }
        }
        if start >= 0 { centres.append(CGFloat(start + lastOn) / 2 / s.scale) }
        return centres
    }

    /// Whether the band's top-left corner, 4pt in from its left edge and 2pt down from its top, is tinted.
    private func cornerIsTinted(_ s: Shot) -> Bool {
        let midY = s.height / 2
        guard let left = (0..<s.width).first(where: { isBand(rgb(s, $0, midY)) }) else { return false }
        let probeX = left + Int(rowHeight * s.scale / 2)
        guard let top = (0..<midY).reversed().first(where: { !isBand(rgb(s, probeX, $0)) }).map({ $0 + 1 }) else { return false }
        return isBand(rgb(s, left + Int(4 * s.scale), top + Int(2 * s.scale)))
    }

    func testACapsuleBandLeavesItsCornerUntinted() throws {
        XCTAssertFalse(cornerIsTinted(try render(["wheel_band_shape": "capsule"])))
    }

    func testPackedColumnsSitCloseTogetherAndCentred() throws {
        let packed = columnCentres(try render(["wheel_column_layout": "packed", "wheel_column_gap": 24]))
        let fill = columnCentres(try render([:]))
        XCTAssertEqual(packed.count, 3, "hour, minute and AM/PM are drawn")
        XCTAssertEqual(fill.count, 3)
        guard packed.count == 3, fill.count == 3 else { return }
        XCTAssertLessThan(packed[2] - packed[0], (fill[2] - fill[0]) * 0.75, "packed columns are closer together")
        XCTAssertEqual((packed[0] + packed[2]) / 2, size.width / 2, accuracy: 24, "the packed group is centred")
    }

    func testTheControlUnsetKeepsARoundedBand() throws {
        XCTAssertTrue(cornerIsTinted(try render([:])))
    }

    /// `wheel_band_color` is the band, drawn as authored (pure magenta here), instead of the green highlight at 10%.
    /// RED before: the band was always the highlight. Control: unset, the band row reads green-tinted.
    func testAnAuthoredBandColourIsDrawnAsAuthored() throws {
        let s = try render(["wheel_band_color": "#FF00FF"])
        let midY = s.height / 2
        let magenta = (0..<s.width).filter { let c = rgb(s, $0, midY); return c.0 > 230 && c.2 > 230 && c.1 < 30 }.count
        XCTAssertGreaterThan(magenta, s.width / 3, "the band row is magenta across the wheel")
        let plain = try render([:])
        XCTAssertGreaterThan((0..<plain.width).filter { isBand(rgb(plain, $0, plain.height / 2)) }.count, plain.width / 3, "control: unset is the green tint")
    }
}
