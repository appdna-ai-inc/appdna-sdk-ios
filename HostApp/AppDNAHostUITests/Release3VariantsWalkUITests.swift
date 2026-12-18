// Release3VariantsWalkUITests.swift — the release-3 paywall / survey / onboarding variants, walked on the simulator.
//
// Synthetic documents bundled in `WalkFlows/r3-variants-*.json` are seeded into the SDK's caches (no server), drawn by
// production code and OPERATED: a top-row title over price-first rows with a check on the selected row only (a row is
// tapped and the button names it); a rating caption under the stars and an avatar beside the quote, with a plans
// section collapsed behind "Show other plans" on a single-hero layout (ONE tap must show every plan); a single-hero
// section with no link (the default plan is the hero, "More options" shows the rest); a survey question with a round
// avatar (answered and submitted); and a slider linked to a kg / lbs choice (tapped both ways, Continue, the stored
// answer read back). Each screen is saved as a screenshot under /tmp/r3-variants-walk-shots.
import XCTest

final class Release3VariantsWalkUITests: XCTestCase {
    static let shotDir = "/tmp/r3-variants-walk-shots"

    override func setUp() {
        continueAfterFailure = true
        try? FileManager.default.createDirectory(atPath: Self.shotDir, withIntermediateDirectories: true)
    }

