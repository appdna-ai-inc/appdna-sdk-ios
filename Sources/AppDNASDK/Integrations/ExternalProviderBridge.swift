import Foundation
import StoreKit

/// The bridge for a provider that owns billing but is NOT linked into this build
/// (RevenueCat or Adapty on every published channel).
///
/// Before this, `.revenueCat` without RevenueCat linked silently built a `StoreKit2Bridge`: the SDK's
/// paywall bought through StoreKit directly and the subscription observer finished every transaction
/// RevenueCat was about to process. Now:
///   - With a host purchase controller (SPEC-557, `AppDNAPurchaseController`), `purchase` and `restore` call
///     it: the host's provider buys and finishes, and the SDK maps the outcome. Without one they throw
///     `BillingError.providerNotAvailable` WITHOUT calling StoreKit (the older hand-off: the host buys from
///     `onPaywallPurchaseFailed(errorType: "providerNotAvailable")`).
///   - `getEntitlements` reads `Transaction.currentEntitlements` exactly as `StoreKit2Bridge` does (same
///     `EntitlementOwnerFilter`), read-only: nothing here ever calls `finish()`.
///   - Product metadata (`Product.products(for:)`, used for paywall prices) is not a bridge concern and
///     stays available.
///
/// A bridge never emits the metered purchase events (`check-purchase-emit-chokepoint.ts`): the caller
/// emits `purchase_failed`.
final class ExternalProviderBridge: BillingBridgeProtocol {

    enum Provider: String {
        case revenueCat
        case adapty

        var displayName: String {
            switch self {
            case .revenueCat: return "RevenueCat"
            case .adapty: return "Adapty"
            }
        }
    }

    let provider: Provider

    /// The host's purchase controller, read at call time (SPEC-557): a controller set after `configure` is
    /// honoured without rebuilding the bridge. Injectable for tests.
    private let controllerSource: () -> AppDNAPurchaseController?
    /// Read-only StoreKit facts for a controller purchase. Injectable for tests.
    private let storeFacts: (_ productId: String, _ expectedTransactionId: String?) async -> ControllerStoreFacts?
    /// The StoreKit entitlement transaction ids before a purchase (re-buy detection). Injectable for tests.
    private let preCallTransactionIds: () async -> Set<String>

    init(
        provider: Provider,
        controllerSource: @escaping () -> AppDNAPurchaseController? = { PurchaseControllerRegistry.current },
        storeFacts: @escaping (_ productId: String, _ expectedTransactionId: String?) async -> ControllerStoreFacts? = { id, tx in
            await ControllerStoreFactsReader.read(productId: id, expectedTransactionId: tx)
        },
        preCallTransactionIds: @escaping () async -> Set<String> = { await ControllerStoreFactsReader.entitlementTransactionIds() }
    ) {
        self.provider = provider
        self.controllerSource = controllerSource
        self.storeFacts = storeFacts
        self.preCallTransactionIds = preCallTransactionIds
    }

    /// Can the SDK buy and restore right now? Only through a host controller.
    var hasController: Bool { controllerSource() != nil }

    /// The `provider` value purchase events carry.
    var eventProvider: String {
        switch provider {
        case .revenueCat: return "revenuecat"
        case .adapty: return "adapty"
        }
    }

    /// The error every refused call throws.
    var refusal: BillingError {
        .providerNotAvailable("\(provider.displayName): purchases are made by \(provider.displayName) in your app")
    }

    func purchase(productId: String, appAccountToken: UUID?) async throws -> PurchaseResult {
        // The provider binds purchases to its own app user id (`Purchases.logIn` / `Adapty.identify`); the
        // StoreKit token is not passed to it.
        _ = appAccountToken
        guard let controller = controllerSource() else {
            let error = refusal
            // Parity: every bridge reports its failures to the billing delegate.
            await MainActor.run {
                AppDNA.billingDelegate?.onPurchaseFailed(productId: productId, error: error)
            }
            throw error
        }
        let preCall = await preCallTransactionIds()
        let outcome = await controller.purchase(
            productId: productId,
            context: AppDNAPurchaseContext(paywallId: PurchaseContextLocal.paywallId)
        )
        if let error = ControllerPurchaseMapping.error(for: outcome) {
            await MainActor.run {
                AppDNA.billingDelegate?.onPurchaseFailed(productId: productId, error: error)
            }
            throw error
        }
        guard case .purchased(let transactionId, let originalTransactionId) = outcome else {
            throw refusal // unreachable: every other outcome maps to an error above
        }
        let facts = await storeFacts(productId, transactionId)
        let result = ControllerPurchaseMapping.result(
            productId: productId,
            provider: eventProvider,
            transactionId: transactionId,
            originalTransactionId: originalTransactionId,
            facts: facts,
            preCallTransactionIds: preCall
        )
        let txInfo = TransactionInfo(
            transactionId: result.transactionId,
            productId: productId,
            purchaseDate: Date(),
            environment: result.environment ?? StoreKitEnvironment.fallback
        )
        await MainActor.run {
            StoreKit2Bridge.deliverToLiveCaller(alreadyOwned: result.alreadyOwned, transaction: txInfo, delegate: AppDNA.billingDelegate)
        }
        return result
    }

    func restore(appAccountToken: UUID?) async throws -> [String] {
        _ = appAccountToken
        // `AppStore.sync()` is deliberately NOT called: restoring is the provider's job.
        guard let controller = controllerSource() else { throw refusal }
        switch await controller.restorePurchases() {
        case .restored(let productIds):
            var seen = Set<String>()
            let unique = productIds.filter { !$0.isEmpty && seen.insert($0).inserted }
            await MainActor.run {
                AppDNA.billingDelegate?.onRestoreCompleted(restoredProducts: unique)
            }
            return unique
        case .failed(let error):
            throw error
        }
    }

    func getEntitlements(appAccountToken: UUID?) async -> [String] {
        await StoreKitEntitlementReader.productIds(appAccountToken: appAccountToken, label: "ExternalProviderBridge")
    }
}

/// The read-only `Transaction.currentEntitlements` pass shared by `StoreKit2Bridge` and
/// `ExternalProviderBridge`. Never finishes anything.
enum StoreKitEntitlementReader {
    static func productIds(appAccountToken: UUID?, label: String) async -> [String] {
        var entitlements: [String] = []
        // Resolve the first-identifier anchor once, so the decision matrix sees a stable value even if
        // the host identifies a different user mid-iteration.
        let firstIdentifier = AppAccountTokenResolver.firstIdentifiedToken()

        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            switch EntitlementOwnerFilter.decide(
                transactionToken: transaction.appAccountToken,
                expectedToken: appAccountToken,
                firstIdentifiedToken: firstIdentifier
            ) {
            case .grant, .grantAnonymousPolicy, .grantUntaggedMigration:
                entitlements.append(transaction.productID)
            case .denyOtherUser:
                Log.warning("\(label).getEntitlements: skipped transaction \(transaction.id) — appAccountToken does not match the current user.")
            case .denyUntaggedOtherUser:
                Log.warning("\(label).getEntitlements: skipped untagged transaction \(transaction.id) — the current user is not the device's first-identifier, so the untagged history is not inherited (cross-account leak guard).")
            }
        }
        return entitlements
    }
}
