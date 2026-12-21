// UnitSwitchWalkUITests.swift — one two-sided switch driving a height and a weight wheel, walked on the simulator.
//
// Synthetic flow (`WalkFlows/units-switch-walk.json`): an `input_toggle` "Imperial (o) Metric" (`label_off`, starts
// off = Imperial) above a row of two measurement wheels that follow it (`unit_source`): height in feet + inches
// (`units[].parts`) or cm, weight in lb or kg, no value echoed above them (`show_value: false`). A text block on the
// step prints the live answers (`{{step.*}}`). The walk OPERATES it: reads Imperial, drags the feet column and the
// inches column, taps a weight row, flips to Metric by tapping the label and back by tapping the switch, and reads the
// stored answers back on the step and from the host's raw bucket after Finish.
import XCTest

final class UnitSwitchWalkUITests: XCTestCase {
    static let flowId = "units_switch_walk_flow"
    static let shotDir = "/tmp/unit-switch-walk-shots"

    override func setUp() {
        continueAfterFailure = false
        try? FileManager.default.createDirectory(atPath: Self.shotDir, withIntermediateDirectories: true)
    }

    private func shot(_ name: String) {
        let s = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: s)
        a.name = name
        a.lifetime = .keepAlways
        add(a)
        try? s.pngRepresentation.write(to: URL(fileURLWithPath: "\(Self.shotDir)/\(name).png"))
    }

    private func probe(_ app: XCUIApplication) -> String {
        let p = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "STORED")).firstMatch
        return p.exists ? p.label : ""
    }

    private func text(_ app: XCUIApplication, _ s: String) -> XCUIElement { app.staticTexts[s].firstMatch }

    /// One `key=value` from the live probe as an Int (-1 when absent).
    private func field(_ app: XCUIApplication, _ key: String) -> Int {
        for kv in probe(app).split(separator: " ") where kv.hasPrefix("\(key)=") { return Int(kv.dropFirst(key.count + 1)) ?? -1 }
        return -1
    }

    /// The columns show the stored inches, and the stored cm is that value converted (clamped to the cm range 120-220).
    @discardableResult
    private func consistent(_ app: XCUIApplication, _ tag: String) -> Int {
        let hv = field(app, "hv"), h = field(app, "h")
        let cm = Int((Double(hv) / 0.393701 + 0.5).rounded(.down))
        NSLog("UNITWALK \(tag) probe=\(probe(app))")
        XCTAssertTrue(text(app, "\(hv / 12) ft").exists && text(app, "\(hv % 12) in").exists, "\(tag): columns show \(hv) in")
        XCTAssertEqual(h, min(220, max(120, cm)), "\(tag): stored cm matches \(hv) in")
        return hv
    }

    func testOneSwitchDrivesBothWheelsBothWays() {
        let app = XCUIApplication()
        app.launchArguments += ["-appdnaSeedOnboarding", "units-switch-walk", "-appdnaFlow", Self.flowId, "-appdnaLogLevel", "debug"]
        app.launch()
        XCTAssertTrue(app.staticTexts["host.title"].waitForExistence(timeout: 30), "the host did not launch")
        var presented = false
        for _ in 0..<12 where !presented {
            app.buttons["host.onboarding"].tap()
            presented = app.staticTexts["Height and weight"].waitForExistence(timeout: 5)
        }
        XCTAssertTrue(presented, "the seeded flow never presented")
        Thread.sleep(forTimeInterval: 1.0)

        // 1. Imperial (the switch's default): feet + inches and pounds, no per-wheel toggles.
        XCTAssertTrue(text(app, "Imperial").exists && text(app, "Metric").exists, "both switch labels drawn")
        XCTAssertTrue(text(app, "5 ft").exists && text(app, "6 in").exists, "168 cm reads 5 ft 6 in")
        XCTAssertTrue(text(app, "154 lb").exists, "70 kg reads 154 lb")
        XCTAssertFalse(app.buttons["cm"].exists || app.buttons["kg"].exists, "no per-wheel unit toggle")
        NSLog("UNITWALK 1 imperial probe=\(probe(app))")
        XCTAssertTrue(probe(app).contains("hu=in") && probe(app).contains("wu=lb") && probe(app).contains("h=168"), probe(app))
        shot("unitswitch-ios-1-imperial")

        // 2. Drag the feet column up: a whole number of feet higher (clamped at 87 in = 7 ft 3 in), the columns showing
        //    the stored value.
        let major = app.descendants(matching: .any)["measurement.compound.major"]
        XCTAssertTrue(major.exists, "the feet column")
        major.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62))
            .press(forDuration: 0.05, thenDragTo: major.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.42)))
        Thread.sleep(forTimeInterval: 0.8)
        let hv2 = consistent(app, "2 feet")
        XCTAssertTrue(hv2 / 12 > 5 && (hv2 % 12 == 6 || hv2 == 87), "feet moved up, inches kept: \(hv2)")
        shot("unitswitch-ios-2-feet-dragged")

        // 3. Drag the inches column down: fewer inches, the feet kept.
        let minor = app.descendants(matching: .any)["measurement.compound.minor"]
        XCTAssertTrue(minor.exists, "the inches column")
        minor.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            .press(forDuration: 0.05, thenDragTo: minor.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)))
        Thread.sleep(forTimeInterval: 0.8)
        let hv3 = consistent(app, "3 inches")
        XCTAssertTrue(hv3 < hv2 && hv3 / 12 == hv2 / 12, "inches moved down, feet kept: \(hv2) -> \(hv3)")
        shot("unitswitch-ios-3-inches-dragged")

        // 4. Tap a weight row two below: 156 lb = 70.76 kg, stored 71.
        XCTAssertTrue(text(app, "156 lb").exists, "a weight row two below")
        text(app, "156 lb").tap()
        Thread.sleep(forTimeInterval: 0.8)
        NSLog("UNITWALK 4 weight probe=\(probe(app))")
        XCTAssertTrue(probe(app).contains("wv=156") && probe(app).contains("w=71"), probe(app))
        shot("unitswitch-ios-4-weight-tapped")
        let h3 = field(app, "h")

        // 5. Tap "Metric": both wheels convert and keep their values.
        text(app, "Metric").tap()
        Thread.sleep(forTimeInterval: 1.0)
        NSLog("UNITWALK 5 metric probe=\(probe(app))")
        XCTAssertTrue(text(app, "\(h3) cm").exists, "height reads \(h3) cm")
        XCTAssertTrue(text(app, "71 kg").exists, "weight reads 71 kg")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", " ft")).firstMatch.exists, "the feet column is gone")
        XCTAssertTrue(probe(app).contains("hu=cm") && probe(app).contains("wu=kg") && probe(app).contains("m=true") && field(app, "h") == h3, probe(app))
        shot("unitswitch-ios-5-metric")

        // 6. Tap the switch itself: back to Imperial, the same feet + inches and 156 lb.
        let sw = app.switches.firstMatch
        XCTAssertTrue(sw.exists, "the switch is a switch to the screen reader")
        sw.tap()
        Thread.sleep(forTimeInterval: 1.0)
        NSLog("UNITWALK 6 back probe=\(probe(app))")
        XCTAssertTrue(text(app, "\(hv3 / 12) ft").exists && text(app, "\(hv3 % 12) in").exists && text(app, "156 lb").exists, "round trip keeps the value")
        XCTAssertTrue(field(app, "hv") == hv3 && field(app, "h") == h3 && probe(app).contains("w=71") && probe(app).contains("m=false"), probe(app))
        shot("unitswitch-ios-6-back-to-imperial")

        // 7. Continue, Finish: the stored answers in the host's raw bucket.
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.staticTexts["Walk finished"].waitForExistence(timeout: 5), "advanced")
        let saved = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "SAVED")).firstMatch
        NSLog("UNITWALK 7 saved=\(saved.exists ? saved.label : "-")")
        shot("unitswitch-ios-7-saved")
        app.buttons["Finish"].tap()
        let raw = app.staticTexts["host.responsesRaw"]
        XCTAssertTrue(raw.waitForExistence(timeout: 10))
        NSLog("UNITWALK responses=\(raw.label)")
        for needle in ["\"height\":\(h3)", "\"height_display_unit\":\"in\"", "\"height_display_value\":\(hv3)", "\"weight\":71",
                       "\"weight_display_unit\":\"lb\"", "\"metric\":false"] {
            XCTAssertTrue(raw.label.contains(needle), "\(needle) in \(raw.label)")
        }
        shot("unitswitch-ios-8-responses")
    }
}
