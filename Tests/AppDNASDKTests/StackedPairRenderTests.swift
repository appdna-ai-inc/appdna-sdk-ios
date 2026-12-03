import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 RENDERED: the before/after pair (`chart_type: "stacked_pair"`), from a block decoded through the real `ContentBlock`
 decode and drawn through the real block renderer. In a 200×100 pair with no texts the plot runs y 10…90; panel 0 is
 x 0…94, panel 1 x 106…200, one day each, a 0.56-wide bar centred at x 47 and x 153. Panel 0's bar is red 5 under
 green 5 (red y 50…90, green y 10…50); panel 1's is blue 5, so on ONE scale it is half height (y 50…90) and white
 above. THE CONTROLS: the same config as a `bar` chart draws nothing (the pair is what drew), and between the panels
 is white. Synthetic data only. The same assertions as Android `StackedPairRenderTest`.
*/
@MainActor
final class StackedPairRenderTests: XCTestCase {
    private let size = CGSize(width: 200, height: 100)

    private var pair: [String: Any] {
        let red: [String: Any] = ["value": 5, "color": "#FF0000"]
        let green: [String: Any] = ["value": 5, "color": "#00FF00"]
        let blue: [String: Any] = ["value": 5, "color": "#0000FF"]
        let before: [String: Any] = ["days": [["label": "a", "segments": [red, green]]]]
        let after: [String: Any] = ["days": [["label": "a", "segments": [blue]]]]
        return ["chart_type": "stacked_pair", "show_labels": false, "animate": false, "panels": [before, after]]
    }

    private func block(_ fc: [String: Any]) throws -> ContentBlock {
        let data = try JSONSerialization.data(withJSONObject: ["id": "c", "type": "chart", "height": 100, "field_config": fc])
        return try JSONDecoder().decode(ContentBlock.self, from: data)
    }

    private typealias Frame = (px: [UInt8], w: Int, h: Int, scale: CGFloat)

