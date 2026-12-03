// Flows10ElementsRenderTests.swift
//
// flows10 element agent p2 — RENDERED through the real `ContentBlockRendererView` and read back through the
// accessibility tree: the animated_loading big percentage headline ("18%") in its authored slot over the title; the
// input_slider headline style (the value large, the unit as authored). Controls in the same tests: absent keys draw
// no headline. Android `LoadingPercentRenderTest` / `SliderHeadlineRenderTest` are the same checks; the shared
// fixtures `dto_parsing/animated_loading_percent` and `dto_parsing/slider_headline` pin the rules. Synthetic copy only.
import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

@MainActor
final class Flows10ElementsRenderTests: XCTestCase {

    private func step(_ json: String) throws -> HostedStep {
        let block = try JSONDecoder().decode(ContentBlock.self, from: Data(json.utf8))
        return HostedStep(ContentBlockRendererView(blocks: [block], onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
            .padding(24).background(Color.white).environment(\.colorScheme, .light))
    }

    func testTheLoadingPercentHeadlineIsDrawnInItsSlot() throws {
        let h = try step(#"""
        { "id": "ld", "type": "animated_loading", "loading_variant": "linear", "progress_value": 18,
          "loading_text": "Preparing your plan", "loading_text_size": 28,
          "field_config": { "loading_order": ["percent", "message", "bar"], "percent_font_size": 56, "loading_text_weight": 700 } }
        """#)
        defer { h.close() }
        XCTAssertTrue(h.wait(4) { h.has(label: "18%") }, "percent headline not drawn: \(h.labels())")
        XCTAssertTrue(h.has(label: "Preparing your plan"), "title not drawn: \(h.labels())")
        XCTAssertEqual(LoadingPercent.fontSize(["percent_font_size": 56]), 56)
        XCTAssertEqual(LoadingPercent.messageWeight(["loading_text_weight": 700]), 700)
    }

    func testControlWithoutPercentInTheOrderThereIsNoHeadline() throws {
        let h = try step(#"""
        { "id": "ld", "type": "animated_loading", "loading_variant": "linear", "progress_value": 18,
          "loading_text": "Preparing your plan", "field_config": { "loading_order": ["message", "bar"] } }
        """#)
        defer { h.close() }
        XCTAssertTrue(h.wait(4) { h.has(label: "Preparing your plan") }, "message not drawn: \(h.labels())")
        XCTAssertFalse(h.has(label: "18%"))
    }

    func testTheHeadlineSliderDrawsItsValueLarge() throws {
        let h = try step(#"""
        { "id": "sl", "type": "input_slider", "field_id": "speed", "unit": " kg", "field_label": "Speed per week",
          "field_config": { "slider_style": "headline", "min_value": 0.1, "max_value": 1.5, "step": 0.1, "default_value": 1.0,
                            "stop_icons": ["🐢", "🐇", "🐆"] } }
        """#)
        defer { h.close() }
        XCTAssertTrue(h.wait(4) { h.labels().contains { $0.contains("1.0 kg") } }, "headline value not drawn: \(h.labels())")
        XCTAssertEqual(SliderHeadline.activeStop(value: 1.0, min: 0.1, max: 1.5, count: 3), 1)
        XCTAssertEqual(SliderHeadline.activeStop(value: 1.5, min: 0.1, max: 1.5, count: 3), 2)
        XCTAssertEqual(SliderHeadline.stopIcons(["stop_icons": ["🐢", ["library": "lucide", "name": "rabbit"], 5]]).count, 2)
    }

    // #2835 — an image stop decodes as library `image` (a blank URL is dropped), and the inactive opacity is authorable.
    func testImageStopsAndInactiveOpacity() throws {
        let stops = SliderHeadline.stopIcons(["stop_icons": [["image_url": " https://cdn.example.com/slow.png "], ["image_url": " "], "🐇"]])
        XCTAssertEqual(stops.map { $0.library ?? "" }, ["image", "emoji"])
        XCTAssertEqual(stops.first?.name, "https://cdn.example.com/slow.png")
        XCTAssertEqual(SliderHeadline.inactiveStopOpacity(nil), 0.35)
        XCTAssertEqual(SliderHeadline.inactiveStopOpacity(["stop_icon_inactive_opacity": 1]), 1)
        XCTAssertEqual(SliderHeadline.inactiveStopOpacity(["stop_icon_inactive_opacity": -2.0]), 0)
        let h = try step(#"""
        { "id": "sl", "type": "input_slider", "field_id": "speed", "unit": " kg", "field_label": "Speed per week",
          "field_config": { "slider_style": "headline", "min_value": 0.1, "max_value": 1.5, "step": 0.1, "default_value": 1.0,
                            "stop_icon_inactive_opacity": 1,
                            "stop_icons": [{ "image_url": "https://cdn.example.com/slow.png" }, "🐇", { "image_url": "https://cdn.example.com/fast.png" }] } }
        """#)
        defer { h.close() }
        // The step still draws (an image stop does not break the row): the value and the emoji stop are there.
        XCTAssertTrue(h.wait(4) { h.labels().contains { $0.contains("1.0 kg") } }, "headline value not drawn: \(h.labels())")
    }

    func testATrailingButtonIsDrawnInsideTheTextField() throws {
        let h = try step(#"""
        { "id": "tx", "type": "input_text", "field_id": "code", "field_placeholder": "Code",
          "field_config": { "trailing_button": { "text": "Submit", "action": "submit", "bg_color": "#222222" } } }
        """#)
        defer { h.close() }
        XCTAssertTrue(h.wait(4) { h.has(label: "Submit") }, "trailing button not drawn: \(h.labels())")
        XCTAssertEqual(InputTrailingButton.resolve(["trailing_button": ["text": " Go ", "action": "x"]]),
                       InputTrailingButton.Config(text: "Go", action: "next", bgHex: "#111827", textHex: "#FFFFFF"))
        XCTAssertFalse(InputTrailingButton.enabled("  "))
        // CONTROL: without the key there is no button.
        let plain = try step(#"{ "id": "tx2", "type": "input_text", "field_placeholder": "Code" }"#)
        defer { plain.close() }
        XCTAssertTrue(plain.wait(2) { !plain.labels().isEmpty })
        XCTAssertFalse(plain.has(label: "Submit"))
    }

    /// [redLeft, blueLeft, redRight, blueRight] glyph pixels of a hosted heading.
    private func gradientCounts(_ styleJSON: String) throws -> [Int] {
        let json = #"{ "id": "hd", "type": "heading", "text": "WWWWWW", "style": "# + styleJSON + #" }"#
        let h = try step(json)
        defer { h.close() }
        let cg = try XCTUnwrap(SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.8).cgImage)
        let w = cg.width, hh = cg.height
        var b = [UInt8](repeating: 0, count: w * hh * 4)
        b.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: w, height: hh, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hh))
        }
        var minX = w, maxX = -1
        for y in 0..<hh { for x in 0..<w { let i = (y * w + x) * 4; if b[i] < 230 || b[i + 1] < 230 || b[i + 2] < 230 { minX = min(minX, x); maxX = max(maxX, x) } } }
        let mid = (minX + maxX) / 2
        var out = [0, 0, 0, 0]
        for y in 0..<hh { for x in 0..<w {
            let i = (y * w + x) * 4
            let red = b[i] > 150 && b[i + 2] < 110 && b[i + 1] < 110
            let blue = b[i + 2] > 150 && b[i] < 110 && b[i + 1] < 110
            if red { out[x < mid ? 0 : 2] += 1 }
            if blue { out[x < mid ? 1 : 3] += 1 }
        } }
        return out
    }

    func testAHeadingTextGradientRunsLeftToRightOverTheWords() throws {
        let n = try gradientCounts(##"{ "font_size": 48, "font_weight": 800, "alignment": "center", "text_gradient": { "type": "linear", "angle": 90, "stops": [ { "color": "#FF0000", "position": 0 }, { "color": "#0000FF", "position": 100 } ] } }"##)
        print("[text-gradient] ios counts=\(n)")
        XCTAssertGreaterThan(n[0], 200, "no red on the left: \(n)")
        XCTAssertGreaterThan(n[3], 200, "no blue on the right: \(n)")
        XCTAssertLessThan(n[1], n[0] / 4)
        XCTAssertLessThan(n[2], n[3] / 4)
        // CONTROL: the same heading in flat black has neither colour (the harness can tell).
        XCTAssertEqual(try gradientCounts(##"{ "font_size": 48, "font_weight": 800, "color": "#000000" }"##).reduce(0, +), 0)
    }

    // an image block's gradient scrim. The photo URL does not resolve on the test host, so the drawn
    // branch is the placeholder; the scrim itself is checked by rendering `OverlayGradientScrim` in a white box.
    func testTheOverlayGradientScrimDarkensTheFoot() throws {
        let og: [String: Any] = ["direction": "to_bottom", "stops": [["color": "#000000", "position": 0, "opacity": 0], ["color": "#000000", "position": 100, "opacity": 1]]]
        let g = try XCTUnwrap(TextGradient.resolve(og, defaultAngle: 180))
        XCTAssertEqual(g.angle, 180)
        let view = ZStack { Color.white; OverlayGradientScrim(raw: og) }.frame(width: 200, height: 200)
        let r = ImageRenderer(content: view)
        r.scale = 1
        let cg = try XCTUnwrap(r.cgImage)
        var px = [UInt8](repeating: 0, count: 4)
        func luminanceAt(_ y: Int) -> UInt8 {
            px.withUnsafeMutableBytes { buf in
                let ctx = CGContext(data: buf.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                ctx?.draw(cg.cropping(to: CGRect(x: 100, y: y, width: 1, height: 1))!, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            }
            return px[0]
        }
        XCTAssertGreaterThan(luminanceAt(4), 200, "the top is not light")
        XCTAssertLessThan(luminanceAt(195), 50, "the foot is not dark")
        // CONTROL: no gradient = no scrim.
        XCTAssertNil(TextGradient.resolve(nil, defaultAngle: 180))
    }

    // progress_rows: held at 30%, two equal rows read 60% and 0%.
    func testProgressRowsDrawEachRowsOwnPercent() throws {
        let h = try step(#"""
        { "id": "ld", "type": "animated_loading", "loading_variant": "progress_rows", "progress_value": 30,
          "loading_items": [ { "label": "Preparing part one", "duration_ms": 2000 }, { "label": "Preparing part two", "duration_ms": 2000 } ] }
        """#)
        defer { h.close() }
        XCTAssertTrue(h.wait(4) { h.labels().contains { $0.contains("60%") } }, "row 1 percent not drawn: \(h.labels())")
        XCTAssertTrue(h.labels().contains { $0.contains("Preparing part two") && $0.contains("0%") }, "row 2 not drawn: \(h.labels())")
        XCTAssertEqual(LoadingRows.fractions(progress: 0.75, durations: [2000, 2000]), [1, 0.5])
    }
}
