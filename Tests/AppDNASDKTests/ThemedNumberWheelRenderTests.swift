import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 RENDERED in the phone-shaped host: a vertical `wheel_picker` that authors `highlight_color` draws its selection band in
 that colour (at `DateWheelBand.opacity`, as the date wheel and Android do), with rows above and below the band, and a
 tap on the row below the band stores that value. `Picker(.wheel)` drew the system's grey band whatever was authored,
 and a whole-screen render did not capture it at all.

 THE CONTROL: the same wheel with no `highlight_color` keeps the system wheel and draws no red-tinted band, so a
 harness that found "tint" everywhere would fail it.
*/
@MainActor
final class ThemedNumberWheelRenderTests: XCTestCase {
    private final class Answers { var values: [String: Any] = [:] }

    /// A year wheel: 1950–2012, default 2002, seven rows, black text on white.
    private func wheel(band: String?) -> [String: Any] {
        var b: [String: Any] = [
            "id": "year", "type": "wheel_picker", "field_id": "year", "min_value": 1950, "max_value": 2012, "step_value": 1,
            "default_value": 2002, "visible_items": 7, "wheel_orientation": "vertical",
            "style": ["font_size": 22, "color": "#000000"] as [String: Any],
        ]
        if let band { b["highlight_color"] = band }
        return b
    }

    private func host(_ raw: [String: Any], answers: Answers) throws -> PhoneFrameHost {
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: [raw]))
        let binding = Binding<[String: Any]>(get: { answers.values }, set: { answers.values = $0 })
        let view = VStack {
            Spacer()
            ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: binding)
                .padding(24)
            Spacer()
        }
        .frame(width: PhoneFrameHost.size.width, height: PhoneFrameHost.size.height)
        .background(Color.white)
        .environment(\.colorScheme, .light)
        let phone = PhoneFrameHost(view)
        phone.spin(1.0)
        return phone
    }

    private struct Pixels {
        let px: [UInt8]
        let w: Int
        let h: Int
        let scale: CGFloat

        func at(_ x: Int, _ y: Int) -> (UInt8, UInt8, UInt8) {
            let i = (y * w + x) * 4
            return (px[i], px[i + 1], px[i + 2])
        }
    }

    private func pixels(_ phone: PhoneFrameHost) throws -> Pixels {
        let image = SettledRender.image(of: phone.host.view, size: PhoneFrameHost.size, minimum: 0.2, timeout: 0.3)
        let cg = try XCTUnwrap(image.cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        return Pixels(px: px, w: cg.width, h: cg.height, scale: CGFloat(cg.width) / PhoneFrameHost.size.width)
    }

    /// Red at 10% over white is about (255, 230, 230).
    private func isTint(_ p: (UInt8, UInt8, UInt8)) -> Bool {
        p.0 > 245 && p.1 >= 210 && p.1 <= 242 && p.2 >= 210 && p.2 <= 242
    }

    private func isInk(_ p: (UInt8, UInt8, UInt8)) -> Bool {
        p.0 < 170 && p.1 < 170 && p.2 < 170
    }

    /// The rows (pixel y) of the tinted band, read down a column 40 pt in from the left edge (beside the centred digits).
    private func bandRows(_ r: Pixels) -> ClosedRange<Int>? {
        let x = Int(40 * r.scale)
        var low = Int.max, high = -1
        for y in 0..<r.h where isTint(r.at(x, y)) {
            low = min(low, y)
            high = max(high, y)
        }
        return high >= 0 ? low...high : nil
    }

    /// Ink pixels in the `rows` above (negative) or below (positive) the band, across the middle half of the screen.
    private func ink(_ r: Pixels, band: ClosedRange<Int>, above: Bool) -> Int {
        let reach = Int(80 * r.scale)
        let aboveStart: Int = max(0, band.lowerBound - reach)
        let belowStart: Int = band.upperBound + 1
        let belowEnd: Int = min(r.h, belowStart + reach)
        let ys: Range<Int> = above ? aboveStart..<band.lowerBound : belowStart..<belowEnd
        var n = 0
        for y in ys {
            for x in (r.w / 4)..<(r.w * 3 / 4) where isInk(r.at(x, y)) { n += 1 }
        }
        return n
    }

    private func wheelScroll(in view: UIView) -> WheelScrollView? {
        if let w = view as? WheelScrollView { return w }
        for s in view.subviews { if let w = wheelScroll(in: s) { return w } }
        return nil
    }

    func testAnAuthoredHighlightDrawsTheBandWithRowsEitherSide() throws {
        let answers = Answers()
        let phone = try host(wheel(band: "#FF0000"), answers: answers)
        let r = try pixels(phone)
        let band = try XCTUnwrap(bandRows(r), "the authored highlight draws a tinted band")
        let bandPt = CGFloat(band.upperBound - band.lowerBound + 1) / r.scale
        let above = ink(r, band: band, above: true)
        let below = ink(r, band: band, above: false)
        NSLog("[number-wheel] band=\(band) (\(bandPt)pt) inkAbove=\(above) inkBelow=\(below) answers=\(answers.values)")
        XCTAssertEqual(bandPt, 34, accuracy: 3, "the band is one row of the seven-row drum")
        XCTAssertGreaterThan(above, 50, "rows are drawn above the band")
        XCTAssertGreaterThan(below, 50, "rows are drawn below the band")
        XCTAssertEqual(answers.values["year"] as? Int, 2002, "an optional wheel stores its default")

        // Operate it: a tap on the row below the band stores that row's value.
        let column = try XCTUnwrap(wheelScroll(in: phone.host.view), "the themed column is in the hierarchy")
        column.tapRow(atY: 53 * 34 + 17)
        phone.spin(0.6)
        XCTAssertEqual(answers.values["year"] as? Int, 2003, "the tapped row is the answer")
        phone.close()
    }

    func testNoHighlightKeepsTheSystemWheel() throws {
        let answers = Answers()
        let phone = try host(wheel(band: nil), answers: answers)
        let r = try pixels(phone)
        XCTAssertNil(bandRows(r), "control: no authored highlight, no tinted band")
        XCTAssertNil(wheelScroll(in: phone.host.view), "control: the system wheel, not the themed column")
        phone.close()
    }
}
