// SharedFixtureDrivers+SignIn.swift
//
// iOS drivers for the sign-in fixture kinds. Dispatched from `driveMapFixtures`.
//
//   auth_step_redaction     REAL: `AuthSecretRedactor.isAuthStep` / `redact(_:in:)`, the one map every sink but the
//                           host's `onBeforeStepAdvance` receives (responses, selection_data, the step webhook).
//   forgot_password_target  REAL: `ForgotPasswordStep.target(actionValue:)` → `targetIndex(_:flow:currentIndex:)`,
//                           the two calls the renderer and the flow host make for a `reset_password` press.
//
// © 2026 AppDNA AI, Inc.

import Foundation
import XCTest
@testable import AppDNASDK

extension SharedFixtureTests {

    func runAuthStepRedaction(_ f: Fixture, _ h: Harness) {
        guard let flow = onboardingFlow(f), let cases = f.action.raw["cases"]?.arrayValue else {
            return XCTFail("[\(f.id)] auth_step_redaction needs setup.config steps and action.cases")
        }
        var authSteps: [Any] = []
        var redacted: [Any] = []
        for c in cases {
            let o = c.objectValue ?? [:]
            let stepId = o["step_id"]?.stringValue ?? ""
            guard let step = flow.steps.first(where: { $0.id == stepId }) else {
                return XCTFail("[\(f.id)] no step '\(stepId)'")
            }
            let data = (o["data"]?.objectValue ?? [:]).mapValues { $0.foundation }
            authSteps.append(AuthSecretRedactor.isAuthStep(step))
            redacted.append(AuthSecretRedactor.redact(data, in: step) ?? [:])
        }
        h.state["auth_steps"] = authSteps
        h.state["redacted"] = redacted
    }

