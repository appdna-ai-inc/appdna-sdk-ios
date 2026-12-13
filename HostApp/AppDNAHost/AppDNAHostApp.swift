// AppDNAHostApp.swift
//
// The iOS counterpart of `packages/appdna-sdk-android/sample`. Android has had one all along,
// which is why every device walk this month has an Android column and an "iOS unproven" note.
//
// 🔴 NOTHING REAL IS COMMITTED HERE. This directory is force-pushed to the PUBLIC SDK mirror, so
// the api key, the base URL and the surface ids are all read at RUN time — from launch arguments
// or the environment — and the defaults below are placeholders. `scripts/sdk-host-ios.ts` supplies
// the real ones, exactly as `patch-sample.py` does for the Android sample.
//
// Driving it:
//
//     -appdnaApiKey <key>            the SDK key to configure with
//     -appdnaPaywall <id>            ids for the four buttons
//     -appdnaFlow <id>
//     -appdnaSurvey <id>
//     -appdnaScreen <id>
//     -appdnaAutoPresent paywall     present one straight away, without a tap
//     -appdnaAutoPresentDelay 8      seconds before presenting, so the fetched config has landed
//     -appdnaIdentify <user id>      identify after configure (a consent walk)
//     -appdnaConsent true|false      setConsent after configure (a consent walk)
//     -appdnaIdentifyAt tick|ready   when: right after configure, on the same tick, or in onReady (default)
//     -appdnaCheckDeferredLink 1     call checkDeferredDeepLink in onReady and show its answer (host.deferredLink)
//     -appdnaResetFirstLaunch 1      forget the SDK's first-launch flag first, so that check runs again
//
// Auto-present exists because the simulator exposes no tap verb to this environment — no `simctl`
// verb, no `idb`, and `osascript` is blocked. A UI TEST can tap (it runs inside the simulator), and
// `AppDNAHostUITests` does exactly that; auto-present is for the screenshot walks that do not want
// a test runner in the way.
import SwiftUI
import UIKit
import WidgetKit
import AppDNASDK

@main
struct AppDNAHostApp: App {
    // Forwards the APNs token to the SDK (a walk build asks for notification permission from its menu).
    @UIApplicationDelegateAdaptor(WalkAppDelegate.self) private var appDelegate
    init() { Launch.configureSDK() }
    var body: some Scene {
        WindowGroup {
            // A walk build (`APPDNA_WALK_MENU` set) opens on its menu; every other build is unchanged.
            Group { if WalkMenu.isActive { WalkMenuView() } else { ContentView() } }
                // `appdnasample://…` (declared in Info.plist) — a custom-scheme CTA or push deep link
                // opened by the OS comes back here, and the SDK hands it to the deep-link delegate.
                .onOpenURL { url in
                    // Deep-link walks: mirrored, so a walk sees the SDK's system fallback reach the app.
                    TrackedEventLog.shared.onOpenURLFromSystem(url)
                    AppDNA.deepLinks.handleURL(url)
                }
        }
    }
}

/// Launch-time configuration, read from arguments so nothing has to be baked into the bundle.
enum Launch {
    static func arg(_ name: String) -> String? {
        let v = UserDefaults.standard.string(forKey: name)
        return (v?.isEmpty == false) ? v : nil
    }

    static var paywallId: String { arg("appdnaPaywall") ?? "demo_paywall" }
    static var flowId: String { arg("appdnaFlow") ?? "demo_onboarding" }
    static var surveyId: String { arg("appdnaSurvey") ?? "demo_survey" }
    static var screenId: String { arg("appdnaScreen") ?? "demo_screen" }

    /*
     The field id whose STORED location answer the host reads back.
     `getLocationData(fieldId:)` scans every onboarding response for that key, so the walk can
     assert what was persisted rather than what the dropdown drew. Without it the only evidence a
     suggestion was really selected is a screenshot of the suggestion, which says nothing about
     whether the city, country, coordinates and zone reached the store.
     */
    static var locationFieldId: String? { arg("appdnaLocationField") }

