import Foundation
import UIKit
import SwiftUI

/// Manages onboarding flow presentation, state, and event tracking.
final class OnboardingFlowManager {
    private let remoteConfigManager: RemoteConfigManager
    private let eventTracker: EventTracker
    /// Consulted at present-time for a running onboarding
    /// experiment targeting the resolved flow.
    private let experimentManager: ExperimentManager?

    init(
        remoteConfigManager: RemoteConfigManager,
        eventTracker: EventTracker,
        experimentManager: ExperimentManager? = nil
    ) {
        self.remoteConfigManager = remoteConfigManager
        self.eventTracker = eventTracker
        self.experimentManager = experimentManager
    }

    /// Present an onboarding flow. Returns false if config is unavailable.
    @discardableResult
    func present(
        flowId: String?,
        from viewController: UIViewController,
        delegate: AppDNAOnboardingDelegate?
    ) -> Bool {
        // Resolve flow config
        guard let activeFlow = resolveFlow(flowId: flowId) else {
            /*
             * DO NOT ASSERT A FACT THIS HAS NOT CHECKED.
             *
             * "Onboarding flow not found" while the SDK is still configuring is wrong: at that
             * moment nothing has been looked up, because no config has loaded. The old line sent
             * integrators to their flow id and their console — the one place the problem is not.
             * Both answers returned `false`, so a host could not tell them apart either; see
             * `AppDNA.isReady`, which is the question to ask before retrying.
             */
            if AppDNA.isReady {
                Log.warning("Onboarding flow not found — flowId: \(flowId ?? "active")")
            } else {
                Log.warning(
                    "Onboarding flow \(flowId ?? "active") was NOT looked up: the SDK is still "
                        + "configuring. This is not a missing flow — wait for AppDNA.onReady() (or "
                        + "check AppDNA.isReady) and present again."
                )
            }
            return false
        }

        // Experiment-aware presentation. A running onboarding
        // experiment targeting this flow + a treatment bucket → render the
        // treatment payload flow; otherwise the active flow (cohort isolation).
        var flow = activeFlow
        if let experimentManager,
           case let .renderTreatment(_, _, payload) = experimentManager.resolveSurfacePresentation(surfaceType: "onboarding_flow", entityId: activeFlow.id),
           let treatment = remoteConfigManager.decodeOnboardingPayload(payload) {
            Log.info("Onboarding flow \(activeFlow.id) rendering experiment treatment variant")
            flow = treatment
        }

        // Drop any after-onboarding destination left over from a flow the user ABANDONED. Without
        // this the SDK would open it when the NEXT flow completed, and the app would navigate
        // somewhere the user never asked to go.
        PendingCompletionRoute.shared.clear()
        OnboardingPressedButton.shared.clear()

        // The content on screen, from the SERVED flow: an experiment treatment is told
        // apart by `context.experiment_exposures`, not by these keys (D6).
        let contentStamp = ContentStamp.props(for: activeFlow)

        // Track flow started
        eventTracker.track(event: "onboarding_flow_started", properties: ContentStamp.stamped([
            "flow_id": flow.id,
            "flow_version": flow.version as Any,
        ], contentStamp))
        // Notify the host app — the protocol declared this hook but no
        // call site existed. Customers implementing the delegate would
        // never see `onOnboardingStarted` fire even though the other
        // three lifecycle methods worked.
        delegate?.onOnboardingStarted(flowId: flow.id)

        // Kick off image prefetch for the first step immediately — by the time
        // the hosting controller's view appears a few hundred ms later, the
        // URL cache is warm and the background image renders synchronously
        // with no placeholder flash.
        if let firstStep = flow.steps.first {
            let urls = OnboardingFlowHost.collectImageURLs(from: firstStep)
            if !urls.isEmpty {
                ImagePreloader.prefetch(urls: urls, timeout: 3.0) { }
            }
        }

        let startTime = Date()

        // Before anything draws: an answer already held (a resumed flow, a default) labels from this.
        SelectedOptionStore.shared.setFlowOptions(flow)

        // Build the SwiftUI view with state
        // The flow for the device appearance (its dark variant in dark mode), re-resolved when it changes. The host is
        // built inside a closure now, so the tracker is captured as a value rather than through self.
        let tracker = eventTracker
        let rendererView = OnboardingAppearanceResolved(flow: flow) { appearanceFlow in OnboardingFlowHost(
            flow: appearanceFlow,
            delegate: delegate,
            eventTracker: tracker,
            contentStamp: contentStamp,
            onStepViewed: { [weak self] stepId, stepIndex in
                self?.eventTracker.track(event: "onboarding_step_viewed", properties: ContentStamp.stamped([
                    "flow_id": flow.id,
                    "step_id": stepId,
                    "step_index": stepIndex,
                    "step_type": flow.steps[stepIndex].type.rawValue,
                ], contentStamp))
                delegate?.onOnboardingStepChanged(flowId: flow.id, stepId: stepId, stepIndex: stepIndex, totalSteps: flow.steps.count)
            },
            onStepCompleted: { [weak self] stepId, stepIndex, data in
                self?.eventTracker.track(event: "onboarding_step_completed", properties: ContentStamp.stamped([
                    "flow_id": flow.id,
                    "step_id": stepId,
                    "step_index": stepIndex,
                    "selection_data": data ?? [:],
                ], contentStamp))
                // Step completion tracked via event above
            },
            onStepSkipped: { [weak self] stepId, stepIndex in
                self?.eventTracker.track(event: "onboarding_step_skipped", properties: ContentStamp.stamped([
                    "flow_id": flow.id,
                    "step_id": stepId,
                    "step_index": stepIndex,
                ], contentStamp))
                // Step skip tracked via event above
            },
            onFlowCompleted: { [weak self] responses in
                let durationMs = Int(Date().timeIntervalSince(startTime) * 1000)
                // The completion contract (event name, props, track → persist → delegate
                // ordering) lives in `OnboardingCompletion` so it is reachable — and provable —
                // without a UIViewController. This closure used to BE the contract, which meant the
                // funnel's denominator had no test seam at all.
                OnboardingCompletion.complete(
                    flowId: flow.id,
                    totalSteps: flow.steps.count,
                    durationMs: durationMs,
                    responses: responses,
                    track: { name, props in self?.eventTracker.track(event: name, properties: props) },
                    delegate: delegate,
                    contentStamp: contentStamp,
                    // The delegate hears of the completion once the flow is off the screen.
                    afterClose: Self.afterDismissal(of: viewController)
                )
            },
            onFlowDismissed: { [weak self] lastStepId, lastStepIndex in
                self?.eventTracker.track(event: "onboarding_flow_dismissed", properties: ContentStamp.stamped([
                    "flow_id": flow.id,
                    "last_step_id": lastStepId,
                    "last_step_index": lastStepIndex,
                ], contentStamp))
                delegate?.onOnboardingDismissed(flowId: flow.id, atStep: lastStepIndex)
                viewController.dismiss(animated: true)
            },
            // a `sign_in` press ends the flow. The exit is counted as a dismissal with `reason: sign_in`;
            // the host hears `onOnboardingDismissed` only when it did not take the user to its own sign-in.
            onSignInExit: { [weak self] lastStepId, lastStepIndex, hostTookIt in
                self?.eventTracker.track(event: "onboarding_flow_dismissed", properties: ContentStamp.stamped([
                    "flow_id": flow.id,
                    "last_step_id": lastStepId,
                    "last_step_index": lastStepIndex,
                    "reason": SignInRequest.dismissReason,
                ], contentStamp))
                if !hostTookIt { delegate?.onOnboardingDismissed(flowId: flow.id, atStep: lastStepIndex) }
                viewController.dismiss(animated: true)
            }
        ) }

        let hostingController = UIHostingController(rootView: rendererView)
        hostingController.modalPresentationStyle = UIModalPresentationStyle.fullScreen
        viewController.present(hostingController, animated: true)
        return true
    }