    /// REAL `SignInTestMode`: the refusals and the answers, plus the real settings decode.
    /// REAL `AuthActionPolicy.refusedWithoutDelegate`, the flow host's no-delegate gate.
    func runNoDelegateRefusal(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            return XCTFail("[\(f.id)] no_delegate_refusal needs action.cases")
        }
        h.state["refused"] = cases.map { c -> Any in
            let o = c.objectValue ?? [:]
            return AuthActionPolicy.refusedWithoutDelegate(
                action: o["action"]?.foundation as? String ?? "",
                provider: o["provider"]?.foundation as? String,
                stepHasWebhook: o["step_has_webhook"]?.foundation as? Bool ?? false
            )
        }
    }

    func runSignInTestMode(_ f: Fixture, _ h: Harness) {
        guard let flow = onboardingFlow(f), let cases = f.action.raw["cases"]?.arrayValue,
              let presses = f.action.raw["presses"]?.arrayValue else {
            return XCTFail("[\(f.id)] sign_in_test_mode needs setup.config, action.cases and action.presses")
        }
        // The setting lives in the flow's `settings`, which `onboardingFlow` does not carry: decode it with the SDK's own
        // `OnboardingSettings` decoder.
        let settings = (f.setup.config?.objectValue?["settings"]?.foundation)
            .flatMap { try? JSONSerialization.data(withJSONObject: $0) }
            .flatMap { try? JSONDecoder().decode(OnboardingSettings.self, from: $0) }
        h.state["parsed"] = settings?.sign_in_test_mode ?? NSNull()
        h.state["active"] = cases.map { c -> Any in
            let o = c.objectValue ?? [:]
            return SignInTestMode.isActive(setting: o["setting"]?.foundation as? Bool,
                                           environment: o["environment"]?.stringValue == "sandbox" ? .sandbox : .production,
                                           apiKey: o["api_key"]?.stringValue)
        }
        h.state["answers"] = presses.map { c -> Any in
            let o = c.objectValue ?? [:]
            let a = o["action"]?.stringValue ?? ""
            guard SignInTestMode.actions.contains(a) else { return "not_answered" }
            if SignInTestMode.ignores(action: a, provider: o["provider"]?.stringValue) { return "ignored" }
            return StepAdvanceResultNaming.name(SignInTestMode.answer(step: flow.steps.first, pressedButtonId: o["button"]?.stringValue, action: a))
        }
    }

    /// REAL `StepAutoAdvance.delaySeconds(for:)` / `tapAnywhereAdvances`, the flow host's two questions.
    func runStepSelfAdvance(_ f: Fixture, _ h: Harness) {
        guard let flow = onboardingFlow(f), let cases = f.action.raw["cases"]?.arrayValue else {
            return XCTFail("[\(f.id)] step_self_advance needs setup.config steps and action.cases")
        }
        var delays: [Any] = [], taps: [Any] = []
        for c in cases {
            let id = c.objectValue?["step_id"]?.stringValue ?? ""
            guard let step = flow.steps.first(where: { $0.id == id }) else { return XCTFail("[\(f.id)] no step '\(id)'") }
            if let d = StepAutoAdvance.delaySeconds(for: step) { delays.append(d) } else { delays.append(NSNull()) }
            taps.append(StepAutoAdvance.tapAnywhereAdvances(step))
        }
        h.state["delays"] = delays
        h.state["taps"] = taps
    }

    /// REAL `AuthAdvanceGuard`: the delegate protocol's own default answer is the `unhandled` case.
    func runAuthUnhandledDecision(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            return XCTFail("[\(f.id)] auth_unhandled_decision needs action.cases")
        }
        final class SilentHost: AppDNAOnboardingDelegate {}
        let host = SilentHost()
        var silent: StepAdvanceResult?
        let done = expectation(description: "default answer")
        Task {
            silent = await host.onBeforeStepAdvance(flowId: "f", fromStepId: "s", stepIndex: 0, stepType: "custom", responses: [:], stepData: nil)
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
        h.state["results"] = cases.map { c -> Any in
            let o = c.objectValue ?? [:]
            let answer: StepAdvanceResult
            switch o["answer"]?.stringValue {
            case "unhandled": answer = silent ?? .proceed
            case "proceed": answer = .proceed
            case "block": answer = .block(message: "no")
            case "complete": answer = .complete
            default: XCTFail("[\(f.id)] unknown answer"); answer = .proceed
            }
            return StepAdvanceResultNaming.name(AuthAdvanceGuard.resolve(answer, action: o["action"]?.stringValue))
        }
    }

    func runForgotPasswordTarget(_ f: Fixture, _ h: Harness) {
        guard let flow = onboardingFlow(f), let cases = f.action.raw["cases"]?.arrayValue else {
            return XCTFail("[\(f.id)] forgot_password_target needs setup.config steps and action.cases")
        }
        let stepId = f.action.raw["step_id"]?.stringValue ?? ""
        let currentIndex = max(flow.steps.firstIndex(where: { $0.id == stepId }) ?? 0, 0)
        h.state["target_step_ids"] = cases.map { c -> Any in
            let value = c.objectValue?["action_value"]?.stringValue
            guard let target = ForgotPasswordStep.target(actionValue: value) else { return NSNull() }
            let submitted: [String: Any] = ["action": "reset_password", ForgotPasswordStep.key: target]
            guard let index = ForgotPasswordStep.targetIndex(submitted, flow: flow, currentIndex: currentIndex) else {
                return NSNull()
            }
            return flow.steps[index].id
        }
    }

    /// SPEC-571 — REAL: `SignInRequest.submission` (what the renderer hands up) → `isRequest` → `decide`, the calls the
    /// flow host makes for a `sign_in` press, with the host's answer and the delegate's presence scripted per case.
    func runSignInDecision(_ f: Fixture, _ h: Harness) {
        guard let flow = onboardingFlow(f), let cases = f.action.raw["cases"]?.arrayValue else {
            return XCTFail("[\(f.id)] sign_in_decision needs setup.config steps and action.cases")
        }
        let stepId = f.action.raw["step_id"]?.stringValue ?? ""
        guard let currentIndex = flow.steps.firstIndex(where: { $0.id == stepId }) else {
            return XCTFail("[\(f.id)] no step '\(stepId)'")
        }
        var outcomes: [Any] = []
        var targets: [Any] = []
        for c in cases {
            let o = c.objectValue ?? [:]
            let submitted = SignInRequest.submission(actionValue: o["action_value"]?.stringValue, blockId: "btn_have_account")
            XCTAssertTrue(SignInRequest.isRequest(submitted), "[\(f.id)] a sign_in submission must be recognised")
            let outcome = SignInRequest.decide(
                hostHandled: o["host_handled"]?.boolValue ?? false,
                hasDelegate: o["has_delegate"]?.boolValue ?? false,
                actionValue: submitted[SignInRequest.targetKey] as? String,
                flow: flow,
                currentIndex: currentIndex
            )
            outcomes.append(outcome.name)
            if case .step(let index) = outcome { targets.append(flow.steps[index].id) } else { targets.append(NSNull()) }
        }
        h.state["outcomes"] = outcomes
        h.state["target_step_ids"] = targets
    }

    /// SPEC-571 — REAL: `SignInRequest.decodeBridgeReply`, the one decoder the Flutter and RN bridges call.
    func runDecodeSignInReply(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            return XCTFail("[\(f.id)] decode_sign_in_reply needs action.cases")
        }
        h.state["results"] = cases.map { c -> Any in
            SignInRequest.decodeBridgeReply(c.objectValue?["reply"]?.foundation)
        }
    }
}
