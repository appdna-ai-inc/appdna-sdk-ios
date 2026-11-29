import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 THE WALK, as a hosted test (on-device walk rules): the build bridge's iOS simulator has no tap
 verb, so the real `MessageRenderer` and `SurveyContainerView` are hosted in a key window, every
 element is OPERATED through the accessibility tree (activate = a VoiceOver double-tap, which runs
 the same Button action a touch does), the outcome is read back (callbacks, completion answers),
 and every screen is written as a PNG.

 Opt-in: it writes only when `.walk-2415/` exists next to this package (the walk script creates it),
 and skips otherwise, so a normal suite run writes nothing. It uses no new API, so the SAME file
 runs against the renderer before the change for the BEFORE screens.

 Synthetic content only (Rule 11).
*/
@MainActor
final class SurfaceChromeWalkTests: XCTestCase {

    private var out: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".walk-2415")
    }

    override func setUpWithError() throws {
        try super.setUpWithError()
        guard FileManager.default.fileExists(atPath: out.path) else {
            throw XCTSkip("[walk-2415] no \(out.path) — opt-in walk not requested")
        }
    }

    private func shot(_ hosted: HostedStep, _ name: String) {
        let image = SettledRender.image(of: hosted.host.view, size: CGSize(width: 393, height: 852), minimum: 0.4, timeout: 4)
        let url = out.appendingPathComponent("\(name).png")
        try? image.pngData()?.write(to: url)
        print("[walk-2415] wrote \(name).png labels=\(hosted.labels())")
    }

    /// Types into the first UIKit text view (a SwiftUI TextEditor), as a keystroke does: the text, then the delegate.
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

    private final class Calls { var cta = 0; var dismiss = 0 }

    func testWalkAModalMessage() throws {
        let server = try HeroRedirectServer()
        defer { server.stop() }
        let json = """
        { "name": "synthetic", "message_type": "modal",
          "content": { "title": "A new way to track your week", "body": "Three short steps, and your plan adapts as you go.",
                       "cta_text": "Get started", "secondary_cta_text": "Maybe later",
                       "image_url": "\(server.url("/api/v1/public/message-hero/walk"))",
                       "background_color": "#FFFFFF", "text_color": "#111827", "button_color": "#4F46E5" },
          "trigger_rules": { "event": "e" } }
        """
        let config = try JSONDecoder().decode(MessageConfig.self, from: Data(json.utf8))
        let calls = Calls()
        let hosted = HostedStep(MessageRenderer(messageId: "m", config: config,
                                                onCTATap: { calls.cta += 1 }, onDismiss: { calls.dismiss += 1 })
            .environment(\.colorScheme, .light))
        defer { hosted.close() }
        hosted.spin(2.5) // the hero loads over loopback
        shot(hosted, "message-1-open")

        XCTAssertTrue(hosted.tap("CTA") { $0 == "Get started" })
        XCTAssertEqual(calls.cta, 1, "the CTA runs its action")
        print("[walk-2415] message CTA tapped: cta=\(calls.cta) dismiss=\(calls.dismiss)")

        XCTAssertTrue(hosted.tap("secondary") { $0 == "Maybe later" })
        XCTAssertEqual(calls.dismiss, 1, "the secondary link dismisses")
        print("[walk-2415] message secondary tapped: cta=\(calls.cta) dismiss=\(calls.dismiss)")

        XCTAssertTrue(hosted.tap("close") { $0 == "Close" })
        XCTAssertEqual(calls.dismiss, 2, "the ✕ dismisses")
        print("[walk-2415] message close tapped: cta=\(calls.cta) dismiss=\(calls.dismiss)")
        shot(hosted, "message-2-after-taps")
    }

    private func surveyConfig() throws -> SurveyConfig {
        let json = #"""
        { "id": "s", "name": "synthetic", "survey_type": "custom",
          "questions": [
            { "id": "q1", "type": "single_choice", "text": "What brought you here today?", "required": true,
              "options": [ { "id": "a", "text": "Build a daily habit" }, { "id": "b", "text": "Learn something new" },
                           { "id": "c", "text": "Track my progress" } ] },
            { "id": "q2", "type": "emoji_scale", "text": "How do you feel about it so far?",
              "emoji_config": { "emojis": ["😡", "😕", "😐", "😊", "😍"], "low_label": "Poorly", "high_label": "Great" } },
            { "id": "q3", "type": "free_text", "text": "Anything we could do better?",
              "free_text_config": { "placeholder": "Tell us in a sentence or two" } } ],
          "appearance": { "presentation": "fullscreen", "dismiss_allowed": true, "show_progress": true,
                          "theme": { "background_color": "#0F172A", "text_color": "#F8FAFC", "accent_color": "#22D3EE",
                                     "button_color": "#22D3EE", "button_text_color": "#0F172A" } } }
        """#
        return try JSONDecoder().decode(SurveyConfig.self, from: Data(json.utf8))
    }

    func testWalkAThreeQuestionSurvey() throws {
        var result: SurveyResult?
        let hosted = HostedStep(SurveyContainerView(config: try surveyConfig(), completion: { result = $0 })
            .environment(\.colorScheme, .light))
        defer { hosted.close() }
        hosted.spin(0.6)
        shot(hosted, "survey-1-q1-open")

        // Next is disabled until the required question is answered.
        hosted.tap("next (disabled)") { $0 == "Next" }
        XCTAssertTrue(hosted.has(label: "Build a daily habit"), "a disabled Next does not advance")

        XCTAssertTrue(hosted.tap("option") { $0 == "Learn something new" })
        shot(hosted, "survey-2-q1-selected")
        XCTAssertTrue(hosted.tap("next") { $0 == "Next" })
        XCTAssertTrue(hosted.wait(4) { hosted.labels().contains(where: { $0.contains("How do you feel") }) }, "advanced to q2: \(hosted.labels())")
        shot(hosted, "survey-3-q2-open")
        XCTAssertTrue(hosted.has(label: "Poorly") && hosted.has(label: "Great"), "the emoji scale's end captions: \(hosted.labels())")

        XCTAssertTrue(hosted.tap("emoji") { $0 == "😊" || $0.lowercased().contains("smiling") })
        shot(hosted, "survey-4-q2-selected")
        XCTAssertTrue(hosted.tap("next") { $0 == "Next" })
        XCTAssertTrue(hosted.wait(4) { hosted.labels().contains(where: { $0.contains("Anything we could") }) }, "advanced to q3: \(hosted.labels())")
        shot(hosted, "survey-5-q3-open")

        XCTAssertTrue(typeIntoTextView(hosted, "Shorter reminders in the evening"), "no text view to type into")
        shot(hosted, "survey-6-q3-typed")

        XCTAssertTrue(hosted.tap("submit") { $0 == "Submit" })
        XCTAssertTrue(hosted.wait(3) { result != nil }, "Submit completes the survey")
        if case .completed(let answers)? = result {
            let pairs = answers.map { "\($0.question_id)=\($0.answer)" }
            print("[walk-2415] survey completed: \(pairs)")
            XCTAssertEqual(answers.count, 3, "three answers: \(pairs)")
        } else {
            XCTFail("expected .completed, got \(String(describing: result))")
        }
    }

    func testWalkSurveyNotNowDismisses() throws {
        var result: SurveyResult?
        let hosted = HostedStep(SurveyContainerView(config: try surveyConfig(), completion: { result = $0 })
            .environment(\.colorScheme, .light))
        defer { hosted.close() }
        hosted.spin(0.6)
        XCTAssertTrue(hosted.tap("not now") { $0 == "Not now" })
        if case .dismissed(let n)? = result {
            print("[walk-2415] survey Not now: dismissed answered=\(n)")
        } else {
            XCTFail("expected .dismissed, got \(String(describing: result))")
        }
    }
}
