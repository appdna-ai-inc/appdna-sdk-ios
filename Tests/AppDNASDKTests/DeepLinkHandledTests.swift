import XCTest
@testable import AppDNASDK

/// `deep_link_handled` on iOS, and the push-tap → deep-link route that never existed.
///
/// THE BUG (two halves):
///   1. iOS never emitted `deep_link_handled`. Android has always emitted it
///      (`AppDNAModules.kt:676`), so every deep-link-attributed session was missing from iOS
///      analytics — a hole in the attribution data, not a cosmetic gap.
///   2. iOS's push tap handler routed ONLY `show_screen`. A push whose action was a deep link did
///      nothing at all: no navigation, no delegate call, no event. Android routes it
///      (`AppDNA.kt:1391/1397`).
///
/// Event name and props are Android's verbatim: `deep_link_handled` / `{"url": <absolute string>}`.
final class DeepLinkHandledTests: XCTestCase {

    private final class SpyDeepLinkDelegate: AppDNADeepLinkDelegate {
        private(set) var url: URL?
        private(set) var params: [String: String] = [:]
        private(set) var urls: [String] = []
        func onDeepLinkReceived(url: URL, params: [String: String]) {
            self.url = url
            self.urls.append(url.absoluteString)
            self.params = params
        }
    }

    // MARK: - The emission

