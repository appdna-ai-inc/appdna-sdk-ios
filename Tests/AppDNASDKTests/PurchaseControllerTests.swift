// SPEC-557 — the host purchase controller behind `ExternalProviderBridge`.
//
// The tap path, events and delegate calls are pinned by the shared `*_controller_*` fixtures; these tests
// pin the bridge's own contract: it calls the controller only when one is set, passes the paywall id, maps
// every outcome, prefers the provider's ids over StoreKit's, detects a re-buy, and leaves the no-controller
// refusal exactly as it was.

import XCTest
@testable import AppDNASDK

final class PurchaseControllerTests: XCTestCase {

    final class MockController: AppDNAPurchaseController {
        var outcome: AppDNAPurchaseOutcome = .purchased(transactionId: "TX-1", originalTransactionId: "OTX-1")
        var restoreOutcome: AppDNARestoreOutcome = .restored(productIds: [])
        private(set) var purchases: [(String, AppDNAPurchaseContext)] = []
        private(set) var restores = 0

        func purchase(productId: String, context: AppDNAPurchaseContext) async -> AppDNAPurchaseOutcome {
            purchases.append((productId, context))
            return outcome
        }
        func restorePurchases() async -> AppDNARestoreOutcome {
            restores += 1
            return restoreOutcome
        }
    }

    struct ProviderError: LocalizedError { var errorDescription: String? { "card declined" } }

    private let subscriptionFacts = ControllerStoreFacts(
        price: 9.99, currency: "USD", isSubscription: true, isConsumable: false,
        transactionId: "SK-LATEST", originalTransactionId: "SK-ORIG", environment: "sandbox", isTrial: false
    )

    private func bridge(_ controller: MockController?, facts: ControllerStoreFacts? = nil, owned: Set<String> = []) -> ExternalProviderBridge {
        ExternalProviderBridge(
            provider: .revenueCat,
            controllerSource: { controller },
            storeFacts: { _, _ in facts },
            preCallTransactionIds: { owned }
        )
    }

    // MARK: - purchase

    func testPurchasedMapsToAResultWithTheProvidersIdsAndTheStoreFacts() async throws {
        let c = MockController()
        let result = try await PurchaseContextLocal.$paywallId.withValue("pw_1") {
            try await bridge(c, facts: subscriptionFacts).purchase(productId: "pro_monthly", appAccountToken: nil)
        }
        XCTAssertEqual(c.purchases.count, 1)
        XCTAssertEqual(c.purchases.first?.0, "pro_monthly")
        XCTAssertEqual(c.purchases.first?.1.paywallId, "pw_1")
        XCTAssertEqual(result.productId, "pro_monthly")
        // The controller's ids win: they are what the provider's webhook reports.
        XCTAssertEqual(result.transactionId, "TX-1")
        XCTAssertEqual(result.originalTransactionId, "OTX-1")
        XCTAssertEqual(result.price, 9.99)
        XCTAssertEqual(result.currency, "USD")
        XCTAssertEqual(result.provider, "revenuecat")
        XCTAssertTrue(result.isSubscription)
        XCTAssertFalse(result.alreadyOwned)
        XCTAssertEqual(result.environment, "sandbox")
    }

    func testPurchasedWithoutIdsFallsBackToStoreKitsLatestTransaction() async throws {
        let c = MockController()
        c.outcome = .purchased(transactionId: nil, originalTransactionId: nil)
        let result = try await bridge(c, facts: subscriptionFacts).purchase(productId: "pro_monthly", appAccountToken: nil)
        XCTAssertEqual(result.transactionId, "SK-LATEST")
        XCTAssertEqual(result.originalTransactionId, "SK-ORIG")
    }

    func testAnAdaptyPurchaseReportsTheAdaptyProvider() async throws {
        let c = MockController()
        let b = ExternalProviderBridge(provider: .adapty, controllerSource: { c }, storeFacts: { _, _ in nil }, preCallTransactionIds: { [] })
        let result = try await b.purchase(productId: "coins_100", appAccountToken: nil)
        XCTAssertEqual(result.provider, "adapty")
        // No store facts: no invented price or subscription.
        XCTAssertEqual(result.price, 0)
        XCTAssertFalse(result.isSubscription)
    }

