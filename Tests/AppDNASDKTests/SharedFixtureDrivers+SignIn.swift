// SharedFixtureDrivers+SignIn.swift
//
// iOS drivers for the SPEC-564 sign-in fixture kinds. Dispatched from `driveMapFixtures`.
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
}