    /*
     `-appdnaStdoutFile <name>` (a launch argument, or the app's defaults domain): stdout goes to
     Documents/<name>, line-buffered. The SDK logs with `print`, and an app the OS launches in the BACKGROUND
     (a silent push, a fetch) has no console, so without this nothing it logged there can be read.
    */
    static func redirectStdoutIfAsked() {
        guard let name = arg("appdnaStdoutFile"),
              let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let path = docs.appendingPathComponent(name).path
        guard freopen(path, "a", stdout) != nil else { return }
        setvbuf(stdout, nil, _IOLBF, 0)
        print("AppDNA-E2E stdout → \(path) at \(Date())")
    }

    /// `-appdnaCheckDeferredLink`: the first-launch deferred-link check a host makes, answered on screen.
    static func deferredLinkCheckIfAsked() {
        guard arg("appdnaCheckDeferredLink") != nil else { return }
        AppDNA.onReady {
            let started = Date()
            AppDNA.checkDeferredDeepLink { link in
                let ms = Int(Date().timeIntervalSince(started) * 1000)
                let text = link.map { "deferred link → \($0.screen) visitor=\($0.visitorId)" } ?? "deferred link → none"
                NSLog("AppDNA-E2E \(text) after \(ms)ms")
                DispatchQueue.main.async { TrackedEventLog.shared.deferredLink = text }
            }
        }
    }

    static func configureSDK() {
        redirectStdoutIfAsked()
        _ = TrackedEventLog.path  // start watching the network path now, so the test validator's first read is real
        // An absent key still configures: the SDK then fails its bootstrap loudly, which is a
        // better state to debug than an app that quietly did nothing at launch.
        let key = arg("appdnaApiKey") ?? WalkMenu.bundledApiKey ?? "appdna_sandbox_demo_key"
        #if DEBUG
        if arg("appdnaResetFirstLaunch") != nil {
            UserDefaults.standard.removeObject(forKey: "ai.appdna.sdk.first_launch_completed")
            UserDefaults.standard.removeObject(forKey: "ai.appdna.sdk.ddl_failed_attempts")
        }
        #endif
        // `-appdnaEnvironment production`: what a setting refused outside sandbox does (sign-in test mode).
        AppDNA.configure(apiKey: key, environment: arg("appdnaEnvironment") == "production" ? .production : .sandbox)
        deferredLinkCheckIfAsked()
        /*
         `-appdnaLogLevel info` (or debug). The SDK defaults to `.warning`, so every `Log.info` is
         SUPPRESSED — including the lines that say which branch a decision took. That cost a cycle
         on the store-price substitution: the store-price lookup logs its three failure modes at info, the paywall rendered
         the authored price, and the log had nothing in it either way, which is indistinguishable
         from the code never running.
        */
        #if DEBUG
        armRootSwapIfAsked()
        seedOnboardingCacheIfAsked()
        seedPaywallCacheIfAsked()
        seedSurveyAndMessageCachesIfAsked()
        probeWidgetsIfAsked()
        probeFoldIfAsked()
        #endif

        if let lvl = arg("appdnaLogLevel") {
            switch lvl.lowercased() {
            case "debug": AppDNA.setLogLevel(.debug)
            case "info": AppDNA.setLogLevel(.info)
            case "error": AppDNA.setLogLevel(.error)
            case "none": AppDNA.setLogLevel(.none)
            default: AppDNA.setLogLevel(.warning)
            }
            NSLog("AppDNA-E2E log level \(lvl)")
        }
        NSLog("AppDNA-E2E host configured env=sandbox key=\(key.prefix(8))…")
        consentWalkIfAsked()
    }

