// TrackedEventLog.swift
//
// The host's `AppDNALifecycleDelegate`, kept for ONE reason: a UI test can only assert what is
// drawn, and the SDK's stdout is invisible under `xcodebuild test`. So every event the SDK tracks
// is rendered into a zero-opacity label (`host.lastEvents`) that `XCUIApplication` reads like any
// other element.
//
// 🔴 This is HOST code, not SDK code. An integrator does not need it — they implement
// `onEventTracked` for their own pipeline. It lives here because the gap it closes is ours: before
// it, an event that renders nothing could be proven on Android (logcat) and only inferred here.
import Foundation
import Network
import UIKit
import SwiftUI
import AppDNASDK

final class TrackedEventLog: ObservableObject, AppDNALifecycleDelegate, AppDNAPaywallDelegate, AppDNADeepLinkDelegate, AppDNAOnboardingDelegate {
    static let shared = TrackedEventLog()

    /// Newest first, capped — a test asserts on an event from several steps ago without racing
    /// the next one, and an app that runs for a while does not grow this without bound.
    private static let capacity = 8

    /// The device's network path, read by the test validator: a real backend check cannot answer offline.
    final class PathWatch: @unchecked Sendable {
        private let monitor = NWPathMonitor()
        private let lock = NSLock()
        private var satisfied = true
        init() {
            monitor.pathUpdateHandler = { [weak self] p in
                guard let self else { return }
                self.lock.lock(); self.satisfied = (p.status == .satisfied); self.lock.unlock()
            }
            monitor.start(queue: DispatchQueue(label: "ai.appdna.host.path"))
        }
        var isOnline: Bool { lock.lock(); defer { lock.unlock() }; return satisfied }
    }
    static let path = PathWatch()

    @Published private(set) var names: [String] = []

    /// The walk menu's visible log (`WalkMenuView`): newest first, with the detail a person needs to
    /// judge a row — the presentation result, the deep link, a completed flow's responses.
    @Published private(set) var detail: [String] = []

    /// The last deep link the SDK handed the host; the walk menu shows it on its own screen.
    @Published var deepLink: WalkDeepLink?

    /// What `checkDeferredDeepLink` answered, when `-appdnaCheckDeferredLink` asked for it.
    @Published var deferredLink: String = ""

    /// Walk: the host "opened its sign-in" (the screen a `sign_in` press asked for), shown by ContentView.
    @Published var signInScreen = false

