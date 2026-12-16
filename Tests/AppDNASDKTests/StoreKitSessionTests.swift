// StoreKitSessionTests.swift
//
// The StoreKit half of the billing proof, driven by `SKTestSession`
// over `AppDNATestProducts.storekit` (no Apple account, no UI: dialogs disabled).
//
//   SubscriptionObserverOwnership (a) storeKit2: a forced renewal is FINISHED by the owning observer.
//                                  (b) revenueCat (unlinked): baseline, forced renewal → NO lifecycle event,
//                                      the renewal stays in `Transaction.unfinished`, entitlements still
//                                      read the product, the snapshot is persisted.
//                                  (c) adapty (unlinked): the same sequence → `subscription_renewed`
//                                      IS emitted, and the renewal still stays unfinished.
//   StoreKitRestoreNoNetwork       a storeKit2 restore succeeds with every network request failing, and
//                                  makes none (replaces device row C1-7i).
//   Purchase path                  charged price == product price for a plain monthly; free trial → 0 and
//                                  is_trial; pay-up-front intro → the intro price; is_consumable; a re-buy
//                                  of the lifetime product is `alreadyOwned`.
//   Late purchase                  an interrupted purchase resolved later arrives through
//                                  `Transaction.updates` → exactly one `purchase_completed`, then finished.
//   Unverified approval            an approval StoreKit cannot verify (simulated `invalidDeviceVerification`) is
//                                  reported once and finished only when the server verifies it; refused → not
//                                  reported, still unfinished.
//   Approved while nothing listened  an Ask to Buy purchase approved before the observer starts (no listener, or
//                                  between two listeners) is read from `Transaction.unfinished` at start →
//                                  reported once, finished; an unfinished one the purchase path already reported,
//                                  and an unfinished renewal, are finished without a report; one from before the
//                                  SDK first ran on the device, and any under a provider, are left alone.
//
// The spec calls SKTestSession inside the hostless SPM test target "unproven". If
// the session cannot be created here, every test SKIPS with that reason (the fallback target is the RN
// pod's app-hosted `test_spec`); the emission half is always asserted hostless in
// SubscriptionObserverEmissionTests.

import XCTest
import StoreKit
import StoreKitTest
@testable import AppDNASDK

final class StoreKitSessionTests: XCTestCase {

    private var session: SKTestSession!
    private var observer: SubscriptionStatusObserver?
    private var suiteName = ""
    private var defaults: UserDefaults!
    private var events: [SDKEvent] = []
    private var tracker: EventTracker!
    private var queue: PurchaseDeliveryQueue!

    override func setUpWithError() throws {
        try super.setUpWithError()
        // Inside the host app, the app's own SDK owns the store and would finish the transactions these observers watch.
        AppDNA.shutdown()
        guard let url = Bundle.module.url(forResource: "AppDNATestProducts", withExtension: "storekit") else {
            throw XCTSkip("AppDNATestProducts.storekit is not in the test bundle")
        }
        do {
            session = try SKTestSession(contentsOf: url)
        } catch {
            throw XCTSkip("SKTestSession cannot run in this (hostless) test target: \(error)")
        }
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()

        suiteName = "ai.appdna.sdk.test.sk.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        events = []
        tracker = EventTracker(identityManager: IdentityManager(keychainStore: KeychainStore(service: "t.\(UUID())")))
        tracker.eventSink = { [weak self] in self?.events.append($0) }
        try probePurchasesWork()
        queue = PurchaseDeliveryQueue(environment: PurchaseDeliveryQueue.Environment(
            defaults: defaults, now: Date.init, currentToken: { nil }, firstIdentifiedToken: { nil },
            deliveringDelegate: { nil }, tracker: { [weak self] in self?.tracker }
        ))
    }