    /*
     A CONSENT WALK: identify and set the analytics decision the way a host app calls them, after
     `configure`, from launch arguments. The SDK sends its consent signal on its own; the walk reads
     the server's row. Nothing happens without the arguments.
    */
    static func consentWalkIfAsked() {
        let user = arg("appdnaIdentify")
        let consent = arg("appdnaConsent")
        guard user != nil || consent != nil else { return }
        let apply = {
            if let user { AppDNA.identify(userId: user) }
            if let consent { AppDNA.setConsent(analytics: consent == "true") }
        }
        if arg("appdnaIdentifyAt") == "tick" {
            // On the configure tick, as a host that restores its signed-in user at launch does: the SDK is still
            // configuring, so the calls are held and applied once it has.
            apply()
            NSLog("AppDNA-E2E consent-walk at=tick user_id=\(user ?? "(unchanged)") consent=\(consent ?? "(unchanged)")")
            return
        }
        // Once the SDK is ready, as a host that identifies after its own sign-in does.
        AppDNA.onReady {
            apply()
            NSLog("AppDNA-E2E consent-walk at=ready user_id=\(user ?? "(unchanged)") consent=\(consent ?? "(unchanged)")")
        }
    }

    /*
     TEAR THE PRESENTATION STACK DOWN WHILE A FORM IS UP.

     The defect is a feedback form orphaned when its presenter goes away for a reason of the host's
     own. Reproducing it needs a host that does exactly that, deterministically, at a moment a test
     controls — so the swap is triggered by the app being BACKGROUNDED and brought back, which a UI
     test can drive precisely (`XCUIDevice.press(.home)` then `activate()`), rather than by a timer
     a test has to race.

     Debug-only and opt-in: `-appdnaSwapRootOnForeground`.
    */
    #if DEBUG
    /*
     A SYNTHETIC FLOW WITHOUT A SERVER: `-appdnaSeedOnboarding <name>` writes the bundled
     `WalkFlows/<name>.json` (the published shape: `{"flows": {<id>: <flow>}}`) into the SDK's config
     cache before `configure`. With no reachable bootstrap the SDK runs on its cached config, so the
     flow is decoded, rendered and operated by production code; only the delivery from the console is
     skipped. Debug-only and opt-in.
    */
    static func seedOnboardingCacheIfAsked() {
        guard let name = arg("appdnaSeedOnboarding"),
              let url = Bundle.main.url(forResource: name, withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return }
        UserDefaults(suiteName: "ai.appdna.sdk.config")?.set(data, forKey: "onboarding")
        NSLog("AppDNA-E2E seeded the onboarding cache from \(name).json")
    }

    /// The same for paywalls: `-appdnaSeedPaywalls <name>` writes `WalkFlows/<name>.json` (the published shape:
    /// `{"paywalls": {<id>: <paywall>}}`) into the SDK's paywall cache before `configure`. Debug-only and opt-in.
    static func seedPaywallCacheIfAsked() {
        guard let name = arg("appdnaSeedPaywalls"),
              let url = Bundle.main.url(forResource: name, withExtension: "json"),
              var text = try? String(contentsOf: url, encoding: .utf8) else { return }
        // `walk-bundle:<file>` names a file in this app's bundle, so a page can play a real video with no server.
        text = text.replacingOccurrences(of: "walk-bundle:", with: Bundle.main.bundleURL.absoluteString)
        UserDefaults(suiteName: "ai.appdna.sdk.config")?.set(Data(text.utf8), forKey: "paywalls")
        NSLog("AppDNA-E2E seeded the paywall cache from \(name).json")
    }

    /// The same for surveys and in-app messages: `-appdnaSeedSurveys <name>` writes `WalkFlows/<name>.json`
    /// (`{"surveys": {<id>: <survey>}}`) and `-appdnaSeedMessages <name>` writes `{"messages": {<id>: <message>}}` into
    /// the SDK's caches before `configure`. A seeded message is shown by tracking its trigger event. Debug-only and opt-in.
    static func seedSurveyAndMessageCachesIfAsked() {
        for (argName, key) in [("appdnaSeedSurveys", "surveys"), ("appdnaSeedMessages", "messages")] {
            guard let name = arg(argName),
                  let url = Bundle.main.url(forResource: name, withExtension: "json"),
                  let data = try? Data(contentsOf: url) else { continue }
            let suite = UserDefaults(suiteName: "ai.appdna.sdk.config")
            suite?.set(data, forKey: key)
            // A cache with no fetch time holds event triggers until the first fetch, which a serverless walk
            // never makes; a real fetch stamps it (`ConfigCache.markFetched`).
            if suite?.object(forKey: "fetchedAt") == nil { suite?.set(Date(), forKey: "fetchedAt") }
            NSLog("AppDNA-E2E seeded the \(key) cache from \(name).json")
        }
    }