    func note(_ line: String) {
        let stamp = Self.clock.string(from: Date())
        // Also to the unified log, so a walk can read a row the menu's list has scrolled out of view.
        NSLog("AppDNA-WALK %@", line)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.detail = Array(([stamp + " " + line] + self.detail).prefix(40))
        }
    }

    private static let clock: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    /// One string, because an accessibility value is one string. The separator is a space so a
    /// test can use `contains("survey_followup_winback")` without worrying about neighbours.
    var joined: String { names.joined(separator: " ") }

    private init() {}

    /*
     🔴 A PAYWALL ACTION IS NOT A TRACKED EVENT, so it needs its own door into the same
     mirror. `onPaywallAction` reports what the user DID — the CTA was tapped — separately from
     what it achieved, and a tap that cannot become a purchase emits no event at all. Folding it in
     here under its raw value means one label carries both, and a walk reading `host.lastEvents`
     can tell "the SDK never heard the tap" from "the store did not answer".
     */
    func onPaywallAction(paywallId: String, action: PaywallAction) {
        record("action:" + action.rawValue)
        note("paywall action: " + action.rawValue)
    }

    /*
     The paywall's own purchase success, mirrored as `paywall_purchase_completed` so a walk can tell it from the
     tracked `purchase_completed` (revenue) — a re-buy of an owned plan fires this and tracks `purchase_restored`.
     With `-appdnaCloseOnPurchase YES` the host also closes the paywall here, as the documented integration does
     when the paywall authors no `post_purchase.on_success`. Off by default, so other walks keep the paywall up.
     */
    func onPaywallPurchaseCompleted(paywallId: String, productId: String, transaction: TransactionInfo) {
        record("paywall_purchase_completed")
        note("paywall purchase completed: " + productId)
        guard UserDefaults.standard.bool(forKey: "appdnaCloseOnPurchase") else { return }
        DispatchQueue.main.async {
            let root = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.rootViewController
            var top = root
            while let next = top?.presentedViewController { top = next }
            if top !== root { top?.dismiss(animated: true) }
        }
    }

    /// The paywall's Back button and the dismissal after it, mirrored so a walk can read the host's
    /// side of a Back tap (the order matters: Back first, then the dismissal).
    func onPaywallBack(paywallId: String) {
        record("paywall_back_delegate")
        note("paywall back: " + paywallId)
    }

    func onPaywallDismissed(paywallId: String) {
        note("paywall dismissed: " + paywallId)
    }

    /// A deep link the SDK delivered (`AppDNA.deepLinks.handleURL`), mirrored so a walk can read it.
    func onDeepLinkReceived(url: URL, params: [String: String]) {
        // Which AppDNA surface routed it (`appdna_source`), or `-` for a link the host passed itself.
        let source = params["appdna_source"] ?? "-"
        record("deeplink:" + url.absoluteString + "|source=" + source)
        note("deep link received: \(url.absoluteString) source=\(source)")
        DispatchQueue.main.async { [weak self] in
            self?.deepLink = WalkDeepLink(url: url, via: "delegate", source: source)
            if !WalkMenu.isActive { HostLinkScreen.show(url: url, via: "delegate", source: source) }
        }
    }

    /// With a paywall delegate set, a post-purchase link comes HERE only (the deep-link delegate is not
    /// called). Shown as `via=paywall-delegate`, so a walk can tell it apart from the router's `via=delegate`.
    func onPostPurchaseDeepLink(paywallId: String, url: String) {
        record("post_purchase_deep_link:" + url)
        note("post-purchase deep link (paywall delegate): \(url)")
        guard let link = URL(string: url) else { return }
        DispatchQueue.main.async { [weak self] in
            self?.deepLink = WalkDeepLink(url: link, via: "paywall-delegate", source: "-")
            if !WalkMenu.isActive { HostLinkScreen.show(url: link, via: "paywall-delegate", source: "-") }
        }
    }

    /// A link the OS gave the host (`onOpenURL`) — the router's fallback when no delegate is set.
    func onOpenURLFromSystem(_ url: URL) {
        record("openurl:" + url.absoluteString)
        note("opened by the system: \(url.absoluteString)")
        DispatchQueue.main.async { if !WalkMenu.isActive { HostLinkScreen.show(url: url, via: "system", source: "-") } }
    }

    /*
     The onboarding callbacks a walk has to READ, not infer: which step is on screen (so a timed
     advance can be clocked from the log), what a toggle or other element handed the host
     (`onElementInteraction`, e.g. `toggle_dark_mode` with "true"/"false"), and the responses a
     completed flow delivered. Observe-only: every hook returns the SDK's default.
     */
    func onOnboardingStepChanged(flowId: String, stepId: String, stepIndex: Int, totalSteps: Int) {
        note("step \(stepIndex + 1)/\(totalSteps) \(stepId)")
    }

    /// walk: a dismissed flow is read back, so a walk can tell "closed" from "completed".
    func onOnboardingDismissed(flowId: String, atStep: Int) {
        note("onboarding dismissed flow=\(flowId) at_step=\(atStep)")
    }

    func onOnboardingCompleted(flowId: String, responses: [String: Any]) {
        let json = (try? JSONSerialization.data(withJSONObject: responses, options: [.sortedKeys]))
            .flatMap { String(data: $0, encoding: .utf8) } ?? "\(responses)"
        note("onboarding completed responses=" + json)
    }

    /*
     a synthetic sign-in handler for the sign-in walk (no real account system). `login` / `register` with
     the password "correct-pass" signs in (`.complete`: the SDK ends onboarding and opens the button's authored link);
     any other password is refused with a message, and the user stays. `reset_password` "sends" a reset and stays
     with "Check your email". `social_login` stands in for the provider's own sign-in and completes with a link the host
     picks. The log shows WHICH keys the host received and the password's length, never a value.
     */
    func onBeforeStepAdvance(flowId: String, fromStepId: String, stepIndex: Int, stepType: String,
                             responses: [String: Any], stepData: [String: Any]?) async -> StepAdvanceResult {
        guard let action = stepData?["action"] as? String else { return .proceed }
        let keys = (stepData ?? [:]).keys.sorted().joined(separator: ",")
        let pwLen = (stepData?["password"] as? String)?.count ?? 0
        note("auth hook action=\(action) keys=\(keys) password_len=\(pwLen)")
        switch action {
        case "login", "register":
            try? await Task.sleep(nanoseconds: 500_000_000)
            return (stepData?["password"] as? String) == "correct-pass"
                ? .complete
                : .block(message: "That password is not right.")
        case "reset_password":
            return .stay(message: "Check your email")
        case "social_login":
            // The email provider opens the app's own form on the next step: both of its actions proceed.
            if stepData?["provider"] as? String == "email" { return .proceed }
            return .completeWithDeepLink(url: "appdnasample://home?via=\(stepData?["provider"] as? String ?? "social")")
        default:
            return .proceed
        }
    }

    /*
     Walk: the `sign_in` action ("I already have an account"). `-appdnaSignInAction host` answers `true` and the
     host "opens its sign-in" (`host.signInScreen`) once the flow has closed; anything else answers `false`, so the SDK
     opens the button's in-flow sign-in step or ends the flow as a dismissal.
     */
    func onSignInRequested(flowId: String, stepId: String) async -> Bool {
        let takes = UserDefaults.standard.string(forKey: "appdnaSignInAction") == "host"
        note("sign-in requested flow=\(flowId) step=\(stepId) answer=\(takes)")
        if takes {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.signInScreen = true }
        }
        return takes
    }

    func onElementInteraction(flowId: String, stepId: String, blockId: String, action: String,
                              value: String?, inputValues: [String: Any]) async -> ElementInteractionResult? {
        note("element blockId=\(blockId) action=\(action) value=\(value ?? "nil")")
        return nil
    }

    /*
     A test validator for live text-input validation (synthetic rules, for a walk): a value containing "taken" is
     refused with "Already taken"; "slow" answers after 8 s (past the 5 s default timeout); "boom" gives no answer;
     anything else is accepted after 0.4 s. Offline, like a real backend call, it gives no answer (the same as the
     Android walk sample) — so the SDK's offline policy is what decides, which is what an airplane-mode walk tests.
     The walk menu's `validator` item swaps in a delegate without this hook.
     */
    func onValidateInput(flowId: String, stepId: String, fieldId: String, value: String) async -> InputValidationResult? {
        note("validate field=\(fieldId) value=\(value)")
        if value.contains("slow") {
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            return .valid(message: "Slow answer")
        }
        if value.contains("boom") { return nil }
        if !Self.path.isOnline {
            try? await Task.sleep(nanoseconds: 300_000_000)
            note("validate offline value=\(value)")
            return nil
        }
        try? await Task.sleep(nanoseconds: 400_000_000)
        if Task.isCancelled { note("validate cancelled value=\(value)"); return nil }
        return value.contains("taken") ? .invalid(message: "Already taken") : .valid()
    }

    func onEventTracked(name: String, properties: [String: Any]) {
        record(name)
        note(name + Self.summary(properties))
    }

    private func record(_ name: String) {
        /*
         🔴 Hop to the main thread HERE, in the host, rather than asking the SDK to.
         `onEventTracked` fires on whatever thread tracked the event — deliberately, because
         hopping inside the SDK would reorder events against the queue they were just written to —
         and `@Published` must be mutated on the main thread.
         */
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            var next = [name] + self.names
            if next.count > Self.capacity { next = Array(next.prefix(Self.capacity)) }
            self.names = next
        }
    }
}

