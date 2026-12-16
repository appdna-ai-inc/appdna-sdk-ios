// UnverifiedTransactionServerCheckTests.swift
//
// A `Transaction.updates` item StoreKit could not verify on the device is sent to the server, and only the server's
// answer makes it a purchase:
//   verified    → one `purchase_completed`, finished, one server call (no second verify), even when StoreKit offers
//                 it again;
//   rejected    → nothing reported, not finished;
//   unavailable → nothing reported, not finished (StoreKit offers it again at the next launch);
//   provider-owned → the observer never touches it.
// Hostless: the update is a plain-value `OwnedTransactionUpdate`. The same path with a real StoreKit transaction made
// unverified by `SKTestSession` is in StoreKitSessionTests (host app).

import XCTest
@testable import AppDNASDK

final class UnverifiedTransactionServerCheckTests: XCTestCase {

    private final class Box<T>: @unchecked Sendable {
        private let lock = NSLock()
        private var _value: T
        init(_ value: T) { _value = value }
        var value: T {
            get { lock.lock(); defer { lock.unlock() }; return _value }
            set { lock.lock(); _value = newValue; lock.unlock() }
        }
    }

    private var suiteName = ""
    private var defaults: UserDefaults!
    private let events = Box<[String]>([])
    private var tracker: EventTracker!
    private var queue: PurchaseDeliveryQueue!
    /// Never sends (no verifier): what is queued here stays here, so a second verify would be visible.
    private var verifications: PurchaseVerificationQueue!

