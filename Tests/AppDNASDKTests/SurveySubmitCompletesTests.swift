import XCTest
import SwiftUI
@testable import AppDNASDK

/// A survey is completed at Submit: its response is sent and `survey_completed` tracked there, once, and leaving during
/// the thank-you changes nothing about that. The REAL path: `SurveyManager.present` → the shipping survey view, operated
/// through accessibility → the manager's own events, the host's delegate, and the POST on a stubbed session. The survey
/// is a bottom sheet that may be dismissed, with no thank-you animation. Synthetic content.
///
/// Uses only what the tree before the fix has too, so it can be run there: each of these fails on it.
@MainActor
final class SurveySubmitCompletesTests: XCTestCase {
    private final class Host: NSObject, AppDNASurveyDelegate {
        var log: (String) -> Void = { _ in }
        func onSurveyCompleted(surveyId: String, responses: [SurveyResponse]) { log("delegate:completed") }
        func onSurveyDismissed(surveyId: String) { log("delegate:dismissed") }
    }

    private var log: [String] = []
    private let delegate = Host()
    private var manager: SurveyManager!
    private var hosted: HostedStep!

    override func setUp() {
        super.setUp()
        delegate.log = { [weak self] in self?.log.append($0) }
        AppDNA.surveys.setDelegate(delegate)
    }

    override func tearDown() {
        AppDNA.surveys.setDelegate(nil)
        hosted?.close()
        hosted = nil
        manager = nil
        super.tearDown()
    }

    private func show(action: String) throws {
        let cache = ConfigCache(ttl: 3600, suiteName: "ai.appdna.sdk.test.\(UUID().uuidString)")
        let rcm = RemoteConfigManager(firestorePath: "orgs/o/apps/a", configCache: cache, configTTL: 3600)
        let identity = IdentityManager(keychainStore: KeychainStore(service: "ai.appdna.sdk.test.\(UUID().uuidString)"))
        let tracker = EventTracker(identityManager: identity)
        tracker.eventSink = { [weak self] in self?.log.append($0.event_name) }
        rcm._applyIndexedItemForTesting(indexPath: "survey_index", id: "fx_submit", data: [
            "name": "fx_submit", "survey_type": "custom",
            "questions": [["id": "q1", "type": "single_choice", "text": "Which part?", "required": true,
                           "choice_config": ["options": [["id": "a", "label": "Option A"], ["id": "b", "label": "Option B"]]]]],
            "appearance": ["presentation": "bottom_sheet", "dismiss_allowed": true],
            "follow_up_actions": ["on_positive": ["action": action], "on_negative": ["action": action], "on_neutral": ["action": action]],
        ])
        manager = SurveyManager(remoteConfigManager: rcm, eventTracker: tracker)
        manager.updateConfigs(rcm.getSurveyConfigs())
        manager.presentForTesting = { [weak self] config, onAnswered, completion in
            var view = SurveyContainerView(config: config, completion: completion)
            view.onQuestionAnswered = onAnswered
            self?.hosted = HostedStep(view.environment(\.colorScheme, .dark))
        }
        manager.present(surveyId: "fx_submit")
        hosted.spin(0.5)
        XCTAssertTrue(hosted.tap("option") { $0 == "Option A" }, "\(hosted.labels())")
        XCTAssertTrue(hosted.tap("submit") { $0 == "Submit" }, "\(hosted.labels())")
        XCTAssertTrue(hosted.wait(1.0) { hosted.has(label: SurveyThankYou.defaultText) }, "the thank-you is up: \(hosted.labels())")
    }

    private func count(_ name: String) -> Int { log.filter { $0 == name }.count }

    /// What is true while the thank-you is up is all a kill, or a suspension the app never returns from, leaves behind.
    func testEverythingButTheScreenIsReportedWhileTheThankYouIsUp() throws {
        try show(action: "trigger_winback")
        hosted.spin(0.2)
        XCTAssertEqual(log.filter { !$0.hasPrefix("delegate") },
                       ["survey_shown", "survey_question_answered", "survey_completed", "survey_followup_winback"])
        XCTAssertTrue(hosted.has(label: SurveyThankYou.defaultText), "control: still up")
        hosted.spin(SurveyThankYou.plainHold + 1)
        XCTAssertEqual(count("survey_completed"), 1, "once: \(log)")
        XCTAssertEqual(count("survey_followup_winback"), 1, "once: \(log)")
        XCTAssertEqual(count("survey_dismissed") + count("delegate:dismissed"), 0, "\(log)")
    }

    func testAFormIsNotOpenedOverTheThankYou() throws {
        try show(action: "show_feedback_form")
        XCTAssertEqual(count("survey_completed"), 1, "completed at Submit: \(log)")
        XCTAssertEqual(count("survey_followup_feedback_form"), 0, "\(log)")
    }
}
