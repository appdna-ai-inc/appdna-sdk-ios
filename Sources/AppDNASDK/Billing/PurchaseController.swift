import Foundation
import StoreKit

// SPEC-557 — an AppDNA paywall buys through the host's own purchase layer (RevenueCat, Adapty, or any other).
//
// Published builds link neither RevenueCat nor Adapty, so under `billingProvider: .revenueCat` / `.adapty` the
// SDK used to refuse every paywall purchase (`providerNotAvailable`) and leave the host to buy from the failure
// callback — the paywall never learned the outcome. A host now hands the SDK a purchase controller: a few lines
// that call its provider. The SDK calls it with the tapped product id and maps the outcome onto the same
// events, delegate calls and post-purchase routing as its own StoreKit purchases. The provider makes, finishes
// and owns the transaction; the SDK never finishes one on this path.

/// Where a controller purchase was started from.
public struct AppDNAPurchaseContext: Sendable, Equatable {
    /// The AppDNA paywall the plan was tapped on; nil for a direct `AppDNA.billing.purchase(...)`.
    public let paywallId: String?

    public init(paywallId: String?) {
        self.paywallId = paywallId
    }
}

/// What a controller purchase ended in.
public enum AppDNAPurchaseOutcome: Sendable {
    /// The provider completed the purchase. Pass the STORE transaction ids when the provider exposes them
    /// (RevenueCat `StoreTransaction.transactionIdentifier`); nil lets the SDK read them from StoreKit's local
    /// history. They are what lets analytics count this purchase once against the provider's webhook.
    case purchased(transactionId: String?, originalTransactionId: String?)
    /// The user closed the store sheet. Not a failure: no failure banner, `purchase_canceled`.
    case cancelled
    /// Ask to Buy / deferred approval. Not a conversion and not a failure: `purchase_pending`.
    case pending
    /// The purchase failed; the error is reported as is (`billingErrorType` types it).
    case failed(Error)
}

/// What a controller restore ended in.
public enum AppDNARestoreOutcome: Sendable {
    /// The product ids the user now owns (for RevenueCat, the product ids behind the active entitlements).
    case restored(productIds: [String])
    case failed(Error)
}

/// The host's purchase layer, as the SDK sees it.
///
/// Set it with `AppDNAOptions(billingProvider: .revenueCat, purchaseController: ...)` or
/// `AppDNA.billing.setPurchaseController(_:)`. It is used when `billingProvider` is `.revenueCat` or `.adapty`
/// (the provider owns transactions); under `.storeKit2` the SDK buys itself and the controller is ignored.
/// The SDK holds it strongly until it is replaced or `setPurchaseController(nil)` is called.
public protocol AppDNAPurchaseController: AnyObject {
    /// Buy `productId` with the host's provider. Return when the store answered; there is no timeout.
    func purchase(productId: String, context: AppDNAPurchaseContext) async -> AppDNAPurchaseOutcome
    /// Restore with the host's provider.
    func restorePurchases() async -> AppDNARestoreOutcome
}

/// The one controller the SDK uses. Survives `configure` / `shutdown` (it belongs to the host, not a session).
enum PurchaseControllerRegistry {
    private static let lock = NSLock()
    private static var _current: AppDNAPurchaseController?

    static var current: AppDNAPurchaseController? {
        get { lock.lock(); defer { lock.unlock() }; return _current }
        set { lock.lock(); _current = newValue; lock.unlock() }
    }
}

/// The paywall a purchase came from, carried to the bridge without widening `BillingBridgeProtocol`.
enum PurchaseContextLocal {
    @TaskLocal static var paywallId: String?
}

/// The store facts a controller purchase is reported with. Gathered from StoreKit (read-only) in
/// production; injected in tests.
struct ControllerStoreFacts: Equatable {
    var price: Double
    var currency: String
    var isSubscription: Bool
    var isConsumable: Bool
    var transactionId: String?
    var originalTransactionId: String?
    var environment: String?
    var isTrial: Bool?
}

/// The pure outcome → result mapping. Shared by production and the fixtures.
enum ControllerPurchaseMapping {

