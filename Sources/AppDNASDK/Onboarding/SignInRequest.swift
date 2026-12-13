import Foundation

/// The `sign_in` button action: hand a returning user to the app's own sign-in.
///
/// A press asks the host (`AppDNAOnboardingDelegate.onSignInRequested`, default `false`) and then, through
/// ``decide(hostHandled:hasDelegate:actionValue:flow:currentIndex:)``:
///   - `host`: the host took the user to its sign-in. The flow closes; `onOnboardingDismissed` is not called.
///   - `step`: the host did not, and the button names another step of this flow (an in-flow sign-in step the
///     author designed). That step opens.
///   - `dismissed`: otherwise. The flow ends as a dismiss and `onOnboardingDismissed` fires.
/// With no delegate the host is not asked and an in-flow step is never opened: nothing could sign the user in there.
///
/// No required-field gate and nothing collected: the user has not done anything on this step. Android has the same
/// object (`SignInRequest.kt`); fixture `action_dispatch/sign_in_action_decision`.
public enum SignInRequest {
    static let actionName = "sign_in"
    /// What the renderer hands the flow host for a press (it does not know the flow).
    static let requestKey = "__appdna_sign_in"
    static let targetKey = "__appdna_sign_in_target"
    static let blockKey = "__appdna_sign_in_block"
    /// `onboarding_sign_in_requested` on every press; `onboarding_flow_dismissed` carries `reason` = this.
    static let eventName = "onboarding_sign_in_requested"
    static let dismissReason = "sign_in"

    enum Outcome: Equatable {
        case host
        case step(Int)
        case dismissed

        var name: String {
            switch self {
            case .host: return "host"
            case .step: return "step"
            case .dismissed: return "dismissed"
            }
        }
    }

    /// The map the renderer submits for a press.
    static func submission(actionValue: String?, blockId: String?) -> [String: Any] {
        var out: [String: Any] = ["action": actionName, requestKey: true]
        if let actionValue { out[targetKey] = actionValue }
        if let blockId, !blockId.isEmpty { out[blockKey] = blockId }
        return out
    }

    static func isRequest(_ data: [String: Any]?) -> Bool {
        (data?[requestKey] as? Bool) == true
    }

    /// The in-flow step the button names: trimmed, another step of this flow, not the current one.
    static func targetIndex(actionValue: String?, flow: OnboardingFlowConfig, currentIndex: Int) -> Int? {
        guard let raw = actionValue?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty,
              let index = flow.steps.firstIndex(where: { $0.id == raw }), index != currentIndex else { return nil }
        return index
    }

    static func decide(hostHandled: Bool, hasDelegate: Bool, actionValue: String?, flow: OnboardingFlowConfig, currentIndex: Int) -> Outcome {
        guard hasDelegate else { return .dismissed }
        if hostHandled { return .host }
        if let index = targetIndex(actionValue: actionValue, flow: flow, currentIndex: currentIndex) { return .step(index) }
        return .dismissed
    }

    /// A wrapper bridge's reply (Flutter / React Native): only a boolean `true` means the host took it.
    public static func decodeBridgeReply(_ reply: Any?) -> Bool {
        // NSNumber bridges a JSON 1 to `true` under `as? Bool`; only a real boolean counts.
        guard let number = reply as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { return false }
        return number.boolValue
    }
}