    /// What `OnboardingCompletion` waits on: the flow presented from `presenter` is dismissed, then `notify` runs, so
    /// the host hears of the completion with its own screen on top. With nothing presented there is no dismissal to
    /// wait for (and UIKit's completion is not a promise there): the call is made as before and `notify` runs at once.
    static func afterDismissal(of presenter: UIViewController) -> (@escaping () -> Void) -> Void {
        { notify in
            // SPEC-561: through `SurfaceClosing`, so any other link that arrives during the dismissal (a push tapped
            // during the animation) also waits until the flow is gone, and an interrupted dismissal cannot hold
            // `notify` for ever (its 2 s limit).
            SurfaceClosing.close({ done in
                let shown = presenter.presentedViewController
                if let shown, !shown.isBeingDismissed {
                    presenter.dismiss(animated: true, completion: done)
                } else if let inFlight = shown?.transitionCoordinator {
                    // Already closing (the host did it): wait for the dismissal in flight.
                    inFlight.animate(alongsideTransition: nil) { _ in done() }
                } else {
                    presenter.dismiss(animated: true)
                    done()
                }
            }, then: notify)
        }
    }

    /// The flow answering a placement name for this user, or nil when none does.
    func flowId(placement: String) -> String? {
        ItemPlacementResolver.pickFlow(
            from: Array(remoteConfigManager.getAllOnboardingFlows().values),
            placement: placement,
            traits: AppDNA.getUserTraits()
        )?.id
    }

    // MARK: - Private

    private func resolveFlow(flowId: String?) -> OnboardingFlowConfig? {
        // If explicit flowId, use it directly
        if let flowId {
            return remoteConfigManager.getOnboardingFlow(id: flowId)
        }

        // Try audience-based selection: evaluate all flows, pick highest priority match
        // an app with no traits but a stored attribution still targets (attribution.* rules).
        let userTraits = AppDNA.getUserTraits()
        if !userTraits.isEmpty || AttributionTargeting.payload != nil {
            let allFlows = remoteConfigManager.getAllOnboardingFlows()
            let matching = allFlows.values
                .filter { flow in
                    guard flow.audience_rules != nil else { return false }
                    return AudienceRuleEvaluator.evaluate(rules: flow.audience_rules, traits: userTraits)
                }
                .sorted {
                    let p0 = ($0.audience_rules?.value as? [String: Any])?["priority"] as? Int ?? 0
                    let p1 = ($1.audience_rules?.value as? [String: Any])?["priority"] as? Int ?? 0
                    return p0 > p1
                }

            if let bestMatch = matching.first {
                let priority = (bestMatch.audience_rules?.value as? [String: Any])?["priority"] as? Int ?? 0
                Log.info("[Onboarding] Audience-matched flow: \(bestMatch.id) (priority: \(priority))")
                return bestMatch
            }
        }

        // Fallback: active flow
        return remoteConfigManager.getOnboardingFlow(id: nil)
    }
}
