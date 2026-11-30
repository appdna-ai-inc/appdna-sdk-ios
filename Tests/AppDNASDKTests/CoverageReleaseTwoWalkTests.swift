import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 THE RELEASE-2 WALK, as a hosted test (the build bridge's iOS simulator has no tap verb): the REAL `SurveyContainerView`,
 `MessageRenderer` and `PaywallRenderer` inside `PresentedSurface` are hosted in a key window, every element is
 OPERATED through the accessibility tree (activate = a VoiceOver double-tap, which runs the same action a touch does),
 the outcome is read back, and every screen is written as a PNG.

 Covers: a survey with a subtitle (and inline rich text) on EVERY question type, answered one by one; a modal message
 as a bottom sheet with rich text, a link span and content blocks (list, badge, two side-by-side buttons, a link
 button), each button operated; a non-dismissible centred card whose backdrop refuses to close it; a fullscreen
 message with blocks; a paywall as a medium bottom sheet with a rich header, closed by its backdrop.

 Opt-in: writes only when `.walk-cov/` exists next to this package, and skips otherwise. Synthetic content (Rule 11).
*/
@MainActor
final class CoverageReleaseTwoWalkTests: XCTestCase {

    private var out: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".walk-cov")
    }

    override func setUpWithError() throws {
        try super.setUpWithError()
        guard FileManager.default.fileExists(atPath: out.path) else {
            throw XCTSkip("[walk-cov] no \(out.path) — opt-in walk not requested")
        }
    }

    private func shot(_ hosted: HostedStep, _ name: String) {
        let image = SettledRender.image(of: hosted.host.view, size: CGSize(width: 393, height: 852), minimum: 0.4, timeout: 4)
        try? image.pngData()?.write(to: out.appendingPathComponent("\(name).png"))
        print("[walk-cov] wrote \(name).png labels=\(hosted.labels())")
    }

    private func typeIntoTextView(_ hosted: HostedStep, _ text: String) -> Bool {
        func find(_ v: UIView) -> UITextView? {
            if let tv = v as? UITextView { return tv }
            for s in v.subviews { if let f = find(s) { return f } }
            return nil
        }
        guard let tv = find(hosted.host.view) else { return false }
        tv.text = text
        tv.delegate?.textViewDidChange?(tv)
        hosted.spin(0.3)
        return true
    }

    private func contains(_ h: HostedStep, _ s: String) -> Bool { h.labels().contains(where: { $0.contains(s) }) }

    // MARK: survey — a subtitle on every question type

    private static let questions: [(id: String, json: String, title: String, subtitle: String, answer: [String])] = [
        ("q1", #""type": "single_choice", "options": [ { "id": "a", "text": "Morning" }, { "id": "b", "text": "Evening" } ]"#,
         "When do you **usually** train?", "Pick the one that fits most days", ["Evening"]),
        ("q2", #""type": "multi_choice", "options": [ { "id": "a", "text": "Strength" }, { "id": "b", "text": "Mobility" }, { "id": "c", "text": "Cardio" } ]"#,
         "What do you want more of?", "Select all that apply", ["Strength", "Cardio"]),
        ("q3", #""type": "nps", "nps_config": { "low_label": "Not likely", "high_label": "Very likely" }"#,
         "How likely are you to recommend us?", "0 is not at all, 10 is extremely", ["8"]),
        ("q4", #""type": "rating", "rating_config": { "max_rating": 5, "style": "stars" }"#,
         "Rate today's session", "Your answer is anonymous", ["4", "4 stars", "Rating 4 of 5", "4 of 5"]),
        ("q5", #""type": "likert", "likert_config": { "scale_min": 1, "scale_max": 5, "low_label": "Disagree", "high_label": "Agree" }"#,
         "The plan felt right for me", "1 means disagree, 5 means agree", ["Rating 4 of 5"]),
        ("q6", #""type": "yes_no""#, "Would you train with a friend?", "A quick yes or no", ["Yes"]),
        ("q7", #""type": "csat""#, "How satisfied are you with coaching?", "Think about the last week", ["Rating 4 of 5"]),
        ("q8", #""type": "emoji_scale", "emoji_config": { "emojis": ["😡", "😕", "😐", "😊", "😍"], "low_label": "Poorly", "high_label": "Great" }"#,
         "How does it feel so far?", "Tap the face that fits", ["😊"]),
        ("q9", #""type": "free_text", "free_text_config": { "placeholder": "A sentence or two" }"#,
         "Anything we could do [better](color:22D3EE)?", "Optional, but it helps", []),
    ]

    private func surveyConfig() throws -> SurveyConfig {
        let qs = Self.questions.map { q in
            #"{ "id": "\#(q.id)", \#(q.json), "text": "\#(q.title)", "subtitle": "\#(q.subtitle)", "required": false }"#
        }.joined(separator: ",\n")
        let json = """
        { "id": "s", "name": "synthetic", "survey_type": "custom", "questions": [ \(qs) ],
          "appearance": { "presentation": "fullscreen", "dismiss_allowed": true, "show_progress": true,
                          "theme": { "background_color": "#0F172A", "text_color": "#F8FAFC", "accent_color": "#22D3EE",
                                     "button_color": "#22D3EE", "button_text_color": "#0F172A",
                                     "subtitle_font_size": 15 } } }
        """
        return try JSONDecoder().decode(SurveyConfig.self, from: Data(json.utf8))
    }

    func testWalkASurveyWithASubtitleOnEveryQuestionType() throws {
        var result: SurveyResult?
        let hosted = HostedStep(SurveyContainerView(config: try surveyConfig(), completion: { result = $0 })
            .environment(\.colorScheme, .light))
        defer { hosted.close() }
        hosted.spin(0.8)
        for (i, q) in Self.questions.enumerated() {
            let plainTitle = InlineRichText.plain(q.title)
            XCTAssertTrue(hosted.wait(4) { self.contains(hosted, String(plainTitle.prefix(18))) }, "[\(q.id)] question shown: \(hosted.labels())")
            XCTAssertTrue(contains(hosted, q.subtitle), "[\(q.id)] subtitle '\(q.subtitle)' drawn: \(hosted.labels())")
            XCTAssertFalse(hosted.labels().contains(where: { $0.contains("**") || $0.contains("](color:") }), "[\(q.id)] no raw markup: \(hosted.labels())")
            shot(hosted, String(format: "survey-%02d-%@-open", i + 1, q.id))
            if q.id == "q9" {
                XCTAssertTrue(typeIntoTextView(hosted, "Shorter warm-ups"), "no text view")
            } else {
                for a in (q.id == "q2" ? q.answer : [q.answer.first!]) {
                    let hit = hosted.tap("\(q.id) answer") { label in (q.id == "q2" ? [a] : q.answer).contains(where: { label == $0 }) }
                    XCTAssertTrue(hit, "[\(q.id)] could not operate '\(a)'; labels: \(hosted.labels())")
                }
            }
            shot(hosted, String(format: "survey-%02d-%@-answered", i + 1, q.id))
            let isLast = i == Self.questions.count - 1
            XCTAssertTrue(hosted.tap(isLast ? "submit" : "next") { $0 == (isLast ? "Submit" : "Next") }, "[\(q.id)] \(hosted.labels())")
            hosted.spin(0.5)
        }
        XCTAssertTrue(hosted.wait(3) { result != nil }, "Submit completes the survey")
        if case .completed(let answers)? = result {
            let pairs = answers.map { "\($0.question_id)=\($0.answer)" }
            print("[walk-cov] survey completed: \(pairs)")
            XCTAssertEqual(Set(answers.map(\.question_id)), Set(Self.questions.map(\.id)), "every question answered: \(pairs)")
        } else {
            XCTFail("expected .completed, got \(String(describing: result))")
        }
    }

    // MARK: messages

    private final class Calls { var cta = 0; var dismiss = 0 }

    private func message(_ type: String, _ content: String) throws -> MessageConfig {
        let json = """
        { "name": "synthetic", "message_type": "\(type)",
          "content": { \(content) }, "trigger_rules": { "event": "e" } }
        """
        return try JSONDecoder().decode(MessageConfig.self, from: Data(json.utf8))
    }

    private func host(_ c: MessageConfig) -> (HostedStep, Calls) {
        let calls = Calls()
        let h = HostedStep(MessageRenderer(messageId: "m", config: c, onCTATap: { calls.cta += 1 }, onDismiss: { calls.dismiss += 1 })
            .environment(\.colorScheme, .light))
        h.spin(1.2)
        return (h, calls)
    }

    private static let blocks = #"""
    "content_blocks": [
      { "id": "badge", "type": "badge", "badge_text": "NEW", "badge_bg_color": "#6366F1", "badge_text_color": "#FFFFFF" },
      { "id": "list", "type": "list", "list_style": "check", "items": ["Plans that adapt each week", "Coach notes after every session", "Offline workouts"] },
      { "id": "row", "type": "row", "children": [
          { "id": "later", "type": "button", "text": "Not now", "action": "dismiss", "variant": "outline" },
          { "id": "go", "type": "button", "text": "Start free week", "action": "next", "variant": "primary" } ] },
      { "id": "terms", "type": "button", "text": "See the terms", "action": "link", "action_value": "https://example.com/terms", "variant": "text" },
      { "id": "legal", "type": "text", "text": "Cancel anytime in settings.", "style": { "font_size": 12, "alignment": "center" } } ]
    """#

    func testWalkAModalAsABottomSheetWithRichTextAndBlocks() throws {
        let (h, calls) = host(try message("modal", #"""
            "title": "Meet your **new** coach", "body": "Plans that adapt to [your week](color:4F46E5). Read [how it works](https://example.com/how).",
            "cta_text": "Continue", "background_color": "#FFFFFF", "text_color": "#111827", "button_color": "#4F46E5",
            "presentation": { "style": "bottom_sheet", "height": "fit", "backdrop_color": "#0F172A", "backdrop_opacity": 0.5 },
            """# + Self.blocks))
        defer { h.close() }
        shot(h, "message-sheet-1-open")
        for t in ["Meet your new coach", "NEW", "Plans that adapt each week", "Coach notes after every session", "Not now", "Start free week", "See the terms", "Cancel anytime in settings."] {
            XCTAssertTrue(contains(h, t), "'\(t)' drawn: \(h.labels())")
        }
        XCTAssertFalse(h.labels().contains(where: { $0.contains("**") || $0.contains("](") }), "no raw markup: \(h.labels())")
        XCTAssertTrue(h.tap("link block") { $0 == "See the terms" })
        h.spin(0.6)
        XCTAssertEqual(calls.cta + calls.dismiss, 0, "a link block keeps the message open")
        XCTAssertTrue(h.tap("next block") { $0 == "Start free week" })
        XCTAssertTrue(h.wait(2) { calls.cta == 1 }, "next = the CTA (cta \(calls.cta))")
        XCTAssertTrue(h.tap("dismiss block") { $0 == "Not now" })
        XCTAssertTrue(h.wait(2) { calls.dismiss == 1 }, "dismiss closes")
        // The backdrop, not the card's ✕ (both read "Close"): the element spanning the space above the sheet.
        let backdrop = h.elements().filter { $0.accessibilityLabel == "Close" }.max { $0.accessibilityFrame.height < $1.accessibilityFrame.height }
        XCTAssertGreaterThan(backdrop?.accessibilityFrame.height ?? 0, 300, "the backdrop: \(String(describing: backdrop?.accessibilityFrame))")
        XCTAssertTrue(backdrop?.accessibilityActivate() ?? false)
        h.spin(0.3)
        XCTAssertTrue(h.wait(2) { calls.dismiss >= 2 }, "a backdrop tap on a dismissible sheet closes it (dismiss \(calls.dismiss))")
        shot(h, "message-sheet-2-after-taps")
        print("[walk-cov] sheet message: cta=\(calls.cta) dismiss=\(calls.dismiss)")
    }

    func testWalkANonDismissibleCentredCardRefusesItsBackdrop() throws {
        let (h, calls) = host(try message("modal", #"""
            "title": "Your trial ends *tomorrow*", "body": "Keep your plan going.", "cta_text": "Keep my plan",
            "background_color": "#FFFFFF", "text_color": "#111827", "dismiss_allowed": false,
            "presentation": { "style": "centered_card", "backdrop": "blur", "corner_radius": 24 }
            """#))
        defer { h.close() }
        shot(h, "message-card-1-open")
        XCTAssertFalse(h.labels().contains("Close"), "no closable backdrop / ✕ on a non-dismissible card: \(h.labels())")
        for e in h.elements() where e.accessibilityLabel == "Close" { _ = e.accessibilityActivate() }
        h.spin(0.5)
        XCTAssertEqual(calls.dismiss, 0)
        XCTAssertTrue(h.tap("cta") { $0 == "Keep my plan" })
        XCTAssertTrue(h.wait(2) { calls.cta == 1 })
        print("[walk-cov] card message: cta=\(calls.cta) dismiss=\(calls.dismiss)")
    }

    func testWalkAFullscreenMessageWithBlocks() throws {
        let (h, calls) = host(try message("fullscreen", #"""
            "title": "Everything in **Pro**", "body": "One plan, every feature.", "cta_text": "Continue",
            "background_color": "#0F172A", "text_color": "#F8FAFC", "button_color": "#22D3EE", "button_text_color": "#0F172A",
            """# + Self.blocks))
        defer { h.close() }
        shot(h, "message-fullscreen-1-open")
        XCTAssertTrue(contains(h, "Plans that adapt each week"), "\(h.labels())")
        XCTAssertTrue(h.tap("next block") { $0 == "Start free week" })
        XCTAssertTrue(h.wait(2) { calls.cta == 1 })
        print("[walk-cov] fullscreen message: cta=\(calls.cta) dismiss=\(calls.dismiss)")
    }

    // MARK: paywall

    func testWalkAPaywallAsAMediumBottomSheet() throws {
        let json = #"""
        { "id": "p", "name": "synthetic",
          "layout": { "type": "stack", "spacing": 12, "background": { "color": "#FFFFFF" },
            "presentation": { "style": "bottom_sheet", "height": "medium", "backdrop_color": "#000000", "backdrop_opacity": 0.45 },
            "sections": [
              { "type": "header", "config": { "title": "Unlock **every** plan", "subtitle": "Train with [a coach](color:4F46E5) in your pocket" } },
              { "type": "features", "config": { "features": ["**Unlimited** plans", "Offline workouts"] } } ] },
          "plans": [], "dismiss": { "allowed": true } }
        """#
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        var dismissed = 0
        let presentation = ResolvedSurfacePresentation.resolve(config.layout?.presentation, dismissible: true)
        let h = HostedStep(PresentedSurface(presentation: presentation, greedy: true, fill: .white, onDismiss: { dismissed += 1 }) {
            PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
        }.environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(1.2)
        shot(h, "paywall-sheet-1-open")
        // The full renderer's sections sit in a UIScrollView this harness's tree walk does not enter (only the two
        // "Close" elements surface), so the header's spans are asserted on `HeaderSection` in InlineRichTextRenderTests
        // and seen here in the screenshot; this walk operates the sheet itself.
        // Two elements read "Close": the paywall's own ✕ and the backdrop. The backdrop is the one spanning the window.
        let backdrop = h.elements().filter { $0.accessibilityLabel == "Close" }.max { $0.accessibilityFrame.height < $1.accessibilityFrame.height }
        XCTAssertGreaterThan(backdrop?.accessibilityFrame.height ?? 0, 300, "the backdrop is above the sheet: \(String(describing: backdrop?.accessibilityFrame))")
        XCTAssertTrue(backdrop?.accessibilityActivate() ?? false, "the backdrop takes a tap")
        h.spin(0.3)
        XCTAssertTrue(h.wait(2) { dismissed == 1 }, "the backdrop closes a dismissible sheet")
        print("[walk-cov] paywall sheet: dismissed=\(dismissed)")
    }

    // MARK: generated artifacts (Rule 13) — the DEVICE copy a real generation produced, placed in .walk-cov/gen/

    func testWalkTheGeneratedMessageAndSurvey() throws {
        let gen = out.appendingPathComponent("gen")
        guard FileManager.default.fileExists(atPath: gen.appendingPathComponent("message.json").path) else {
            throw XCTSkip("[walk-cov] no generated artifacts in \(gen.path)")
        }
        // The message: decoded exactly as the SDK decodes the synced entry, drawn, its CTA operated.
        let m = try JSONDecoder().decode(MessageConfig.self, from: Data(contentsOf: gen.appendingPathComponent("message.json")))
        var cta = 0
        let hm = HostedStep(MessageRenderer(messageId: "gen", config: m, onCTATap: { cta += 1 }, onDismiss: {}).environment(\.colorScheme, .light))
        defer { hm.close() }
        hm.spin(1.2)
        shot(hm, "gen-message-1-open")
        XCTAssertFalse(hm.labels().contains(where: { $0.contains("**") || $0.contains("](") }), "no raw markup: \(hm.labels())")
        if let ctaText = m.content?.cta_text { XCTAssertTrue(hm.tap("generated CTA") { $0 == ctaText }); XCTAssertTrue(hm.wait(2) { cta == 1 }) }
        print("[walk-cov] generated message labels=\(hm.labels())")
        // The survey: every question shown with its subtitle; the first one shot.
        let s = try JSONDecoder().decode(SurveyConfig.self, from: Data(contentsOf: gen.appendingPathComponent("survey.json")))
        let hs = HostedStep(SurveyContainerView(config: s, completion: { _ in }).environment(\.colorScheme, .light))
        defer { hs.close() }
        hs.spin(1.0)
        shot(hs, "gen-survey-1-open")
        if let first = s.questions?.first, let sub = first.subtitle {
            XCTAssertTrue(hs.wait(4) { self.contains(hs, String(sub.prefix(16))) }, "the generated subtitle is drawn: \(hs.labels())")
        }
        print("[walk-cov] generated survey labels=\(hs.labels())")
    }
}
