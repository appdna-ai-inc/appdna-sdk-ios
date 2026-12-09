import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 SEVERAL QUESTIONS ON ONE SCREEN, OPERATED through the REAL `SurveyContainerView` in a key window (`HostedStep`;
 activate = a VoiceOver double-tap, which runs the same action a touch does).

 Consecutive questions with the same `page` share one screen. A several-question screen scrolls, and this harness's
 accessibility reader cannot see inside a SwiftUI ScrollView, so the screen is read three ways: the progress bar's
 VoiceOver value (outside the ScrollView) counts screens and follows Next / Back; an unanswered required question
 holds Next; and the frame's pixels show three questions' ink where the one-question control shows one. Answering on
 the screen is operated on Android (`SurveyPagesRenderTest`); the grouping itself is the shared fixture
 `survey_pages`. Synthetic survey.
*/
@MainActor
final class SurveyPagesOperateTests: XCTestCase {

    private final class Calls { var answered: [(String, Any)] = []; var result: SurveyResult? }

    private func show(paged: Bool, required: Bool = true) throws -> (HostedStep, Calls) {
        let p = paged ? #", "page": 1"# : ""
        let json = """
        { "name": "synthetic", "survey_type": "custom",
          "questions": [
            { "id": "q1", "type": "yes_no", "text": "Was it easy?", "required": \(required)\(p) },
            { "id": "q2", "type": "yes_no", "text": "Would you return?", "required": \(required)\(p) },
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

    /// The screen position VoiceOver reads off the progress bar ("Page 1 of 2"), which sits outside the ScrollView a
    /// several-question screen scrolls in (this harness cannot read a ScrollView's contents; the frames below are
    /// read as pixels instead).
    private func progress(_ h: HostedStep) -> String {
        h.elements().first { $0.accessibilityLabel == "Progress" }?.accessibilityValue ?? ""
    }

    func testThreeQuestionsShareTheFirstScreenAndNextMovesByScreen() throws {
        let (h, _) = try show(paged: true, required: false); defer { h.close() }
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { self.progress(h) == "Page 1 of 2" }, "four questions, two screens: \(progress(h))")
        press(h, "Next")
        XCTAssertTrue(h.wait(3) { self.progress(h) == "Page 2 of 2" }, "Next moves a whole screen: \(progress(h))")
        XCTAssertTrue(shown(h, "Last question here"), "the second screen is the fourth question: \(h.labels())")
        press(h, "Back")
        XCTAssertTrue(h.wait(3) { self.progress(h) == "Page 1 of 2" }, "Back returns to the first screen: \(progress(h))")
    }

    func testAnUnansweredRequiredQuestionOnTheScreenHoldsNext() throws {
        let (h, _) = try show(paged: true, required: true); defer { h.close() }
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { self.progress(h) == "Page 1 of 2" }, "\(progress(h))")
        press(h, "Next")
        h.spin(0.5)
        XCTAssertEqual(progress(h), "Page 1 of 2", "two unanswered required questions hold the screen")
    }

    /// Pixels: the first screen of the paged survey draws ink well below where the one-question control screen ends
    /// (questions 2 and 3 under question 1).
    func testTheFirstScreenDrawsAllThreeQuestions() throws {
        func inkRows(_ paged: Bool) throws -> Int {
            let (h, _) = try show(paged: paged, required: false); defer { h.close() }
            let img = SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.8, timeout: 6)
            let cg = try XCTUnwrap(img.cgImage)
            let w = cg.width, hgt = cg.height
            var buf = [UInt8](repeating: 0, count: w * hgt * 4)
            let ctx = try XCTUnwrap(CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
            var rows = 0
            for y in stride(from: 0, to: Int(Double(hgt) * 0.75), by: 1) {
                var dark = 0
                for x in stride(from: 0, to: w, by: 2) { let i = (y * w + x) * 4; if buf[i] < 90 && buf[i + 1] < 90 && buf[i + 2] < 90 { dark += 1 } }
                if dark > 2 { rows += 1 }
            }
            return rows
        }
        let paged = try inkRows(true), single = try inkRows(false)
        print("[survey-pages] ios ink rows paged=\(paged) single=\(single)")
        XCTAssertGreaterThan(single, 10, "control harness: the one-question screen draws ink")
        XCTAssertGreaterThan(Double(paged), Double(single) * 1.8, "three questions draw well over the ink of one: \(paged) vs \(single)")
    }

    func testControlWithNoPagesEachQuestionHasItsOwnScreen() throws {
        let (h, _) = try show(paged: false); defer { h.close() }
        XCTAssertTrue(shown(h, "Was it easy?"))
        XCTAssertFalse(h.labels().contains(where: { $0.contains("Would you return?") }), "question 2 waits for its own screen")
        XCTAssertTrue(h.wait(3) { self.progress(h).hasSuffix("of 4") }, "four screens: \(progress(h))")
    }
}
