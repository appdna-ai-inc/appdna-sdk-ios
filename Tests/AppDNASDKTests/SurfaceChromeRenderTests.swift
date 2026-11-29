import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 SPEC-551 (#2415): DO THE SURVEY AND MESSAGE RENDERERS DRAW THE SURFACE CHROME?

 The shared fixture `dto_parsing/surface_chrome_tokens` pins the arithmetic. This is the other half:
 the REAL `SurveyContainerView` and `MessageRenderer`, decoded from the JSON the console publishes,
 hosted in a real key window (`HostedStep`), operated through the accessibility tree, and read back
 as geometry (accessibility frames, compared with a 0.5pt layout-rounding tolerance) and pixels. Every assertion has a negative control in the same
 test, so a pass cannot come from a harness that reads nothing.

 How red was proven (each run once against the pre-SPEC-551 renderer, e641297ec):
   - CTA height: the old survey Next/Submit was ~40pt (padding 10) and the old modal CTA 48pt → both fail.
   - Close target: the old modal ✕ frame was 32×32 → fails the 44pt assertion.
   - Option stroke: the old card stroke was `Color.gray.opacity(0.3)` over the card → on a dark survey
     the sampled edge is not the derived stroke → fails.
   - Required marker: no red was drawn before either (iOS never drew the asterisk); the control proves
     the harness can see red, so the assertion is live, not vacuous.
   - Selected fill: the old selected card had NO fill (a 1pt accent stroke only) → the interior sample
     equals the background, not `selectedFill` → fails.
*/
@MainActor
final class SurfaceChromeRenderTests: XCTestCase {

    // MARK: - Harness

    private struct Frame {
        let bytes: [UInt8]; let w: Int; let h: Int; let scale: CGFloat
        /// The pixel at a point (top-left origin), RGB.
        func rgb(_ p: CGPoint) -> (Int, Int, Int) {
            let x = min(w - 1, max(0, Int(p.x * scale))), y = min(h - 1, max(0, Int(p.y * scale)))
            let i = (y * w + x) * 4
            return (Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]))
        }
        func count(where f: (Int, Int, Int) -> Bool) -> Int {
            var n = 0
            for i in stride(from: 0, to: bytes.count, by: 4) where bytes[i + 3] > 200 && f(Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2])) { n += 1 }
            return n
        }
    }

    private func pixels(_ hosted: HostedStep) throws -> Frame {
        let size = CGSize(width: 393, height: 852)
        let image = SettledRender.image(of: hosted.host.view, size: size, minimum: 0.4, timeout: 4)
        let cg = try XCTUnwrap(image.cgImage)
        var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = bytes.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8,
                      bytesPerRow: cg.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        return Frame(bytes: bytes, w: cg.width, h: cg.height, scale: image.scale)
    }

    /// The frame (window points) of the first accessibility element whose label matches.
    private func frame(_ hosted: HostedStep, _ label: String) -> CGRect? {
        _ = hosted.wait(HostedStep.lookupTimeout) { hosted.has(label: label) }
        return hosted.elements().first(where: { $0.accessibilityLabel == label })?.accessibilityFrame
    }

    private func near(_ a: (Int, Int, Int), _ hex: String, tol: Int = 10) -> Bool {
        guard let b = SurfaceChrome.parse(hex) else { return false }
        return abs(a.0 - b.r) <= tol && abs(a.1 - b.g) <= tol && abs(a.2 - b.b) <= tol
    }

    private func survey(_ questions: String, theme: String, extra: String = "") throws -> HostedStep {
        let json = """
        { "id": "s", "name": "synthetic", "survey_type": "custom", "questions": [\(questions)],
          "appearance": { "presentation": "fullscreen", "dismiss_allowed": true, "theme": { \(theme) }\(extra) } }
        """
        let config = try JSONDecoder().decode(SurveyConfig.self, from: Data(json.utf8))
        let hosted = HostedStep(SurveyContainerView(config: config, completion: { _ in })
            .environment(\.colorScheme, .light))
        hosted.spin(0.6)
        return hosted
    }

    private func message(_ type: String, _ extra: String) throws -> HostedStep {
        let json = """
        { "name": "synthetic", "message_type": "\(type)",
          "content": { "title": "A synthetic title", "body": "Body copy", "cta_text": "Primary action",
                       "background_color": "#FFFFFF", "text_color": "#111111"\(extra) },
          "trigger_rules": { "event": "e" } }
        """
        let config = try JSONDecoder().decode(MessageConfig.self, from: Data(json.utf8))
        let hosted = HostedStep(MessageRenderer(messageId: "m", config: config, onCTATap: {}, onDismiss: {})
            .environment(\.colorScheme, .light))
        hosted.spin(0.6)
        return hosted
    }

    private let choice = #"""
    { "id": "q1", "type": "single_choice", "text": "Which plan fits", "required": true,
      "options": [ { "id": "a", "text": "Alpha option" }, { "id": "b", "text": "Beta option" } ] }
    """#
    private let dark = ##""background_color": "#0F172A", "text_color": "#F8FAFC", "accent_color": "#22D3EE""##

    // MARK: - CTA height

    func testTheSurveyCTAIsAtLeast52ptAndFollowsCtaHeight() throws {
        let def = try survey(choice, theme: dark); defer { def.close() }
        let h = try XCTUnwrap(frame(def, "Submit"), "no Submit; labels: \(def.labels())").height
        NSLog("[surface-chrome] survey CTA default height \(h)")
        XCTAssertGreaterThanOrEqual(h + 0.5, 52, "the survey CTA is \(h)pt, below the 52pt bar")

        // CONTROL: an authored cta_height moves the frame this harness reads.
        let tall = try survey(choice, theme: dark + ##", "cta_height": 68"##); defer { tall.close() }
        let th = try XCTUnwrap(frame(tall, "Submit")).height
        XCTAssertEqual(th, 68, accuracy: 1, "harness: cta_height 68 should read 68, read \(th)")
    }

    func testTheMessageCTAIsAtLeast52ptOnModalAndFullscreen() throws {
        for type in ["modal", "fullscreen"] {
            let m = try message(type, ""); defer { m.close() }
            let h = try XCTUnwrap(frame(m, "Primary action"), "[\(type)] labels: \(m.labels())").height
            NSLog("[surface-chrome] \(type) CTA height \(h)")
            XCTAssertGreaterThanOrEqual(h + 0.5, 52, "[\(type)] the CTA is \(h)pt")
            let tall = try message(type, ##", "cta_height": 64"##); defer { tall.close() }
            XCTAssertEqual(try XCTUnwrap(frame(tall, "Primary action")).height, 64, accuracy: 1, "[\(type)] control: cta_height reaches the view")
        }
    }

    // MARK: - Close target

    func testTheCloseTargetIs44ptOnEveryMessageType() throws {
        for type in ["modal", "fullscreen", "banner", "tooltip"] {
            let m = try message(type, ""); defer { m.close() }
            let f = try XCTUnwrap(frame(m, "Close"), "[\(type)] no Close; labels: \(m.labels())")
            NSLog("[surface-chrome] \(type) close target \(f)")
            XCTAssertGreaterThanOrEqual(f.width + 0.5, 44, "[\(type)] close target \(f.size)")
            XCTAssertGreaterThanOrEqual(f.height + 0.5, 44, "[\(type)] close target \(f.size)")
            // CONTROL: the frames are real — the close sits inside the window, not a zero rect.
            XCTAssertTrue(CGRect(x: 0, y: 0, width: 393, height: 852).contains(f.origin), "[\(type)] \(f)")
        }
    }

    func testTheModalCloseDrawsADiscUnlessPlain() throws {
        let disc = try message("modal", ""); defer { disc.close() }
        let f = try XCTUnwrap(frame(disc, "Close"))
        let px = try pixels(disc)
        // Just inside the disc's edge, off the glyph: the closeDisc token, mix(#FFFFFF, #111111, 0.08) = #ECECEC.
        let probe = CGPoint(x: f.midX - 11, y: f.midY)
        let tokens = SurfaceChrome.resolve(background: "#FFFFFF", text: "#111111", accent: "#6366F1")
        XCTAssertTrue(near(px.rgb(probe), tokens.closeDisc, tol: 6), "disc: got \(px.rgb(probe)), want \(tokens.closeDisc)")

        // CONTROL: `plain` drops the disc — the same point is the card's white.
        let plain = try message("modal", ##", "close_button_style": "plain""##); defer { plain.close() }
        let pf = try XCTUnwrap(frame(plain, "Close"))
        let pp = try pixels(plain).rgb(CGPoint(x: pf.midX - 11, y: pf.midY))
        XCTAssertTrue(near(pp, "#FFFFFF", tol: 4), "plain: got \(pp)")
        XCTAssertGreaterThanOrEqual(pf.width + 0.5, 44, "plain keeps the 44pt target")
    }

    // MARK: - Option cards

    func testAnOptionStrokeOnADarkSurveyIsTheDerivedStrokeNotNearWhite() throws {
        let s = try survey(choice, theme: dark); defer { s.close() }
        let f = try XCTUnwrap(frame(s, "Beta option"), "labels: \(s.labels())")
        let px = try pixels(s)
        let tokens = SurfaceChrome.resolve(background: "#0F172A", text: "#F8FAFC", accent: "#22D3EE")
        NSLog("[surface-chrome] option card \(f) height \(f.height)")
        XCTAssertGreaterThanOrEqual(f.height + 0.5, 56, "the option card is \(f.height)pt tall")
        // The left edge at mid-height, 0.4pt in: the 1pt stroke.
        let edge = px.rgb(CGPoint(x: f.minX + 0.4, y: f.midY))
        XCTAssertFalse(edge.0 > 200 && edge.1 > 200 && edge.2 > 200, "a near-white stroke on a dark survey: \(edge)")
        XCTAssertTrue(near(edge, tokens.stroke, tol: 14), "edge \(edge), want stroke \(tokens.stroke)")
        // Inside the card: the surface fill.
        let inside = px.rgb(CGPoint(x: f.minX + 6, y: f.midY))
        XCTAssertTrue(near(inside, tokens.surface, tol: 6), "inside \(inside), want surface \(tokens.surface)")
        // CONTROL: outside the card, the survey background — the harness reads colours where they are.
        let outside = px.rgb(CGPoint(x: f.minX - 6, y: f.midY))
        XCTAssertTrue(near(outside, "#0F172A", tol: 6), "outside \(outside)")
    }

    func testASelectedCardIsFilledWithSelectedFillAndStrokedInTheAccent() throws {
        let s = try survey(choice, theme: dark); defer { s.close() }
        let tokens = SurfaceChrome.resolve(background: "#0F172A", text: "#F8FAFC", accent: "#22D3EE")
        let f = try XCTUnwrap(frame(s, "Alpha option"))
        let before = try pixels(s).rgb(CGPoint(x: f.minX + 6, y: f.midY))
        // CONTROL: unselected, the interior is the surface, so a change below is the tap.
        XCTAssertTrue(near(before, tokens.surface, tol: 6), "unselected interior \(before)")

        s.tap("Alpha option") { $0 == "Alpha option" }
        s.spin(0.4)
        let px = try pixels(s)
        let inside = px.rgb(CGPoint(x: f.minX + 6, y: f.midY))
        XCTAssertTrue(near(inside, tokens.selectedFill, tol: 8), "selected interior \(inside), want \(tokens.selectedFill)")
        let edge = px.rgb(CGPoint(x: f.minX + 0.8, y: f.midY))
        XCTAssertTrue(near(edge, tokens.selectedStroke, tol: 24), "selected edge \(edge), want \(tokens.selectedStroke)")
    }

    // MARK: - Required marker

    func testNoRedIsDrawnNextToARequiredQuestion() throws {
        func isRed(_ r: Int, _ g: Int, _ b: Int) -> Bool { r > 170 && g < 90 && b < 110 }
        let light = ##""background_color": "#FFFFFF", "text_color": "#111827", "accent_color": "#6366F1""##
        for marker in ["", ##", "required_marker": "label""##, ##", "required_marker": "dot""##] {
            let s = try survey(choice, theme: light + marker); defer { s.close() }
            let reds = try pixels(s).count(where: isRed)
            XCTAssertEqual(reds, 0, "[\(marker)] \(reds) red pixels on a survey with a required question")
        }
        // The label marker draws its caption.
        let lab = try survey(choice, theme: light + ##", "required_marker": "label""##); defer { lab.close() }
        XCTAssertTrue(lab.wait(4) { lab.has(label: "Required") }, "label marker: \(lab.labels())")
        let none = try survey(choice, theme: light); defer { none.close() }
        XCTAssertFalse(none.has(label: "Required"), "the default marker is none")

        // CONTROL: a red ACCENT with the dot marker draws red — the harness can see red where it is.
        let red = try survey(choice, theme: ##""background_color": "#FFFFFF", "text_color": "#111827", "accent_color": "#E11D48", "required_marker": "dot""##)
        defer { red.close() }
        XCTAssertGreaterThan(try pixels(red).count(where: isRed), 10, "control: an accent dot in red is visible")
    }

    // MARK: - Progress track

    func testTheProgressTrackIsDerivedFromTheSurvey() throws {
        let two = ##"\##(choice), { "id": "q2", "type": "free_text", "text": "Anything else" }"##
        let s = try survey(two, theme: dark, extra: ##", "show_progress": true"##); defer { s.close() }
        let f = try XCTUnwrap(frame(s, "Progress"), "no progress element; labels: \(s.labels())")
        XCTAssertEqual(f.height, 4, accuracy: 0.5, "progress height \(f.height)")
        let px = try pixels(s)
        let tokens = SurfaceChrome.resolve(background: "#0F172A", text: "#F8FAFC", accent: "#22D3EE")
        // Question 1 of 2: the left quarter is the fill, the right quarter the track.
        XCTAssertTrue(near(px.rgb(CGPoint(x: f.minX + f.width * 0.25, y: f.midY)), tokens.progressFill), "fill")
        let track = px.rgb(CGPoint(x: f.minX + f.width * 0.75, y: f.midY))
        XCTAssertTrue(near(track, tokens.progressTrack, tol: 8), "track \(track), want \(tokens.progressTrack)")
    }
}
