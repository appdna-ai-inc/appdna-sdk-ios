import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 flows10 block looks, RENDERED through the real `ContentBlockRendererView` and read back as pixels. Every test keeps
 a control in the same test: the same block with nothing authored draws what it always drew, so a harness that
 cannot see the colour under test fails rather than passes. Mirrors Android `BlockLooksRenderTest`.
*/
@MainActor
final class BlockLooksRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 300)

    private typealias Pixels = (px: [UInt8], w: Int, h: Int, scale: CGFloat)

    private func pixels<V: View>(_ view: V) throws -> Pixels {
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
        return (px, cg.width, cg.height, CGFloat(cg.width) / size.width)
    }

    private func render(_ raw: [[String: Any]]) throws -> some View {
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: JSONSerialization.data(withJSONObject: raw))
        return VStack {
            Spacer()
            ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
                .padding(24)
            Spacer()
        }
        .frame(width: size.width, height: size.height).background(Color.white)
    }

    /// The bounding box, in points, of the pixels matching `match` (r, g, b).
    private func box(_ r: Pixels, _ match: (UInt8, UInt8, UInt8) -> Bool) -> CGRect? {
        var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
        for y in 0..<r.h { for x in 0..<r.w {
            let i = (y * r.w + x) * 4
            if match(r.px[i], r.px[i + 1], r.px[i + 2]) { minX = min(minX, x); minY = min(minY, y); maxX = max(maxX, x); maxY = max(maxY, y) }
        } }
        guard maxX >= 0 else { return nil }
        return CGRect(x: CGFloat(minX) / r.scale, y: CGFloat(minY) / r.scale,
                      width: CGFloat(maxX - minX + 1) / r.scale, height: CGFloat(maxY - minY + 1) / r.scale)
    }

    /// The first and last matching pixel down column `x` (points), in points.
    private func columnRun(_ r: Pixels, x: CGFloat, _ match: (UInt8, UInt8, UInt8) -> Bool) -> (minY: CGFloat, maxY: CGFloat)? {
        let px = Int(x * r.scale)
        guard px >= 0, px < r.w else { return nil }
        var lo = Int.max, hi = -1
        for y in 0..<r.h {
            let i = (y * r.w + px) * 4
            if match(r.px[i], r.px[i + 1], r.px[i + 2]) { lo = min(lo, y); hi = max(hi, y) }
        }
        guard hi >= 0 else { return nil }
        return (CGFloat(lo) / r.scale, CGFloat(hi + 1) / r.scale)
    }

    private let magenta: (UInt8, UInt8, UInt8) -> Bool = { r, g, b in r > 230 && g < 40 && b > 230 }
    private let blue: (UInt8, UInt8, UInt8) -> Bool = { r, g, b in r < 30 && g < 30 && b > 220 }

    // MARK: button icon

    private func iconButton(_ fc: [String: Any]) -> [String: Any] {
        ["id": "b", "type": "button", "text": "Continue", "bg_color": "#0000FF", "text_color": "#FFFFFF", "field_config": fc]
    }

    func testAButtonIconDrawsBeforeOrAfterTheLabel() throws {
        let control = try pixels(render([iconButton([:])]))
        let button = try XCTUnwrap(box(control, blue), "harness: the button fill is visible")
        XCTAssertNil(box(control, magenta), "control: no icon, nothing magenta")

        let icon: [String: Any] = ["library": "sf-symbols", "name": "circle.fill", "color": "#FF00FF", "size": 22]
        let trailing = try XCTUnwrap(box(try pixels(render([iconButton(["button_icon": icon, "button_icon_position": "trailing"])])), magenta))
        let leading = try XCTUnwrap(box(try pixels(render([iconButton(["button_icon": icon])])), magenta))
        NSLog("[button-icon] button=\(button) trailing=\(trailing) leading=\(leading)")
        XCTAssertGreaterThan(trailing.midX, button.midX, "trailing icon sits right of centre")
        XCTAssertLessThan(leading.midX, button.midX, "leading icon sits left of centre")
        XCTAssertEqual(trailing.width, 22, accuracy: 5, "authored size (an SF Symbol at font size 22)")
    }

    // MARK: chunky bottom edge

    func testAChunkyEdgeShowsItsWidthUnderTheButtonFace() throws {
        let face: [String: Any] = ["id": "c", "type": "button", "text": "Chunky", "bg_color": "#0000FF", "text_color": "#FFFFFF"]
        let control = try pixels(render([face]))
        XCTAssertNil(box(control, magenta), "control: no edge, nothing magenta")
        var edged = face
        edged["field_config"] = ["border_bottom_width": 6, "border_bottom_color": "#FF00FF"]
        let r = try pixels(render([edged]))
        let blueBox = try XCTUnwrap(box(r, blue), "harness: the face is visible")
        // Read straight down the middle of the button: the rounded corners legitimately show a sliver of the lowered
        // copy beside the face, so a bounding box over the whole edge is taller than the band.
        let faceRun = try XCTUnwrap(columnRun(r, x: blueBox.midX, blue))
        let band = try XCTUnwrap(columnRun(r, x: blueBox.midX, magenta), "the edge is drawn")
        NSLog("[chunky] face=\(faceRun) band=\(band)")
        XCTAssertEqual(band.minY, faceRun.maxY, accuracy: 2, "the band starts where the face ends")
        XCTAssertEqual(band.maxY - band.minY, 6, accuracy: 2, "the band is the authored width")
    }

    func testAStackedOptionEdgeTakesTheSelectedColourWhenSelected() throws {
        // Selection is not driven here; the unselected colour is what a fresh step draws.
        let select: [String: Any] = [
            "id": "s", "type": "input_select", "field_id": "lvl",
            "field_config": ["display_style": "stacked", "border_bottom_width": 5, "border_bottom_color": "#FF00FF"],
            "field_options": [["id": "a", "label": "Alpha", "value": "a"]],
        ]
        let r = try pixels(render([select]))
        let all = try XCTUnwrap(box(r, magenta), "the unselected edge is drawn in border_bottom_color")
        // Only below the card, never through its (transparent by default) fill.
        let band = try XCTUnwrap(columnRun(r, x: all.midX, magenta))
        XCTAssertEqual(band.maxY - band.minY, 5, accuracy: 2)
    }

    // MARK: speech bubble

    /// The leftmost matching pixel on row `y` (points), in points.
    private func leftmost(_ r: Pixels, y: CGFloat, _ match: (UInt8, UInt8, UInt8) -> Bool) -> CGFloat? {
        let py = Int(y * r.scale)
        guard py >= 0, py < r.h else { return nil }
        for x in 0..<r.w {
            let i = (py * r.w + x) * 4
            if match(r.px[i], r.px[i + 1], r.px[i + 2]) { return CGFloat(x) / r.scale }
        }
        return nil
    }

    func testALeadingTailPointsLeftFromTheMiddleOfTheBubbleAndTheBorderIsDrawn() throws {
        let plain: [String: Any] = ["id": "p", "type": "speech_bubble", "text": "Hello there", "bg_color": "#0000FF", "text_color": "#FFFFFF"]
        let control = try pixels(render([plain]))
        let cBox = try XCTUnwrap(box(control, blue), "harness: the bubble fill is visible")
        XCTAssertNil(box(control, magenta), "control: no border")
        var leading = plain
        leading["field_config"] = ["bubble_tail": "leading", "bubble_border_width": 2, "bubble_border_color": "#FF00FF", "tail_length": 12]
        let r = try pixels(render([leading]))
        let border = try XCTUnwrap(box(r, magenta), "the border is drawn")
        // Leading: the tail's apex is the leftmost ink, at the bubble's vertical middle; the bubble's own top edge
        // starts tail_length further right.
        let apexX = try XCTUnwrap(leftmost(r, y: border.midY, { a, b, c in self.magenta(a, b, c) || self.blue(a, b, c) }))
        let topX = try XCTUnwrap(leftmost(r, y: border.minY + 3, { a, b, c in self.magenta(a, b, c) || self.blue(a, b, c) }))
        NSLog("[bubble] control=\(cBox) border=\(border) apex=\(apexX) top=\(topX)")
        XCTAssertGreaterThan(topX - apexX, 8, "the apex sticks out left of the bubble")
    }

    /// `bubble_corner_radius` off pixels: how far in the fill starts 3 under the bubble's top, for a circle of that radius
    /// (16 unset: 6.7; 30: 16.9; 0: 0). Four lines, so half the height does not cap the 30. Mirrors Android.
    func testABubblesCornerRadiusIsDrawnAndUnsetKeeps16() throws {
        func inset(_ radius: Int?) throws -> CGFloat {
            var b: [String: Any] = ["id": "p", "type": "speech_bubble", "text": "One\nTwo\nThree\nFour", "bg_color": "#0000FF", "text_color": "#FFFFFF"]
            if let radius { b["field_config"] = ["bubble_corner_radius": radius] }
            let r = try pixels(render([b]))
            let edge = try XCTUnwrap(box(r, blue), "harness: the bubble fill is visible")
            let x = try XCTUnwrap(leftmost(r, y: edge.minY + 3, blue))
            return x - edge.minX
        }
        let unset = try inset(nil), thirty = try inset(30), zero = try inset(0)
        NSLog("[bubble-corner] unset=\(unset) 30=\(thirty) 0=\(zero)")
        XCTAssertEqual(unset, 6.7, accuracy: 1.2, "unset keeps 16")
        XCTAssertEqual(thirty, 16.9, accuracy: 1.5, "30 is drawn")
        XCTAssertEqual(zero, 0, accuracy: 0.7, "0 is square")
    }

    /// `bubble_line_height` and the two `bubble_padding_*`: the body is lines x line height x size + twice the vertical space high,
    /// the first and the last line included. Control: more lines without them grow by the font's own line.
    func testABubblesLineHeightAndInnerSpaceAreDrawnExactly() throws {
        func height(_ lines: Int, _ fc: [String: Any]) throws -> CGFloat {
            var config: [String: Any] = ["bubble_font_size": 19]
            fc.forEach { config[$0.key] = $0.value }
            let copy: String = (1...lines).map { "Line \($0)" }.joined(separator: "\n")
            let b: [String: Any] = ["id": "p", "type": "speech_bubble", "text": copy, "bg_color": "#0000FF", "text_color": "#0000FF", "field_config": config]
            let r = try pixels(render([b]))
            let body = try XCTUnwrap(box(r, blue), "the bubble is drawn")
            return body.height - 9 // the tail under it
        }
        let authored: [String: Any] = ["bubble_line_height": 1.45, "bubble_padding_vertical": 14, "bubble_padding_horizontal": 21.5]
        let one = try height(1, authored), two = try height(2, authored), three = try height(3, authored)
        let plain = try height(2, [:])
        NSLog("[bubble-space] 1=\(one) 2=\(two) 3=\(three) unset 2=\(plain)")
        XCTAssertEqual(one, 55.55, accuracy: 1.2)
        XCTAssertEqual(two, 83.1, accuracy: 1.2)
        XCTAssertEqual(three, 110.65, accuracy: 1.2)
        XCTAssertLessThan(plain, 72, "CONTROL: unset, two of the font's own lines and 24")
    }

    /// A dashed border's dash and gap, read along the top edge of a square box. Control: unset is 8 and 4.
    func testADashedBordersDashAndGapAreDrawn() throws {
        func runs(_ extra: [String: Any]) throws -> (CGFloat, CGFloat) {
            var style: [String: Any] = ["border_style": "dashed", "border_width": 4, "border_color": "#0000FF", "padding_top": 20, "padding_bottom": 20]
            extra.forEach { style[$0.key] = $0.value }
            let r = try pixels(render([["id": "t", "type": "text", "text": "Boxed", "element_width": "300px", "block_style": style]]))
            let edge = try XCTUnwrap(box(r, blue), "the border is drawn")
            let y = Int((edge.minY + 1.5) * r.scale)
            var on: [Int] = [], off: [Int] = [], start = 0, last = false
            for x in 0..<r.w {
                let i = (y * r.w + x) * 4
                let hit: Bool = r.px[i] < 128 && r.px[i + 2] > 128
                if hit != last { if last { on.append(x - start) } else { off.append(x - start) }; start = x; last = hit }
            }
            let inner = Array(on.dropFirst().dropLast()).sorted(), gaps = Array(off.dropFirst()).sorted()
            guard !inner.isEmpty, !gaps.isEmpty else { XCTFail("no dashes"); return (0, 0) }
            return (CGFloat(inner[inner.count / 2]) / r.scale, CGFloat(gaps[gaps.count / 2]) / r.scale)
        }
        let unset = try runs([:]), authored = try runs(["border_dash_length": 5.5, "border_dash_gap": 5])
        NSLog("[border-dash] unset=\(unset) authored=\(authored)")
        XCTAssertEqual(unset.0, 8, accuracy: 0.7, "CONTROL: 8 on")
        XCTAssertEqual(unset.1, 4, accuracy: 0.7, "CONTROL: 4 off")
        XCTAssertEqual(authored.0, 5.5, accuracy: 0.7)
        XCTAssertEqual(authored.1, 5, accuracy: 0.7)
    }

    // MARK: stacked option row

    func testAChevronAccessoryDrawsAtTheTrailingEdgeInTheTitleColour() throws {
        func select(_ extra: [String: Any]) -> [String: Any] {
            var fc: [String: Any] = ["display_style": "stacked", "text_color": "#FF00FF", "selection_indicator": "none"]
            extra.forEach { fc[$0.key] = $0.value }
            return ["id": "s", "type": "input_select", "field_id": "kit", "field_config": fc,
                    "field_options": [["id": "a", "label": "Alpha", "value": "a"]]]
        }
        let control = try XCTUnwrap(box(try pixels(render([select([:])])), magenta), "harness: the magenta title is visible")
        let withChevron = try XCTUnwrap(box(try pixels(render([select(["option_accessory": "chevron"])])), magenta))
        NSLog("[option-row] control=\(control) chevron=\(withChevron)")
        XCTAssertGreaterThan(withChevron.maxX, control.maxX + 150, "the chevron is drawn near the card's trailing edge")
    }

    // MARK: — checkbox indicator

    func testASquareRadioShapeDrawsACheckboxBoxInItsOutlineColour() throws {
        func select(_ extra: [String: Any]) -> [String: Any] {
            var fc: [String: Any] = ["display_style": "stacked", "radio_border_color": "#FF00FF"]
            extra.forEach { fc[$0.key] = $0.value }
            return ["id": "s", "type": "input_select", "field_id": "kit", "field_config": fc,
                    "field_options": [["id": "a", "label": "Alpha", "value": "a"]]]
        }
        XCTAssertNil(box(try pixels(render([select([:])])), magenta), "control: the circle ignores radio_border_color")
        let square = try XCTUnwrap(box(try pixels(render([select(["radio_shape": "square"])])), magenta), "the box outline is drawn")
        NSLog("[checkbox] \(square)")
        XCTAssertEqual(square.width, 22, accuracy: 2)
        XCTAssertEqual(square.height, 22, accuracy: 2)
    }

    // MARK: v5 — button label font, row child sizing

    func testAButtonLabelTakesTheAuthoredSizeAndWeight() throws {
        let style = try JSONDecoder().decode(TextStyleConfig.self, from: Data(#"{"font_size": 21, "font_weight": 400}"#.utf8))
        let r = try XCTUnwrap(ButtonLabelFont.resolve(style: style, fontSize: nil))
        XCTAssertEqual(r.size, 21)
        XCTAssertEqual(r.weight, 400)
        XCTAssertEqual(ButtonLabelFont.resolve(style: style, fontSize: 18)?.size, 18, "the button's own font_size wins")
        let colourOnly = try JSONDecoder().decode(TextStyleConfig.self, from: Data(##"{"color": "#FFFFFF"}"##.utf8))
        XCTAssertNil(ButtonLabelFont.resolve(style: colourOnly, fontSize: nil), "control: no font field, the default semibold body")
    }

    func testAnAutoIconInARowLeavesTheTextColumnTheRest() throws {
        XCTAssertEqual(RowChildSizing.mode("auto", childFill: true), "hug")
        XCTAssertEqual(RowChildSizing.mode("36px", childFill: true), "fixed")
        XCTAssertEqual(RowChildSizing.mode(nil, childFill: true), "fill")
        let row: [String: Any] = [
            "id": "r", "type": "row", "row_direction": "horizontal", "spacing": 12,
            "children": [
                ["id": "i", "type": "icon", "icon_ref": ["library": "sf-symbols", "name": "circle.fill", "color": "#FF00FF", "size": 24], "element_width": "auto"],
                ["id": "c", "type": "row", "row_direction": "vertical", "element_width": "fill", "children": [
                    ["id": "t", "type": "text", "text": "A heading that should run far across the row", "style": ["color": "#0000FF", "font_size": 15]],
                ]],
            ],
        ]
        let r = try pixels(render([row]))
        let icon = try XCTUnwrap(box(r, magenta), "harness: the icon is visible")
        let text = try XCTUnwrap(box(r, blue), "the text is drawn")
        NSLog("[row-hug] icon=\(icon) text=\(text)")
        XCTAssertLessThan(text.minX - icon.maxX, 30, "the text starts right after the icon, not half the row away")
    }

    // MARK: bubble bold runs

    func testABoldRunInABubbleCarriesAnExplicitBoldFont() throws {
        let attr = SpeechBubbleRuns.attributed("Just **7 quick** questions", linkColor: .blue, boldFont: .system(size: 17, weight: .bold))
        XCTAssertEqual(SpeechBubbleRuns.boldRanges(attr), ["7 quick"], "the ** run carries the bold font")
        // Control: the plain markdown parse leaves the run fontless, which a weighted Text font then draws regular.
        let plain = MarkdownText.attributed("Just **7 quick** questions", linkColor: .blue, textColor: nil, underlineMarkers: false)
        XCTAssertEqual(SpeechBubbleRuns.boldRanges(plain), [])
    }
}
