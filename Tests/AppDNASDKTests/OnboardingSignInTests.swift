// OnboardingSignInTests.swift
//
// SPEC-564 — sign-in inside onboarding: `complete` / `completeWithDeepLink`, the authored `auth_success_link`,
// "Redact on auth steps", and the forgot-password step. The shared fixtures under
// `sdk-shared-fixtures/{step_advance,action_dispatch,delegate_contracts,webhook_bridge}` pin the same contract on
// both platforms; this file adds the iOS-only seams (the opener, the webhook parser) and the red controls.
//
// © 2026 AppDNA AI, Inc.

import XCTest
@testable import AppDNASDK

final class OnboardingSignInTests: XCTestCase {

    private var savedOpener: ((URL) -> Void)!
    private var savedSchemes: Set<String> = []
    private var opened: [String] = []

    override func setUp() {
        super.setUp()
        savedOpener = URLSafety.opener
        savedSchemes = URLSafety.hostSchemes
        URLSafety.hostSchemes = savedSchemes.union(["exampleapp"])
        URLSafety.opener = { [unowned self] url in self.opened.append(url.absoluteString) }
        PendingCompletionRoute.shared.clear()
    }

    override func tearDown() {
        URLSafety.opener = savedOpener
        URLSafety.hostSchemes = savedSchemes
        PendingCompletionRoute.shared.clear()
        SessionDataStore.shared.clearAll()
        super.tearDown()
    }

