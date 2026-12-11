import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 A MODAL OR FULL-SCREEN MESSAGE TALLER THAN THE ROOM SCROLLS ITS COPY AND KEEPS ITS CTA ON SCREEN.

 The REAL `MessageRenderer` in a key window (`HostedStep`, 393 x 852): a long body makes the copy taller than the
 room. The CTA must be inside the window, the copy must sit in a scroll view whose content is taller than it, a
 scroll to the end must leave the CTA where it was, and a tap on the CTA must run it. Red against the previous
 renderer: the card / column grew past the window, so the CTA's frame ended below 852 and there was no scroll view.
 The controls: a short message has no scroll view, a short modal stays a centred card, and a short full-screen
 message keeps its CTA anchored at the foot. Synthetic content.
*/
@MainActor
final class MessagePinnedCtaRenderTests: XCTestCase {

    private static let longBody = (1...60).map { "Sentence \($0) of a long synthetic body that wraps over many lines." }
        .joined(separator: " ")

    private final class Calls { var cta = 0 }

    private func show(_ type: String, body: String, presentation: String? = nil) throws -> (HostedStep, Calls) {
        let p = presentation.map { #", "presentation": \#($0)"# } ?? ""
        let json = """
        { "name": "synthetic", "message_type": "\(type)",
          "content": { "title": "A synthetic title", "body": "\(body)", "cta_text": "Continue", "dismiss_text": "Not now",
                       "background_color": "#FFFFFF", "text_color": "#111111"\(p) },
          "trigger_rules": { "event": "e" } }
        """
        let config = try JSONDecoder().decode(MessageConfig.self, from: Data(json.utf8))
        let calls = Calls()
        let hosted = HostedStep(MessageRenderer(messageId: "m", config: config, onCTATap: { calls.cta += 1 }, onDismiss: {})
            .environment(\.colorScheme, .light))
        hosted.spin(1.0)
        return (hosted, calls)
    }

    private func frame(_ h: HostedStep, _ label: String) -> CGRect? {
        _ = h.wait(HostedStep.lookupTimeout) { h.has(label: label) }
        return h.elements().first(where: { $0.accessibilityLabel == label })?.accessibilityFrame
    }

    /// The vertical scroll views under the host (SwiftUI's ScrollView is backed by one on iOS 16+).
    private func scrollViews(_ h: HostedStep) -> [UIScrollView] {
        var out: [UIScrollView] = []
        func walk(_ v: UIView) {
            if let s = v as? UIScrollView, !(v is UITextView), s.bounds.height > 40 { out.append(s) }
            v.subviews.forEach(walk)
        }
        walk(h.host.view)
        return out
    }

    private func assertPinnedAndScrolls(_ type: String, presentation: String? = nil, file: StaticString = #filePath, line: UInt = #line) throws {
        let (h, calls) = try show(type, body: Self.longBody, presentation: presentation); defer { h.close() }
        let tag = "[\(type) \(presentation ?? "classic")]"
        let cta = try XCTUnwrap(frame(h, "Continue"), "\(tag) labels: \(h.labels())", file: file, line: line)
        XCTAssertLessThanOrEqual(cta.maxY, 852, "\(tag) the CTA is on screen; it is at \(cta)", file: file, line: line)
        XCTAssertGreaterThanOrEqual(cta.minY, 0, "\(tag) the CTA is on screen; it is at \(cta)", file: file, line: line)
        let scroll = try XCTUnwrap(scrollViews(h).first(where: { $0.contentSize.height > $0.bounds.height + 1 }),
                                   "\(tag) the copy sits in a scroll view taller than its frame", file: file, line: line)
        scroll.setContentOffset(CGPoint(x: 0, y: scroll.contentSize.height - scroll.bounds.height), animated: false)
        h.spin(0.4)
        let after = try XCTUnwrap(frame(h, "Continue"), file: file, line: line)
        XCTAssertEqual(after.minY, cta.minY, accuracy: 0.5, "\(tag) the CTA stays put while the copy scrolls", file: file, line: line)
        XCTAssertTrue(h.tap("the CTA", where: { $0 == "Continue" }), file: file, line: line)
        XCTAssertEqual(calls.cta, 1, "\(tag) a tap on the pinned CTA runs it", file: file, line: line)
    }

    func testATallFullscreenMessageScrollsAndPinsItsCta() throws { try assertPinnedAndScrolls("fullscreen") }
    func testATallModalMessageScrollsAndPinsItsCta() throws { try assertPinnedAndScrolls("modal") }
    func testATallFitBottomSheetMessageScrollsAndPinsItsCta() throws {
        try assertPinnedAndScrolls("modal", presentation: #"{ "style": "bottom_sheet", "height": "fit" }"#)
    }
    func testATallCentredCardMessageScrollsAndPinsItsCta() throws {
        try assertPinnedAndScrolls("modal", presentation: #"{ "style": "centered_card", "height": "medium" }"#)
    }

    // ── controls: a message that fits is laid out as before ──

    func testAShortModalIsStillACentredCardWithNothingToScroll() throws {
        let (h, _) = try show("modal", body: "A short body."); defer { h.close() }
        let cta = try XCTUnwrap(frame(h, "Continue"))
        let title = try XCTUnwrap(frame(h, "A synthetic title"))
        XCTAssertLessThan(cta.maxY, 852 * 0.75, "the card hugs its content; CTA at \(cta)")
        XCTAssertGreaterThan(title.minY, 852 * 0.25, "the card is centred; title at \(title)")
        XCTAssertNil(scrollViews(h).first(where: { $0.contentSize.height > $0.bounds.height + 1 }), "nothing to scroll")
    }

    func testAShortFullscreenStillCentresItsCopyAndAnchorsTheCta() throws {
        let (h, _) = try show("fullscreen", body: "A short body."); defer { h.close() }
        let cta = try XCTUnwrap(frame(h, "Continue"))
        let title = try XCTUnwrap(frame(h, "A synthetic title"))
        XCTAssertGreaterThan(cta.maxY, 852 * 0.8, "the CTA is anchored near the foot; at \(cta)")
        XCTAssertGreaterThan(title.minY, 852 * 0.25, "the copy is centred, not at the top; title at \(title)")
        XCTAssertNil(scrollViews(h).first(where: { $0.contentSize.height > $0.bounds.height + 1 }), "nothing to scroll")
    }

    func testAShortFitSheetStillHugsItsContent() throws {
        let (h, _) = try show("modal", body: "A short body.", presentation: #"{ "style": "bottom_sheet", "height": "fit" }"#); defer { h.close() }
        let title = try XCTUnwrap(frame(h, "A synthetic title"))
        XCTAssertGreaterThan(title.minY, 852 * 0.5, "a fit sheet of short copy sits in the lower half; title at \(title)")
    }
}
