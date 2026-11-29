import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 DOES A SURVEY QUESTION DRAW ITS SUBTITLE?

 The shared fixture `dto_parsing/survey_question_subtitle` pins the decode and the resolved style.
 This is the render half: the REAL `SurveyContainerView`, decoded from the JSON the console
 publishes, hosted in a real key window, read back through the accessibility tree (presence and
 geometry) and pixels (colour). Each assertion carries a control in the same test.

 Red was proven against the previous renderer: no question view drew a subtitle, so every
 presence assertion fails there and the coloured-pixel count is zero.
*/
@MainActor
final class SurveyQuestionSubtitleRenderTests: XCTestCase {

    private func survey(_ question: String, theme: String = "") throws -> HostedStep {
        let json = """
        { "id": "s", "name": "synthetic", "survey_type": "custom", "questions": [\(question)],
          "appearance": { "presentation": "fullscreen", "dismiss_allowed": true,
                          "theme": { "background_color": "#FFFFFF", "text_color": "#111827", "accent_color": "#6366F1"\(theme) } } }
        """
        let config = try JSONDecoder().decode(SurveyConfig.self, from: Data(json.utf8))
        let hosted = HostedStep(SurveyContainerView(config: config, completion: { _ in })
            .environment(\.colorScheme, .light))
        hosted.spin(0.6)
        return hosted
    }

    private func frame(_ hosted: HostedStep, _ label: String) -> CGRect? {
        _ = hosted.wait(HostedStep.lookupTimeout) { hosted.has(label: label) }
        return hosted.elements().first(where: { $0.accessibilityLabel == label })?.accessibilityFrame
    }

    private func q(_ type: String, subtitle: String?, extra: String = "") -> String {
        let sub = subtitle.map { #", "subtitle": "\#($0)""# } ?? ""
        return #"{ "id": "q1", "type": "\#(type)", "text": "A synthetic question"\#(sub), "required": false\#(extra) }"#
    }

    private let options = #", "options": [ { "id": "a", "text": "Alpha option" }, { "id": "b", "text": "Beta option" } ]"#

    func testTheSubtitleDrawsUnderTheQuestionAndAboveTheOptions() throws {
        let s = try survey(q("multi_choice", subtitle: "Select all that apply", extra: options)); defer { s.close() }
        let sub = try XCTUnwrap(frame(s, "Select all that apply"), "no subtitle; labels: \(s.labels())")
        let title = try XCTUnwrap(frame(s, "A synthetic question"))
        let first = try XCTUnwrap(frame(s, "Alpha option"))
        XCTAssertGreaterThanOrEqual(sub.minY + 0.5, title.maxY, "subtitle \(sub) must sit under the title \(title)")
        XCTAssertLessThanOrEqual(sub.maxY, first.minY + 0.5, "subtitle \(sub) must sit above the first option \(first)")

        // CONTROL: no subtitle authored, nothing drawn; a blank one draws nothing either.
        let none = try survey(q("multi_choice", subtitle: nil, extra: options)); defer { none.close() }
        XCTAssertTrue(none.wait(4) { none.has(label: "Alpha option") })
        XCTAssertFalse(none.has(label: "Select all that apply"))
        let blank = try survey(q("multi_choice", subtitle: "   ", extra: options)); defer { blank.close() }
        XCTAssertTrue(blank.wait(4) { blank.has(label: "Alpha option") })
        XCTAssertEqual(blank.labels().count, none.labels().count,
                       "a blank subtitle drew an element: \(blank.labels()) vs \(none.labels())")
    }

    func testEveryQuestionTypeDrawsTheSubtitle() throws {
        for type in ["nps", "csat", "rating", "single_choice", "multi_choice", "free_text", "yes_no", "emoji_scale", "likert"] {
            let extra = (type == "single_choice" || type == "multi_choice") ? options : ""
            let s = try survey(q(type, subtitle: "Helper line for \(type)", extra: extra)); defer { s.close() }
            XCTAssertTrue(s.wait(4) { s.has(label: "Helper line for \(type)") }, "[\(type)] no subtitle; labels: \(s.labels())")
        }
    }

    func testTheSubtitleSizeAndColourFollowTheTheme() throws {
        let small = try survey(q("free_text", subtitle: "Your answer is anonymous"), theme: #", "subtitle_font_size": 11"#)
        defer { small.close() }
        let big = try survey(q("free_text", subtitle: "Your answer is anonymous"), theme: #", "subtitle_font_size": 22"#)
        defer { big.close() }
        let hs = try XCTUnwrap(frame(small, "Your answer is anonymous")).height
        let hb = try XCTUnwrap(frame(big, "Your answer is anonymous")).height
        XCTAssertGreaterThan(hb, hs + 6, "subtitle_font_size 22 (\(hb)pt) should be taller than 11 (\(hs)pt)")

        // Colour: a red subtitle_color draws red pixels inside the subtitle's frame; the default (INK-2) draws none.
        func reds(_ hosted: HostedStep) throws -> Int {
            let f = try XCTUnwrap(frame(hosted, "Your answer is anonymous"))
            let image = SettledRender.image(of: hosted.host.view, size: CGSize(width: 393, height: 852), minimum: 0.4, timeout: 4)
            let cg = try XCTUnwrap(image.cgImage)
            var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
            _ = bytes.withUnsafeMutableBytes { buf in
                CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8,
                          bytesPerRow: cg.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                    .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            }
            let sc = image.scale
            var n = 0
            for y in Int(f.minY * sc)..<min(cg.height, Int(f.maxY * sc)) {
                for x in Int(f.minX * sc)..<min(cg.width, Int(f.maxX * sc)) {
                    let i = (y * cg.width + x) * 4
                    if bytes[i] > 170 && bytes[i + 1] < 90 && bytes[i + 2] < 110 { n += 1 }
                }
            }
            return n
        }
        let red = try survey(q("free_text", subtitle: "Your answer is anonymous"), theme: ##", "subtitle_color": "#E11D48""##)
        defer { red.close() }
        XCTAssertGreaterThan(try reds(red), 10, "an authored red subtitle_color is visible")
        XCTAssertEqual(try reds(small), 0, "the default subtitle colour is the derived secondary ink, not red")
    }
}
