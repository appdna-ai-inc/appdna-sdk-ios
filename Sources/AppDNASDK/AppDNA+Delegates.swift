import Foundation

// MARK: - v1.0 Delegate Protocols
//
// NOTE: The following delegate protocols are defined in their respective module files
// and are NOT duplicated here to avoid compilation conflicts:
//
//   - AppDNAOnboardingDelegate → Sources/AppDNASDK/Onboarding/OnboardingConfig.swift
//     Methods: onOnboardingStarted, onOnboardingStepChanged, onOnboardingCompleted, onOnboardingDismissed
//
//   - AppDNAPaywallDelegate → Sources/AppDNASDK/Paywalls/PaywallConfig.swift
//     Methods: onPaywallPresented, onPaywallAction, onPaywallPurchaseStarted,
//              onPaywallPurchaseCompleted, onPaywallPurchaseFailed, onPaywallDismissed,
//              onPromoCodeSubmit, onPostPurchaseDeepLink, onPostPurchaseNextStep,
//              onPaywallRestoreStarted, onPaywallRestoreCompleted, onPaywallRestoreFailed
//
//   - AppDNAPushDelegate → Sources/AppDNASDK/Integrations/AppDNAPushDelegate.swift
//     Methods: onPushTokenRegistered, onPushReceived, onPushTapped
//

/// Delegate for billing/purchase events.
public protocol AppDNABillingDelegate: AnyObject {
    func onPurchaseCompleted(productId: String, transaction: TransactionInfo)
    func onPurchaseFailed(productId: String, error: Error)
    func onEntitlementsChanged(entitlements: [Entitlement])
    func onRestoreCompleted(restoredProducts: [String])
}

/// Default implementations — all methods optional.
public extension AppDNABillingDelegate {
    func onPurchaseCompleted(productId: String, transaction: TransactionInfo) {}
    func onPurchaseFailed(productId: String, error: Error) {}
    func onEntitlementsChanged(entitlements: [Entitlement]) {}
    func onRestoreCompleted(restoredProducts: [String]) {}
}

/// Delegate for in-app message events.
public protocol AppDNAInAppMessageDelegate: AnyObject {
    func onMessageShown(messageId: String, trigger: String)
    func onMessageAction(messageId: String, action: String, data: [String: Any]?)
    func onMessageDismissed(messageId: String)
    func shouldShowMessage(messageId: String) -> Bool
}

/// Default implementations — all methods optional.
public extension AppDNAInAppMessageDelegate {
    func onMessageShown(messageId: String, trigger: String) {}
    func onMessageAction(messageId: String, action: String, data: [String: Any]?) {}
    func onMessageDismissed(messageId: String) {}
    func shouldShowMessage(messageId: String) -> Bool { true }
}

/// Delegate for survey events.
public protocol AppDNASurveyDelegate: AnyObject {
    func onSurveyPresented(surveyId: String)
    /// Submitted, and the survey has left the screen: a screen of your own can be presented from here. The response is
    /// sent, and `survey_completed` tracked, before this, at Submit.
    func onSurveyCompleted(surveyId: String, responses: [SurveyResponse])
    func onSurveyDismissed(surveyId: String)
}

/// Default implementations — all methods optional.
public extension AppDNASurveyDelegate {
    func onSurveyPresented(surveyId: String) {}
    func onSurveyCompleted(surveyId: String, responses: [SurveyResponse]) {}
    func onSurveyDismissed(surveyId: String) {}
}

/// Delegate for deep link events.
public protocol AppDNADeepLinkDelegate: AnyObject {
    /// Veto: return `false` to suppress a link before it is delivered (for example, defer it until the user has
    /// signed in). Asked for every link, the host's own `handleURL` ones too; the default allows.
    func shouldOpen(url: URL, params: [String: String]) -> Bool
    func onDeepLinkReceived(url: URL, params: [String: String])
}

/// Default implementations — all methods optional.
public extension AppDNADeepLinkDelegate {
    func shouldOpen(url: URL, params: [String: String]) -> Bool { true }
    func onDeepLinkReceived(url: URL, params: [String: String]) {}
}

