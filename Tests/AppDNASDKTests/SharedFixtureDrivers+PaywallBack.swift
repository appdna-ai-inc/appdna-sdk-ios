// SharedFixtureDrivers+PaywallBack.swift
//
// iOS driver for `tap_paywall_back`: the paywall's separate Back button (`dismiss.back`).
//
//   presented_by: host        `setup.config.paywall` parsed by the per-item paywall parser, presented by the REAL
//                             `PaywallManager.present` with a recording host delegate; Back tapped through the
//                             presented `PaywallRenderer.tapBack()` — the exact action the Back button runs.
//   presented_by: onboarding  `setup.config.flow` decoded as the SDK decodes a flow and advanced from
//                             `action.from_step_id` by the REAL `OnboardingAdvance.advance`, which must hand back the
//                             paywall_trigger node. The paywall is then presented by the REAL manager with the SDK's
//                             own `OnboardingPaywallBridge` as its delegate; the bridge's routing closures record
//                             which outcome it chose. The host's global delegate (`AppDNA.paywall.delegate`) hears
//                             the bridge's forwarding.
//
// Only paywall_* events and the Back / Dismissed delegate calls are part of this contract.
//
// © 2026 AppDNA AI, Inc.

import Foundation
import SwiftUI
import UIKit
import XCTest
@testable import AppDNASDK

extension SharedFixtureTests {

    /// Records the two callbacks a Back tap produces, in order.
    final class PaywallBackSpy: AppDNAPaywallDelegate {
        private weak var harness: Harness?
        init(harness: Harness) { self.harness = harness }
        func onPaywallBack(paywallId: String) {
            harness?.recordDelegate("onPaywallBack", ["paywallId": paywallId])
        }
        func onPaywallDismissed(paywallId: String) {
            harness?.recordDelegate("onPaywallDismissed", ["paywallId": paywallId])
        }
    }

    /// Returns `true` when this file owns `fixture.action.kind` (and drove it).
    @MainActor
    func drivePaywallBackFixtures(_ f: Fixture, _ h: Harness) async -> Bool {
        guard f.action.kind == "tap_paywall_back" else { return false }
        await runTapPaywallBack(f, h)
        return true
    }

    @MainActor
    private func runTapPaywallBack(_ f: Fixture, _ h: Harness) async {
        let action = f.action.raw
        guard let id = action["paywall_id"]?.stringValue,
              let doc = f.setup.config?.objectValue?["paywall"]?.foundation as? [String: Any] else {
            return XCTFail("[\(f.id)] tap_paywall_back needs action.paywall_id and setup.config.paywall")
        }
        let start = h.events.count
        let cache = ConfigCache(ttl: 3600, suiteName: "ai.appdna.sdk.fixture.\(UUID().uuidString)")
        let rcm = RemoteConfigManager(firestorePath: nil, configCache: cache, configTTL: 3600)
        rcm._applyIndexedItemForTesting(indexPath: "paywall_index", id: id, data: doc)
        let manager = PaywallManager(
            remoteConfigManager: rcm,
            billingBridge: ContentStampSucceedingBridge(isConsumable: false),
            billingPolicy: BillingOwnership.policy(for: .storeKit2, bridgeLinked: true),
            eventTracker: h.tracker
        )
        let spy = PaywallBackSpy(harness: h)
        let delegate: AppDNAPaywallDelegate
        var route: String?
        var historyAfter: [String] = []

        switch action["presented_by"]?.stringValue ?? "host" {
        case "onboarding":
            guard let flowDoc = f.setup.config?.objectValue?["flow"]?.foundation,
                  let data = try? JSONSerialization.data(withJSONObject: flowDoc),
                  let flow = try? JSONDecoder().decode(OnboardingFlowConfig.self, from: data) else {
                return XCTFail("[\(f.id)] setup.config.flow is not a decodable onboarding flow")
            }
            let from = action["from_step_id"]?.stringValue ?? ""
            guard let index = flow.steps.firstIndex(where: { $0.id == from }) else {
                return XCTFail("[\(f.id)] the flow has no step '\(from)'")
            }
            let historyBefore = (action["history_before"]?.arrayValue ?? []).compactMap(\.stringValue)
            // The REAL advance: the step's rule must hand the paywall_trigger node back to the renderer.
            let outcome = OnboardingAdvance.advance(
                flow: flow, currentIndex: index, responses: [:], previousStepId: historyBefore.last
            )
            guard case .presentPaywallTrigger(let nodeId) = outcome.navigation else {
                return XCTFail("[\(f.id)] advancing '\(from)' did not present a paywall_trigger: \(outcome.navigation)")
            }
            h.state["advance_presented_paywall_trigger"] = nodeId
            // iOS pushes history only when it navigates to a STEP (`navigate(to:)`); presenting a paywall
            // pushes nothing, so the flow's history while the paywall is up is the history before it.
            historyAfter = historyBefore
            let trigger = (flowDoc as? [String: Any]).flatMap { ($0["graph_nodes"] as? [String: Any])?[nodeId] as? [String: Any] }
            // graph_nodes entries are flat, as published: `{type, paywall_id, on_dismiss_target, ...}`.
            let triggerData = trigger
            AppDNA.paywall.setDelegate(spy)
            delegate = OnboardingPaywallBridge(
                onPurchased: { route = triggerData?["on_success_target"] as? String },
                onFailed: { route = triggerData?["on_fail_target"] as? String ?? "stay" },
                onDismissedWithoutPurchase: { route = triggerData?["on_dismiss_target"] as? String },
                // What the renderer passes: nothing to navigate, the step never left the screen.
                onBack: { route = "returned_to_step" }
            )
            h.state["current_step_id"] = from
        default:
            delegate = spy
        }

        let presenter = ContentStampCapturingController()
        manager.present(id: id, from: presenter, context: PaywallContext(placement: "fixture"), delegate: delegate)
        let deadline = Date().addingTimeInterval(6)
        while !h.events[start...].contains(where: { $0.event_name == "paywall_view" }) && Date() < deadline {
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        // The paywall is drawn inside the appearance resolver (the dark variant in dark mode); this harness runs light.
        guard let wrapper = (presenter.captured as? UIHostingController<PresentedSurface<PaywallAppearanceResolved<PaywallRenderer>>>)?.rootView.content() else {
            AppDNA.paywall.setDelegate(nil)
            return XCTFail("[\(f.id)] paywall '\(id)' was not presented")
        }
        let paywall = wrapper.content(wrapper.config)
        // Back is authored and on: the renderer's own resolution of `dismiss.back`.
        XCTAssertEqual(paywall.config.dismiss?.back?.isEnabled, true, "[\(f.id)] dismiss.back is not enabled")

        paywall.tapBack()
        // The bridge forwards on the main queue; let both forwards land.
        for _ in 0..<4 { await SharedFixtureTests.drainMainQueue() }

        if action["presented_by"]?.stringValue == "onboarding" {
            h.state["onboarding_route"] = SharedFixtureTests.orNull(route)
            h.state["back_arrow_target"] = SharedFixtureTests.orNull(historyAfter.last)
        } else {
            h.state["paywall_dismissed"] = h.delegateCalls.contains { $0.name == "onPaywallDismissed" }
        }
        // Only the paywall's own events are part of this contract.
        let kept = h.events[start...].filter { $0.event_name.hasPrefix("paywall_") }
        h.events = Array(h.events[..<start]) + kept
        AppDNA.paywall.setDelegate(nil)
        withExtendedLifetime(manager) {}
        withExtendedLifetime(delegate) {}
    }
}