    private func render(_ b: ContentBlock) throws -> Frame {
        let inner = ContentBlockRendererView(blocks: [b], onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
        let view = AnyView(inner.frame(width: size.width, height: size.height, alignment: .top).background(Color.white))
        var out: UIImage?
        let done = expectation(description: "snapshot")
        let snap = Snapshotting<AnyView, UIImage>.image(layout: .fixed(width: size.width, height: size.height))
        snap.snapshot(view).run { out = $0; done.fulfill() }
        wait(for: [done], timeout: 10)
        let cg = try XCTUnwrap(out?.cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        return (px, cg.width, cg.height, CGFloat(cg.width) / size.width)
    }

    private func rgb(_ f: Frame, _ x: CGFloat, _ y: CGFloat) -> (Int, Int, Int) {
        let i = (Int(y * f.scale) * f.w + Int(x * f.scale)) * 4
        return (Int(f.px[i]), Int(f.px[i + 1]), Int(f.px[i + 2]))
    }

    private func isRed(_ c: (Int, Int, Int)) -> Bool { c.0 > 200 && c.1 < 80 && c.2 < 80 }
    private func isGreen(_ c: (Int, Int, Int)) -> Bool { c.1 > 200 && c.0 < 80 && c.2 < 80 }
    private func isBlue(_ c: (Int, Int, Int)) -> Bool { c.2 > 200 && c.0 < 80 && c.1 < 80 }
    private func isWhite(_ c: (Int, Int, Int)) -> Bool { c.0 > 240 && c.1 > 240 && c.2 > 240 }

    func testBothPanelsStackTheirSegmentsOnOneScale() throws {
        let f = try render(try block(pair))
        XCTAssertTrue(isRed(rgb(f, 47, 70)), "panel 0's bottom segment is red: \(rgb(f, 47, 70))")
        XCTAssertTrue(isGreen(rgb(f, 47, 30)), "panel 0's top segment is green, stacked on the red: \(rgb(f, 47, 30))")
        XCTAssertTrue(isBlue(rgb(f, 153, 70)), "panel 1's bar is blue: \(rgb(f, 153, 70))")
        XCTAssertTrue(isWhite(rgb(f, 153, 30)), "panel 1's bar is half height on the shared scale: \(rgb(f, 153, 30))")
        XCTAssertTrue(isWhite(rgb(f, 100, 70)), "control: between the panels is white: \(rgb(f, 100, 70))")
    }

    func testControlTheSameConfigAsABarChartDrawsNothing() throws {
        var fc = pair
        fc["chart_type"] = "bar"
        let f = try render(try block(fc))
        XCTAssertTrue(isWhite(rgb(f, 47, 70)), "control: no pair is drawn for chart_type bar: \(rgb(f, 47, 70))")
    }

    func testAnAverageLineAndTheModelAgree() throws {
        var fc = pair
        let panels = try XCTUnwrap(fc["panels"] as? [[String: Any]])
        let blue: [String: Any] = ["value": 5, "color": "#0000FF"]
        let after: [String: Any] = ["average": 10, "days": [["segments": [blue]]]]
        fc["panels"] = [panels[0], after]
        fc["average_color"] = "#FF0000"
        let b = try block(fc)
        let m = try XCTUnwrap(StackedPairModel.from(b.field_config?.mapValues { $0.value }))
        XCTAssertEqual(m.panels.map(\.averageFraction), [-1, 1])
        let f = try render(b)
        // the dashed line sits at the plot top (y=10) across panel 1's bars: red along it there, none over panel 0.
        let redAfter = (116...190).filter { isRed(rgb(f, CGFloat($0), 10)) }.count
        let redBefore = (10...84).filter { isRed(rgb(f, CGFloat($0), 10)) }.count
        XCTAssertGreaterThan(redAfter, 10, "panel 1 draws its average line at y=10")
        XCTAssertEqual(redBefore, 0, "control: panel 0 has no average")
    }

    func testAPaywallChartSectionResolvesThePair() throws {
        let json = #"{"type":"chart","id":"s","config":{"chart_type":"stacked_pair","panels":[{"title":"A","days":[{"segments":[{"value":2}]}]},{"title":"B","days":[{"segments":[{"value":1}]}]}]}}"#
        let section = try JSONDecoder().decode(PaywallSection.self, from: Data(json.utf8))
        let m = try XCTUnwrap(StackedPairModel.from(section.chartConfig))
        XCTAssertEqual(m.panels.map(\.title), ["A", "B"])
        XCTAssertEqual(m.panels[1].days[0].segments[0].fraction, 0.5)
        XCTAssertNil(ChartModel.from(section.chartConfig), "control: a pair is not a line or bar chart")
    }

    private func isYellow(_ c: (Int, Int, Int)) -> Bool { c.0 > 200 && c.1 > 200 && c.2 < 80 }

    /// #2793 — `panels_joined`: one card across the gap between the panels, and a divider down its middle (x 100).
    func testJoinedPanelsDrawOneCardAcrossTheGapAndADivider() throws {
        var fc = pair
        fc["panel_color"] = "#FFFF00"
        fc["panels_joined"] = true
        fc["divider_color"] = "#0000FF"
        let f = try render(try block(fc))
        XCTAssertTrue(isYellow(rgb(f, 96, 70)), "the gap between the panels is card: \(rgb(f, 96, 70))")
        XCTAssertTrue(isYellow(rgb(f, 104, 70)), "the gap's other side is card: \(rgb(f, 104, 70))")
        let blue = (98...101).filter { x in let c = rgb(f, CGFloat(x), 50); return c.2 > c.0 + 60 }.count
        XCTAssertGreaterThanOrEqual(blue, 1, "a blue divider at x 100")
        let blueTop = (98...101).filter { x in let c = rgb(f, CGFloat(x), 2); return c.2 > c.0 + 60 }.count
        XCTAssertGreaterThanOrEqual(blueTop, 1, "the divider runs the pair's full height")
    }

    func testControlUnjoinedPanelsLeaveTheGapAndDrawNoDivider() throws {
        var fc = pair
        fc["panel_color"] = "#FFFF00"
        fc["divider_color"] = "#0000FF"
        let f = try render(try block(fc))
        XCTAssertTrue(isWhite(rgb(f, 100, 70)), "control: the gap is white: \(rgb(f, 100, 70))")
        XCTAssertTrue(isYellow(rgb(f, 20, 70)), "control: each panel has its card: \(rgb(f, 20, 70))")
    }

    func testTitleWeightsAreReadPerLine() throws {
        var fc = pair
        fc["title_font_weights"] = [300, 700]
        XCTAssertEqual(StackedPairModel.from(fc)?.titleWeights, [300, 700])
        XCTAssertEqual(StackedPairModel.from(pair)?.titleWeights, [500, 500], "control: unset is medium on both lines")
    }

    func testVoiceOverReadsTheTitlesAndFigures() throws {
        let fc: [String: Any] = [
            "chart_type": "stacked_pair",
            "panels": [["title": "Before\nus", "value_text": "6h"], ["title": "After", "value_text": "2h"]],
        ]
        let m = try XCTUnwrap(StackedPairModel.from(try block(fc).field_config?.mapValues { $0.value }))
        XCTAssertEqual(m.accessibilityLabel, "Chart: Before us 6h, After 2h.")
    }
}
