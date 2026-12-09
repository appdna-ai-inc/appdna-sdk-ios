import XCTest
import SwiftUI
import UIKit
import Network
@testable import AppDNASDK

/// One press leaves one step, through the real decoder, the real renderer and the real flow host in a key window.
@MainActor
final class SingleAdvanceHostTests: XCTestCase {
    /// Answers each action from `answer` after `delay`.
    private final class Host: AppDNAOnboardingDelegate {
        var actions: [String?] = []
        let delay: (String?) -> TimeInterval
        let answer: (String?) -> StepAdvanceResult

        init(delay: @escaping (String?) -> TimeInterval = { _ in 0 }, answer: @escaping (String?) -> StepAdvanceResult) {
            self.delay = delay
            self.answer = answer
        }

        @MainActor
        func onBeforeStepAdvance(
            flowId: String, fromStepId: String, stepIndex: Int, stepType: String,
            responses: [String: Any], stepData: [String: Any]?
        ) async -> StepAdvanceResult {
            let action = stepData?["action"] as? String
            actions.append(action)
            let wait = delay(action)
            if wait > 0 { try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000)) }
            return answer(action)
        }
    }

    private var viewed: [String] = []
    private var completed: [String] = []
    private var flowCompletions = 0
    /// The flow host holds its delegate weakly.
    private var retained: Host?

    override func setUp() {
        super.setUp()
        viewed = []
        completed = []
        flowCompletions = 0
    }

    override func tearDown() {
        SessionDataStore.shared.clearAll()
        super.tearDown()
    }

    /// Every control sits in the step's pinned bottom zone: a package test's accessibility tree publishes the pinned
    /// zone, not the step's scroll view (StepViewDriverTests), so a control in the scroll view cannot be tapped and the
    /// whole class read as broken (iOS 26.2: the tree held only "Close").
    private func flow(steps after: Int = 2, hookURL: String? = nil) throws -> OnboardingFlowConfig {
        let hook = hookURL.map { #""hook":{"enabled":true,"webhook_url":"\#($0)"},"# } ?? ""
        let signup = #"{"id":"signup","type":"custom",\#(hook)"content_blocks":[{"id":"h","type":"heading","text":"Sign up"},{"id":"s","type":"social_login","zone":"bottom","providers":[{"type":"google","label":"With Google"},{"type":"email","label":"With email"}]},{"id":"l","type":"button","text":"Log in","action":"login","zone":"bottom"},{"id":"g","type":"button","text":"Continue","action":"next","zone":"bottom"}]}"#
        let rest = ["form", "goals"].prefix(after).map { #","# + #"{"id":"\#($0)","type":"custom","content_blocks":[{"id":"h_\#($0)","type":"heading","text":"\#($0) screen"},{"id":"c_\#($0)","type":"button","text":"Go \#($0)","action":"next","zone":"bottom"}]}"# }.joined()
        let json = #"{"id":"f","name":"f","version":1,"steps":[\#(signup)\#(rest)],"settings":{}}"#
        return try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
    }

    private func show(_ flow: OnboardingFlowConfig, _ host: Host?) -> HostedStep {
        retained = host
        return HostedStep(AnyView(OnboardingFlowHost(
            flow: flow, delegate: host, eventTracker: nil,
            onStepViewed: { [unowned self] id, _ in viewed.append(id) },
            onStepCompleted: { [unowned self] id, _, _ in completed.append(id) },
            onStepSkipped: { _, _ in },
            onFlowCompleted: { [unowned self] _ in flowCompletions += 1 },
            onFlowDismissed: { _, _ in }
        )))
    }

    private func tap(_ h: HostedStep, _ label: String) {
        XCTAssertTrue(h.tap(label) { $0 == label }, "control: the harness can tap \(label)")
        h.spin(1.5)
    }

    func testAnEmailTapLeavesOneStepAndTheHostStillHearsBothActions() throws {
        let host = Host { _ in .proceed }
        let h = show(try flow(), host)
        defer { h.close() }
        tap(h, "With email")
        XCTAssertEqual(Set(host.actions.compactMap { $0 }), ["email_login", "social_login"])
        XCTAssertEqual(host.actions.count, 2)
        XCTAssertEqual(viewed, ["signup", "form"])
        XCTAssertEqual(completed, ["signup"])
    }

    func testASlowHostAnEmailTapLeavesOneStep() throws {
        let host = Host(delay: { $0 == "email_login" ? 0.6 : 1.0 }) { _ in .proceed }
        let h = show(try flow(), host)
        defer { h.close() }
        tap(h, "With email")
        h.spin(1)
        XCTAssertEqual(viewed, ["signup", "form"])
        XCTAssertEqual(completed, ["signup"])
    }

    func testALateEmailLoginBlockDoesNotPutItsErrorOverTheNextStep() throws {
        let host = Host(delay: { $0 == "social_login" ? 0 : 1.2 }) { $0 == "social_login" ? .proceed : .block(message: "Late refusal") }
        let h = show(try flow(), host)
        defer { h.close() }
        tap(h, "With email")
        h.spin(0.5)
        XCTAssertEqual(viewed, ["signup", "form"])
        XCTAssertFalse(h.labels().contains { $0.contains("Late refusal") })
    }

    func testTwoBlocksKeepTheStepAndCompleteNothing() throws {
        let host = Host { _ in .block(message: "Refused for this test") }
        let h = show(try flow(), host)
        defer { h.close() }
        tap(h, "With email")
        // control for every "no stray error" assertion in this class: a refusal that IS shown can be read by the harness.
        XCTAssertTrue(h.wait { h.labels().contains { $0.contains("Refused for this test") } }, "control: the harness reads a shown refusal; labels: \(h.labels())")
        XCTAssertEqual(host.actions.count, 2)
        XCTAssertEqual(viewed, ["signup"])
        XCTAssertEqual(completed, [])
    }

    func testTwoAnswersThatEndTheFlowEndItOnce() throws {
        let host = Host { _ in .proceed }
        let h = show(try flow(steps: 0), host)
        defer { h.close() }
        tap(h, "With email")
        XCTAssertEqual(host.actions.count, 2, "control: both calls were made")
        XCTAssertEqual(flowCompletions, 1)
        XCTAssertEqual(completed, ["signup"])
    }

    func testADoubleTapOnContinueAsksOnceAndLeavesOneStep() throws {
        let host = Host(delay: { _ in 0.5 }) { _ in .proceed }
        let h = show(try flow(), host)
        defer { h.close() }
        let label = "Continue"
        guard let button = h.elements().first(where: { $0.accessibilityLabel == label && $0.accessibilityTraits.contains(.button) }) else {
            return XCTFail("control: the harness sees Continue; labels: \(h.labels())")
        }
        _ = button.accessibilityActivate()
        _ = button.accessibilityActivate()
        h.spin(2)
        XCTAssertEqual(host.actions.count, 1)
        XCTAssertEqual(viewed, ["signup", "form"])
        XCTAssertEqual(completed, ["signup"])
    }

    func testControlGoogleLeavesOneStep() throws {
        let host = Host { _ in .proceed }
        let h = show(try flow(), host)
        defer { h.close() }
        tap(h, "With Google")
        XCTAssertEqual(host.actions, ["social_login"])
        XCTAssertEqual(viewed, ["signup", "form"])
        XCTAssertEqual(completed, ["signup"])
    }

    func testControlLogInLeavesOneStep() throws {
        let host = Host { _ in .proceed }
        let h = show(try flow(), host)
        defer { h.close() }
        tap(h, "Log in")
        XCTAssertEqual(host.actions, ["login"])
        XCTAssertEqual(viewed, ["signup", "form"])
    }

    func testControlContinueThenTheNextStepsButtonEachLeaveOneStep() throws {
        let h = show(try flow(), Host { _ in .proceed })
        defer { h.close() }
        tap(h, "Continue")
        tap(h, "Go form")
        XCTAssertEqual(viewed, ["signup", "form", "goals"])
        XCTAssertEqual(completed, ["signup", "form"])
    }

    func testControlWithNoDelegateAnEmailTapStays() throws {
        let h = show(try flow(), nil)
        defer { h.close() }
        tap(h, "With email")
        XCTAssertEqual(viewed, ["signup"])
        tap(h, "Continue")
        XCTAssertEqual(viewed, ["signup", "form"])
    }

    private let refusal = "Sign-in isn't available right now."

    /// The published sample handler's shape: it answers the actions it knows and blocks every other sign-in action.
    private func sample(_ handled: String...) -> Host {
        Host { [refusal] action in
            guard let action else { return .proceed }
            return handled.contains(action) ? .proceedWithData(["user_id": "u"]) : .block(message: refusal)
        }
    }

    /// Taps the email provider on a fresh flow against `host`, and returns what is on screen.
    private func emailTap(_ host: Host) throws -> [String] {
        setUp()
        let h = show(try flow(), host)
        defer { h.close() }
        tap(h, "With email")
        XCTAssertEqual(host.actions.count, 2, "control: both calls were made")
        return h.labels()
    }

    func testThePublishedSampleHostThatHandlesEmailLoginSignsInWithNoStrayError() throws {
        let labels = try emailTap(sample("email_login"))
        XCTAssertEqual(viewed, ["signup", "form"])
        XCTAssertEqual(completed, ["signup"])
        XCTAssertFalse(labels.contains { $0.contains(refusal) })
    }

    /// The published sample before `email_login` existed: it signs email users in under `social_login` and blocks every
    /// sign-in action it does not know, `email_login` included. That host must work exactly as before: one advance.
    func testAHostThatHandlesOnlyTheLegacyActionMovesOnceAndShowsTheAccountStep() throws {
        let labels = try emailTap(sample("social_login"))
        XCTAssertEqual(viewed, ["signup", "form"])
        XCTAssertEqual(completed, ["signup"])
        XCTAssertFalse(labels.contains { $0.contains(refusal) })
    }

    func testALegacyOnlyHostWhoseLegacyCallAnswersLastStillMovesOnce() throws {
        let legacyOnly = sample("social_login")
        _ = try emailTap(Host(delay: { $0 == "social_login" ? 0.5 : 0 }) { legacyOnly.answer($0) })
        XCTAssertEqual(viewed, ["signup", "form"])
        XCTAssertEqual(completed, ["signup"])
    }

    func testThePublishedSampleHostThatHandlesNeitherStaysAndOneThatHandlesBothMovesOnce() throws {
        _ = try emailTap(sample())
        XCTAssertEqual(viewed, ["signup"])
        _ = try emailTap(sample("email_login", "social_login"))
        XCTAssertEqual(viewed, ["signup", "form"])
        XCTAssertEqual(completed, ["signup"])
    }

    func testTheLegacyProceedDrivesOverAnEmailLoginRefusalOnceWhicheverAnswersFirst() throws {
        for slow in ["email_login", "social_login"] {
            _ = try emailTap(Host(delay: { $0 == slow ? 0.5 : 0 }) { $0 == "email_login" ? .block(message: "Wrong password") : .proceed })
            XCTAssertEqual(viewed, ["signup", "form"], "\(slow) answers last")
            XCTAssertEqual(completed, ["signup"])
        }
    }

    func testTwoStaysKeepTheStep() throws {
        _ = try emailTap(Host { _ in .stay(message: "Check your inbox") })
        XCTAssertEqual(viewed, ["signup"])
        XCTAssertEqual(completed, [])
    }

    func testAnUnhandledEmailLoginLeavesTheDecisionToTheLegacyAnswer() throws {
        let unhandled = StepAdvanceResult.proceedWithData(["__appdna_unhandled": true])
        _ = try emailTap(Host { $0 == "email_login" ? unhandled : .block(message: "Legacy says no") })
        XCTAssertEqual(viewed, ["signup"])
        _ = try emailTap(Host { $0 == "email_login" ? unhandled : .proceed })
        XCTAssertEqual(viewed, ["signup", "form"])
    }

    func testAHostThatHandlesOnlyEmailLoginStillSignsInOnce() throws {
        let unhandled = StepAdvanceResult.proceedWithData(["__appdna_unhandled": true])
        _ = try emailTap(Host { $0 == "social_login" ? unhandled : .proceed })
        XCTAssertEqual(viewed, ["signup", "form"])
        XCTAssertEqual(completed, ["signup"])
    }

    /// With no delegate a step webhook takes both calls: the legacy reply drives, `email_login`'s is used when the legacy
    /// one refuses, and the step moves once.
    func testAWebhookStepsEmailTapMovesOnceAndTheLegacyReplyDrives() throws {
        for (email, social, expected) in [("proceed", "block", ["signup", "form"]), ("block", "proceed", ["signup", "form"]), ("proceed", "proceed", ["signup", "form"]), ("block", "block", ["signup"])] {
            setUp()
            let server = try LoopbackServer { body in
                #"{"action":"\#(body.contains(#""email_login""#) ? email : social)","message":"m"}"#
            }
            defer { server.stop() }
            let h = show(try flow(hookURL: server.url), nil)
            tap(h, "With email")
            h.spin(1.5)
            XCTAssertEqual(server.requestCount, 2, "control: both posts arrived")
            XCTAssertEqual(viewed, expected, "email \(email), social \(social)")
            h.close()
        }
    }
}

/// One-answer-per-connection HTTP server on the loopback interface.
private final class LoopbackServer {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "single-advance-loopback")
    private var count = 0
    var requestCount: Int { queue.sync { count } }
    let url: String

    init(_ respond: @escaping (String) -> String) throws {
        let listener = try NWListener(using: .tcp)
        self.listener = listener
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
        var onRequest: () -> Void = {}
        let queue = self.queue
        listener.newConnectionHandler = { c in
            c.start(queue: queue)
            var received = Data()
            func read() {
                c.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, done, _ in
                    received.append(data ?? Data())
                    let text = String(decoding: received, as: UTF8.self)
                    if let head = text.range(of: "\r\n\r\n") {
                        let length = text[..<head.lowerBound].lowercased().components(separatedBy: "content-length: ").dropFirst().first
                            .flatMap { Int($0.prefix { $0.isNumber }) } ?? 0
                        if text[head.upperBound...].utf8.count >= length {
                            onRequest()
                            let body = respond(String(text[head.upperBound...]))
                            let reply = "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
                            c.send(content: Data(reply.utf8), completion: .contentProcessed { _ in c.cancel() })
                            return
                        }
                    }
                    if !done { read() }
                }
            }
            read()
        }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 5) == .success, let port = listener.port else {
            throw NSError(domain: "LoopbackServer", code: 1)
        }
        url = "http://127.0.0.1:\(port.rawValue)/h"
        queue.sync { onRequest = { [unowned self] in self.count += 1 } }
    }

    func stop() { listener.cancel() }
}
