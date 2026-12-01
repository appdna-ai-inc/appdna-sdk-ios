import XCTest
@testable import AppDNASDK

/*
 #2222 — an iOS purchase from a paywall reached `/billing/verify` with no `paywall_id` / `experiment_id`, so the
 subscription row had no attribution (Android sends both). The paywall now records them before the StoreKit call, the
 queued entry for that product takes them, and the verify body carries them. The control: a purchase not started from
 a paywall (another product) carries neither, and an entry stored by an older build (no such keys) still decodes.
*/
final class VerifyPaywallAttributionTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: "verify-attribution-\(UUID().uuidString)")
        PurchaseAttribution.resetForTesting()
    }

    override func tearDown() {
        PurchaseAttribution.resetForTesting()
        super.tearDown()
    }

    private static let okReply = Data(#"{"data":{"entitled":true,"product_id":"m","store":"app_store","status":"active"}}"#.utf8)

    private func send(_ entry: PendingVerification) async -> [String: Any]? {
        var body: [String: Any]?
        let queue = PurchaseVerificationQueue(environment: .init(defaults: defaults, now: Date.init, verifier: {
            ReceiptVerifier(send: { endpoint in
                if case .verifyReceipt(let b) = endpoint { body = b }
                return Self.okReply
            })
        }))
        await queue.submit(entry)
        return body
    }

    func testAPaywallPurchaseCarriesItsPaywallAndExperimentToVerify() async {
        PurchaseAttribution.record(productId: "premium_monthly", paywallId: "pw-1", experimentId: "exp-9")
        let entry = StoreKit2Bridge.verificationEntry(transactionId: "1", productId: "premium_monthly", signedTransaction: "jws",
                                                      productType: "subs", appUserId: nil)
        let body = await send(entry)
        XCTAssertEqual(body?["paywall_id"] as? String, "pw-1")
        XCTAssertEqual(body?["experiment_id"] as? String, "exp-9")
        // Taken once: the next transaction of the same product (a renewal) is not re-attributed.
        let renewal = StoreKit2Bridge.verificationEntry(transactionId: "2", productId: "premium_monthly", signedTransaction: "jws2",
                                                        productType: "subs", appUserId: nil)
        XCTAssertNil(renewal.paywallId)
    }

    func testControlAnotherProductCarriesNoAttribution() async {
        PurchaseAttribution.record(productId: "premium_monthly", paywallId: "pw-1", experimentId: nil)
        let other = StoreKit2Bridge.verificationEntry(transactionId: "3", productId: "coins_100", signedTransaction: "jws3",
                                                      productType: "inapp", appUserId: nil)
        let body = await send(other)
        XCTAssertNotNil(body, "control: the verify was sent")
        XCTAssertNil(body?["paywall_id"])
        XCTAssertNil(body?["experiment_id"])
    }

    func testAnEntryStoredByAnOlderBuildStillDecodes() throws {
        let old = #"{"transactionId":"4","productId":"m","signedTransaction":"j","productType":"subs","queuedAt":1,"attempts":0}"#
        let e = try JSONDecoder().decode(PendingVerification.self, from: Data(old.utf8))
        XCTAssertNil(e.paywallId)
        XCTAssertEqual(e.transactionId, "4")
    }
}
