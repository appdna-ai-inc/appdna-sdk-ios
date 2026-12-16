import XCTest
import SwiftUI
import UIKit
import StoreKit
import StoreKitTest
@testable import AppDNASDK

/*
 A PENDING PURCHASE NEVER SHOWS THE FAILURE BANNER, AUTHORED OR NOT.

 Driven end to end inside the simulator: a live `SKTestSession` with Ask to Buy on, the REAL
 `StoreKit2Bridge`, the REAL `PaywallManager.handlePurchase`, and a REAL `PaywallRenderer` in a key
 window whose pixels are read. The paywall authors `post_purchase.on_failure` as `show_error`, the
 shape that used to put "Payment failed" over a purchase that had not failed.

 - pending (Ask to Buy): the host still gets `onPaywallPurchaseFailed(errorType: "pending")` and one
   `purchase_pending`; no `.paywallPurchaseFailure` is posted and no banner red is drawn; the CTA comes
   back (`.paywallPurchaseEnded`). Then the parent approves, and the purchase completes through the
   SDK's transaction observer: one `purchase_completed`, the transaction finished.
 - the control: the same paywall and the same authored `on_failure`, with the store FAILING the
   purchase: the banner is posted and drawn. Without it, "no banner" could come from a renderer or a
   harness that cannot show one at all.
*/
@MainActor
final class PendingPurchaseNoFailureBannerSessionTests: XCTestCase {

    private var session: SKTestSession!
    private var suiteName = ""
    private var defaults: UserDefaults!
    private var events: [SDKEvent] = []
    private var tracker: EventTracker!
    private var queue: PurchaseDeliveryQueue!
    private let size = CGSize(width: 393, height: 852)
    private let monthly = "ai.appdna.test.monthly"
    private let authoredMessage = "Payment failed. Please try again."

    override func setUp() async throws {
        try await super.setUp()
        // StoreKit purchases run only inside an app (HostApp/AppDNAHostTests compiles this file); the package's own
        // test target has no scene, and there `Product.purchase()` never completes.
        guard UIApplication.shared.connectedScenes.contains(where: { $0 is UIWindowScene }) else {
            throw XCTSkip("needs an app-hosted test target (HostApp/AppDNAHostTests): no StoreKit purchase completes hostless")
        }
        AppDNA.shutdown()
        guard let url = Bundle.module.url(forResource: "AppDNATestProducts", withExtension: "storekit") else {
            throw XCTSkip("AppDNATestProducts.storekit is not in the test bundle")
        }
        session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        PendingPurchaseAttribution.resetForTesting()
        suiteName = "ai.appdna.sdk.test.pending.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        events = []
        tracker = EventTracker(identityManager: IdentityManager(keychainStore: KeychainStore(service: "t.\(UUID())")))
        tracker.eventSink = { [weak self] in self?.events.append($0) }
        queue = PurchaseDeliveryQueue(environment: PurchaseDeliveryQueue.Environment(
            defaults: defaults, now: Date.init, currentToken: { nil }, firstIdentifiedToken: { nil },
            deliveringDelegate: { nil }, tracker: { [weak self] in self?.tracker }
        ))
        // A first purchase in a fresh simulator can hang: warm the store up with a throwaway consumable, bounded.
        let warmed = XCTestExpectation(description: "store warm-up")
        Task.detached {
            if let coins = try? await Product.products(for: ["ai.appdna.test.coins"]).first,
               case .success(.verified(let t))? = try? await coins.purchase() { await t.finish() }
            warmed.fulfill()
        }
        _ = await XCTWaiter().fulfillment(of: [warmed], timeout: 30)
        session.clearTransactions()
    }

    override func tearDown() async throws {
        session?.askToBuyEnabled = false
        session?.failTransactionsEnabled = false
        session?.clearTransactions()
        defaults?.removePersistentDomain(forName: suiteName)
        try await super.tearDown()
    }

    // MARK: - helpers