    override func tearDown() {
        observer?.stop()
        observer = nil
        session?.clearTransactions()
        defaults?.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    // MARK: - Helpers

    /// SKTestSession purchases in the HOSTLESS SPM test target are "unproven". On
    /// the Mac bridge (Xcode 26, iOS 26 simulator) `Product.purchase()` there fails with an unknown
    /// StoreKit error, so these tests skip with that reason and the SPM run stays honest; the fallback
    /// is the RN pod's app-hosted `test_spec`. Probed once per process with a consumable.
    private static var purchaseProbe: String??

    private func probePurchasesWork() throws {
        if Self.purchaseProbe == nil {
            // The main run loop keeps running while the probe waits: in an app, `purchase()` needs the main actor, and a
            // blocked main thread made every probe time out there.
            let finished = XCTestExpectation(description: "purchase probe")
            var failure: String?
            Task.detached {
                do {
                    guard let coins = try await Product.products(for: ["ai.appdna.test.coins"]).first else {
                        failure = "the .storekit products did not load"
                        finished.fulfill(); return
                    }
                    let result = try await coins.purchase()
                    if case .success(.verified(let t)) = result { await t.finish() } else { failure = "purchase result \(result)" }
                } catch {
                    failure = "Product.purchase() threw \(error)"
                }
                finished.fulfill()
            }
            if XCTWaiter().wait(for: [finished], timeout: 20) != .completed { failure = "purchase probe timed out" }
            Self.purchaseProbe = .some(failure)
            session.clearTransactions()
        }
        if let reason = Self.purchaseProbe ?? nil {
            throw XCTSkip("SKTestSession purchases do not run in this hostless test target (\(reason)); the same tests run inside the host app (HostApp, AppDNAHostTests).")
        }
    }

    private func unfinishedIds(productId: String) async -> [UInt64] {
        var ids: [UInt64] = []
        for await result in Transaction.unfinished {
            if case .verified(let t) = result, t.productID == productId { ids.append(t.id) }
        }
        return ids
    }

    private func buyWithoutFinishing(_ productId: String) async throws -> Transaction {
        let products = try await Product.products(for: [productId])
        let product = try XCTUnwrap(products.first)
        let result = try await product.purchase()
        guard case .success(.verified(let transaction)) = result else {
            throw XCTSkip("SKTestSession purchase did not succeed in this target: \(result)")
        }
        return transaction
    }

    private func waitUntil(_ timeout: TimeInterval = 5, _ condition: () async -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if await condition() { return true }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        return await condition()
    }

    private func makeObserver(mode: SubscriptionObserverMode, emits: Bool) -> SubscriptionStatusObserver {
        SubscriptionStatusObserver(
            eventTracker: tracker, defaults: defaults, mode: mode,
            emitsLifecycleEvents: emits, deliveryQueue: queue
        )
    }

    // MARK: - (a) storeKit2 finishes

    func testStoreKit2ObserverFinishesARenewal() async throws {
        let obs = makeObserver(mode: .storeKitOwned, emits: true)
        observer = obs
        obs.start()
        _ = try await StoreKit2Bridge(deliveryQueue: queue).purchase(productId: "ai.appdna.test.monthly", appAccountToken: nil)
        try session.forceRenewalOfSubscription(productIdentifier: "ai.appdna.test.monthly")
        let drained = await waitUntil { await self.unfinishedIds(productId: "ai.appdna.test.monthly").isEmpty }
        XCTAssertTrue(drained, "the owning observer finishes the renewal")
    }

    // MARK: - (b) revenueCat never finishes, never emits lifecycle

    func testRevenueCatObserverNeverFinishesAndEmitsNothing() async throws {
        let obs = makeObserver(mode: .providerOwned, emits: false)
        observer = obs
        _ = try await buyWithoutFinishing("ai.appdna.test.monthly")
        await obs.reconcile()                                            // baseline
        try session.forceRenewalOfSubscription(productIdentifier: "ai.appdna.test.monthly")
        try? await Task.sleep(nanoseconds: 500_000_000)
        await obs.reconcile()
        XCTAssertFalse(events.contains { $0.event_name.hasPrefix("subscription_") }, "owner Q2: no device lifecycle events")
        let unfinished = await unfinishedIds(productId: "ai.appdna.test.monthly")
        XCTAssertFalse(unfinished.isEmpty, "the SDK finished nothing — the renewal is still unfinished")
        XCTAssertFalse(obs.loadSnapshot().isEmpty, "the snapshot is still persisted")
        let entitlements = await ExternalProviderBridge(provider: .revenueCat).getEntitlements(appAccountToken: nil)
        XCTAssertTrue(entitlements.contains("ai.appdna.test.monthly"), "entitlements still read from the store")
    }

    // MARK: - (c) adapty emits, never finishes

    func testAdaptyObserverEmitsRenewalButNeverFinishes() async throws {
        let obs = makeObserver(mode: .providerOwned, emits: true)
        observer = obs
        _ = try await buyWithoutFinishing("ai.appdna.test.monthly")
        await obs.reconcile()                                            // baseline
        try session.forceRenewalOfSubscription(productIdentifier: "ai.appdna.test.monthly")
        let renewed = await waitUntil {
            await obs.reconcile()
            return self.events.contains { $0.event_name == "subscription_renewed" }
        }
        XCTAssertTrue(renewed, "LD-R10-1: Adapty keeps device lifecycle events")
        let unfinished = await unfinishedIds(productId: "ai.appdna.test.monthly")
        XCTAssertFalse(unfinished.isEmpty, "…and the SDK still finishes nothing")
    }

    // MARK: - Restore without network (replaces C1-7i)

    func testStoreKit2RestoreSucceedsAndMakesNoNetworkCall() async throws {
        _ = try await StoreKit2Bridge(deliveryQueue: queue).purchase(productId: "ai.appdna.test.lifetime", appAccountToken: nil)
        FailingURLProtocol.requests = 0
        URLProtocol.registerClass(FailingURLProtocol.self)
        defer { URLProtocol.unregisterClass(FailingURLProtocol.self) }
        let restored = try await StoreKit2Bridge(deliveryQueue: queue).restore(appAccountToken: nil)
        XCTAssertTrue(restored.contains("ai.appdna.test.lifetime"))
        XCTAssertEqual(FailingURLProtocol.requests, 0, "a storeKit2 restore makes no network call")
    }

    final class FailingURLProtocol: URLProtocol {
        static var requests = 0
        override class func canInit(with request: URLRequest) -> Bool { requests += 1; return true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)) }
        override func stopLoading() {}
    }

    // MARK: - Purchase path: charged price, trial, consumable, re-buy

    func testPlainMonthlyReportsTheChargedPriceEqualToTheProductPrice() async throws {
        let products = try await Product.products(for: ["ai.appdna.test.monthly"])
        let product = try XCTUnwrap(products.first)
        let result = try await StoreKit2Bridge(deliveryQueue: queue).purchase(productId: product.id, appAccountToken: nil)
        XCTAssertEqual(result.price, NSDecimalNumber(decimal: product.price).doubleValue, accuracy: 1e-9)
        XCTAssertEqual(result.isTrial, false)
        XCTAssertFalse(result.isConsumable)
        XCTAssertTrue(result.isSubscription)
        XCTAssertNotNil(result.originalTransactionId)
    }

    func testFreeTrialIsTrialWithPriceZero() async throws {
        let result = try await StoreKit2Bridge(deliveryQueue: queue).purchase(productId: "ai.appdna.test.monthly_trial", appAccountToken: nil)
        XCTAssertEqual(result.isTrial, true)
        XCTAssertEqual(PurchaseSuccessEvents.properties(paywallId: nil, result: result)["price"] as? Double, 0)
    }

    func testPaidIntroReportsTheIntroPriceAndIsNotATrial() async throws {
        let result = try await StoreKit2Bridge(deliveryQueue: queue).purchase(productId: "ai.appdna.test.monthly_paidintro", appAccountToken: nil)
        XCTAssertEqual(result.isTrial, false)
        XCTAssertEqual(result.price, 2.99, accuracy: 1e-9)
    }

    func testConsumableFlagAndLifetimeRebuyIsAlreadyOwned() async throws {
        let bridge = StoreKit2Bridge(deliveryQueue: queue)
        let coins = try await bridge.purchase(productId: "ai.appdna.test.coins", appAccountToken: nil)
        XCTAssertTrue(coins.isConsumable)
        XCTAssertFalse(coins.alreadyOwned)

        let first = try await bridge.purchase(productId: "ai.appdna.test.lifetime", appAccountToken: nil)
        XCTAssertFalse(first.isConsumable)
        XCTAssertFalse(first.alreadyOwned)
        let second = try await bridge.purchase(productId: "ai.appdna.test.lifetime", appAccountToken: nil)
        XCTAssertTrue(second.alreadyOwned, "a re-buy of an owned non-consumable is flagged")
    }

    // MARK: - During the observer's first pass

    /// The real first pass, `seconds` slower.
    private func slowPassObserver(_ seconds: Double) -> SubscriptionStatusObserver {
        SubscriptionStatusObserver(eventTracker: tracker, defaults: defaults, mode: .storeKitOwned, emitsLifecycleEvents: true,
                                   loadCurrent: { [weak self] in
                                       if self?.takeFirstPass() == true { try? await Task.sleep(nanoseconds: UInt64(seconds * 1e9)) }
                                       return await SubscriptionStatusObserver.storeKitSnapshot()
                                   }, deliveryQueue: queue)
    }
    private let passLock = NSLock()
    private var firstPassTaken = false
    private func takeFirstPass() -> Bool { passLock.lock(); defer { firstPassTaken = true; passLock.unlock() }; return !firstPassTaken }

    private func askToBuy(_ productId: String) async throws -> UInt {
        session.askToBuyEnabled = true
        let products = try await Product.products(for: [productId])
        _ = try await XCTUnwrap(products.first).purchase()
        session.askToBuyEnabled = false
        return try XCTUnwrap(session.allTransactions().first { $0.productIdentifier == productId && $0.pendingAskToBuyConfirmation }).identifier
    }

    private func count(_ name: String) -> Int { events.filter { $0.event_name == name }.count }

    /// A purchase approved while the first pass runs is reported once and finished, and the subscription is in the
    /// snapshot: the same as when it is approved after that pass.
    func testAnApprovalDuringTheFirstPassEndsLikeOneAfterIt() async throws {
        let monthly = "ai.appdna.test.monthly"
        var ends: [[String]] = []
        for slow in [3.0, 0.0] {
            session.clearTransactions(); events = []; firstPassTaken = false
            defaults.removePersistentDomain(forName: suiteName)
            queue = PurchaseDeliveryQueue(environment: .init(defaults: defaults, now: Date.init, currentToken: { nil }, firstIdentifiedToken: { nil },
                                                             deliveringDelegate: { nil }, tracker: { [weak self] in self?.tracker }))
            let id = try await askToBuy(monthly)
            let obs = slowPassObserver(slow)
            observer = obs
            obs.start()
            try await Task.sleep(nanoseconds: 1_000_000_000)
            try session.approveAskToBuyTransaction(identifier: id)
            let reported = await waitUntil(12) { self.count("purchase_completed") >= 1 && obs.loadSnapshot()[monthly] != nil }
            XCTAssertTrue(reported, "first pass \(slow) s: \(events.map(\.event_name)), snapshot \(obs.loadSnapshot().keys)")
            try await Task.sleep(nanoseconds: 1_000_000_000)
            let unfinished = await unfinishedIds(productId: monthly)
            XCTAssertTrue(unfinished.isEmpty, "first pass \(slow) s: finished")
            ends.append(events.map(\.event_name).sorted() + obs.loadSnapshot().keys.sorted())
            obs.stop()
        }
        XCTAssertEqual(ends[0], ends[1])
        XCTAssertEqual(ends[0].filter { $0 == "purchase_completed" }.count, 1, "once: \(ends[0])")
    }

    func testARenewalDuringTheFirstPassIsNotAPurchase() async throws {
        let monthly = "ai.appdna.test.monthly"
        let bought = try await buyWithoutFinishing(monthly)
        await bought.finish()
        let obs = slowPassObserver(3)
        observer = obs
        obs.start()
        try await Task.sleep(nanoseconds: 1_000_000_000)
        try session.forceRenewalOfSubscription(productIdentifier: monthly)
        let renewed = await waitUntil(5) { self.session.allTransactions().filter { $0.productIdentifier == monthly }.count >= 2 }
        XCTAssertTrue(renewed, "control: there is a renewal")
        try await Task.sleep(nanoseconds: 4_000_000_000)
        XCTAssertEqual(count("purchase_completed"), 0, "\(events.map(\.event_name))")
        let unfinished = await unfinishedIds(productId: monthly)
        XCTAssertTrue(unfinished.isEmpty, "the renewal is finished")
    }

    /// A subscriber from before the SDK: bought and finished without it. The renewal, with the app open, is no new purchase.
    func testAnOldSubscriberWhoRenewsIsNotANewPurchase() async throws {
        let monthly = "ai.appdna.test.monthly"
        let bought = try await buyWithoutFinishing(monthly)
        await bought.finish()
        try await Task.sleep(nanoseconds: 2_000_000_000)
        let openAtStart = await unfinishedIds(productId: monthly)
        NSLog("STOREKIT-DIAG old-subscriber bought=\(bought.id) unfinished-at-start=\(openAtStart)")
        let obs = makeObserver(mode: .storeKitOwned, emits: true)
        observer = obs
        obs.start()
        try await Task.sleep(nanoseconds: 2_000_000_000)
        try session.forceRenewalOfSubscription(productIdentifier: monthly)
        try await Task.sleep(nanoseconds: 4_000_000_000)
        XCTAssertEqual(session.allTransactions().filter { $0.productIdentifier == monthly }.count, 2, "control: renewed")
        let reported = events.map { "\($0.event_name):\($0.properties?["transaction_id"]?.value ?? "-")" }
        XCTAssertEqual(count("purchase_completed"), 0, "bought \(bought.id), unfinished at start \(openAtStart); \(reported)")
        XCTAssertEqual(count("subscription_started"), 0)
    }

    /// A real approval that renews at once (a sandbox month is minutes long) is still a purchase, once.
    func testAnApprovalThatRenewsAtOnceIsReportedOnce() async throws {
        let monthly = "ai.appdna.test.monthly"
        let id = try await askToBuy(monthly)
        let obs = makeObserver(mode: .storeKitOwned, emits: true)
        observer = obs
        obs.start()
        try await Task.sleep(nanoseconds: 2_000_000_000)
        try session.approveAskToBuyTransaction(identifier: id)
        try session.forceRenewalOfSubscription(productIdentifier: monthly)
        _ = await waitUntil(10) { self.count("purchase_completed") >= 1 }
        try await Task.sleep(nanoseconds: 2_000_000_000)
        XCTAssertEqual(count("purchase_completed"), 1, "\(events.map(\.event_name))")
    }

    // MARK: - Late purchase (interrupted)

    func testInterruptedPurchaseIsReportedOnceThroughUpdatesThenFinished() async throws {
        let obs = makeObserver(mode: .storeKitOwned, emits: true)
        observer = obs
        obs.start()
        session.interruptedPurchasesEnabled = true
        _ = try? await StoreKit2Bridge(deliveryQueue: queue).purchase(productId: "ai.appdna.test.coins", appAccountToken: nil)
        session.interruptedPurchasesEnabled = false
        guard let interrupted = session.allTransactions().last(where: { $0.productIdentifier == "ai.appdna.test.coins" }) else {
            throw XCTSkip("SKTestSession produced no interrupted transaction in this target")
        }
        try session.resolveIssueForTransaction(identifier: interrupted.identifier)
        let reported = await waitUntil { self.events.contains { $0.event_name == "purchase_completed" } }
        XCTAssertTrue(reported, "the late purchase is reported")
        XCTAssertEqual(events.filter { $0.event_name == "purchase_completed" }.count, 1)
        XCTAssertEqual(events.first { $0.event_name == "purchase_completed" }?.properties?["paywall_id"]?.value as? String, "")
        let finished = await waitUntil { await self.unfinishedIds(productId: "ai.appdna.test.coins").isEmpty }
        XCTAssertTrue(finished, "…then finished")
        let queued = await queue.queuedIds()
        XCTAssertEqual(queued.count, 1, "queued for delivery (no delegate here)")
    }

    // MARK: - Unverified approval (StoreKit's device check fails)

    /// StoreKit reports an approved Ask to Buy purchase as unverified (`invalidDeviceVerification`, simulated by the
    /// test session as Apple's test store does for some approvals). Nothing is granted locally: the server decides.
    /// Verified there → reported once and finished. Refused → not reported, still unfinished.
    func testAnUnverifiedApprovalIsReportedOnlyWhenTheServerVerifiesIt() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("SKTestSession simulated errors need iOS 17") }
        let monthly = "ai.appdna.test.monthly"
        // The simulated error belongs to the test environment, not to this test: never leave it set for the next one.
        addTeardownBlock { [session] in try? await session?.setSimulatedError(nil, forAPI: .verification) }
        for verdict in [UnverifiedTransactionCheck.Verdict.verified, .rejected("HTTP 400")] {
            session.clearTransactions(); events = []
            defaults.removePersistentDomain(forName: suiteName)
            queue = PurchaseDeliveryQueue(environment: .init(defaults: defaults, now: Date.init, currentToken: { nil }, firstIdentifiedToken: { nil },
                                                             deliveringDelegate: { nil }, tracker: { [weak self] in self?.tracker }))
            let checks = CheckCounter()
            let obs = SubscriptionStatusObserver(eventTracker: tracker, defaults: defaults, mode: .storeKitOwned, emitsLifecycleEvents: true,
                                                 deliveryQueue: queue, serverCheck: { entry in
                                                     checks.add(entry.productId)
                                                     return verdict
                                                 })
            observer = obs
            let id = try await askToBuy(monthly)
            obs.start()
            try await Task.sleep(nanoseconds: 1_000_000_000)
            try await session.setSimulatedError(.verification(.invalidDeviceVerification), forAPI: .verification)
            try session.approveAskToBuyTransaction(identifier: id)
            let checked = await waitUntil(10) { checks.products.contains(monthly) }
            try await Task.sleep(nanoseconds: 2_000_000_000)
            try await session.setSimulatedError(nil, forAPI: .verification)
            let cleared = await session.simulatedError(forAPI: .verification)
            XCTAssertNil(cleared, "the simulated verification error is cleared")
            // Control: the approval reached the SDK UNVERIFIED (only an unverified update goes to the server check).
            XCTAssertTrue(checked, "\(verdict): the unverified approval was sent to the server check; events \(events.map(\.event_name))")
            // Every unfinished transaction of the product, verified or not.
            var unfinished: [String] = []
            for await result in Transaction.unfinished where result.unsafePayloadValue.productID == monthly {
                if case .verified = result { unfinished.append("verified") } else { unfinished.append("unverified") }
            }
            switch verdict {
            case .verified:
                XCTAssertEqual(count("purchase_completed"), 1, "server verified: reported once; \(events.map(\.event_name))")
                XCTAssertTrue(unfinished.isEmpty, "server verified: finished; unfinished \(unfinished)")
            default:
                XCTAssertEqual(count("purchase_completed"), 0, "server refused: not reported; \(events.map(\.event_name))")
                XCTAssertFalse(unfinished.isEmpty, "server refused: still unfinished")
                session.clearTransactions()
            }
            obs.stop()
        }
    }

    // MARK: - Approved while nothing listened

    private func freshState() {
        session.clearTransactions(); events = []
        defaults.removePersistentDomain(forName: suiteName)
        queue = PurchaseDeliveryQueue(environment: .init(defaults: defaults, now: Date.init, currentToken: { nil }, firstIdentifiedToken: { nil },
                                                         deliveringDelegate: { nil }, tracker: { [weak self] in self?.tracker }))
    }

    /// An earlier session: the SDK's observer ran and stopped (it records its first start on this device).
    private func aSessionRanBefore() async throws {
        let earlier = makeObserver(mode: .storeKitOwned, emits: true)
        earlier.start()
        try await Task.sleep(nanoseconds: 1_200_000_000)
        earlier.stop()
        XCTAssertNotNil(defaults.object(forKey: SubscriptionStatusObserver.firstStartKey), "control: the first start is recorded")
    }

    /// Approve an Ask to Buy purchase while no observer listens, and check StoreKit holds it unfinished (the condition
    /// the SDK must handle: StoreKit did not hand it to any listener).
    private func approveWhileNothingListens(_ productId: String) async throws -> UInt64 {
        let id = try await askToBuy(productId)
        try session.approveAskToBuyTransaction(identifier: id)
        try await Task.sleep(nanoseconds: 2_500_000_000)
        let unfinished = await unfinishedIds(productId: productId)
        XCTAssertEqual(unfinished.count, 1, "control: the approved purchase is unfinished before the SDK starts")
        return try XCTUnwrap(unfinished.first)
    }

    /// Approved with no listener; the observer starts 2.5 s later. Before: never reported (3 of 3 in Apple's test
    /// store). Now: reported once at start, then finished. Three rounds, each from a clean store.
    func testAnApprovalWithNoListenerIsReportedOnceWhenTheObserverStarts() async throws {
        let monthly = "ai.appdna.test.monthly"
        for round in 1...3 {
            freshState()
            try await aSessionRanBefore()
            let txId = try await approveWhileNothingListens(monthly)
            let obs = makeObserver(mode: .storeKitOwned, emits: true)
            observer = obs
            obs.start()
            let done = await waitUntil(10) {
                let open = await self.unfinishedIds(productId: monthly)
                return self.count("purchase_completed") >= 1 && open.isEmpty
            }
            try await Task.sleep(nanoseconds: 2_000_000_000)
            XCTAssertTrue(done, "round \(round): reported and finished; events \(events.map(\.event_name))")
            XCTAssertEqual(count("purchase_completed"), 1, "round \(round): once; \(events.map(\.event_name))")
            let reported = events.first { $0.event_name == "purchase_completed" }?.properties?["transaction_id"]?.value as? String
            XCTAssertEqual(reported, String(txId), "round \(round): the approved transaction")
            let queued = await queue.queuedIds()
            XCTAssertEqual(queued.count, 1, "round \(round): queued for delivery (no delegate here)")
            obs.stop()
        }
    }

    /// One observer runs and stops (a session that ended, or `shutdown()`); the purchase is approved; a second one
    /// starts. Reported once, by the second.
    func testAnApprovalBetweenTwoListenersIsReportedOnce() async throws {
        let monthly = "ai.appdna.test.monthly"
        freshState()
        let first = makeObserver(mode: .storeKitOwned, emits: true)
        observer = first
        first.start()
        try await Task.sleep(nanoseconds: 1_200_000_000)
        let id = try await askToBuy(monthly)
        try await Task.sleep(nanoseconds: 300_000_000)
        first.stop()
        try await Task.sleep(nanoseconds: 500_000_000)
        try session.approveAskToBuyTransaction(identifier: id)
        try await Task.sleep(nanoseconds: 2_500_000_000)
        let pending = await unfinishedIds(productId: monthly)
        XCTAssertEqual(pending.count, 1, "control: unfinished, reported by nobody yet; events \(events.map(\.event_name))")
        XCTAssertEqual(count("purchase_completed"), 0, "control: the stopped observer reported nothing")
        let second = makeObserver(mode: .storeKitOwned, emits: true)
        observer = second
        second.start()
        let done = await waitUntil(10) {
            let open = await self.unfinishedIds(productId: monthly)
            return self.count("purchase_completed") >= 1 && open.isEmpty
        }
        try await Task.sleep(nanoseconds: 2_000_000_000)
        XCTAssertTrue(done, "reported and finished; events \(events.map(\.event_name))")
        XCTAssertEqual(count("purchase_completed"), 1, "\(events.map(\.event_name))")
    }

    /// A purchase the purchase path already reported, left unfinished (the app stopped before `finish()`): finished at
    /// start, not reported a second time.
    func testAnUnfinishedPurchaseAlreadyReportedIsFinishedWithoutASecondReport() async throws {
        let monthly = "ai.appdna.test.monthly"
        freshState()
        try await aSessionRanBefore()
        let txId = try await approveWhileNothingListens(monthly)
        await queue.recordReport(PendingDelivery(transactionId: String(txId), productId: monthly, purchaseTime: 0, ownerToken: nil,
                                                 emitPending: false, properties: nil, isSubscription: true))
        let obs = makeObserver(mode: .storeKitOwned, emits: true)
        observer = obs
        obs.start()
        let finished = await waitUntil(10) { await self.unfinishedIds(productId: monthly).isEmpty }
        try await Task.sleep(nanoseconds: 2_000_000_000)
        XCTAssertTrue(finished, "finished at start")
        XCTAssertEqual(count("purchase_completed"), 0, "not reported twice; \(events.map(\.event_name))")
    }

    /// A renewal that happened while nothing listened, left unfinished: finished at start, and it is no purchase (nor
    /// is the first purchase, which StoreKit may still list as unfinished after it was finished).
    func testAnUnfinishedRenewalAtStartIsNotAPurchase() async throws {
        let monthly = "ai.appdna.test.monthly"
        freshState()
        try await aSessionRanBefore()
        // Bought through the SDK (reported, finished), as a subscriber of an app with the SDK is.
        _ = try await StoreKit2Bridge(deliveryQueue: queue).purchase(productId: monthly, appAccountToken: nil)
        try session.forceRenewalOfSubscription(productIdentifier: monthly)
        let renewed = await waitUntil(5) { await !self.unfinishedIds(productId: monthly).isEmpty }
        XCTAssertTrue(renewed, "control: the renewal is unfinished before the SDK starts")
        let obs = makeObserver(mode: .storeKitOwned, emits: true)
        observer = obs
        obs.start()
        let finished = await waitUntil(10) { await self.unfinishedIds(productId: monthly).isEmpty }
        try await Task.sleep(nanoseconds: 2_000_000_000)
        XCTAssertTrue(finished, "the renewal is finished")
        XCTAssertEqual(count("purchase_completed"), 0, "\(events.map(\.event_name))")
        XCTAssertEqual(count("subscription_started"), 0)
    }

    /// A purchase from before the SDK first ran on the device, still unfinished (an app's own code never finished it,
    /// or StoreKit still lists it after `finish()`): the first start leaves it alone, as before. Not reported, not
    /// finished.
    func testAnUnfinishedPurchaseFromBeforeTheSDKFirstRanIsLeftAlone() async throws {
        let monthly = "ai.appdna.test.monthly"
        freshState()
        let bought = try await buyWithoutFinishing(monthly)
        try await Task.sleep(nanoseconds: 1_200_000_000)
        let before = await unfinishedIds(productId: monthly)
        XCTAssertEqual(before, [bought.id], "control: unfinished before the SDK's first start")
        XCTAssertNil(defaults.object(forKey: SubscriptionStatusObserver.firstStartKey), "control: the SDK never ran here")
        let obs = makeObserver(mode: .storeKitOwned, emits: true)
        observer = obs
        obs.start()
        try await Task.sleep(nanoseconds: 4_000_000_000)
        XCTAssertEqual(count("purchase_completed"), 0, "\(events.map(\.event_name))")
        let after = await unfinishedIds(productId: monthly)
        XCTAssertEqual(after, [bought.id], "left unfinished, as before")
    }

    /// Under RevenueCat or Adapty the provider owns its transactions: the SDK neither reports nor finishes one it finds
    /// unfinished at start.
    func testUnderAProviderAnUnfinishedApprovalIsLeftAlone() async throws {
        let monthly = "ai.appdna.test.monthly"
        freshState()
        try await aSessionRanBefore()
        _ = try await approveWhileNothingListens(monthly)
        let obs = makeObserver(mode: .providerOwned, emits: true)
        observer = obs
        obs.start()
        try await Task.sleep(nanoseconds: 3_000_000_000)
        XCTAssertEqual(count("purchase_completed"), 0, "\(events.map(\.event_name))")
        let unfinished = await unfinishedIds(productId: monthly)
        XCTAssertEqual(unfinished.count, 1, "still unfinished: the provider finishes it")
    }

    private final class CheckCounter: @unchecked Sendable {
        private let lock = NSLock()
        private var _products: [String] = []
        func add(_ productId: String) { lock.lock(); _products.append(productId); lock.unlock() }
        var products: [String] { lock.lock(); defer { lock.unlock() }; return _products }
    }
}