extension TrackedEventLog {
    /// The properties a walk reads, compactly: ids, products, errors and a completed flow's responses.
    static func summary(_ properties: [String: Any]) -> String {
        let keys = ["flow_id", "paywall_id", "survey_id", "product_id", "placement", "step_id", "experiment_id", "variant", "error", "reason", "url", "responses", "outcome", "block_id", "last_step_id"]
        let parts = keys.compactMap { k -> String? in
            guard let v = properties[k] else { return nil }
            if JSONSerialization.isValidJSONObject(v),
               let d = try? JSONSerialization.data(withJSONObject: v, options: [.sortedKeys]),
               let s = String(data: d, encoding: .utf8) { return "\(k)=\(s)" }
            return "\(k)=\(v)"
        }
        return parts.isEmpty ? "" : " " + parts.joined(separator: " ")
    }
}

/// A received deep link, identifiable so a sheet can present it.
struct WalkDeepLink: Identifiable {
    let id = UUID()
    let url: URL
    var via: String = "delegate"
    var source: String = "-"
}

/// Deep-link walks: the host app "navigating" to the linked screen — a full-screen page over whatever is on top
/// (an onboarding flow, a message), naming the link, how it arrived (`delegate` or `system`) and its `appdna_source`.
enum HostLinkScreen {
    static func show(url: URL, via: String, source: String) {
        let root = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.rootViewController
        var top = root
        while let next = top?.presentedViewController { top = next }
        let page = UIHostingController(rootView: VStack(spacing: 16) {
            Text("Host screen").font(.largeTitle.bold()).accessibilityIdentifier("host.linkScreen")
            Text("\(url.host ?? "")\(url.path)").font(.title2.monospaced())
            Text(url.absoluteString).font(.footnote.monospaced()).foregroundColor(.secondary)
            Text("via=\(via) source=\(source)").font(.body.monospaced()).accessibilityIdentifier("host.linkScreen.via")
        }.padding())
        page.modalPresentationStyle = .fullScreen
        top?.present(page, animated: false)
    }
}

/// An onboarding delegate WITHOUT `onValidateInput`: a host that has not shipped the hook (walk menu `validator` off).
final class PlainOnboardingDelegate: AppDNAOnboardingDelegate {
    static let shared = PlainOnboardingDelegate()
    func onOnboardingStepChanged(flowId: String, stepId: String, stepIndex: Int, totalSteps: Int) {
        TrackedEventLog.shared.note("step \(stepIndex + 1)/\(totalSteps) \(stepId) (plain delegate)")
    }
}