    private func shot(_ name: String) {
        let s = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: s); a.name = name; a.lifetime = .keepAlways; add(a)
        try? s.pngRepresentation.write(to: URL(fileURLWithPath: "\(Self.shotDir)/\(name).png"))
    }

    private func launch(_ args: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += args + ["-appdnaLogLevel", "debug"]
        app.launch()
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 30), "the host did not launch")
        return app
    }

    /// Tap the host's surface button until `marker` appears (a tap before the cached config lands does nothing).
    @discardableResult
    private func present(_ app: XCUIApplication, _ surface: String, until marker: XCUIElement) -> Bool {
        for _ in 0..<12 {
            let b = app.buttons["host.\(surface)"]
            if b.exists && b.isHittable { b.tap() }
            if marker.waitForExistence(timeout: 5) { return true }
        }
        return false
    }

    private func text(_ app: XCUIApplication, containing s: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", s)).firstMatch
    }

    private func button(_ app: XCUIApplication, startingWith s: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", s)).firstMatch
    }

    func testP1NavTitlePriceFirstRowsAndTheCheckFollowAndBuyTheRowTapped() {
        let app = launch(["-appdnaSeedPaywalls", "r3-variants-paywalls", "-appdnaPaywall", "P1"])
        let title = app.staticTexts["Buy more credits"]
        XCTAssertTrue(present(app, "paywall", until: title), "the seeded paywall never presented")
        sleep(1); shot("p1-00-open")
        let rows = app.descendants(matching: .any).matching(identifier: "paywall.plans.grouped_row.price_first")
        XCTAssertEqual(rows.count, 3, "three price-first rows")
        XCTAssertTrue(text(app, containing: "$10.00").exists && text(app, containing: "500 credits").exists, "a row leads with its price, the name under it")
        // the title sits in the top row, above the first row
        XCTAssertLessThan(title.frame.maxY, rows.element(boundBy: 0).frame.minY, "the title is above the rows")
        XCTAssertTrue(button(app, startingWith: "Continue").label.contains("2,000 credits"), "the default plan is selected: \(button(app, startingWith: "Continue").label)")
        rows.element(boundBy: 0).tap(); sleep(1); shot("p1-01-small")
        XCTAssertTrue(button(app, startingWith: "Continue").label.contains("500 credits"), "after the tap the button names the row: \(button(app, startingWith: "Continue").label)")
        button(app, startingWith: "Continue").tap(); sleep(3); shot("p1-02-cta")
        NSLog("R3WALK p1 events: \(app.staticTexts["host.lastEvents"].label)")
    }

    func testP2CaptionBelowAvatarBesideQuoteAndOneTapShowsEveryPlan() {
        let app = launch(["-appdnaSeedPaywalls", "r3-variants-paywalls", "-appdnaPaywall", "P2"])
        let link = app.buttons["paywall.more_plans.link"]
        XCTAssertTrue(present(app, "paywall", until: link), "the seeded paywall never presented")
        sleep(1); shot("p2-00-open")
        XCTAssertTrue(app.descendants(matching: .any)["paywall.testimonial.avatar_leading"].exists, "the avatar-beside-quote testimonial is drawn")
        let caption = text(app, containing: "Loved by our readers")
        XCTAssertTrue(caption.exists, "the rating caption")
        XCTAssertTrue(text(app, containing: "Annual plan").exists && !text(app, containing: "Monthly plan").exists, "one plan under the link, the other hidden")
        link.tap(); sleep(1); shot("p2-01-reveal")
        XCTAssertTrue(text(app, containing: "Monthly plan").exists && text(app, containing: "Annual plan").exists, "ONE tap shows every plan")
        XCTAssertFalse(app.buttons["paywall.single_hero.toggle"].exists, "no second 'More options' toggle")
        text(app, containing: "Monthly plan").tap(); sleep(1); shot("p2-02-monthly")
        XCTAssertTrue(button(app, startingWith: "Start now").label.contains("Monthly"), "the button names the plan picked: \(button(app, startingWith: "Start now").label)")
        button(app, startingWith: "Start now").tap(); sleep(3); shot("p2-03-cta")
        NSLog("R3WALK p2 events: \(app.staticTexts["host.lastEvents"].label)")
    }

    func testP3SingleHeroHeroesTheDefaultPlanAndMoreOptionsShowsTheRest() {
        let app = launch(["-appdnaSeedPaywalls", "r3-variants-paywalls", "-appdnaPaywall", "P3"])
        let more = app.buttons["paywall.single_hero.toggle"]
        XCTAssertTrue(present(app, "paywall", until: more), "the seeded paywall never presented, or it has no 'More options'")
        sleep(1); shot("p3-00-open")
        XCTAssertTrue(text(app, containing: "Monthly plan").exists, "the hero is the default plan (Monthly)")
        XCTAssertFalse(text(app, containing: "Weekly plan").exists, "the others wait behind 'More options'")
        more.tap(); sleep(1); shot("p3-01-more")
        XCTAssertTrue(text(app, containing: "Weekly plan").exists && text(app, containing: "Annual plan").exists, "'More options' shows the other plans")
        text(app, containing: "Weekly plan").tap(); sleep(1); shot("p3-02-weekly")
        XCTAssertTrue(button(app, startingWith: "Subscribe").label.contains("Weekly"), "the button names the plan picked: \(button(app, startingWith: "Subscribe").label)")
        button(app, startingWith: "Subscribe").tap(); sleep(3); shot("p3-03-cta")
        NSLog("R3WALK p3 events: \(app.staticTexts["host.lastEvents"].label)")
    }

    func testS1QuestionAvatarAndTheSurveyCompletes() {
        let app = launch(["-appdnaSeedSurveys", "r3-variants-surveys", "-appdnaSurvey", "S1"])
        let q = text(app, containing: "How did you hear about us?")
        XCTAssertTrue(present(app, "survey", until: q), "the seeded survey never presented")
        sleep(2); shot("s1-00-open")
        let avatar = app.descendants(matching: .any)["survey.question.avatar"]
        XCTAssertTrue(avatar.exists, "the question image is drawn as the round avatar")
        if avatar.exists { XCTAssertEqual(avatar.frame.width, 40, accuracy: 2, "a 40pt circle: \(avatar.frame)") }
        text(app, containing: "A friend").tap(); sleep(1)
        button(app, startingWith: "Submit").tap(); sleep(4); shot("s1-01-submitted")
        let events = app.staticTexts["host.lastEvents"].label
        NSLog("R3WALK s1 events: \(events)")
        XCTAssertTrue(events.contains("survey_completed") || events.contains("survey_question_answered"), "the answer is reported: \(events)")
    }

    func testO1SliderFollowsTheUnitChoiceAndStoresTheUnitShown() {
        let app = launch(["-appdnaSeedOnboarding", "r3-variants-onboarding", "-appdnaFlow", "O1"])
        let kg = text(app, containing: "70.0 kg")
        XCTAssertTrue(present(app, "onboarding", until: kg), "the seeded flow never presented, or the slider does not show 70.0 kg")
        sleep(1); shot("o1-00-open")
        app.buttons["lbs"].firstMatch.tap(); sleep(1); shot("o1-01-lbs")
        XCTAssertTrue(text(app, containing: "154 lbs").exists, "choosing lbs converts the number")
        app.buttons["kg"].firstMatch.tap(); sleep(1); shot("o1-02-kg")
        XCTAssertTrue(text(app, containing: "70.0 kg").exists, "back to kg returns the same number")
        app.buttons["lbs"].firstMatch.tap(); sleep(1)
        let slider = app.sliders.firstMatch
        if slider.exists { slider.adjust(toNormalizedSliderPosition: 0.8); sleep(1) }
        shot("o1-03-dragged")
        button(app, startingWith: "Continue").tap(); sleep(3); shot("o1-04-done")
        let raw = app.staticTexts["host.responsesRaw"]
        var stored = raw.label
        for _ in 0..<10 where !stored.contains("weight_unit") { sleep(1); stored = raw.label }
        NSLog("R3WALK o1 responses: \(stored)")
        XCTAssertTrue(stored.contains("\"weight_unit\":\"lbs\"") && stored.contains("\"weight\""), "the answer stores the number shown with its unit: \(stored)")
    }
}
