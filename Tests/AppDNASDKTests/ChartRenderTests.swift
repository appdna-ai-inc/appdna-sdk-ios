import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 RENDERED: the real `ChartBlockView`, from a block decoded through the real `ContentBlock` decode, drawn into
 pixels. A line from 0 to 10 in a 200×100 chart (no fill, no labels) has its plot from y=10 to y=94, so the smooth
 curve crosses x=100 at y=52: red there, white well above and below it. Bars: the highlighted bar is full red, the
 others 35% red. A highlight label draws its bubble at the top right. THE CONTROLS: a chart with nothing to draw is
 white everywhere, and a pixel the line never reaches stays white — so "red at (100, 52)" cannot pass because the
 harness paints everything.
*/
@MainActor
final class ChartRenderTests: XCTestCase {
    private let size = CGSize(width: 200, height: 100)

    private func block(_ fc: [String: Any], height: Double = 100) throws -> ContentBlock {
        let data = try JSONSerialization.data(withJSONObject: ["id": "c", "type": "chart", "height": height, "field_config": fc])
        return try JSONDecoder().decode(ContentBlock.self, from: data)
    }

    private func render(_ b: ContentBlock, throughRenderer: Bool = false) throws -> (px: [UInt8], w: Int, h: Int, scale: CGFloat) {
        let inner: AnyView = throughRenderer
            ? AnyView(ContentBlockRendererView(blocks: [b], onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:])))
            : AnyView(ChartBlockView(block: b))
        let view = inner
            .frame(width: size.width, height: size.height, alignment: .top)
            .background(Color.white)
        var out: UIImage?
        let done = expectation(description: "snapshot")
        Snapshotting<AnyView, UIImage>.image(layout: .fixed(width: size.width, height: size.height)).snapshot(AnyView(view)).run { out = $0; done.fulfill() }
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

    private func rgb(_ f: (px: [UInt8], w: Int, h: Int, scale: CGFloat), _ x: CGFloat, _ y: CGFloat) -> (Int, Int, Int) {
        let i = (Int(y * f.scale) * f.w + Int(x * f.scale)) * 4
        return (Int(f.px[i]), Int(f.px[i + 1]), Int(f.px[i + 2]))
    }

    private func isRed(_ c: (Int, Int, Int)) -> Bool { c.0 > 200 && c.1 < 80 && c.2 < 80 }
    private func isWhite(_ c: (Int, Int, Int)) -> Bool { c.0 > 240 && c.1 > 240 && c.2 > 240 }

    /// Red anywhere in a 7×7pt window around (x, y): the stroke is 3pt and anti-aliased.
    private func redNear(_ f: (px: [UInt8], w: Int, h: Int, scale: CGFloat), _ x: CGFloat, _ y: CGFloat) -> Bool {
        for dx in stride(from: -3.0, through: 3.0, by: 1.0) { for dy in stride(from: -3.0, through: 3.0, by: 1.0) where isRed(rgb(f, x + dx, y + dy)) { return true } }
        return false
    }

    private let line: [String: Any] = [
        "chart_type": "line", "color": "#FF0000", "show_fill": false, "show_labels": false, "animate": false,
        "points": [["label": "a", "value": 0], ["label": "b", "value": 10]],
    ]

    func testControlNothingToDrawIsWhite() throws {
        let f = try render(try block(["points": [["label": "a", "value": 1]], "color": "#FF0000", "animate": false]))
        for (x, y) in [(100.0, 52.0), (8.0, 94.0), (192.0, 10.0), (160.0, 4.0)] { XCTAssertTrue(isWhite(rgb(f, x, y)), "a one-point chart draws nothing at (\(x), \(y))") }
    }

    func testTheLineRunsFromTheLowestToTheHighestPoint() throws {
        let f = try render(try block(line))
        XCTAssertTrue(redNear(f, 100, 52), "the smooth curve crosses the middle at y=52")
        XCTAssertTrue(redNear(f, 10, 94), "it starts at the bottom left")
        XCTAssertTrue(redNear(f, 190, 10), "it ends at the top right")
        XCTAssertTrue(isWhite(rgb(f, 100, 20)), "control: above the curve at the middle is white")
        XCTAssertTrue(isWhite(rgb(f, 100, 85)), "control: below the curve at the middle is white (no fill)")
    }

    func testTheFillShadesUnderTheLineOnly() throws {
        var fc = line; fc["show_fill"] = true
        let f = try render(try block(fc))
        let under = rgb(f, 150, 40), over = rgb(f, 50, 30)
        XCTAssertTrue(under.0 > 240 && under.1 < 230, "under the line is tinted red: \(under)")
        XCTAssertTrue(isWhite(over), "above the line is white: \(over)")
    }

    func testTheHighlightBubbleIsDrawnAtTheHighlightedPoint() throws {
        var fc = line; fc["highlight_index"] = "last"; fc["highlight_label"] = "Goal"
        let f = try render(try block(fc))
        XCTAssertTrue(isRed(rgb(f, 156, 4)), "the bubble (48pt wide, clamped to the right edge) is filled red at its left end")
        XCTAssertTrue(isWhite(rgb(f, 20, 4)), "control: no bubble at the left")
        let plain = try render(try block(line))
        XCTAssertTrue(isWhite(rgb(plain, 156, 4)), "control: without a highlight label there is no bubble")
    }

    func testBarsDimEveryBarButTheHighlightedOne() throws {
        let f = try render(try block([
            "chart_type": "bar", "color": "#FF0000", "show_labels": false, "animate": false, "highlight_index": 0,
            "points": [["label": "a", "value": 10], ["label": "b", "value": 5], ["label": "c", "value": 10]],
        ]))
        // 3 slots of 66.7pt; bars 37.3pt wide centred in each; plot y 10…94.
        let first = rgb(f, 33, 80), third = rgb(f, 167, 80), gap = rgb(f, 66, 80), halfBarTop = rgb(f, 100, 30)
        XCTAssertTrue(isRed(first), "the highlighted bar is full red: \(first)")
        XCTAssertTrue(third.0 > 240 && third.1 > 120 && third.1 < 200, "an other bar is 35% red: \(third)")
        XCTAssertTrue(isWhite(gap), "control: between bars is white: \(gap)")
        XCTAssertTrue(isWhite(halfBarTop), "the half-height bar does not reach y=30: \(halfBarTop)")
    }

    private func isGreen(_ c: (Int, Int, Int)) -> Bool { c.1 > 200 && c.0 < 80 && c.2 < 80 }

    func testAComparisonLineSharesTheScaleWithTheMainLine() throws {
        // main flat at 0, comparison flat at 10: on one scale the main line runs along the bottom (y=94) in blue and the
        // comparison along the top (y=10) in red.
        var fc: [String: Any] = [
            "chart_type": "line", "color": "#0000FF", "compare_color": "#FF0000", "show_fill": false, "show_labels": false, "animate": false,
            "points": [["label": "a", "value": 0], ["label": "b", "value": 0]],
        ]
        let plain = try render(try block(fc))
        fc["compare_points"] = [["value": 10], ["value": 10]]
        let f = try render(try block(fc))
        XCTAssertTrue(redNear(f, 100, 10), "the comparison line is red along the top")
        XCTAssertFalse(redNear(f, 100, 94), "control: no red along the bottom (the main line is blue there)")
        XCTAssertFalse(redNear(plain, 100, 10), "control: without compare_points there is no red line")
    }

    // a comparison fill, and the series badge. Main line blue, comparison red, on one scale.
    private func twoLines(_ main: Int, _ cmp: Int, _ extra: [String: Any] = [:]) -> [String: Any] {
        var fc: [String: Any] = [
            "chart_type": "line", "color": "#0000FF", "compare_color": "#FF0000", "show_fill": false, "show_labels": false, "animate": false,
            "points": [["label": "a", "value": main], ["label": "b", "value": main]],
            "compare_points": [["value": cmp], ["value": cmp]],
        ]
        for (k, v) in extra { fc[k] = v }
        return fc
    }

    func testAComparisonFillShadesItsSideOfTheLine() throws {
        XCTAssertTrue(isWhite(rgb(try render(try block(twoLines(0, 10))), 100, 50)), "control: no fill, the middle is white")
        let below = try render(try block(twoLines(0, 10, ["compare_fill": "below", "compare_fill_opacity": 1])))
        XCTAssertTrue(isRed(rgb(below, 100, 50)), "below the top comparison line is red")
        let above = try render(try block(twoLines(10, 0, ["compare_fill": "above", "compare_fill_opacity": 1])))
        XCTAssertTrue(isRed(rgb(above, 100, 50)), "above the bottom comparison line is red")
    }

    private func isBlue(_ c: (Int, Int, Int)) -> Bool { c.2 > 200 && c.0 < 80 && c.1 < 80 }

    func testASeriesBadgeIsDrawnAtTheBottomLeft() throws {
        let plain = try render(try block(twoLines(0, 10)))
        XCTAssertEqual((8...60).filter { isBlue(rgb(plain, CGFloat($0), 82)) }.count, 0, "control: no blue above the bottom line")
        let f = try render(try block(twoLines(0, 10, ["series_badge_text": "WWW"])))
        XCTAssertGreaterThan((8...60).filter { isBlue(rgb(f, CGFloat($0), 82)) }.count, 10, "the blue pill sits at the bottom-left")
    }

    // `compare_fill: above_baseline`. The comparison line starts mid-plot (5 of 0-10), dips to 0, ends at 10;
    // the main line is flat at 0. Plot y 10…94, x 8 / 100 / 192, straight segments: the baseline is y 52, and at x 170
    // the rising line is at y ≈ 30.
    private func dipAndRise(_ fill: String) -> [String: Any] {
        [
            "chart_type": "line", "color": "#0000FF", "compare_color": "#FF0000", "show_fill": false, "show_labels": false,
            "animate": false, "smooth": false, "compare_fill": fill, "compare_fill_opacity": 1,
            "points": [["label": "a", "value": 0], ["label": "b", "value": 0], ["label": "c", "value": 0]],
            "compare_points": [["value": 5], ["value": 0], ["value": 10]],
        ]
    }

    func testABaselineFillShadesOnlyWhereTheLineRisesAboveItsStart() throws {
        let f = try render(try block(dipAndRise("above_baseline")))
        XCTAssertTrue(isRed(rgb(f, 170, 42)), "between the risen line and the baseline is red")
        XCTAssertTrue(isWhite(rgb(f, 170, 20)), "above the line stays white")
        XCTAssertTrue(isWhite(rgb(f, 50, 62)), "where the line dips under its start, nothing is filled")
        XCTAssertTrue(isRed(rgb(try render(try block(dipAndRise("above"))), 170, 20)), "control: `above` fills over the line to the top")
        XCTAssertTrue(isWhite(rgb(try render(try block(dipAndRise("above-baseline"))), 170, 42)), "control: a hyphenated spelling draws no fill")
    }

    func testATrackedBarSitsAtTheBottomOfItsColumn() throws {
        // 2 slots of 100pt, bars 56pt wide (x 22…78, 122…178), plot y 10…94; the first bar is half height (y 52…94).
        var fc: [String: Any] = [
            "chart_type": "bar", "color": "#FF0000", "show_labels": false, "animate": false,
            "points": [["label": "a", "value": 5], ["label": "b", "value": 10]],
        ]
        let untracked = try render(try block(fc))
        fc["bar_track_color"] = "#00FF00"
        let f = try render(try block(fc))
        XCTAssertTrue(isGreen(rgb(f, 50, 30)), "the column shows above the short bar: \(rgb(f, 50, 30))")
        XCTAssertTrue(isRed(rgb(f, 50, 80)), "the short bar fills the column's bottom: \(rgb(f, 50, 80))")
        XCTAssertTrue(isRed(rgb(f, 150, 30)), "the full bar fills its column: \(rgb(f, 150, 30))")
        XCTAssertTrue(isWhite(rgb(f, 100, 50)), "control: between the columns is white: \(rgb(f, 100, 50))")
        XCTAssertTrue(isWhite(rgb(untracked, 50, 30)), "control: without a track, above the short bar is white")
    }

    func testAPaywallChartSectionKeepsItsConfigForTheChart() throws {
        let json = #"{"type":"chart","id":"s","config":{"chart_type":"bar","points":[{"label":"a","value":1},{"label":"b","value":"3"}],"highlight_index":"last"}}"#
        let section = try JSONDecoder().decode(PaywallSection.self, from: Data(json.utf8))
        let m = try XCTUnwrap(ChartModel.from(section.chartConfig))
        XCTAssertEqual(m.type, "bar"); XCTAssertEqual(m.fractions, [0.333, 1]); XCTAssertEqual(m.highlightIndex, 1)
        let other = try JSONDecoder().decode(PaywallSection.self, from: Data(#"{"type":"header","config":{"title":"x"}}"#.utf8))
        XCTAssertNil(other.chartConfig, "control: only a chart section keeps a raw config")
        XCTAssertEqual(other.data?.title, "x", "the typed config still decodes")
    }

    /// The block renderer (onboarding steps and message content blocks) dispatches `chart` to the chart.
    func testTheBlockRendererDrawsAChartBlock() throws {
        func redCount(_ f: (px: [UInt8], w: Int, h: Int, scale: CGFloat)) -> Int {
            stride(from: 0, to: f.px.count, by: 4).filter { f.px[$0] > 200 && f.px[$0 + 1] < 80 && f.px[$0 + 2] < 80 }.count
        }
        let chart = try render(try block(line), throughRenderer: true)
        XCTAssertGreaterThan(redCount(chart), 100, "a chart block draws its line through the block renderer")
        let unknown = try JSONDecoder().decode(ContentBlock.self, from: JSONSerialization.data(withJSONObject: ["id": "c", "type": "chart_v9", "height": 100, "field_config": line]))
        XCTAssertEqual(redCount(try render(unknown, throughRenderer: true)), 0, "control: an unknown block type draws nothing")
    }

    func testVoiceOverReadsThePoints() throws {
        var fc = line; fc["highlight_index"] = 1; fc["highlight_label"] = "Goal"
        let m = try XCTUnwrap(ChartModel.from(try block(fc).field_config?.mapValues { $0.value }))
        XCTAssertEqual(m.accessibilityLabel, "Chart: a 0, b 10. Goal: b.")
    }

    // `grid_top_value`: the main line runs 0 -> 10 (plot y 10…94, no labels), guide lines in pure green at 35%. With the
    // top guide line at 5 the lines sit at y 52 / 73 / 94 (red before: always 10 / 52 / 94). Control: unset keeps y 10.
    private func gridLine(_ f: (px: [UInt8], w: Int, h: Int, scale: CGFloat), _ y: CGFloat) -> Bool {
        for x in stride(from: 0.0, to: 200.0, by: 1.0) {
            for dy in stride(from: -1.0, through: 1.0, by: 0.5) {
                let c = rgb(f, x, y + dy)
                if c.1 > 240 && c.0 < 235 && c.2 < 235 && c.0 > 60 { return true }
            }
        }
        return false
    }
    private func gridChart(_ extra: [String: Any]) -> [String: Any] {
        var fc: [String: Any] = [
            "chart_type": "line", "color": "#FF0000", "label_color": "#00FF00", "show_fill": false, "show_labels": false,
            "animate": false, "show_grid": true, "points": [["label": "a", "value": 0], ["label": "b", "value": 10]],
        ]
        for (k, v) in extra { fc[k] = v }
        return fc
    }

    func testTheTopGuideLineSitsAtTheAuthoredValue() throws {
        let f = try render(try block(gridChart(["grid_top_value": 5])))
        XCTAssertTrue(gridLine(f, 52), "a guide line at the value's level (y 52)")
        XCTAssertTrue(gridLine(f, 73), "the middle one halfway to the bottom (y 73)")
        XCTAssertFalse(gridLine(f, 10), "none at the plot's top (y 10)")
        let plain = try render(try block(gridChart([:])))
        XCTAssertTrue(gridLine(plain, 10), "control: unset keeps a guide line at the plot's top (y 10)")
        XCTAssertFalse(gridLine(plain, 73), "control: and none at y 73")
    }
}