    private func paywall() throws -> PaywallConfig {
        let json = """
        {
          "id": "pw_pending_banner",
          "plans": [ { "product_id": "\(monthly)", "label": "Monthly", "price_display": "$9.99", "is_default": true } ],
          "layout": {
            "type": "stack",
            "background": { "type": "color", "value": "#FFFFFF" },
            "sections": [
              { "type": "header", "config": { "title": "Choose a plan" } },
              { "type": "plans", "config": { "plan_display_style": "vertical_stack", "plans": [
                { "product_id": "\(monthly)", "label": "Monthly", "price_display": "$9.99", "is_default": true }
              ] } },
              { "type": "cta", "config": { "cta": { "text": "Continue" } } }
            ]
          },
          "post_purchase": { "on_failure": { "action": "show_error", "message": "\(authoredMessage)" } }
        }
        """
        return try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
    }

    final class DelegateSpy: AppDNAPaywallDelegate {
        var failed: [String] = []
        var completed: [String] = []
        func onPaywallPresented(paywallId: String) {}
        func onPaywallPurchaseStarted(paywallId: String, productId: String) {}
        func onPaywallPurchaseCompleted(paywallId: String, productId: String, transaction: TransactionInfo) { completed.append(productId) }
        func onPaywallPurchaseFailed(paywallId: String, error: Error, errorType: String, productId: String?) { failed.append(errorType) }
        func onPaywallDismissed(paywallId: String) {}
        func onPaywallRestoreStarted(paywallId: String) {}
        func onPaywallRestoreCompleted(paywallId: String, productIds: [String]) {}
        func onPaywallRestoreFailed(paywallId: String, error: Error) {}
    }

    private func waitUntil(_ timeout: TimeInterval, _ condition: () async -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if await condition() { return true }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        return await condition()
    }

    private func count(_ name: String) -> Int { events.filter { $0.event_name == name }.count }

