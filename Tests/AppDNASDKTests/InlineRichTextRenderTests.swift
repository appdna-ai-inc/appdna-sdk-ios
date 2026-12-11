import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 DO PAYWALL, MESSAGE AND SURVEY TEXT VIEWS DRAW INLINE RICH TEXT?

 The shared fixture `dto_parsing/inline_rich_text` pins when a string is parsed and what it reads. This is the
 render half: the REAL `HeaderSection`, `MessageRenderer` and `SurveyContainerView`, hosted in a key window and
 read back through the accessibility tree (the markers must be GONE from what a reader hears) and pixels (a
 colour run must draw in its colour). Controls in each test.

 Red against the previous renderers: every one of these views drew `Text(string)`, so the label read
 "Meet **Pro**" with the asterisks and the colour run drew as the literal "[Pro](color:E11D48)" in the ink.
*/
@MainActor
final class InlineRichTextRenderTests: XCTestCase {

    private func reds(_ hosted: HostedStep, in f: CGRect) throws -> Int {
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
        for y in max(0, Int(f.minY * sc))..<min(cg.height, Int(f.maxY * sc)) {
            for x in max(0, Int(f.minX * sc))..<min(cg.width, Int(f.maxX * sc)) {
                let i = (y * cg.width + x) * 4
                if bytes[i] > 170 && bytes[i + 1] < 90 && bytes[i + 2] < 110 { n += 1 }
            }
        }
        return n
    }

    private func frame(_ hosted: HostedStep, _ label: String) -> CGRect? {
        _ = hosted.wait(HostedStep.lookupTimeout) { hosted.has(label: label) }
        return hosted.elements().first(where: { $0.accessibilityLabel == label })?.accessibilityFrame
    }

    private func message(_ title: String, body: String = "Plain body copy") throws -> HostedStep {
        let json = """
        { "name": "synthetic", "message_type": "modal",
          "content": { "title": \(String(reflecting: title)), "body": \(String(reflecting: body)), "cta_text": "Continue",
                       "background_color": "#FFFFFF", "text_color": "#111111" },
          "trigger_rules": { "event": "e" } }
        """
        let config = try JSONDecoder().decode(MessageConfig.self, from: Data(json.utf8))
        let hosted = HostedStep(MessageRenderer(messageId: "m", config: config, onCTATap: {}, onDismiss: {})
            .environment(\.colorScheme, .light))
        hosted.spin(0.6)
        return hosted
    }

    func testAMessageTitleDrawsItsSpansAndReadsWithoutMarkers() throws {
        let rich = try message("Meet [Pro](color:E11D48) today", body: "Get **more** done")
        defer { rich.close() }
        let f = try XCTUnwrap(frame(rich, "Meet Pro today"), "the title read with its markers; labels: \(rich.labels())")
        XCTAssertTrue(rich.has(label: "Get more done"), "body labels: \(rich.labels())")
        XCTAssertFalse(rich.labels().contains { $0.contains("**") || $0.contains("](") }, "a marker reached the reader: \(rich.labels())")
        XCTAssertGreaterThan(try reds(rich, in: f), 10, "the colour run did not draw red")

        // CONTROL: the same words with no run draw no red, and a plain string with a lone * is read verbatim.
        let plain = try message("Meet Pro today", body: "5 * 3 is fifteen")
        defer { plain.close() }
        let pf = try XCTUnwrap(frame(plain, "Meet Pro today"))
        XCTAssertEqual(try reds(plain, in: pf), 0)
        XCTAssertTrue(plain.has(label: "5 * 3 is fifteen"), "a plain string was re-read: \(plain.labels())")
    }

    func testASurveyQuestionDrawsItsSpans() throws {
        let json = """
        { "id": "s", "name": "synthetic", "survey_type": "custom",
          "questions": [ { "id": "q1", "type": "free_text", "text": "How was **Pro** [today](color:E11D48)?", "required": false,
                           "subtitle": "Your answer is *anonymous*" } ],
          "appearance": { "presentation": "fullscreen", "dismiss_allowed": true,
                          "theme": { "background_color": "#FFFFFF", "text_color": "#111827", "accent_color": "#6366F1" } } }
        """
        let config = try JSONDecoder().decode(SurveyConfig.self, from: Data(json.utf8))
        let s = HostedStep(SurveyContainerView(config: config, completion: { _ in }).environment(\.colorScheme, .light))
        s.spin(0.6)
        defer { s.close() }
        let f = try XCTUnwrap(frame(s, "How was Pro today?"), "labels: \(s.labels())")
        XCTAssertTrue(s.has(label: "Your answer is anonymous"), "labels: \(s.labels())")
        XCTAssertGreaterThan(try reds(s, in: f), 10, "the colour run in the question did not draw red")
    }

    func testAPaywallHeaderDrawsItsSpans() throws {
        let data = try JSONDecoder().decode(PaywallSectionData.self, from: Data(#"""
        { "title": "Unlock [Pro](color:E11D48)", "subtitle": "Cancel **anytime**" }
        """#.utf8))
        let h = HostedStep(HeaderSection(data: data).background(Color.white).environment(\.colorScheme, .light))
        h.spin(0.6)
        defer { h.close() }
        let f = try XCTUnwrap(frame(h, "Unlock Pro"), "labels: \(h.labels())")
        XCTAssertTrue(h.has(label: "Cancel anytime"), "labels: \(h.labels())")
        XCTAssertGreaterThan(try reds(h, in: f), 10)
    }
}
