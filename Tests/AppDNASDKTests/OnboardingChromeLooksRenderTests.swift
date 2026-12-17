import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 Onboarding looks, RENDERED through the real `OnboardingFlowHost` and read back as pixels:
   - `bottom_zone_edge`: the fill from the edge to the screen's foot, a line on the edge, a shade above it, and the button
     `top_padding` under it. THE CONTROL: unset, the screen's left edge is one colour from the button's row to the foot.
   - `progress_highlight_color`: a strip inside the continuous bar's fill. THE CONTROL: unset, no strip pixel is drawn.
 - a headline slider's track takes 4 points: the next block starts 12 under it.
   - left-aligned sign-in labels start on one line; THE CONTROL: the same labels centred do not.
 RED before: none of it. Mirrors Android `BottomZoneEdgeRenderTest` / `ProgressHighlightHostTest`.
*/
@MainActor
final class OnboardingChromeLooksRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 852)

    private struct Frame {
        let px: [UInt8]; let w: Int; let h: Int; let scale: CGFloat
        func rgb(_ x: Int, _ y: Int) -> Int {
            let i = (y * w + x) * 4
            return (Int(px[i]) << 16) | (Int(px[i + 1]) << 8) | Int(px[i + 2])
        }
        /// Colour classes, because a simulator frame is colour-managed: r/g/b for a strong primary, "." for anything else.
        func kind(_ x: Int, _ y: Int) -> String {
            let i = (y * w + x) * 4
            let r = px[i], g = px[i + 1], b = px[i + 2]
            if r > 200 && g < 80 && b < 80 { return "r" }
            if g > 200 && r < 130 && b < 130 { return "g" }
            if b > 200 && r < 80 && g < 80 { return "b" }
            if r > 240 && g > 240 && b > 240 { return "w" }
            return "."
        }
    }

    private func frame(settings: String, layout: String = "", steps: Int = 1, content: String? = nil) throws -> Frame {
        let blocks = content ?? ##"[{"id":"r","type":"text","text":"Row"},{"id":"go","type":"button","text":"Go","action":"next","zone":"bottom","bg_color":"#222222"}]"##
        let list = (0..<steps).map { ##"{"id":"s\##($0)","type":"custom","layout":{"content_blocks":"## + blocks + layout + "}}" }.joined(separator: ",")
        let json = ##"{"id":"f","name":"f","version":1,"settings":{"dismiss_allowed":false,"allow_back":false"## + settings + ##"},"steps":["## + list + "]}"
        let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
        let view = OnboardingFlowHost(flow: flow, delegate: nil, eventTracker: nil, onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in },
                                      onStepSkipped: { _, _ in }, onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in })
            .frame(width: size.width, height: size.height).background(Color.white)
        let h = HostedStep(view.environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(0.8)
        let cg = try XCTUnwrap(SettledRender.image(of: h.host.view, size: size, minimum: 0.6, timeout: 6).cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        return Frame(px: px, w: cg.width, h: cg.height, scale: CGFloat(cg.width) / size.width)
    }

    func testThePinnedAreasLineAndFillAreDrawnAcrossTheScreen() throws {
        let edge = ##","bottom_zone_edge":{"line_color":"#FF0000","line_thickness":4,"fill_color":"#00FF00","top_padding":24}"##
        let f = try frame(settings: ##","show_progress":false"##, layout: edge)
        for x in [2, f.w - 3] {
            let column = (0..<f.h).map { f.kind(x, $0) }
            let line = column.indices.filter { column[$0] == "r" }
            let first = try XCTUnwrap(line.first, "the line is drawn at x=\(x)")
            NSLog("[zone-edge] x=\(x) line=\(first)..\(line.last ?? -1) foot=\(column[f.h - 1]) above=\(column[first - 1])")
            XCTAssertEqual(CGFloat(line.count), 4 * f.scale, accuracy: 1, "4 points thick")
            XCTAssertEqual(column[f.h - 1], "g", "the fill reaches the screen's foot")
        }
        // The button starts `top_padding` under the edge, at the screen's centre.
        let cx = f.w / 2
        let column = (0..<f.h).map { f.kind(cx, $0) }
        let top = try XCTUnwrap(column.firstIndex(of: "r"))
        let button = try XCTUnwrap((top + Int(5 * f.scale)..<f.h).first { column[$0] != "g" })
        XCTAssertEqual(CGFloat(button - top), 24 * f.scale, accuracy: 2, "the gap is 24 points")
    }

    /// The shade is a soft glow: strongest in the middle of the edge, weaker at the sides, gone at its height, never jumping from one
    /// row to the next, the edge between the content and the pinned area included.
    func testTheShadeIsASoftGlowWithNoStepAtTheEdge() throws {
        let f = try frame(settings: ##","show_progress":false"##, layout: ##","bottom_zone_edge":{"shade_color":"#00000033","shade_height":100,"top_padding":60}"##)
        func dark(_ x: Int, _ y: Int) -> Int { 255 - Int(f.px[(y * f.w + x) * 4 + 2]) }
        let side = 2, inner = Int(20 * f.scale), cx = f.w / 2
        let shaded = (f.h / 3..<f.h).filter { dark(side, $0) > 0 }
        // The edge is where the glow is darkest down the MIDDLE, above the button (its fill is far darker than the glow). At the
        // screen's side the glow changes too slowly up and down to place the edge: its maximum there is a plateau of equal values
        // many rows high, and its first row sat ~10 points above the edge.
        let button = try XCTUnwrap((f.h / 3..<f.h).first { dark(cx, $0) > 150 }, "the button is drawn")
        let edge = try XCTUnwrap((f.h / 3..<(button - Int(30 * f.scale))).max { dark(cx, $0) < dark(cx, $1) }, "the shade is drawn")
        let middle = dark(cx, edge), atSide = dark(side, edge)
        NSLog("[zone-glow] edge=\(edge) middle=\(middle) side=\(atSide) first=\(shaded.first ?? -1) scale=\(f.scale)")
        XCTAssertEqual(CGFloat(middle), 51, accuracy: 5, "a fifth of black in the middle")
        XCTAssertGreaterThan(atSide, 14, "weaker at the sides, not gone")
        XCTAssertLessThan(atSide, 31, "weaker at the sides")
        XCTAssertEqual(dark(f.w / 2, edge - Int(102 * f.scale)), 0, "gone at its height")
        let from = edge - Int(105 * f.scale), to = edge + Int(30 * f.scale)
        for x in [side, inner] { for y in from..<to { XCTAssertLessThanOrEqual(abs(dark(x, y) - dark(x, y + 1)), 3, "no step at x=\(x) y=\(y)") } }
        XCTAssertEqual(dark(inner, edge + Int(27 * f.scale)), 0, "gone under the edge too")
    }

    func testAStepsHiddenEdgeRemovesTheFlowsAndUnsetDrawsNothing() throws {
        let flowEdge = ##","show_progress":false,"bottom_zone_edge":{"line_color":"#FF0000","fill_color":"#00FF00"}"##
        let on = try frame(settings: flowEdge)
        XCTAssertTrue((0..<on.h).contains { on.kind(2, $0) == "r" }, "the flow's line")
        for f in [try frame(settings: flowEdge, layout: ##","bottom_zone_edge":{"hidden":true}"##), try frame(settings: ##","show_progress":false"##)] {
            XCTAssertFalse((0..<f.h).contains { f.kind(2, $0) != "w" }, "CONTROL: the screen's edge is the page colour")
        }
    }

    func testTheProgressBarsLightStripIsDrawnInsideItsFill() throws {
        let bar = ##","show_progress":true,"progress_style":"continuous_bar","progress_height":20,"progress_color":"#FF0000","progress_track_color":"#00FF00""##
        let strip = ##","progress_highlight_color":"#0000FF","progress_highlight_height":4,"progress_highlight_top":3"##
        let f = try frame(settings: bar + strip, steps: 2)
        let x = Int(60 * f.scale)
        let column = (0..<f.h / 3).map { f.kind(x, $0) }
        let top = try XCTUnwrap(column.firstIndex(of: "r"), "harness: the fill is visible")
        let blue = column.indices.filter { column[$0] == "b" }
        let first = try XCTUnwrap(blue.first, "the strip is drawn")
        NSLog("[progress-highlight] fill top=\(top) blue=\(first)..\(blue.last ?? -1) scale=\(f.scale)")
        XCTAssertEqual(CGFloat(first - top), 3 * f.scale, accuracy: 1.5)
        XCTAssertEqual(CGFloat(blue.count), 4 * f.scale, accuracy: 1.5)
        let plain = try frame(settings: bar, steps: 2)
        XCTAssertFalse((0..<plain.h / 3).contains { plain.kind(x, $0) == "b" }, "CONTROL: unset draws a flat fill")
    }

    func testAHeadlineSlidersTrackTakesOnlyItsOwnHeight() throws {
        let blocks = ##"[{"id":"sl","type":"input_slider","field_id":"sl","field_config":{"slider_style":"headline","min_value":0,"max_value":10,"step":1,"default_value":10},"field_style":{"fill_color":"#FF0000","track_color":"#FF0000"}},{"id":"n","type":"text","text":"Next","block_style":{"background_color":"#00FF00"}}]"##
        let f = try frame(settings: ##","show_progress":false"##, content: blocks)
        // A quarter in: the thumb is at the far end.
        let x = f.w / 4
        let column = (0..<f.h).map { f.kind(x, $0) }
        let track = column.indices.filter { column[$0] == "r" }
        let next = try XCTUnwrap(column.firstIndex(of: "g"), "the next block is drawn")
        let last = try XCTUnwrap(track.last, "the track is drawn")
        NSLog("[slider-row] track=\(track.count) px next starts \(CGFloat(next - last - 1) / f.scale) under it")
        XCTAssertEqual(CGFloat(track.count), 4 * f.scale, accuracy: 1.5, "the track is 4 points")
        XCTAssertEqual(CGFloat(next - last - 1), 12 * f.scale, accuracy: 1.5, "12 to the next block (it was 22)")
    }

    /// Where each button's label starts, in points: the leftmost label-coloured pixel of each run of rows.
    private func labelStarts(align: String) throws -> [CGFloat] {
        let providers = ["apple", "google", "facebook", "email"].map { ##"{"type":"\##($0)","enabled":true,"show_icon":true,"label":"N\##($0)","bg_color":"#FFFFFF","text_color":"#0000FF","icon_style":"monochrome_dark"}"## }.joined(separator: ",")
        let blocks = ##"[{"id":"so","type":"social_login","button_text_align":"\##(align)","field_config":{"button_text_align":"\##(align)"},"providers":["## + providers + "]}]"
        let f = try frame(settings: ##","show_progress":false"##, content: blocks)
        var starts: [CGFloat] = []
        var current: Int?
        var gap = 0
        for y in 0..<f.h {
            if let x = (0..<f.w).first(where: { f.kind($0, y) == "b" }) {
                current = min(current ?? x, x); gap = 0
            } else if let c = current {
                gap += 1
                if gap > Int(12 * f.scale) { starts.append(CGFloat(c) / f.scale); current = nil }
            }
        }
        NSLog("[social-column] \(align) labels start at \(starts)")
        return starts
    }

    func testLeftAlignedSignInLabelsStartOnOneLine() throws {
        let leading = try labelStarts(align: "leading")
        XCTAssertEqual(leading.count, 4, "harness: four labels")
        for x in leading { XCTAssertEqual(x, leading[0], accuracy: 0.7) }
        let centred = try labelStarts(align: "center")
        XCTAssertEqual(centred.count, 4, "harness: four labels")
        XCTAssertGreaterThan((centred.max() ?? 0) - (centred.min() ?? 0), 2, "CONTROL: centred labels of different lengths start apart")
    }
}
