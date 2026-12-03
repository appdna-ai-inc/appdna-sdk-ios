import XCTest
import SwiftUI
@testable import AppDNASDK

/// a month calendar's type through the REAL `ContentBlockRendererView`: the authored weekday labels and the ›
/// after the month heading are drawn, and the day numerals are larger. THE CONTROL, in the same test: the same calendar
/// unset draws S M T, no › and 15pt numerals (all the old renderer could draw). Mirrors Android
/// `CalendarMonthLookRenderTest`. Synthetic data only.
@MainActor
final class CalendarMonthLookRenderTests: XCTestCase {
    private func host(_ fc: [String: Any]) throws -> HostedStep {
        var cfg: [String: Any] = ["month_label": "August 2025", "days_in_month": 31, "start_offset": 5,
                                  "show_nav_arrows": true, "day_color": "#111111"]
        cfg.merge(fc) { _, new in new }
        let raw: [String: Any] = ["id": "c", "type": "calendar_month", "field_id": "c", "active_color": "#0A7A8A", "field_config": cfg]
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: [raw]))
        let h = HostedStep(ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
            .padding(16).background(Color.white).environment(\.colorScheme, .light))
        h.spin(0.6)
        _ = h.wait(HostedStep.lookupTimeout) { h.has(label: "August 2025") }
        return h
    }

    /// The height (points) of the dark ink inside the day "3" cell: the numeral as drawn. The element's own frame is the
    /// fixed 42pt cell, whatever the numeral's size.
    private func dayHeight(_ h: HostedStep) throws -> CGFloat {
        let cell = try XCTUnwrap(h.elements().first { $0.accessibilityLabel == "3" }, "the day cell: \(h.labels())").accessibilityFrame
        let size = CGSize(width: 393, height: 852)
        let cg = try XCTUnwrap(SettledRender.image(of: h.host.view, size: size, minimum: 0.3).cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        let s = CGFloat(cg.width) / size.width
        var first = Int.max, last = -1
        for y in max(0, Int(cell.minY * s))..<min(cg.height, Int(cell.maxY * s)) {
            for x in max(0, Int(cell.minX * s))..<min(cg.width, Int(cell.maxX * s)) where px[(y * cg.width + x) * 4] < 120 {
                first = min(first, y); last = max(last, y)
            }
        }
        XCTAssertGreaterThanOrEqual(last, 0, "CONTROL: the numeral is drawn in the cell \(cell)")
        let height = last < 0 ? 0 : CGFloat(last - first + 1) / s
        NSLog("[ifx calendar] cell=\(cell) numeral=\(height)")
        return height
    }

    func testACalendarDrawsItsAuthoredType() throws {
        let unset = try host([:])
        defer { unset.close() }
        XCTAssertFalse(unset.has(label: "SUN"), "CONTROL: unset draws S M T; labels: \(unset.labels())")
        XCTAssertFalse(unset.has(label: "Month chevron"), "CONTROL: unset draws no ›")
        let unsetDay = try dayHeight(unset)
        XCTAssertTrue((8...14).contains(unsetDay), "CONTROL: a 15pt digit is about 11pt tall, not the 42pt cell (\(unsetDay))")

        let authored = try host(["weekday_format": "short_upper", "day_font_size": 22, "month_label_chevron": true, "month_label_font_weight": 600])
        defer { authored.close() }
        XCTAssertTrue(authored.has(label: "SUN") && authored.has(label: "SAT"), "labels: \(authored.labels())")
        XCTAssertTrue(authored.has(label: "Month chevron"), "the › after the heading")
        XCTAssertGreaterThan(try dayHeight(authored), unsetDay * 1.2, "22pt numerals are taller than 15pt ones")
        XCTAssertEqual(CalendarMonthLook(fieldConfig: nil).summary, "wd:S,M,T,W,T,F,S@12|day:15|label:20/700|chev:0")
    }
}