    func testHandleURLEmitsDeepLinkHandledWithTheUrlProp() throws {
        let module = AppDNA.DeepLinksModule()
        let delegate = SpyDeepLinkDelegate()
        module.setDelegate(delegate)

        var events: [(String, [String: Any])] = []
        module.trackEvent = { name, props in events.append((name, props)) }

        let url = try XCTUnwrap(URL(string: "myapp://workout/123?src=push"))
        module.handleURL(url)

        // The host is told.
        XCTAssertEqual(delegate.url, url)
        XCTAssertEqual(delegate.params["src"], "push")

        // Analytics sees it — this is the half that never happened on iOS.
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events[0].0, "deep_link_handled")
        XCTAssertEqual(events[0].1["url"] as? String, "myapp://workout/123?src=push")
        // Exactly one prop — Android sends `mapOf("url" to url)` and nothing else.
        XCTAssertEqual(events[0].1.count, 1)
    }

    /// The contract lives in one place so the two platforms cannot drift.
    func testAnalyticsContractMatchesAndroid() throws {
        XCTAssertEqual(DeepLinkAnalytics.event, "deep_link_handled")
        let url = try XCTUnwrap(URL(string: "myapp://home"))
        XCTAssertEqual(DeepLinkAnalytics.props(url: url)["url"] as? String, "myapp://home")
    }

    /// A vetoed URL emits nothing — a suppressed deep link is not a handled deep link.
    func testVetoedURLEmitsNothing() throws {
        let module = AppDNA.DeepLinksModule()
        let delegate = SpyDeepLinkDelegate()
        module.setDelegate(delegate)

        var events: [(String, [String: Any])] = []
        module.trackEvent = { name, props in events.append((name, props)) }
        module.asyncShouldOpen = { _, _ in false }

        module.handleURL(try XCTUnwrap(URL(string: "myapp://blocked")))

        let settled = expectation(description: "veto task settles")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { settled.fulfill() }
        wait(for: [settled], timeout: 2.0)

        XCTAssertTrue(events.isEmpty)
        XCTAssertNil(delegate.url)
    }

    // MARK: - Cold start: a link that arrives before the host's delegate (#2759)

    /// A push tapped while the app was not running is routed right after `configure`, often before the host has
    /// set its deep-link delegate. RED before #2759: `delegate?.onDeepLinkReceived` went to nil and the link was
    /// lost, so the host opened on its home screen.
    func testALinkThatArrivesBeforeTheDelegateIsDeliveredWhenTheDelegateIsSet() throws {
        let module = AppDNA.DeepLinksModule()
        var events: [String] = []
        module.trackEvent = { name, _ in events.append(name) }

        let url = try XCTUnwrap(URL(string: "myapp://settings?tab=account"))
        module.handleURL(url)
        XCTAssertEqual(module.pendingCount, 1, "held, not dropped")
        XCTAssertTrue(events.isEmpty, "not 'handled' while nobody has received it")

        let delegate = SpyDeepLinkDelegate()
        module.setDelegate(delegate)
        XCTAssertEqual(delegate.url, url)
        XCTAssertEqual(delegate.params["tab"], "account")
        XCTAssertEqual(events, ["deep_link_handled"])
        XCTAssertEqual(module.pendingCount, 0)

        // Delivered ONCE: setting a delegate again does not replay it.
        let second = SpyDeepLinkDelegate()
        module.setDelegate(second)
        XCTAssertNil(second.url)
    }

    /// A link held longer than the max age is dropped: navigating there minutes later is not what the tap asked for.
    func testAStaleHeldLinkIsNotDelivered() throws {
        let module = AppDNA.DeepLinksModule()
        var clock = Date(timeIntervalSince1970: 1_000)
        module.now = { clock }
        module.handleURL(try XCTUnwrap(URL(string: "myapp://old")))
        clock = clock.addingTimeInterval(AppDNA.DeepLinksModule.pendingMaxAge + 1)
        module.handleURL(try XCTUnwrap(URL(string: "myapp://fresh")))
        let delegate = SpyDeepLinkDelegate()
        module.setDelegate(delegate)
        XCTAssertEqual(delegate.urls, ["myapp://fresh"], "only the fresh link is delivered")
    }

    /// Control: with a delegate already set the link is delivered at once and nothing is held.
    func testWithADelegateNothingIsHeld() throws {
        let module = AppDNA.DeepLinksModule()
        let delegate = SpyDeepLinkDelegate()
        module.setDelegate(delegate)
        module.handleURL(try XCTUnwrap(URL(string: "myapp://now")))
        XCTAssertEqual(delegate.url?.absoluteString, "myapp://now")
        XCTAssertEqual(module.pendingCount, 0)
    }

    // MARK: - SPEC-561: the router (SDK-originated links)

    private func routerModule(configured: Bool) -> (AppDNA.DeepLinksModule, () -> [URL], () -> Void) {
        let module = AppDNA.DeepLinksModule()
        module.trackEvent = { _, _ in }
        var opened: [URL] = []
        module.systemOpen = { opened.append($0) }
        var scheduled: [() -> Void] = []
        module.schedule = { _, work in scheduled.append(work) }
        if configured { module.configuredAt = module.now() }
        return (module, { opened }, { scheduled.forEach { $0() }; scheduled = [] })
    }

    func testARoutedLinkReachesTheDelegateWithItsSourceAndTheOSIsNotAsked() throws {
        let (module, opened, _) = routerModule(configured: true)
        var props: [String: Any] = [:]
        module.trackEvent = { _, p in props = p }
        let delegate = SpyDeepLinkDelegate()
        module.setDelegate(delegate)
        module.route(try XCTUnwrap(URL(string: "myapp://settings?tab=account")), source: "in_app_message")
        XCTAssertEqual(delegate.urls, ["myapp://settings?tab=account"])
        XCTAssertEqual(delegate.params["appdna_source"], "in_app_message")
        XCTAssertEqual(delegate.params["tab"], "account")
        XCTAssertEqual(props["source"] as? String, "in_app_message")
        XCTAssertEqual(opened(), [])
    }

    /// Warm, no delegate: the OS opens it at once (a host scheme comes back into the host app). RED before SPEC-561
    /// for push: the link went to a nil delegate and nothing happened.
    func testWithNoDelegateOutsideTheColdStartWindowTheOSOpensItAtOnce() throws {
        let (module, opened, fire) = routerModule(configured: false)
        let savedSchemes = URLSafety.hostSchemes
        URLSafety.hostSchemes = ["myapp"]
        defer { URLSafety.hostSchemes = savedSchemes }
        let url = try XCTUnwrap(URL(string: "myapp://settings"))
        module.route(url, source: "push")
        XCTAssertEqual(opened(), [url])
        fire()
        XCTAssertEqual(opened(), [url], "once")
    }

    /// Cold: held; a delegate set inside the grace receives it, and the OS is never asked.
    func testColdStartLinkGoesToADelegateSetDuringTheGrace() throws {
        let (module, opened, fire) = routerModule(configured: true)
        module.route(try XCTUnwrap(URL(string: "myapp://settings")), source: "push")
        XCTAssertEqual(module.pendingCount, 1)
        XCTAssertEqual(opened(), [])
        let delegate = SpyDeepLinkDelegate()
        module.setDelegate(delegate)
        XCTAssertEqual(delegate.urls, ["myapp://settings"])
        XCTAssertEqual(delegate.params["appdna_source"], "push")
        fire()
        XCTAssertEqual(opened(), [], "delivered to the host, so the grace has nothing left to open")
    }

    /// Cold, and no delegate ever: after the grace the OS opens it.
    func testColdStartLinkFallsBackToTheOSAfterTheGrace() throws {
        let (module, opened, fire) = routerModule(configured: true)
        let savedSchemes = URLSafety.hostSchemes
        URLSafety.hostSchemes = ["myapp"]
        defer { URLSafety.hostSchemes = savedSchemes }
        var clock = Date()
        module.now = { clock }
        module.configuredAt = clock
        let url = try XCTUnwrap(URL(string: "myapp://settings"))
        module.route(url, source: "push")
        XCTAssertEqual(opened(), [], "held during the grace")
        clock = clock.addingTimeInterval(AppDNA.DeepLinksModule.coldStartGrace)
        fire()
        XCTAssertEqual(opened(), [url])
        XCTAssertEqual(module.pendingCount, 0)
    }

    /// The host's own `handleURL` never goes back to the OS: the OS gave it to the host, and handing it back loops.
    func testTheHostsOwnHandleURLIsNeverOpenedWithTheOS() throws {
        let (module, opened, fire) = routerModule(configured: true)
        module.handleURL(try XCTUnwrap(URL(string: "myapp://settings")))
        fire()
        XCTAssertEqual(opened(), [])
        XCTAssertEqual(module.pendingCount, 1)
    }

    // MARK: - #2766: the host's own shouldOpen

    private final class VetoDelegate: AppDNADeepLinkDelegate {
        var allow: Bool; var urls: [String] = []
        init(allow: Bool) { self.allow = allow }
        func shouldOpen(url: URL, params: [String: String]) -> Bool { allow }
        func onDeepLinkReceived(url: URL, params: [String: String]) { urls.append(url.absoluteString) }
    }

    /// RED before #2766: the native module never asked `shouldOpen`, so a host could not veto a link.
    func testTheHostsShouldOpenVetoSuppressesALinkAndItsEvent() throws {
        let module = AppDNA.DeepLinksModule()
        var events: [String] = []
        module.trackEvent = { name, _ in events.append(name) }
        let host = VetoDelegate(allow: false)
        module.setDelegate(host)
        module.handleURL(try XCTUnwrap(URL(string: "myapp://settings")))
        module.route(try XCTUnwrap(URL(string: "myapp://offer")), source: "push")
        XCTAssertEqual(host.urls, [])
        XCTAssertEqual(events, [])
        // Control: allowing delivers both.
        host.allow = true
        module.handleURL(try XCTUnwrap(URL(string: "myapp://settings")))
        XCTAssertEqual(host.urls, ["myapp://settings"])
        XCTAssertEqual(events, ["deep_link_handled"])
    }

    // MARK: - Push tap routing

    /// A push whose body action is a deep link now routes to the deep-link module. Before, the
    /// handler only matched `show_screen`, so this tap fell on the floor.
    func testPushBodyDeepLinkActionRoutesToDeepLink() {
        let payload = PushPayload(
            pushId: "p1",
            title: "t",
            body: "b",
            action: PushAction(type: "deep_link", value: "myapp://workout/123")
        )
        XCTAssertEqual(
            PushTapRouter.route(payload: payload, userInfo: [:], tappedActionId: nil),
            .deepLink("myapp://workout/123")
        )
    }

    /// A tapped BUTTON routes on that button's own action, not the body's — otherwise every button
    /// would go to the same place.
    func testTappedButtonRoutesOnItsOwnAction() {
        let payload = PushPayload(
            pushId: "p1",
            title: "t",
            body: "b",
            action: PushAction(type: "show_screen", value: "home"),
            actions: [
                PushAction(type: "deep_link", value: "myapp://offer", id: "btn_offer", label: "Offer"),
                PushAction(type: "show_screen", value: "settings", id: "btn_settings", label: "Settings"),
            ]
        )
        XCTAssertEqual(
            PushTapRouter.route(payload: payload, userInfo: [:], tappedActionId: "btn_offer"),
            .deepLink("myapp://offer")
        )
        XCTAssertEqual(
            PushTapRouter.route(payload: payload, userInfo: [:], tappedActionId: "btn_settings"),
            .showScreen("settings")
        )
        // Body tap (no button) falls back to the body action — unchanged behaviour.
        XCTAssertEqual(
            PushTapRouter.route(payload: payload, userInfo: [:], tappedActionId: nil),
            .showScreen("home")
        )
    }

    func testOpenUrlIsTreatedAsADeepLink() {
        let payload = PushPayload(
            pushId: "p1", title: "t", body: "b",
            action: PushAction(type: "open_url", value: "https://example.com/promo")
        )
        XCTAssertEqual(
            PushTapRouter.route(payload: payload, userInfo: [:], tappedActionId: nil),
            .deepLink("https://example.com/promo")
        )
    }

    func testNonRoutableActionsAreIgnored() {
        let dismiss = PushPayload(
            pushId: "p1", title: "t", body: "b",
            action: PushAction(type: "dismiss", value: "x")
        )
        XCTAssertEqual(PushTapRouter.route(payload: dismiss, userInfo: [:], tappedActionId: nil), .ignored)

        // A deep-link action with no target is not a destination.
        let empty = PushPayload(
            pushId: "p1", title: "t", body: "b",
            action: PushAction(type: "deep_link", value: "")
        )
        XCTAssertEqual(PushTapRouter.route(payload: empty, userInfo: [:], tappedActionId: nil), .ignored)

        // No action at all.
        let none = PushPayload(pushId: "p1", title: "t", body: "b")
        XCTAssertEqual(PushTapRouter.route(payload: none, userInfo: [:], tappedActionId: nil), .ignored)
    }

    // MARK: - routing ladder (rungs 1–4 read the RAW userInfo)

    private func ladder(_ userInfo: [AnyHashable: Any], tapped: String? = nil) -> PushTapRoute {
        let payload = PushPayloadParser.parse(userInfo: userInfo, title: "", body: "")
        return PushTapRouter.route(payload: payload, userInfo: userInfo, tappedActionId: tapped)
    }

    func testLadderScreenIdBeatsFirstButtonFallback() {
        let userInfo: [AnyHashable: Any] = [
            "appdna": "1", "push_id": "p", "screen_id": "s1",
            "actions": [["id": "b1", "action_type": "deep_link", "action_value": "x://b"]],
        ]
        XCTAssertEqual(ladder(userInfo), .showScreen("s1"))
        // The tapped button (rung 0) still wins.
        XCTAssertEqual(ladder(userInfo, tapped: "b1"), .deepLink("x://b"))
    }

    func testLadderCanonicalActionBeatsFlatAndScreenId() {
        let userInfo: [AnyHashable: Any] = [
            "action": ["type": "deep_link", "value": "x://canon"],
            "action_type": "show_screen", "action_value": "flat",
            "screen_id": "s1",
        ]
        XCTAssertEqual(ladder(userInfo), .deepLink("x://canon"))
    }

    func testLadderFlatActionBeatsScreenId() {
        XCTAssertEqual(
            ladder(["action_type": "deep_link", "action_value": "x://flat", "screen_id": "s1"]),
            .deepLink("x://flat")
        )
    }

    func testLadderDeepLinkKeyIsTheLastRawRung() {
        XCTAssertEqual(ladder(["deep_link": "x://dl"]), .deepLink("x://dl"))
        XCTAssertEqual(ladder(["screen_id": "s2", "deep_link": "x://dl"]), .showScreen("s2"))
    }

    func testLadderCanonicalActionAsJSONString() {
        XCTAssertEqual(ladder(["action": "{\"type\":\"show_screen\",\"value\":\"home\"}"]), .showScreen("home"))
    }
}