    /*
     WHAT A FOLDING PHONE REPORTS, IN THE SYSTEM LOG: `-appdnaProbeFold` logs the key window's size and its
     reserved regions (`division` = the fold, `occlusion` = a camera), active or not, once a second, as
     `AppDNA-E2E fold …`, so a walk can read the crease the SDK is avoiding. Read through the Objective-C
     runtime, like the SDK, so the host still builds with an SDK older than iOS 27.1. Debug-only and opt-in.
    */
    private static var foldTimer: Timer?
    static func probeFoldIfAsked() {
        guard arg("appdnaProbeFold") != nil, foldTimer == nil else { return }
        let regions = NSSelectorFromString("reservedRegionsOfKind:options:")
        var last = ""
        foldTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            guard let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
                .flatMap(\.windows).first(where: \.isKeyWindow) else { return }
            var parts = ["window=\(Int(window.bounds.width))x\(Int(window.bounds.height))"]
            if let kindClass = NSClassFromString("UIViewReservedRegionKind") as AnyObject?, window.responds(to: regions) {
                for name in ["divisionRegionKind", "occlusionRegionKind"] {
                    let sel = NSSelectorFromString(name)
                    guard kindClass.responds(to: sel), let kind = kindClass.perform(sel)?.takeUnretainedValue() else { continue }
                    typealias Query = @convention(c) (AnyObject, Selector, AnyObject, UInt) -> NSArray
                    let query = unsafeBitCast(window.method(for: regions), to: Query.self)
                    for case let r as NSObject in query(window, regions, kind, 1) {
                        let f = (r.value(forKey: "frame") as? NSValue)?.cgRectValue ?? .zero
                        let active = (r.value(forKey: "active") as? Bool) ?? false
                        parts.append("\(name.replacingOccurrences(of: "RegionKind", with: ""))=\(Int(f.minX)),\(Int(f.minY)) \(Int(f.width))x\(Int(f.height))\(active ? " active" : " inactive")")
                    }
                }
            } else {
                parts.append("no reserved-region API")
            }
            let line = parts.joined(separator: " ")
            if line != last { NSLog("AppDNA-E2E fold \(line)"); last = line }
        }
    }

    /*
     WHAT WIDGETKIT REPORTS, IN THE SYSTEM LOG: `-appdnaProbeWidgets` logs the host's placed widgets
     (`WidgetCenter.getCurrentConfigurations`) at launch and on every return to the foreground, as
     `AppDNA-E2E widgets n=<count> [...]`, so a walk can read what the SDK's detection read — a UI test
     cannot see the SDK's stdout. Debug-only and opt-in.
    */
    private static var widgetProbeObserver: NSObjectProtocol?
    static func probeWidgetsIfAsked() {
        guard arg("appdnaProbeWidgets") != nil, widgetProbeObserver == nil else { return }
        func probe(_ when: String) {
            WidgetCenter.shared.getCurrentConfigurations { result in
                switch result {
                case .success(let infos):
                    NSLog("AppDNA-E2E widgets \(when) n=\(infos.count) \(infos.map { "\($0.kind)/\($0.family)/h\($0.hashValue)" })")
                case .failure(let error):
                    NSLog("AppDNA-E2E widgets \(when) failed \(error)")
                }
            }
        }
        probe("launch")
        widgetProbeObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { _ in
            probe("active")
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { probe("active+2s") }
        }
    }

    private static var swapObserver: NSObjectProtocol?
    private static var backgroundObserver: NSObjectProtocol?

    static func armRootSwapIfAsked() {
        guard arg("appdnaSwapRootOnForeground") != nil, swapObserver == nil else { return }
        /*
         🔴 THE SIGNAL IS A BACKGROUNDING, not an activation count.

         Counting activations was wrong twice over: from zero it missed the first one (so a genuine
         return looked like launch), and seeded from the current state it fired on the SECOND
         activation SwiftUI raises during its own launch sequence — the host swapped its root half
         a second after starting, `host.title` never appeared, and the test failed before it
         reached anything about the SDK.

         `didEnterBackground` happens exactly once per trip to the home screen and never during
         launch, so it is the unambiguous edge.
        */
        NSLog("AppDNA-E2E root swap armed")
        var wasBackgrounded = false
        backgroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
        ) { _ in wasBackgrounded = true }
        swapObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { _ in
            guard wasBackgrounded else { return }
            wasBackgrounded = false
            guard let window = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene }).first?
                .windows.first(where: { $0.isKeyWindow }) else { return }
            NSLog("AppDNA-E2E swapping the root view controller")
            // A LABEL, not a bare controller: an empty `UIViewController`'s view does not surface
            // as a queryable element, so a test could not tell "the swap did not run" from "the
            // swap ran and the alert survived" — which is the whole question.
            let replacement = UIHostingController(
                rootView: Text("swapped").accessibilityIdentifier("host.swappedRoot")
            )
            window.rootViewController = replacement
        }
    }

    #endif

    private static var autoPresented = false

    /// Present a surface without a tap, after giving the SDK time to fetch its config.
    static func autoPresentIfAsked() {
        // Once per launch: the host's main view "appears" again whenever a full-screen page over it closes.
        guard !autoPresented, let what = arg("appdnaAutoPresent") else { return }
        autoPresented = true
        let delay = Double(arg("appdnaAutoPresentDelay") ?? "") ?? 8
        NSLog("AppDNA-E2E auto-presenting \(what) in \(delay)s")
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { present(what) }
    }

    /*
     Deep-link walks: WHEN the host sets its deep-link delegate. `-appdnaDeepLinkDelegate now` (the default) sets it as the
     main screen appears; `none` never sets it (the SDK's system fallback is what reaches the app); `late:<seconds>` sets
     it that long after the screen appears (a cold-start link must be held for it). PERSISTED, because a push tapped
     while the app is not running launches it with no arguments at all.
    */
    static func installDeepLinkDelegate() {
        let key = "appdnaWalkDeepLinkDelegate"
        if let given = arg("appdnaDeepLinkDelegate") { UserDefaults.standard.set(given, forKey: key) }
        let mode = UserDefaults.standard.string(forKey: key) ?? "now"
        NSLog("AppDNA-E2E deep-link delegate mode \(mode)")
        if mode == "none" { AppDNA.deepLinks.setDelegate(nil); return }
        if mode.hasPrefix("late:"), let s = Double(mode.dropFirst(5)) {
            DispatchQueue.main.asyncAfter(deadline: .now() + s) {
                NSLog("AppDNA-E2E deep-link delegate set late (\(s)s)")
                AppDNA.deepLinks.setDelegate(TrackedEventLog.shared)
            }
            return
        }
        AppDNA.deepLinks.setDelegate(TrackedEventLog.shared)
    }

    static func present(_ what: String) {
        // Deep-link walks: `track:<event>` fires a seeded message's trigger; `push` asks for notification permission.
        if what.hasPrefix("track:") { AppDNA.track(event: String(what.dropFirst(6))); return }
        if what == "push" { Task { let ok = await AppDNA.registerForPush(); TrackedEventLog.shared.note("notification permission → \(ok ? "granted" : "denied")") }; return }
        switch what {
        case "paywall": AppDNA.showPaywall(paywallId)
        case "onboarding": AppDNA.presentOnboarding(flowId: flowId)
        case "survey": AppDNA.showSurvey(surveyId)
        case "screen": AppDNA.showScreen(screenId)
        default: NSLog("AppDNA-E2E unknown surface \(what)")
        }
    }
}
