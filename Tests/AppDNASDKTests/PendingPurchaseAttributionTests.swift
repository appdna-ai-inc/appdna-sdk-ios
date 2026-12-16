import XCTest
@testable import AppDNASDK

/*
 #3455 — a paywall purchase StoreKit left pending (Ask to Buy) completes later through `Transaction.updates`. The
 late path knows no paywall, so it reported `purchase_completed` with `paywall_id: ""` and sent `/billing/verify`
 with no paywall or experiment. The paywall now records the attribution when the purchase ends pending
 (`PendingPurchaseAttribution`), and the late path takes it for the next first purchase of that product made after
 the record. The controls: no record → `""` as before; a purchase older than the record, an expired record and a
 renewal never take it.
*/
final class PendingPurchaseAttributionTests: XCTestCase {

    private final class Events: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: [SDKEvent] = []
        func append(_ e: SDKEvent) { lock.lock(); stored.append(e); lock.unlock() }
        var all: [SDKEvent] { lock.lock(); defer { lock.unlock() }; return stored }
    }

    private final class Bodies: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: [[String: Any]] = []
        func append(_ b: [String: Any]) { lock.lock(); stored.append(b); lock.unlock() }
        var all: [[String: Any]] { lock.lock(); defer { lock.unlock() }; return stored }
    }

    private var suite: UserDefaults!
    private let events = Events()
    private let bodies = Bodies()
    private static let okReply = Data(#"{"data":{"entitled":true,"product_id":"p","store":"app_store","status":"active"}}"#.utf8)

    override func setUp() {
        super.setUp()
        suite = UserDefaults(suiteName: "ai.appdna.sdk.i3455.\(UUID().uuidString)")!
        PendingPurchaseAttribution.store = suite
    }

    override func tearDown() {
        PendingPurchaseAttribution.store = .standard
        super.tearDown()
    }

    private func observer() -> SubscriptionStatusObserver {
        let tracker = EventTracker(identityManager: IdentityManager(keychainStore: KeychainStore(service: "ai.appdna.sdk.i3455.\(UUID().uuidString)")))
        let events = self.events
        tracker.eventSink = { events.append($0) }
        let suite = self.suite!
        let delivery = PurchaseDeliveryQueue(environment: PurchaseDeliveryQueue.Environment(
            defaults: suite, now: Date.init, currentToken: { nil }, firstIdentifiedToken: { nil },
            deliveringDelegate: { nil }, tracker: { tracker }
        ))
        let bodies = self.bodies
        let verification = PurchaseVerificationQueue(environment: .init(defaults: suite, now: Date.init, verifier: {
            ReceiptVerifier(send: { endpoint in
                if case .verifyReceipt(let b) = endpoint { bodies.append(b) }
                return Self.okReply
            })
        }))
        return SubscriptionStatusObserver(
            eventTracker: tracker, defaults: suite, mode: .storeKitOwned,
            loadCurrent: { [:] }, updatesSource: { AsyncStream { $0.finish() } },
            deliveryQueue: delivery, verificationQueue: verification
        )
    }

    /// An Ask-to-Buy approval as `Transaction.updates` delivers it: a first purchase, signed, made at [purchaseDate].
    private func approval(_ id: String, productId: String = "p", purchaseDate: Date, reason: String = "purchase") -> OwnedTransactionUpdate {
        OwnedTransactionUpdate(
            transactionId: id, productId: productId, isRevoked: false, appAccountToken: nil,
            facts: { owner, token, user, reported in
                TransactionFacts(
                    ownershipType: "purchased", revocationDate: nil, isUpgraded: false, reason: reason,
                    productType: "nonConsumable", id: id, originalID: id, appAccountToken: nil,
                    ownerUserId: owner, currentToken: token, currentUserId: user, alreadyReported: reported,
                    purchaseDate: purchaseDate
                )
            },
            envelope: { facts in LateEnvelope.make(facts: facts, productId: productId, price: 1.99, currency: "USD", isTrial: false) },
            finish: {},
            signedTransaction: "jws-\(id)"
        )
    }

    private func completed() -> [String: Any]? {
        events.all.last(where: { $0.event_name == "purchase_completed" })?.properties?.mapValues(\.value)
    }

    private func waitForBodies(_ n: Int) async {
        for _ in 0..<250 where bodies.all.count < n { try? await Task.sleep(nanoseconds: 20_000_000) }
    }

    func testAnAskToBuyApprovalIsReportedAndVerifiedWithThePaywallThatLeftItPending() async {
        let recordedAt = Date().addingTimeInterval(-600)
        PendingPurchaseAttribution.record(productId: "p", paywallId: "pw-ask", experimentId: "exp-9",
                                          contentStamp: [ContentStamp.versionKey: 4, ContentStamp.sourceIdKey: "src-1"],
                                          defaults: suite, now: recordedAt)
        await observer().handleOwnedUpdate(approval("t1", purchaseDate: Date()))
        let props = completed()
        XCTAssertEqual(props?["paywall_id"] as? String, "pw-ask")
        XCTAssertEqual(props?["content_version"] as? Int, 4)
        XCTAssertEqual(props?["content_source_id"] as? String, "src-1")
        await waitForBodies(1)
        XCTAssertEqual(bodies.all.first?["paywall_id"] as? String, "pw-ask")
        XCTAssertEqual(bodies.all.first?["experiment_id"] as? String, "exp-9")
        XCTAssertNil(PendingPurchaseAttribution.take(productId: "p", purchaseDate: Date()), "taken once")
    }

    func testControlNoRecordReportsNoPaywall() async {
        await observer().handleOwnedUpdate(approval("t2", purchaseDate: Date()))
        XCTAssertEqual(completed()?["paywall_id"] as? String, "", "a late purchase no paywall left pending stays unattributed")
        await waitForBodies(1)
        XCTAssertNotNil(bodies.all.first, "control: the verify was sent")
        XCTAssertNil(bodies.all.first?["paywall_id"])
    }

    func testAPurchaseMadeBeforeTheRecordDoesNotTakeIt() async {
        PendingPurchaseAttribution.record(productId: "p", paywallId: "pw-ask", experimentId: nil, contentStamp: [:])
        await observer().handleOwnedUpdate(approval("t3", purchaseDate: Date().addingTimeInterval(-3600)))
        XCTAssertEqual(completed()?["paywall_id"] as? String, "")
        XCTAssertEqual(PendingPurchaseAttribution.take(productId: "p", purchaseDate: Date())?.paywallId, "pw-ask",
                       "still waiting for its own purchase")
    }

    func testAnExpiredRecordIsNotUsed() async {
        PendingPurchaseAttribution.record(productId: "p", paywallId: "pw-old", experimentId: nil, contentStamp: [:],
                                          defaults: suite, now: Date().addingTimeInterval(-8 * 24 * 3600))
        await observer().handleOwnedUpdate(approval("t4", purchaseDate: Date()))
        XCTAssertEqual(completed()?["paywall_id"] as? String, "")
    }

    func testARenewalNeverConsumesTheRecord() async {
        PendingPurchaseAttribution.record(productId: "p", paywallId: "pw-ask", experimentId: nil, contentStamp: [:])
        await observer().handleOwnedUpdate(approval("t5", purchaseDate: Date(), reason: "renewal"))
        XCTAssertNil(completed(), "a renewal is not reported")
        XCTAssertEqual(PendingPurchaseAttribution.take(productId: "p", purchaseDate: Date())?.paywallId, "pw-ask")
    }

    func testAnotherProductDoesNotTakeIt() async {
        PendingPurchaseAttribution.record(productId: "p", paywallId: "pw-ask", experimentId: nil, contentStamp: [:])
        await observer().handleOwnedUpdate(approval("t6", productId: "q", purchaseDate: Date()))
        XCTAssertEqual(completed()?["paywall_id"] as? String, "")
        XCTAssertNotNil(PendingPurchaseAttribution.take(productId: "p", purchaseDate: Date()))
    }
}