    func testARebuyOfAnOwnedTransactionIsAlreadyOwned() async throws {
        let c = MockController()
        let result = try await bridge(c, facts: subscriptionFacts, owned: ["TX-1"]).purchase(productId: "pro_monthly", appAccountToken: nil)
        XCTAssertTrue(result.alreadyOwned)
    }

    func testCancelledPendingAndFailedAreTypedForTheCallersSplit() async {
        let cases: [(AppDNAPurchaseOutcome, String)] = [
            (.cancelled, "userCancelled"),
            (.pending, "pending"),
            (.failed(ProviderError()), "unknown"),
        ]
        for (outcome, expected) in cases {
            let c = MockController()
            c.outcome = outcome
            do {
                _ = try await bridge(c).purchase(productId: "p", appAccountToken: nil)
                XCTFail("\(expected): must throw")
            } catch {
                XCTAssertEqual(billingErrorType(error), expected)
            }
        }
    }

    func testAFailedOutcomeKeepsTheProvidersMessage() async {
        let c = MockController()
        c.outcome = .failed(ProviderError())
        do {
            _ = try await bridge(c).purchase(productId: "p", appAccountToken: nil)
            XCTFail("must throw")
        } catch {
            XCTAssertEqual(error.localizedDescription, "card declined")
        }
    }

    /// Red control: with no controller the bridge refuses exactly as before and calls nothing.
    func testWithoutAControllerTheRefusalIsUnchanged() async {
        let b = bridge(nil)
        XCTAssertFalse(b.hasController)
        do {
            _ = try await b.purchase(productId: "p", appAccountToken: nil)
            XCTFail("must throw")
        } catch {
            XCTAssertEqual(billingErrorType(error), "providerNotAvailable")
        }
        do {
            _ = try await b.restore(appAccountToken: nil)
            XCTFail("must throw")
        } catch {
            XCTAssertEqual(billingErrorType(error), "providerNotAvailable")
        }
    }

    // MARK: - restore

    func testRestoreReturnsTheProvidersProductIdsDeduplicated() async throws {
        let c = MockController()
        c.restoreOutcome = .restored(productIds: ["a", "b", "a", ""])
        let ids = try await bridge(c).restore(appAccountToken: nil)
        XCTAssertEqual(ids, ["a", "b"])
        XCTAssertEqual(c.restores, 1)
    }

    func testAFailedRestoreThrowsTheProvidersError() async {
        let c = MockController()
        c.restoreOutcome = .failed(ProviderError())
        do {
            _ = try await bridge(c).restore(appAccountToken: nil)
            XCTFail("must throw")
        } catch {
            XCTAssertEqual(error.localizedDescription, "card declined")
        }
    }

    // MARK: - gating

    func testCanPurchaseFollowsTheControllerUnderANonOwningProvider() {
        let policy = BillingOwnership.policy(for: .revenueCat, bridgeLinked: false)
        XCTAssertFalse(BillingOwnership.canPurchase(policy: policy, bridge: bridge(nil)))
        XCTAssertTrue(BillingOwnership.canPurchase(policy: policy, bridge: bridge(MockController())))
        XCTAssertTrue(BillingOwnership.canRestore(policy: policy, bridge: bridge(MockController())))
        // `none` has no bridge: a controller cannot make it buy.
        XCTAssertFalse(BillingOwnership.canPurchase(policy: BillingOwnership.policy(for: .none, bridgeLinked: false), bridge: nil))
    }

    func testSetPurchaseControllerIsReadByTheProductionBridgeAtCallTime() {
        let previous = PurchaseControllerRegistry.current
        defer { PurchaseControllerRegistry.current = previous }
        let b = ExternalProviderBridge(provider: .revenueCat) // production defaults
        AppDNA.billing.setPurchaseController(nil)
        XCTAssertFalse(b.hasController)
        let c = MockController()
        AppDNA.billing.setPurchaseController(c)
        XCTAssertTrue(b.hasController)
        XCTAssertTrue(AppDNA.billing.purchaseController === c)
        AppDNA.billing.setPurchaseController(nil)
        XCTAssertFalse(b.hasController)
    }
}
