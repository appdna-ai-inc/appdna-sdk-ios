import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 SEVERAL QUESTIONS ON ONE SCREEN, OPERATED through the REAL `SurveyContainerView` in a key window (`HostedStep`;
 activate = a VoiceOver double-tap, which runs the same action a touch does).

 Consecutive questions with the same `page` share one screen: all three are drawn, the one Next waits until every
 required question on the screen is answered, a typed answer on it is reported when the screen is left, Next goes to
 the next screen, Back returns to the whole first screen, and Submit returns every answer. The control: the same survey
 with no pages shows one question per screen. Red against the previous renderer: only the first question of the screen
 is drawn, so the "all three" assertions fail. Synthetic survey.
*/
@MainActor
final class SurveyPagesOperateTests: XCTestCase {

    private final class Calls { var answered: [(String, Any)] = []; var result: SurveyResult? }

    private func show(paged: Bool) throws -> (HostedStep, Calls) {
        let p = paged ? #", "page": 1"# : ""
        let json = """
        { "name": "synthetic", "survey_type": "custom",
          "questions": [
            { "id": "q1", "type": "yes_no", "text": "Was it easy?", "required": true\(p) },
            { "id": "q2", "type": "yes_no", "text": "Would you return?", "required": true\(p) },
            { "id": "q3", "type": "free_text", "text": "Anything else?", "required": false\(p) },
            { "id": "q4", "type": "yes_no", "text": "Last question here", "required": false } ],
          "trigger_rules": { "event": "e" },
          "appearance": { "presentation": "fullscreen", "dismiss_allowed": true, "show_progress": true,
                          "theme": { "background_color": "#FFFFFF", "text_color": "#111111" } } }
        """
        let config = try JSONDecoder().decode(SurveyConfig.self, from: Data(json.utf8))
        let calls = Calls()
        let hosted = HostedStep(SurveyContainerView(config: config, completion: { calls.result = $0 },
                                                    onQuestionAnswered: { _, q, a in calls.answered.append((q.id ?? "", a.answer)) })
            .environment(\.colorScheme, .light))
        hosted.spin(1.0)
        return (hosted, calls)
    }

    private func shown(_ h: HostedStep, _ text: String) -> Bool {
        h.wait(2) { h.labels().contains(where: { $0.contains(text) }) }
    }

    /// Activates the `n`th button labelled exactly `label`.
    @discardableResult
    private func press(_ h: HostedStep, _ label: String, _ n: Int = 0) -> Bool {
        _ = h.wait(HostedStep.lookupTimeout) { h.elements().filter { $0.accessibilityLabel == label }.count > n }
        let buttons = h.elements().filter { $0.accessibilityLabel == label && $0.accessibilityTraits.contains(.button) }
        guard buttons.count > n else { XCTFail("no button #\(n) '\(label)'; labels: \(h.labels())"); return false }
        let ok = buttons[n].accessibilityActivate()
        h.spin(0.4)
        return ok
    }

    private func type(_ h: HostedStep, _ text: String) {
        func find(_ v: UIView) -> UITextView? {
            if let tv = v as? UITextView { return tv }
            for s in v.subviews { if let f = find(s) { return f } }
            return nil
        }
        guard let tv = find(h.host.view) else { XCTFail("no text view"); return }
        tv.text = text
        tv.delegate?.textViewDidChange?(tv)
        h.spin(0.3)
    }

    func testAScreenOfThreeQuestionsIsAnsweredWithOneNext() throws {
        let (h, calls) = try show(paged: true); defer { h.close() }
        XCTAssertTrue(shown(h, "Was it easy?"), "labels: \(h.labels())")
        XCTAssertTrue(shown(h, "Would you return?"), "question 2 is on the first screen; labels: \(h.labels())")
        XCTAssertTrue(shown(h, "Anything else?"), "question 3 is on the first screen; labels: \(h.labels())")

        // Next waits for BOTH required answers.
        press(h, "Next")
        XCTAssertTrue(shown(h, "Was it easy?"), "an unanswered required question holds the screen")
        press(h, "Yes", 0)
        press(h, "Next")
        XCTAssertTrue(shown(h, "Would you return?"), "one required answer of two still holds the screen")
        press(h, "No", 1)
        type(h, "typed note")

        press(h, "Next")
        XCTAssertTrue(shown(h, "Last question here"), "Next goes to the next screen; labels: \(h.labels())")
        XCTAssertFalse(h.labels().contains(where: { $0.contains("Was it easy?") }), "the first screen is gone")
        XCTAssertTrue(calls.answered.contains(where: { $0.0 == "q3" && ($0.1 as? String) == "typed note" }),
                      "the typed answer was reported when its screen was left: \(calls.answered)")

        // Back returns to the WHOLE first screen.
        press(h, "Back")
        XCTAssertTrue(shown(h, "Was it easy?") && shown(h, "Would you return?") && shown(h, "Anything else?"))
        press(h, "Next")
        press(h, "Submit")
        _ = h.wait(3) { calls.result != nil }
        guard case .completed(let answers)? = calls.result else { return XCTFail("the survey did not complete: \(String(describing: calls.result))") }
        XCTAssertEqual(Set(answers.compactMap(\.question_id)), ["q1", "q2", "q3"], "all three first-screen answers are submitted")
    }

    func testControlWithNoPagesEachQuestionHasItsOwnScreen() throws {
        let (h, _) = try show(paged: false); defer { h.close() }
        XCTAssertTrue(shown(h, "Was it easy?"))
        XCTAssertFalse(h.labels().contains(where: { $0.contains("Would you return?") }), "question 2 waits for its own screen")
    }
}