/// Lifecycle delegate for backend-driven SDK lock state.
///
/// The SDK enters "locked mode" when the `/sdk/bootstrap` response carries a
/// `runtime_lock` object (per-key suspended at day 20+, OR org cancelled).
/// In locked mode: paywall_trigger nodes auto-skip; messages/surveys pause;
/// event uploads cleanly disable on first 401 (existing
/// `eventUploadPermanentlyFailed` flag). Identify continues working locally
/// (anchor + UserDefaults), so the EntitlementOwnerFilter still gates
/// correctly per-user.
///
/// Implement this protocol on a host class and set
/// `AppDNA.lifecycleDelegate = self` to surface a custom UI banner
/// ("Service temporarily unavailable") and to be notified when the lock
/// clears (e.g. trigger a one-shot retry of pending event uploads).
public protocol AppDNALifecycleDelegate: AnyObject {
    /// Fires exactly once per idle → locked transition. `reason` is one of
    /// `'billing_overdue' | 'manual_admin' | 'org_cancelled'` (raw string,
    /// host translates if needed). `lockedAt` is the ISO-8601 timestamp the
    /// backend recorded the lock (per-key suspended_at when available).
    /// String type preserves cross-platform parity (Kotlin / Dart / TS
    /// implementations also take the raw ISO string — see
    /// `src/lib/sdk-delegates/index.ts` for the codegen source of truth).
    func onSdkRuntimeLocked(reason: String, lockedAt: String)

    /// Fires exactly once per locked → idle transition (lock cleared, the
    /// next bootstrap returned no `runtime_lock`). Host typically uses this
    /// to drop a "service unavailable" banner and force an event-queue
    /// flush retry.
    func onSdkRuntimeUnlocked()

    /// Part of a published config could not be decoded and was DROPPED; the rest still
    /// renders.
    ///
    /// `surface` is the kind (`"onboarding_flow"`, `"paywall"`, …), `id` the document it came
    /// from when one is known, and `detail` the CODING PATH and reason — for example
    /// `"steps[9].content_blocks[3]: Dictionary<String, Any> was null"`.
    ///
    /// 🔴 A count is deliberately not enough. The first version of the decode log said
    /// `dropped 4 of 5`, which tells an engineer that something is wrong and nothing about what —
    /// and that is how this class of defect stayed invisible for months. The path names the field.
    ///
    /// Fires on the main thread, once per decode that dropped anything. The SDK also tracks
    /// `sdk_decode_dropped` with the same three values, so the fleet answer does not depend on a
    /// host implementing this.
    func onConfigurationIssue(surface: String, id: String?, detail: String)

    /// EVERY event the SDK tracks, with the properties sent with it, immediately after the
    /// event is queued.
    ///
    /// Integrators asked for this to forward AppDNA analytics into their own pipeline without
    /// re-instrumenting. It is also the only way a host can observe an event that RENDERS NOTHING,
    /// which is why a survey follow-up branch could be read out of logcat on Android and only
    /// inferred here: a UI test can see what is drawn and the SDK's stdout is invisible to it.
    ///
    /// 🔴 Fires on whatever thread tracked the event, which is deliberately not the main thread —
    /// `track` is called from renderers, timers and background queues, and hopping would reorder
    /// events against the queue they were just written to. Do not block it, and dispatch to the
    /// main thread yourself if your handler touches UI.
    ///
    /// 🔴 It is an OBSERVER. Returning does not affect whether the event is sent, and a throw is
    /// swallowed, so a host bug cannot lose analytics.
    func onEventTracked(name: String, properties: [String: Any])
}

/// Default no-op extensions — hosts that don't care stay zero-config.
public extension AppDNALifecycleDelegate {
    func onSdkRuntimeLocked(reason: String, lockedAt: String) {}
    func onSdkRuntimeUnlocked() {}
    func onConfigurationIssue(surface: String, id: String?, detail: String) {}
    func onEventTracked(name: String, properties: [String: Any]) {}
}

/// Delegate for server-driven screen events.
public protocol AppDNAScreenDelegate: AnyObject {
    func onScreenPresented(screenId: String)
    func onScreenDismissed(screenId: String, result: ScreenResult)
    func onFlowCompleted(flowId: String, result: FlowResult)
    func onScreenAction(screenId: String, action: SectionAction) -> Bool
}

