// SurveyDismissLockWalkUITests.swift
//
// A SURVEY AUTHORED NOT DISMISSIBLE IS SWIPED, ON THE SIMULATOR.
//
// `appearance.dismiss_allowed: false` hides the ✕ and "Not now". The sheet still went away on a swipe down, and the
// survey reported itself dismissed. Now the swipe is refused until Submit; after Submit the thank-you closes as before.
//
// Serverless: `-appdnaSeedSurveys survey-lock-walk` writes three synthetic surveys into the SDK's cache (a locked
// bottom sheet, a locked modal sheet, and a dismissible control). The host mirrors every tracked event into
// `host.lastEvents`, so the walk reads `survey_dismissed` / `survey_completed` as the host app would see them.
//
// Every step saves an attachment and a frame to the Mac's /tmp/survey-lock-walk-shots/.
import XCTest

final class SurveyDismissLockWalkUITests: XCTestCase {

    override func setUp() { continueAfterFailure = false }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let s = app.screenshot()
        let a = XCTAttachment(screenshot: s)
        a.name = name
        a.lifetime = .keepAlways
        add(a)
        let dir = URL(fileURLWithPath: "/tmp/survey-lock-walk-shots")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? s.pngRepresentation.write(to: dir.appendingPathComponent("\(name).png"))
    }

    private func open(_ id: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-appdnaSeedSurveys", "survey-lock-walk", "-appdnaSurvey", id, "-appdnaLogLevel", "debug"]
        app.launch()
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 20))
        var up = false
        for _ in 0..<12 where !up {
            let b = app.buttons["host.survey"]
            if b.exists && b.isHittable { b.tap() }
            up = question(app, id).waitForExistence(timeout: 5)
        }
        XCTAssertTrue(up, "[\(id)] the seeded survey never presented")
        sleep(1)
        return app
    }

    private func events(_ app: XCUIApplication) -> String { app.staticTexts["host.lastEvents"].label }

    private func question(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Pick one for walk \(id)")).firstMatch
    }
    private func choice(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Choice A")).firstMatch
    }
    private func submit(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Submit")).firstMatch
    }

    /// A real swipe down on the sheet: from the question's title to the bottom of the screen.
    private func swipeDown(_ app: XCUIApplication, _ id: String) {
        let title = question(app, id)
        let from = title.exists ? title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                                : app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
        from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.99)))
        sleep(2)
    }

    func testANonDismissibleSurveyRefusesTheSwipeUntilSubmit() throws {
        for (id, label) in [("lock_walk_sheet", "sheet"), ("lock_walk_modal", "modal")] {
            let app = open(id)
            shot(app, "\(label)-01-shown")
            XCTAssertFalse(app.buttons["survey.dismiss"].exists, "[\(id)] no Not now on a non-dismissible survey")

            swipeDown(app, id)
            shot(app, "\(label)-02-after-swipe")
            XCTAssertTrue(question(app, id).exists, "[\(id)] the swipe took a non-dismissible survey away")
            XCTAssertFalse(events(app).contains("survey_dismissed"), "[\(id)] dismissed by a swipe: \(events(app))")

            // Operate it: answer and submit; the thank-you then closes as before.
            choice(app).tap()
            XCTAssertTrue(submit(app).waitForExistence(timeout: 5))
            shot(app, "\(label)-03-answered")
            submit(app).tap()
            let completed = NSPredicate { _, _ in self.events(app).contains("survey_completed") }
            XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: completed, object: nil)], timeout: 10), .completed,
                           "[\(id)] Submit did not complete: \(events(app))")
            shot(app, "\(label)-04-submitted")
            let gone = NSPredicate { _, _ in !self.question(app, id).exists && !self.submit(app).exists }
            XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: gone, object: nil)], timeout: 15), .completed,
                           "[\(id)] the thank-you did not close")
            shot(app, "\(label)-05-closed")
            XCTAssertFalse(events(app).contains("survey_dismissed"), "[\(id)] a submitted survey reported dismissed: \(events(app))")
            NSLog("[lock-walk] \(id) events: \(events(app))")
            app.terminate()
        }
    }

    /// Control: the same swipe on a dismissible survey takes it away and reports it dismissed.
    func testControlADismissibleSurveyIsSwipedAway() throws {
        let app = open("lock_walk_open")
        shot(app, "open-01-shown")
        swipeDown(app, "lock_walk_open")
        shot(app, "open-02-after-swipe")
        let gone = NSPredicate { _, _ in !self.question(app, "lock_walk_open").exists }
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: gone, object: nil)], timeout: 5), .completed,
                       "the swipe did not take a dismissible survey away: this harness's swipe is not a dismissal")
        let dismissed = NSPredicate { _, _ in self.events(app).contains("survey_dismissed") }
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: dismissed, object: nil)], timeout: 5), .completed,
                       "no survey_dismissed: \(events(app))")
        NSLog("[lock-walk] lock_walk_open events: \(events(app))")
    }
}
