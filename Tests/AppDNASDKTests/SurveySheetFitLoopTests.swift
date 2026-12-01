import XCTest
@testable import AppDNASDK

/*
 A bottom-sheet survey re-fits its sheet to the height the survey reports, and that report is laid out INSIDE the
 sheet, so the two feed each other. On a simulator the second question's report alternated between two heights and
 the app froze on "Next" at 100% CPU. `SurveySheetFit.shouldRefit` is the damper: a report that only returns to the
 height the sheet just left, within half a second, is the loop and is ignored; a real new height is not.
 */
final class SurveySheetFitLoopTests: XCTestCase {

    func testAFlipBackToTheHeightJustLeftIsIgnored() {
        // 552 -> 610 just happened; 552 comes back 0.1 s later: the A/B loop.
        XCTAssertFalse(SurveySheetFit.shouldRefit(needed: 552, current: 610, previous: 552, secondsSinceChange: 0.1))
    }

    func testANewHeightStillRefits() {
        XCTAssertTrue(SurveySheetFit.shouldRefit(needed: 480, current: 610, previous: 552, secondsSinceChange: 0.1))
    }

    func testTheSameHeightLaterIsARealChange() {
        // The next question legitimately needs the height of two questions ago.
        XCTAssertTrue(SurveySheetFit.shouldRefit(needed: 552, current: 610, previous: 552, secondsSinceChange: 2))
    }

    func testNoChangeAndNoHeightAreIgnored() {
        XCTAssertFalse(SurveySheetFit.shouldRefit(needed: 610.5, current: 610, previous: nil, secondsSinceChange: 9))
        XCTAssertFalse(SurveySheetFit.shouldRefit(needed: 0, current: nil, previous: nil, secondsSinceChange: 9))
    }

    func testTheFirstReportRefits() {
        XCTAssertTrue(SurveySheetFit.shouldRefit(needed: 552, current: nil, previous: nil, secondsSinceChange: 9))
    }
}