    private func flow() throws -> OnboardingFlowConfig {
        let json = #"""
        {"id":"sign_in_flow","name":"Sign in","version":1,"steps":[
          {"id":"sign_in","type":"custom","config":{"content_blocks":[
            {"id":"email","type":"input_email","field_id":"email","field_required":true},
            {"id":"password","type":"input_password","field_id":"password","field_required":true},
            {"id":"row","type":"row","children":[
              {"id":"code","type":"otp_input","field_id":"code"}]},
            {"id":"btn_sign_in","type":"button","text":"Sign in","action":"login","auth_success_link":"exampleapp://home"},
            {"id":"btn_forgot","type":"button","text":"Forgot password?","action":"reset_password","action_value":"forgot"}]}},
          {"id":"profile","type":"custom","config":{"content_blocks":[
            {"id":"nickname","type":"input_text","field_id":"nickname"},
            {"id":"contact","type":"input_email","field_id":"contact"}]}},
          {"id":"forgot","type":"custom","config":{"content_blocks":[
            {"id":"forgot_email","type":"input_email","field_id":"forgot_email"},
            {"id":"btn_send","type":"button","text":"Send","action":"reset_password"}]}}]}
        """#
        return try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
    }

    /// The whole completion path the flow host runs: the machine's outcome → `PendingCompletionRoute` →
    /// `OnboardingCompletion.complete` → `URLSafety.open` → the system opener (`UIApplication.open`, swapped here).
    /// A custom scheme therefore never reaches `InAppBrowser` (SFSafariViewController crashes on one, #2758).
    private func completeAndOpen(_ result: StepAdvanceResult, pressed: String?, action: String?) throws -> OnboardingAdvance.Outcome {
        let flow = try flow()
        let outcome = OnboardingAdvance.apply(
            result: result, flow: flow, currentIndex: 0, responses: [:], pressedButtonId: pressed, authAction: action
        )
        guard case .completeFlow(let responses) = outcome.navigation else {
            XCTFail("expected .completeFlow, got \(outcome.navigation)")
            return outcome
        }
        if let link = outcome.completionLink { PendingCompletionRoute.shared.record(link) }
        OnboardingCompletion.complete(
            flowId: flow.id, totalSteps: flow.steps.count, durationMs: 0, responses: responses,
            track: { _, _ in }, delegate: nil
        )
        return outcome
    }

    func testCompleteEndsTheFlowAndOpensTheAuthoredLinkThroughTheSystemOpener() throws {
        let outcome = try completeAndOpen(.complete, pressed: "btn_sign_in", action: "login")
        XCTAssertTrue(outcome.navigation.completesStep)
        XCTAssertEqual(opened, ["exampleapp://home"])
    }

    func testTheHostsLinkWinsOverTheAuthoredOne() throws {
        _ = try completeAndOpen(.completeWithDeepLink(url: "exampleapp://settings"), pressed: "btn_sign_in", action: "login")
        XCTAssertEqual(opened, ["exampleapp://settings"])
    }

    func testABlankHostLinkFallsBackToTheAuthoredOne() throws {
        _ = try completeAndOpen(.completeWithDeepLink(url: "  "), pressed: "btn_sign_in", action: "login")
        XCTAssertEqual(opened, ["exampleapp://home"])
    }

    /// Without a recorded press the authored link is still found: exactly one `login` button carries one.
    func testTheAuthoredLinkIsFoundByActionWhenNoPressWasRecorded() throws {
        _ = try completeAndOpen(.complete, pressed: nil, action: "login")
        XCTAssertEqual(opened, ["exampleapp://home"])
    }

    /// RED CONTROL: a `block` is not a completion: nothing is recorded and nothing opens.
    func testABlockOpensNothing() throws {
        let outcome = OnboardingAdvance.apply(
            result: .block(message: "nope"), flow: try flow(), currentIndex: 0, responses: [:],
            pressedButtonId: "btn_sign_in", authAction: "login"
        )
        XCTAssertFalse(outcome.navigation.completesStep)
        XCTAssertNil(outcome.completionLink)
    }

    func testNamingIsPinned() {
        XCTAssertEqual(StepAdvanceResultNaming.name(.complete), "complete")
        XCTAssertEqual(StepAdvanceResultNaming.name(.completeWithDeepLink(url: "x")), "complete_with_deep_link")
    }

    func testAWebhookCanComplete() {
        let withLink = WebhookResponseParser.parse(Data(#"{"action":"complete","deep_link":"exampleapp://home"}"#.utf8), errorText: nil)
        guard case .completeWithDeepLink(let url) = withLink else { return XCTFail("got \(withLink)") }
        XCTAssertEqual(url, "exampleapp://home")
        let bare = WebhookResponseParser.parse(Data(#"{"action":"complete"}"#.utf8), errorText: nil)
        guard case .complete = bare else { return XCTFail("got \(bare)") }
    }

    func testBridgeRepliesDecode() {
        XCTAssertTrue(StepAdvanceResult.isExplicitBridgeDecision(["type": "complete"]))
        XCTAssertTrue(StepAdvanceResult.isExplicitBridgeDecision(["type": "completeWithDeepLink", "url": "exampleapp://home"]))
        XCTAssertFalse(StepAdvanceResult.isExplicitBridgeDecision(["type": "completed"]))
        guard case .completeWithDeepLink(let url)? = StepAdvanceResult.bridgeCompletion(reply: ["type": "completeWithDeepLink", "url": "exampleapp://home"]) else {
            return XCTFail("completeWithDeepLink did not decode")
        }
        XCTAssertEqual(url, "exampleapp://home")
        guard case .complete? = StepAdvanceResult.bridgeCompletion(reply: ["type": "completeWithDeepLink"]) else {
            return XCTFail("a completeWithDeepLink without a url is complete")
        }
    }

    /// "Redact on auth steps": the password, a one-time code nested in a row, and the email are dropped on the sign-in step; on a
    /// step with no auth action the email is kept. RED CONTROL: the profile step proves the redactor does not drop
    /// every email.
    func testRedactOnAuthSteps() throws {
        let flow = try flow()
        let signIn = flow.steps[0], profile = flow.steps[1], forgot = flow.steps[2]
        XCTAssertTrue(AuthSecretRedactor.isAuthStep(signIn))
        XCTAssertTrue(AuthSecretRedactor.isAuthStep(forgot))
        XCTAssertFalse(AuthSecretRedactor.isAuthStep(profile))
        let raw: [String: Any] = ["email": "user@example.com", "password": "pw-example", "code": "123456", "action": "login"]
        XCTAssertEqual(AuthSecretRedactor.redact(raw, in: signIn)?.keys.sorted(), ["action"])
        let profileRaw: [String: Any] = ["nickname": "sam", "contact": "user@example.com"]
        XCTAssertEqual(AuthSecretRedactor.redact(profileRaw, in: profile)?.keys.sorted(), ["contact", "nickname"])
    }

    func testForgotPasswordOpensItsStep() throws {
        let flow = try flow()
        XCTAssertEqual(ForgotPasswordStep.target(actionValue: " forgot "), "forgot")
        XCTAssertNil(ForgotPasswordStep.target(actionValue: "  "))
        XCTAssertEqual(ForgotPasswordStep.targetIndex([ForgotPasswordStep.key: "forgot"], flow: flow, currentIndex: 0), 2)
        XCTAssertNil(ForgotPasswordStep.targetIndex([ForgotPasswordStep.key: "sign_in"], flow: flow, currentIndex: 0))
        XCTAssertNil(ForgotPasswordStep.targetIndex([ForgotPasswordStep.key: "nope"], flow: flow, currentIndex: 0))
    }

    /// A reset does not require the password: the gate the `reset_password` press runs drops secret blocks.
    func testTheResetGateIgnoresSecretFields() throws {
        let blocks = try flow().steps[0].config.content_blocks ?? []
        let full = RequiredFieldGate.evaluate(blocks: blocks, inputValues: ["email": "user@example.com"])
        XCTAssertFalse(full.canAdvance, "RED CONTROL: the sign-in gate itself needs the password")
        let reset = RequiredFieldGate.evaluate(blocks: AuthSecretRedactor.withoutSecretBlocks(blocks), inputValues: ["email": "user@example.com"])
        XCTAssertTrue(reset.canAdvance)
    }

    func testAnAuthPressIsRecordedForRules() {
        XCTAssertTrue(OnboardingPressedButton.advances(action: "login"))
        XCTAssertTrue(OnboardingPressedButton.advances(action: "reset_password"))
        XCTAssertFalse(OnboardingPressedButton.advances(action: "link"))
    }
}