    /// The `PurchaseResult` of a `.purchased` outcome. The controller's own ids win over StoreKit's, because
    /// they are what the provider's webhook reports. `preCallTransactionIds` are the StoreKit entitlement ids
    /// held BEFORE the purchase: a returned transaction among them is a re-buy of something already owned.
    static func result(
        productId: String,
        provider: String,
        transactionId: String?,
        originalTransactionId: String?,
        facts: ControllerStoreFacts?,
        preCallTransactionIds: Set<String>
    ) -> PurchaseResult {
        let txId = nonEmpty(transactionId) ?? nonEmpty(facts?.transactionId) ?? ""
        let original = nonEmpty(originalTransactionId) ?? nonEmpty(facts?.originalTransactionId)
        return PurchaseResult(
            productId: productId,
            transactionId: txId,
            originalTransactionId: original,
            price: facts?.price ?? 0,
            currency: facts?.currency ?? "USD",
            provider: provider,
            isSubscription: facts?.isSubscription ?? false,
            isConsumable: facts?.isConsumable ?? false,
            isTrial: facts?.isTrial,
            alreadyOwned: !txId.isEmpty && preCallTransactionIds.contains(txId),
            environment: facts?.environment
        )
    }

    /// The error a non-purchased outcome is thrown as, typed so the caller's existing split applies:
    /// cancel → `purchase_canceled`, pending → `purchase_pending`, anything else → `purchase_failed`.
    static func error(for outcome: AppDNAPurchaseOutcome) -> Error? {
        switch outcome {
        case .purchased: return nil
        case .cancelled: return BillingError.userCancelled
        case .pending: return StoreKit2Error.purchasePending
        case .failed(let error): return error
        }
    }

    private static func nonEmpty(_ s: String?) -> String? {
        guard let s, !s.isEmpty else { return nil }
        return s
    }
}

/// Production store facts: the product (price, type) and the latest local transaction of it (ids,
/// environment, charged price, trial). Read-only — nothing here finishes a transaction.
enum ControllerStoreFactsReader {
    /// `expectedTransactionId` is the id the controller reported, if any: StoreKit's latest transaction of
    /// the product is used only when it IS that purchase (or the controller reported none), so a stale
    /// earlier transaction never lends its price or trial flag to this one.
    static func read(productId: String, expectedTransactionId: String?) async -> ControllerStoreFacts? {
        let product = try? await Product.products(for: [productId]).first
        var transaction: Transaction?
        if let latest = await Transaction.latest(for: productId), case .verified(let t) = latest {
            if let expected = expectedTransactionId, !expected.isEmpty, expected != String(t.id) {
                transaction = nil
            } else {
                transaction = t
            }
        }
        guard product != nil || transaction != nil else { return nil }
        let productPrice = product?.price ?? 0
        return ControllerStoreFacts(
            price: chargedPrice(transactionPrice: transaction?.price, productPrice: productPrice),
            currency: transaction?.currency?.identifier ?? product?.priceFormatStyle.currencyCode ?? "USD",
            isSubscription: product.map { $0.subscription != nil } ?? (transaction?.productType == .autoRenewable),
            isConsumable: product.map { $0.type == .consumable } ?? (transaction?.productType == .consumable),
            transactionId: transaction.map { String($0.id) },
            originalTransactionId: transaction.map { String($0.originalID) },
            environment: transaction.map { StoreKitEnvironment.name(of: $0) },
            isTrial: transaction.map { TrialDetection.isFreeTrial(transaction: $0, product: product) }
        )
    }

    static func entitlementTransactionIds() async -> Set<String> {
        var ids: Set<String> = []
        for await entitlement in Transaction.currentEntitlements {
            if case .verified(let owned) = entitlement { ids.insert(String(owned.id)) }
        }
        return ids
    }
}

/// SPEC-557 §7.3 — what the SDK says about its purchase setup, on `sdk_initialized` and every `session_start`:
/// the configured `billingProvider` wire name and whether a purchase controller is set. The console compares it with
/// "Purchases handled by" and warns on a mismatch (e.g. RevenueCat chosen, no controller installed).
enum BillingSetupReport {
    private static let lock = NSLock()
    private static var _requestedProvider: String?

    /// Set by `configure` from `AppDNAOptions.billingProvider` (before the first session starts).
    static var requestedProvider: String? {
        get { lock.lock(); defer { lock.unlock() }; return _requestedProvider }
        set { lock.lock(); _requestedProvider = newValue; lock.unlock() }
    }

    /// The properties both events carry. Nil before `configure` (nothing to report).
    static func properties(controllerSet: Bool = PurchaseControllerRegistry.current != nil) -> [String: Any]? {
        guard let provider = requestedProvider else { return nil }
        return ["billing_provider": provider, "purchase_controller": controllerSet]
    }
}