    override func setUp() {
        super.setUp()
        suiteName = "ai.appdna.sdk.test.unverified.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        events.value = []
        tracker = EventTracker(identityManager: IdentityManager(keychainStore: KeychainStore(service: "t.\(UUID())")))
        tracker.eventSink = { [events] in events.value.append($0.event_name) }
        queue = PurchaseDeliveryQueue(environment: PurchaseDeliveryQueue.Environment(
            defaults: defaults, now: Date.init, currentToken: { nil }, firstIdentifiedToken: { nil },
            deliveringDelegate: { nil }, tracker: { [weak self] in self?.tracker }
        ))
        verifications = PurchaseVerificationQueue(environment: .init(defaults: defaults, now: Date.init, verifier: { nil }))
        PurchaseAttribution.resetForTesting()
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    private func observer(_ mode: SubscriptionObserverMode = .storeKitOwned,
                          check: @escaping UnverifiedTransactionCheck.Check) -> SubscriptionStatusObserver {
        SubscriptionStatusObserver(
            eventTracker: tracker, defaults: defaults, mode: mode,
            loadCurrent: { [:] }, updatesSource: { AsyncStream { $0.finish() } },
            updateSignals: { AsyncStream { $0.finish() } }, deliveryQueue: queue,
            verificationQueue: verifications, serverCheck: check
        )
    }

    private func update(_ id: String, productId: String = "coins", jws: String? = "header.payload.signature",
                        finished: Box<[String]>) -> OwnedTransactionUpdate {
        var u = OwnedTransactionUpdate(
            transactionId: id,
            productId: productId,
            isRevoked: false,
            appAccountToken: nil,
            facts: { owner, token, user, reported in
                TransactionFacts(
                    ownershipType: "purchased", revocationDate: nil, isUpgraded: false,
                    reason: "purchase", productType: "consumable", id: id, originalID: id,
                    appAccountToken: nil, ownerUserId: owner, currentToken: token, currentUserId: user,
                    alreadyReported: reported, purchaseDate: Date(timeIntervalSince1970: 0)
                )
            },
            envelope: { facts in
                LateEnvelope.make(facts: facts, productId: productId, price: 1, currency: "USD", isTrial: false)
            },
            finish: { finished.value.append(id) }
        )
        u.signedTransaction = jws
        return u
    }

    private func count(_ name: String) -> Int { events.value.filter { $0 == name }.count }

    func testServerVerifiedIsReportedOnceAndFinishedEvenWhenOfferedTwice() async {
        let calls = Box<[PendingVerification]>([])
        let obs = observer { entry in calls.value.append(entry); return .verified }
        let finished = Box<[String]>([])

        let first = await obs.handleUnverifiedUpdate(update("u1", finished: finished), deviceError: "invalidDeviceVerification")
        // StoreKit may offer the same transaction again (a second listener, a relaunch before the finish landed).
        let second = await obs.handleUnverifiedUpdate(update("u1", finished: finished), deviceError: "invalidDeviceVerification")

        XCTAssertTrue(first)
        XCTAssertTrue(second)
        XCTAssertEqual(count("purchase_completed"), 1, "reported exactly once: \(events.value)")
        XCTAssertEqual(finished.value.first, "u1", "finished once the server verified it")
        let queued = await queue.queuedIds()
        XCTAssertEqual(queued, ["u1"], "queued for the delegate like any late purchase")
        XCTAssertEqual(calls.value.first?.signedTransaction, "header.payload.signature", "the JWS StoreKit gave is what the server checks")
        XCTAssertEqual(calls.value.first?.productType, "inapp")
        // One server check per offer. The late path is handed the update WITHOUT its JWS, so it does not queue a second
        // verify (asserted below: the verification queue stays empty).
        XCTAssertEqual(calls.value.count, 2)
        try? await Task.sleep(nanoseconds: 200_000_000)   // the late path's queueing runs detached
        let pendingVerifies = await verifications.pendingIds()
        XCTAssertEqual(pendingVerifies, [], "no second verify queued")
    }

    func testServerRejectedIsNotReportedAndNotFinished() async {
        let obs = observer { _ in .rejected("HTTP 400: Apple JWS rejected: signature does not verify") }
        let finished = Box<[String]>([])
        let handled = await obs.handleUnverifiedUpdate(update("r1", finished: finished), deviceError: "invalidSignature")
        XCTAssertFalse(handled)
        XCTAssertEqual(count("purchase_completed"), 0, "\(events.value)")
        XCTAssertEqual(finished.value, [], "not finished")
        let queued = await queue.queuedIds()
        XCTAssertEqual(queued, [])
        let reported = await queue.isReported("r1")
        XCTAssertFalse(reported)
    }

    func testServerUnavailableIsNotReportedAndStaysUnfinishedThenReportedOnceWhenItAnswers() async {
        let verdict = Box<UnverifiedTransactionCheck.Verdict>(.unavailable("offline"))
        let obs = observer { _ in verdict.value }
        let finished = Box<[String]>([])
        let offline = await obs.handleUnverifiedUpdate(update("n1", finished: finished), deviceError: "invalidDeviceVerification")
        XCTAssertFalse(offline)
        XCTAssertEqual(count("purchase_completed"), 0)
        XCTAssertEqual(finished.value, [], "left unfinished, so StoreKit offers it again")

        // StoreKit offers it again (the next launch); the server answers now.
        verdict.value = .verified
        let online = await obs.handleUnverifiedUpdate(update("n1", finished: finished), deviceError: "invalidDeviceVerification")
        XCTAssertTrue(online)
        XCTAssertEqual(count("purchase_completed"), 1)
        XCTAssertEqual(finished.value, ["n1"])
    }

    func testNoSignedTransactionIsNeverSentAndNeverReported() async {
        let calls = Box<Int>(0)
        let obs = observer { _ in calls.value += 1; return .verified }
        let finished = Box<[String]>([])
        let handled = await obs.handleUnverifiedUpdate(update("j1", jws: nil, finished: finished), deviceError: "invalidEncoding")
        XCTAssertFalse(handled)
        XCTAssertEqual(calls.value, 0)
        XCTAssertEqual(count("purchase_completed"), 0)
        XCTAssertEqual(finished.value, [])
    }

    func testProviderOwnedNeverChecksReportsOrFinishes() async {
        let calls = Box<Int>(0)
        let obs = observer(.providerOwned) { _ in calls.value += 1; return .verified }
        let finished = Box<[String]>([])
        let handled = await obs.handleUnverifiedUpdate(update("p1", finished: finished), deviceError: "invalidDeviceVerification")
        XCTAssertFalse(handled)
        XCTAssertEqual(calls.value, 0, "the provider owns its transactions")
        XCTAssertEqual(count("purchase_completed"), 0)
        XCTAssertEqual(finished.value, [])
    }

    func testThePaywallThePurchaseStartedFromGoesToTheServer() async {
        PurchaseAttribution.record(productId: "coins", paywallId: "pw-1", experimentId: "ex-1")
        let calls = Box<[PendingVerification]>([])
        let obs = observer { entry in calls.value.append(entry); return .verified }
        let finished = Box<[String]>([])
        await obs.handleUnverifiedUpdate(update("a1", finished: finished), deviceError: "invalidDeviceVerification")
        XCTAssertEqual(calls.value.first?.paywallId, "pw-1")
        XCTAssertEqual(calls.value.first?.experimentId, "ex-1")
    }

    func testLogLinesSayWhatHappened() {
        XCTAssertNil(UnverifiedTransactionCheck.message(productId: "p", transactionId: "1", deviceError: "e", verdict: .verified))
        let rejected = UnverifiedTransactionCheck.message(productId: "p", transactionId: "1", deviceError: "e", verdict: .rejected("HTTP 400"))
        XCTAssertTrue(rejected?.contains("refused it too (HTTP 400)") == true, rejected ?? "")
        let later = UnverifiedTransactionCheck.message(productId: "p", transactionId: "1", deviceError: "e", verdict: .unavailable("offline"))
        XCTAssertTrue(later?.contains("next launch") == true, later ?? "")
    }
}
