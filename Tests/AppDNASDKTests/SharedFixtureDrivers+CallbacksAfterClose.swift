// SharedFixtureDrivers+CallbacksAfterClose.swift
//
// iOS driver for `callbacks_after_surface_closed`: `onMessageAction` and `onOnboardingCompleted` reach the host only
// once the SDK's own screen is gone. Driven through the REAL `MessageManager` (a config message parsed by the real
// `RemoteConfigManager`, its CTA tapped through the renderer's own `onCTATap`) and the REAL `OnboardingCompletion`.
// Only the screen's close is replaced: the runner holds it open, logs when it is asked for, then lets it finish.
//
// © 2026 AppDNA AI, Inc.

import Foundation
import UIKit
import XCTest
@testable import AppDNASDK

/// Records each host callback, in order, into a shared log.
final class CallbackOrderRecorder: AppDNAInAppMessageDelegate, AppDNAOnboardingDelegate {
    var log: [String] = []
    func onMessageShown(messageId: String, trigger: String) {}
    func onMessageAction(messageId: String, action: String, data: [String: Any]?) { log.append("onMessageAction:\(messageId):\(action)") }
    func onMessageDismissed(messageId: String) { log.append("onMessageDismissed:\(messageId)") }
    func shouldShowMessage(messageId: String) -> Bool { true }
    func onOnboardingStarted(flowId: String) {}
    func onOnboardingStepChanged(flowId: String, stepId: String, stepIndex: Int, totalSteps: Int) {}
    func onOnboardingCompleted(flowId: String, responses: [String: Any]) {
        log.append("onOnboardingCompleted:\(flowId):\(responses.keys.sorted().joined(separator: ","))")
    }
    func onOnboardingDismissed(flowId: String, atStep: Int) {}
}

extension SharedFixtureTests {

    /// One case of `callbacks_after_surface_closed`: the ordered log it produced, or nil on an unknown case.
    @MainActor
    static func runCallbacksAfterCloseCase(_ name: String, action: [String: AnyJSON], tracker: EventTracker) async -> [String]? {
        let rec = CallbackOrderRecorder()
        var finishClose: (() -> Void)?
        switch name {
        case "message_cta":
            guard let raw = action["messages"]?.foundation as? [String: Any],
                  let event = action["trigger_event"]?.stringValue else { return nil }
            let messages = raw.compactMapValues { $0 as? [String: Any] }
            let cache = ConfigCache(ttl: 3600, suiteName: "ai.appdna.sdk.fixture.cb.\(UUID().uuidString)")
            let remote = RemoteConfigManager(firestorePath: nil, configCache: cache, configTTL: 3600)
            for (id, data) in messages {
                UserDefaults.standard.removeObject(forKey: "ai.appdna.sdk.msg_freq.\(id).shown")
                UserDefaults.standard.removeObject(forKey: "ai.appdna.sdk.msg_freq.\(id).count")
                remote._parseMessageDocForTesting(id: id, data: data)
            }
            let host = UIViewController()
            // Its own tracker: this fixture pins the ORDER of host callbacks, not the analytics (its `events` is empty;
            // `in_app_message_shown` / `_clicked` are pinned by the message fixtures).
            let ownTracker = EventTracker(identityManager: IdentityManager(keychainStore: KeychainStore(service: "ai.appdna.sdk.test.\(UUID().uuidString)")))
            let manager = MessageManager(
                remoteConfigManager: remote, eventTracker: ownTracker,
                surface: MessageSurface(
                    host: { host },
                    show: { _, _, _ in },
                    close: { _, done in rec.log.append("close_requested"); finishClose = done },
                    observeActivation: { _ in {} }
                )
            )
            let previous = AppDNA.inAppMessages.delegate
            AppDNA.inAppMessages.delegate = rec
            defer { AppDNA.inAppMessages.delegate = previous }
            manager.onEvent(eventName: event, properties: nil)
            await drainMainQueue()
            manager.tapCTAOnScreenForTesting()
            await drainMainQueue(); await drainMainQueue()
            guard let done = finishClose else { return rec.log + ["no_close_requested"] }
            rec.log.append("surface_closed"); done()
            await drainMainQueue(); await drainMainQueue()
            return rec.log
        case "onboarding_complete":
            guard let flowId = action["flow_id"]?.stringValue,
                  let responses = action["responses"]?.foundation as? [String: Any] else { return nil }
            OnboardingCompletion.complete(
                flowId: flowId, totalSteps: 1, durationMs: 0, responses: responses,
                track: { name, _ in rec.log.append("event:\(name)") },
                delegate: rec,
                afterClose: { block in rec.log.append("close_requested"); finishClose = block }
            )
            await drainMainQueue()
            guard let done = finishClose else { return rec.log + ["no_close_requested"] }
            rec.log.append("surface_closed"); done()
            await drainMainQueue()
            return rec.log
        default:
            return nil
        }
    }

    @MainActor
    func runCallbacksAfterSurfaceClosed(_ f: Fixture, _ h: Harness) async {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            return XCTFail("[\(f.id)] callbacks_after_surface_closed needs action.cases")
        }
        var results: [Any] = []
        for c in cases {
            guard let name = c.objectValue?["name"]?.stringValue,
                  let log = await Self.runCallbacksAfterCloseCase(name, action: f.action.raw, tracker: h.tracker) else {
                return XCTFail("[\(f.id)] unknown case \(c)")
            }
            results.append(log)
        }
        h.state["results"] = results
    }
}