/// Default implementations — all methods optional.
public extension AppDNAScreenDelegate {
    func onScreenPresented(screenId: String) {}
    func onScreenDismissed(screenId: String, result: ScreenResult) {}
    func onFlowCompleted(flowId: String, result: FlowResult) {}
    func onScreenAction(screenId: String, action: SectionAction) -> Bool { true }
}

// MARK: - Support Types

/// Transaction info from a completed purchase.
public struct TransactionInfo {
    public let transactionId: String
    public let productId: String
    public let purchaseDate: Date
    public let environment: String

    public init(transactionId: String, productId: String, purchaseDate: Date, environment: String = "production") {
        self.transactionId = transactionId
        self.productId = productId
        self.purchaseDate = purchaseDate
        self.environment = environment
    }
}

/// Entitlement info.
public struct Entitlement {
    public let identifier: String
    public let isActive: Bool
    public let expiresAt: Date?
    public let productId: String

    public init(identifier: String, isActive: Bool, expiresAt: Date? = nil, productId: String) {
        self.identifier = identifier
        self.isActive = isActive
        self.expiresAt = expiresAt
        self.productId = productId
    }
}

/// Survey response.
public struct SurveyResponse {
    public let questionId: String
    public let answer: Any

    public init(questionId: String, answer: Any) {
        self.questionId = questionId
        self.answer = answer
    }
}

// MARK: - Init-degraded delegate

/// Surfaces a recoverable init failure — a missing `GoogleService-Info-AppDNA.plist`, a malformed
/// bundle config, a subsystem that failed to start. The SDK stays usable; analytics keep flowing.
/// Android has long carried this (`AppDNAInitDelegate`);
/// iOS had no equivalent, so an iOS host could not tell a degraded SDK from a healthy one.
///
/// Implement on a host class and set `AppDNA.initDelegate = self`. Registering after a degraded
/// init still delivers the pending error once, so late binding never misses the signal.
public protocol AppDNAInitDelegate: AnyObject {
    /// Fires on the main thread whenever `lastInitError` transitions from nil to non-nil, and once
    /// on registration if the SDK is already degraded.
    func onInitDegraded(reason: Error)
}

public extension AppDNAInitDelegate {
    func onInitDegraded(reason: Error) {}
}

/// The errors `AppDNA.reportInitDegraded` records. Android reports a bare `Throwable`; iOS names
/// the cases so a host can branch on them without string-matching a log line.
public enum AppDNAInitError: Error, LocalizedError, Equatable {
    /// No usable AppDNA Firebase configuration. Remote config (paywalls, experiments, flags,
    /// onboarding) will not load; analytics still work.
    case firebaseConfigMissing(String)
    /// The bootstrap request failed. The SDK runs on cached config, if any.
    case bootstrapFailed(String)
    /// One subsystem failed to start. The others — analytics above all — are unaffected.
    case subsystemFailed(name: String, message: String)
    /// A published content block whose `type` this SDK version does not know. It renders as
    /// NOTHING — the step draws with a hole where the block belongs — which is indistinguishable
    /// from a layout bug unless the SDK says so. Ship the SDK version that introduced the type.
    ///
    /// This case exists because that silence cost a full investigation: a summary step drew its
    /// heading, both CTAs and its footnote while the card stack in the middle was simply absent,
    /// and nothing anywhere — no log, no delegate, no placeholder — named the reason.
    case unsupportedBlockType(String)

    public var errorDescription: String? {
        switch self {
        case .firebaseConfigMissing(let detail): return "Firebase configuration missing: \(detail)"
        case .bootstrapFailed(let detail): return "Bootstrap failed: \(detail)"
        case .subsystemFailed(let name, let message): return "Subsystem '\(name)' failed to initialize: \(message)"
        case .unsupportedBlockType(let type):
            return "Content block type '\(type)' is not supported by AppDNA SDK \(AppDNA.sdkVersion) and will render as nothing. Update the SDK."
        }
    }
}
