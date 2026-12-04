import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 The REAL `SurveyContainerView` (synthetic content).

 1. The height the survey reports (what a bottom sheet's one detent fits to) shows the whole question: every option
    and the CTA sit inside it, with nothing scrolled away. Control in the same test: at the old medium detent (half
    the window) the harness DOES see the last option cut, so "inside" is not passing for a blind reason.
 2. Submit shows a thank-you and holds it before completing. The old renderer completed in the same frame unless a
    thank-you animation was authored, so the "Thank you!" label never appeared before the result.
*/
@MainActor
final class SurveySheetFitRenderTests: XCTestCase {

    private func config(options: Int) throws -> SurveyConfig {
        let opts = (1...options).map { #"{ "id": "o\#($0)", "label": "Option number \#($0)" }"# }.joined(separator: ",")
        let json = """
        { "id": "s", "name": "synthetic", "survey_type": "custom",
          "questions": [ { "id": "q1", "type": "single_choice", "text": "Which part do you open most?",
                           "subtitle": "Choose the one you return to most often", "required": true,
                           "choice_config": { "options": [\(opts)] } } ],
          "appearance": { "presentation": "bottom_sheet", "dismiss_allowed": true, "show_progress": true,
                          "theme": { "background_color": "#0B1026", "text_color": "#F4EFE6", "accent_color": "#C9A35B",
                                     "button_color": "#C9A35B", "button_text_color": "#0B1026", "question_font_size": 22 } } }
        """
        return try JSONDecoder().decode(SurveyConfig.self, from: Data(json.utf8))
    }

    private final class Hosted {
        let host: UIViewController; let window: UIWindow
        init<V: View>(_ view: V, height: CGFloat) {
            _ = A11yAutomation.enabled
            host = UIHostingController(rootView: view.frame(width: 393, height: height))
            window = UIWindow(frame: CGRect(x: 0, y: 0, width: 393, height: height))
            window.rootViewController = host
            window.makeKeyAndVisible()
            host.view.layoutIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(1.0))
        }
        func frame(_ label: String) -> CGRect? {
            A11yTree.read([host.view]).first {
                $0.accessibilityLabel == label || ($0 as? UIAccessibilityIdentification)?.accessibilityIdentifier == label
            }?.accessibilityFrame
        }
        func labels() -> [String] { A11yTree.read([host.view]).compactMap(\.accessibilityLabel) }
        func close() { window.isHidden = true }
    }

    func testTheReportedHeightShowsTheWholeQuestionAndTheOldMediumDetentDidNot() throws {
        let cfg = try config(options: 4)
        var needed: CGFloat = 0
        var probe = SurveyContainerView(config: cfg, completion: { _ in })
        probe.onNeededHeight = { needed = $0 }
        let tall = Hosted(probe.environment(\.colorScheme, .dark), height: 852); tall.close()
        XCTAssertGreaterThan(needed, 200, "the survey reported the height it needs")
        let fitted = SurveySheetFit.resolve(needed: needed, maximum: 852 - 60)
        print("[2570] needed \(needed) → detent \(fitted)")

        let fit = Hosted(SurveyContainerView(config: cfg, completion: { _ in }).environment(\.colorScheme, .dark), height: fitted)
        defer { fit.close() }
        // The CTA by its label. The config has ONE question, so its CTA reads "Submit", not "Next" (the harness reads labels).
        for label in ["Option number 1", "Option number 4", "Submit"] {
            let f = try XCTUnwrap(fit.frame(label), "\(label) is drawn: \(fit.labels())")
            XCTAssertLessThanOrEqual(f.maxY, fitted + 0.5, "\(label) is inside the fitted sheet (\(f) in \(fitted))")
        }

        // Control: the old medium detent, half of the sheet's maximum.
        let medium = (852 - 60) * 0.5
        let old = Hosted(SurveyContainerView(config: cfg, completion: { _ in }).environment(\.colorScheme, .dark), height: medium)
        defer { old.close() }
        // Cut either way: drawn past the sheet's edge, or clipped out of the drawn tree altogether.
        if let last = old.frame("Option number 4") {
            XCTAssertGreaterThan(last.maxY, medium, "control: at the old medium height the last option is cut (\(last) in \(medium))")
        }
        XCTAssertTrue(old.frame("Option number 4") == nil || old.frame("Option number 4")!.maxY > medium,
                      "control: at the old medium height the last option is not shown whole")
    }

    func testSubmitCompletesAndShowsAThankYouBeforeClosing() throws {
        var result: SurveyResult?
        var closed = 0
        var view = SurveyContainerView(config: try config(options: 2), completion: { result = $0 })
        view.onThankYouDone = { closed += 1 }
        let hosted = HostedStep(view
            .environment(\.colorScheme, .dark))
        defer { hosted.close() }
        hosted.spin(0.6)
        XCTAssertTrue(hosted.tap("option") { $0 == "Option number 2" })
        XCTAssertTrue(hosted.tap("submit") { $0 == "Submit" })
        XCTAssertTrue(hosted.wait(1.0) { hosted.has(label: SurveyThankYou.defaultText) }, "the thank-you is drawn: \(hosted.labels())")
        XCTAssertNotNil(result, "completed at Submit")
        XCTAssertEqual(closed, 0, "the survey has not closed while the thank-you is up")
        XCTAssertTrue(hosted.wait(SurveyThankYou.plainHold + 1.5) { closed == 1 }, "it closes once the thank-you has been read")
        if case .completed(let answers)? = result { XCTAssertEqual(answers.count, 1) } else { XCTFail("expected .completed") }
    }
}