    /// Banner red (`Color.red.opacity(0.9)` over white), as `PaywallFailureBannerRenderTests` reads it.
    private func redPixels(_ image: UIImage) throws -> Int {
        let cg = try XCTUnwrap(image.cgImage)
        let w = cg.width, h = cg.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let drawn: Bool = bytes.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(
                data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        XCTAssertTrue(drawn, "could not read the rendered pixels")
        var n = 0
        for i in stride(from: 0, to: bytes.count, by: 4) where bytes[i] > 200 && bytes[i + 1] < 110 && bytes[i + 2] < 110 { n += 1 }
        return n
    }

    private final class Run {
        var failureNotes = 0
        var endedNotes = 0
        var spy = DelegateSpy()
        var red = 0
        var image: UIImage?
    }

    /// One paywall tap through the real manager and bridge, with the real renderer on screen.
    private func tapAndRender(file: String) async throws -> Run {
        let config = try paywall()
        let view = PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .frame(width: size.width, height: size.height)
        let host = UIHostingController(rootView: view)
        host.view.bounds = CGRect(origin: .zero, size: size)
        let window = SceneWindow.make(width: size.width, height: size.height)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        try await Task.sleep(nanoseconds: 800_000_000)

        let run = Run()
        let failObs = NotificationCenter.default.addObserver(forName: .paywallPurchaseFailure, object: nil, queue: nil) { _ in run.failureNotes += 1 }
        let endObs = NotificationCenter.default.addObserver(forName: .paywallPurchaseEnded, object: nil, queue: nil) { _ in run.endedNotes += 1 }
        defer { NotificationCenter.default.removeObserver(failObs); NotificationCenter.default.removeObserver(endObs) }

        let cache = ConfigCache(ttl: 3600, suiteName: "ai.appdna.sdk.pending.\(UUID().uuidString)")
        let rcm = RemoteConfigManager(firestorePath: "orgs/o/apps/a", configCache: cache, configTTL: 3600)
        let manager = PaywallManager(
            remoteConfigManager: rcm,
            billingBridge: StoreKit2Bridge(deliveryQueue: queue),
            billingPolicy: BillingOwnership.policy(for: .storeKit2, bridgeLinked: true),
            eventTracker: tracker
        )
        let plan = try XCTUnwrap(config.plans?.first { $0.productId == monthly }, "the paywall has no plan for \(monthly)")
        manager.handlePurchase(paywallId: config.id ?? "pw_pending_banner", plan: plan, config: config, delegate: run.spy, viewController: host)
        let terminal = await waitUntil(30) { !run.spy.failed.isEmpty || !run.spy.completed.isEmpty }
        XCTAssertTrue(terminal, "the purchase reached no terminal delegate call")
        // Give the post-purchase route and the renderer time to draw whatever they will draw.
        try await Task.sleep(nanoseconds: 1_500_000_000)
        let image = UIGraphicsImageRenderer(size: size).image { ctx in host.view.layer.render(in: ctx.cgContext) }
        try? image.pngData()?.write(to: URL(fileURLWithPath: "/tmp/i3442-\(file).png"))
        run.red = try redPixels(image)
        run.image = image
        NSLog("[i3442] \(file): delegate failed=\(run.spy.failed) completed=\(run.spy.completed) failureNotes=\(run.failureNotes) endedNotes=\(run.endedNotes) redPixels=\(run.red) events=\(events.map(\.event_name))")
        window.isHidden = true
        return run
    }

    // MARK: - tests

    func testAskToBuyPendingShowsNoBannerEvenWithOnFailureAuthoredThenCompletesOnApproval() async throws {
        let observer = SubscriptionStatusObserver(eventTracker: tracker, defaults: defaults, mode: .storeKitOwned,
                                                  emitsLifecycleEvents: true, deliveryQueue: queue)
        observer.start()
        defer { observer.stop() }

        session.askToBuyEnabled = true
        let run = try await tapAndRender(file: "pending-ask-to-buy")
        session.askToBuyEnabled = false

        XCTAssertEqual(run.spy.failed, ["pending"], "the host is still told the purchase is pending")
        XCTAssertEqual(count("purchase_pending"), 1, "\(events.map(\.event_name))")
        XCTAssertEqual(count("purchase_failed"), 0)
        XCTAssertEqual(run.failureNotes, 0, "a pending purchase posted the failure banner")
        XCTAssertEqual(run.red, 0, "a pending purchase drew banner red on the paywall")
        XCTAssertGreaterThanOrEqual(run.endedNotes, 1, "the CTA came back (purchase ended)")

        // The parent approves: the purchase completes later, through the SDK's observer.
        let pendingTx = try XCTUnwrap(session.allTransactions().first { $0.productIdentifier == monthly && $0.pendingAskToBuyConfirmation })
        try session.approveAskToBuyTransaction(identifier: pendingTx.identifier)
        let completed = await waitUntil(20) { self.count("purchase_completed") >= 1 }
        XCTAssertTrue(completed, "the approved purchase was not reported: \(events.map(\.event_name))")
        XCTAssertEqual(count("purchase_completed"), 1, "\(events.map(\.event_name))")
        // #3455 — the approval arrives through `Transaction.updates`, after the paywall's purchase() returned; it is
        // still attributed to the paywall that left it pending (it reported `paywall_id: ""` before).
        let done = events.last { $0.event_name == "purchase_completed" }?.properties?.mapValues(\.value)
        XCTAssertEqual(done?["paywall_id"] as? String, "pw_pending_banner", "the approval lost its paywall: \(String(describing: done))")
        NSLog("[i3442] approved: events=\(events.map(\.event_name)) paywall_id=\(String(describing: done?["paywall_id"]))")
    }

    func testControlARealStoreFailureWithTheSameAuthoredOnFailureShowsTheBanner() async throws {
        session.failTransactionsEnabled = true
        session.failureError = .unknown
        let run = try await tapAndRender(file: "control-store-failure")
        session.failTransactionsEnabled = false

        XCTAssertEqual(run.spy.failed.count, 1)
        XCTAssertNotEqual(run.spy.failed.first, "pending")
        XCTAssertEqual(run.failureNotes, 1, "a real failure did not post the authored banner")
        XCTAssertGreaterThan(run.red, 5_000, "a real failure drew no banner")
    }
}
