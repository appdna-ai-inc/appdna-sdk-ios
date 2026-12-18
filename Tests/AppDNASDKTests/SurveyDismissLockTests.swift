import XCTest
import SwiftUI
@testable import AppDNASDK

/// `appearance.dismiss_allowed: false` keeps a survey on screen until Submit: the controller production presents
/// (`SurveyRenderer.makeController`) refuses a sheet swipe (`isModalInPresentation`). Submit, through the survey view's
/// own completion, lets the thank-you close as before. Unset or `true` changes nothing. Synthetic content.
///
/// Red control: without the lock in `makeController`, the two locked assertions fail and the controls still pass.
@MainActor
final class SurveyDismissLockTests: XCTestCase {
    private func controller(_ dismissAllowed: String?, presentation: String = "bottom_sheet") throws -> SurveyHostingController {
        let flag = dismissAllowed.map { #","dismiss_allowed":\#($0)"# } ?? ""
        let json = #"{"id":"s","name":"s","survey_type":"custom","questions":[{"id":"q1","type":"nps","text":"How likely?"}],"appearance":{"presentation":"\#(presentation)"\#(flag)}}"#
        let config = try JSONDecoder().decode(SurveyConfig.self, from: Data(json.utf8))
        return SurveyRenderer.makeController(config: config, lifecycle: SurveyLifecycle(onResult: { _ in }, onClosed: {}))
    }

    func testANonDismissibleSheetRefusesTheSwipeUntilSubmit() throws {
        for presentation in ["bottom_sheet", "modal"] {
            let c = try controller("false", presentation: presentation)
            XCTAssertTrue(c.isModalInPresentation, "[\(presentation)] a non-dismissible survey must refuse the swipe")
            c.rootView.completion(.completed(answers: [SurveyAnswer(question_id: "q1", answer: 9)]))
            XCTAssertFalse(c.isModalInPresentation, "[\(presentation)] after Submit the thank-you closes as before")
        }
    }

    func testAnAnsweredQuestionIsNotSubmit() throws {
        let c = try controller("false")
        c.rootView.onAnsweredCount?(1)
        XCTAssertTrue(c.isModalInPresentation, "answering a question is not Submit")
    }

    func testControlADismissibleOrUnsetSurveyCanBeSwipedAway() throws {
        XCTAssertFalse(try controller("true").isModalInPresentation, "dismiss_allowed: true")
        XCTAssertFalse(try controller(nil).isModalInPresentation, "unset means allowed")
    }

    func testThePolicy() {
        XCTAssertTrue(SurveyDismissLock.locked(dismissAllowed: false, submitted: false))
        XCTAssertFalse(SurveyDismissLock.locked(dismissAllowed: false, submitted: true))
        XCTAssertFalse(SurveyDismissLock.locked(dismissAllowed: true, submitted: false))
        XCTAssertFalse(SurveyDismissLock.locked(dismissAllowed: nil, submitted: false))
    }
}
