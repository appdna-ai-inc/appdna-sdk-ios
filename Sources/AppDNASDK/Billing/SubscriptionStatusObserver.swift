import Foundation
import StoreKit
#if canImport(UIKit)
import UIKit
#endif

/// One auto-renewable subscription as the SDK last observed it.
///
/// Field-for-field the same snapshot Android persists (`NativeBillingManager.SubSnapshot`), including
/// `purchaseTime` in epoch **milliseconds** — Play hands out millis, so iOS converts rather than
/// letting the same property mean two different things per platform.
struct SubSnapshot: Codable, Equatable {
    let productId: String
    let purchaseTime: Int64
    let isAutoRenewing: Bool
    /// The ids LAST SEEN for this product (`Transaction.id` /
    /// `originalID`), so lifecycle events can be matched against provider rows. Optional: a snapshot
    /// persisted by an older SDK lacks the keys and must still decode — a required field would make the
    /// `try? … ?? [:]` load silently reset the baseline and lose one cycle of events. When absent, the
    /// event keys are OMITTED, never sent empty.
    var transactionId: String? = nil
    var originalTransactionId: String? = nil
    /// The price CHARGED for the current period (`transaction.price`, the product's price when StoreKit
    /// has none) and its ISO currency — what `subscription_renewed` reports as `price` / `currency`, the
    /// same property names `purchase_completed` uses. Optional for the same reason as the ids: an older
    /// snapshot lacks them, and the keys are then omitted, never sent as 0.
    var price: Double? = nil
    var currency: String? = nil

    init(
        productId: String,
        purchaseTime: Int64,
        isAutoRenewing: Bool,
        transactionId: String? = nil,
        originalTransactionId: String? = nil,
        price: Double? = nil,
        currency: String? = nil
    ) {
        self.productId = productId
        self.purchaseTime = purchaseTime
        self.isAutoRenewing = isAutoRenewing
        self.transactionId = transactionId
        self.originalTransactionId = originalTransactionId
        self.price = price
        self.currency = currency
    }
}

/// Who owns the StoreKit transaction lifecycle while this observer is running.
///
/// It decides ONE thing, and it is not cosmetic: whether the observer may drain `Transaction.updates`
/// and call `transaction.finish()`.
enum SubscriptionObserverMode {
    /// AppDNA owns billing (`billingProvider == .storeKit2`). `StoreKit2Bridge` finishes the
    /// transactions it purchases; nothing else finishes a renewal, so the observer must.
    case storeKitOwned

    /// A third-party provider (RevenueCat / Adapty) owns billing. It finishes transactions itself —
    /// only AFTER posting the receipt to its own backend — so the observer must NOT touch
    /// `Transaction.updates` or `finish()`. It still reconciles, because reading
    /// `Transaction.currentEntitlements` is read-only and provider-agnostic.
    case providerOwned
}

/// 🔴 iOS emitted ZERO subscription-lifecycle events.
///
/// `Billing/NativeBillingManager.swift` had a `Transaction.updates` listener, but that class was never
/// instantiated — the live billing surface is `BillingModule.bridge` → `StoreKit2Bridge`, which tracks
/// nothing. Net effect: an iOS subscriber produced exactly ONE MTPU-qualifying event, ever
/// (`purchase_completed` at signup). Every renewal after that was invisible, so iOS LTV,
/// renewal-retention and churn curves showed subscribers vanishing after month 1 — silently, because
/// `raw.sdk_events.properties` is a JSON blob and a missing event never alerts.
///
/// This observer is the live path's lifecycle emitter. It mirrors Android's
/// `NativeBillingManager.reconcileSubscriptionState` / `diffAndEmit` exactly — same three event names,
/// same property names, same snapshot-diff rules:
///
///   - product **vanished** from the entitlements, previously auto-renewing → `subscription_renewal_failed`
///     (billing retry / grace period), otherwise → `subscription_canceled`
///   - product **still present** with a later `purchaseTime` → `subscription_renewed`
///   - product **new** since the last snapshot → nothing (that is `purchase_completed`'s job — emitting
///     here too is how you get the double-count Android had on its purchase events)
///
/// Triggers, matching Android's: StoreKit's `Transaction.updates` (the direct analogue of Play's
/// `PurchasesUpdatedListener`, but unlike Play's it DOES fire for renewals — `.storeKitOwned` only),
/// app-foreground (Android uses `ProcessLifecycleOwner.ON_START` — it catches the expirations that
/// produce no transaction at all), and, under `.providerOwned`, the provider's own subscriber-state
/// callback via `AppDNA.reconcileSubscriptionState()`.
///
/// 🔴 **Every trigger funnels through a SERIAL chain.** `reconcile()` used to be a plain `async` method
/// with no lock and no in-flight flag, driven from two unsynchronized triggers — and it awaits
/// `Transaction.currentEntitlements` *and* a `Product.products(for:)` NETWORK call before it writes the
/// snapshot. Cold start after a renewal that happened while the app was dead fires both triggers at
/// once; both loaded the same stale `previous`, both saw the later `purchaseTime`, and BOTH emitted
/// `subscription_renewed`. That is an MTPU **over**-count on the single most common renewal case, and
/// MTPU is how customers are metered. Passes now queue behind each other: pass 2 reads the snapshot
/// pass 1 persisted, sees no change, and emits nothing. Serialized — not coalesced: a second trigger
/// still runs a full pass afterwards, because it may carry state the first pass began before.
final class SubscriptionStatusObserver {

    /// Persisted under the same semantic key Android uses (`billing_last_sub_snapshot_v1`).
    static let snapshotKey = "appdna.billing.last_sub_snapshot_v1"

    /// When the `.storeKitOwned` observer first started on this device (epoch ms). Written once, never cleared:
    /// the unfinished read at start reports only transactions requested after it.
    static let firstStartKey = "appdna.billing.observer_first_start_ms_v1"

    /// The async source of the CURRENT subscription state. Defaults to StoreKit; injectable so the
    /// serialization above can be driven by a unit test — StoreKit itself needs a StoreKitTest session,
    /// and a race that only reproduces on a device is a race nobody proves fixed.
    typealias EntitlementLoader = @Sendable () async -> [String: SubSnapshot]

    /// The source of `Transaction.updates` items. Injectable so a test can feed a
    /// real `Transaction` captured from an `SKTestSession` purchase.
    typealias UpdatesSource = () -> AsyncStream<VerificationResult<Transaction>>

    /// The transactions StoreKit holds unfinished (`Transaction.unfinished`), read once at start. Injectable for tests.
    typealias UnfinishedSource = () async -> [VerificationResult<Transaction>]

    /// Under `.providerOwned`: one signal per `Transaction.updates` item, read-only (the item is never
    /// finished — the provider does that). Injectable for tests.
    typealias UpdateSignals = () -> AsyncStream<Void>

    private let eventTracker: EventTracker
    private let defaults: UserDefaults
    private let mode: SubscriptionObserverMode
    private let loadCurrent: EntitlementLoader
    /// Device lifecycle events. `false` under RevenueCat
    /// (its webhook is the single source). The snapshot is computed and persisted EITHER WAY, so a later
    /// switch to `storeKit2` diffs against a current baseline instead of a burst of stale events.
    private let emitsLifecycleEvents: Bool
    private let updatesSource: UpdatesSource
    private let unfinishedSource: UnfinishedSource
    private let updateSignals: UpdateSignals
    private let deliveryQueue: PurchaseDeliveryQueue
    private let verificationQueue: PurchaseVerificationQueue
    /// Runs after EVERY pass (detached, outside the serial chain): the entitlement refresh — which fires
    /// `onEntitlementsChanged` when renewal, expiry or a refund changed them — and the verification retry.
    /// Nil in tests that do not need it.
    private let afterPass: (@Sendable () async -> Void)?
    /// The server check of a transaction StoreKit could not verify (`UnverifiedTransactionCheck`).
    private let serverCheck: UnverifiedTransactionCheck.Check

    private var updatesTask: Task<Void, Never>?
    /// Under `.storeKitOwned`: reads `Transaction.updates` from `start()` on and hands each item to `updatesTask`,
    /// which handles them after the first pass and the unfinished read. Cancelling it closes the listener at once,
    /// even while `updatesTask` still waits for the first pass.
    private var listenTask: Task<Void, Never>?
    private var foregroundToken: NSObjectProtocol?

    /// The tail of the serial chain. Guarded by `chainLock` because the triggers arrive on different
    /// threads: `Transaction.updates` on the cooperative pool, `didBecomeActive` on the main thread,
    /// and a provider callback on whichever thread the provider's SDK uses.
    private let chainLock = NSLock()
    private var chain: Task<Void, Never>?

    init(
        eventTracker: EventTracker,
        defaults: UserDefaults = .standard,
        mode: SubscriptionObserverMode = .storeKitOwned,
        emitsLifecycleEvents: Bool = true,
        loadCurrent: EntitlementLoader? = nil,
        updatesSource: UpdatesSource? = nil,
        unfinishedSource: UnfinishedSource? = nil,
        updateSignals: UpdateSignals? = nil,
        deliveryQueue: PurchaseDeliveryQueue = .shared,
        verificationQueue: PurchaseVerificationQueue = .shared,
        afterPass: (@Sendable () async -> Void)? = nil,
        serverCheck: @escaping UnverifiedTransactionCheck.Check = UnverifiedTransactionCheck.live
    ) {
        self.eventTracker = eventTracker
        self.defaults = defaults
        self.mode = mode
        self.emitsLifecycleEvents = emitsLifecycleEvents
        self.loadCurrent = loadCurrent ?? { await SubscriptionStatusObserver.storeKitSnapshot() }
        self.updatesSource = updatesSource ?? TransactionUpdatesSource.storeKit
        // StoreKit's unfinished set goes with StoreKit's updates: a caller that supplies its own updates is not
        // reading StoreKit, so it reads no StoreKit unfinished set either unless it supplies one too.
        self.unfinishedSource = unfinishedSource ?? (updatesSource == nil ? TransactionUpdatesSource.unfinished : { [] })
        self.updateSignals = updateSignals ?? TransactionUpdatesSource.signals
        self.deliveryQueue = deliveryQueue
        self.verificationQueue = verificationQueue
        self.afterPass = afterPass
        self.serverCheck = serverCheck
    }

    // MARK: - Lifecycle

    /// Start observing. Under `.storeKitOwned` this is long-lived: the `Transaction.updates` sequence
    /// never ends, so the task lives for the whole SDK session and is cancelled by `stop()` (called from
    /// `AppDNA.shutdown()`).
    func start() {
        guard updatesTask == nil else { return }

        switch mode {
        case .storeKitOwned:
            // Renewals that happened while the app was dead do not necessarily arrive as an update —
            // reconcile once at launch so they are still caught. Same reason Android reconciles on
            // every foreground entry rather than trusting its purchase listener.
            let firstPass = enqueueReconcile()
            let since = firstStartMs()
            // Listening starts WITH that pass, not after it: StoreKit gives an approved purchase to the listeners
            // there are. One that was approved during a slow pass stayed unfinished and unreported. What arrives
            // is still handled after the pass.
            let updates = updatesSource()
            let (relay, relayContinuation) = Self.relayStream()
            listenTask = Task {
                for await result in updates { relayContinuation.yield(result) }
                relayContinuation.finish()
            }
            updatesTask = Task { [weak self] in
                await firstPass.value
                // Only transactions requested since the SDK first ran here (`firstStartKey`): an older one was bought
                // without the SDK, and an app's own code may have finished it while StoreKit still lists it as
                // unfinished (Apple's test store does, seconds after `finish()`). Those are left as before: untouched.
                // `purchaseDate` is when the purchase was requested, so an approval that comes days later still counts.
                //
                // A purchase approved while no listener ran (Ask to Buy or an interrupted purchase approved while the
                // app was closed, or before `configure`) stays in `Transaction.unfinished`, and StoreKit does not
                // always offer it to `Transaction.updates` again. Read it once, after subscribing, through the same
                // path as an update. Each transaction is reported once: one already reported (by the purchase path,
                // or here before StoreKit also offers it as an update) is finished silently, and a renewal is never
                // a purchase.
                if let pending = await self?.unfinishedSource() {
                    for result in pending where Self.isFromSDKTime(result, firstStartMs: since) {
                        guard let self, !Task.isCancelled else { return }
                        await self.handleUpdate(result)
                    }
                }
                for await result in relay {
                    guard let self else { return }
                    await self.handleUpdate(result)
                }
            }

        case .providerOwned:
            // RevenueCat and Adapty finish transactions themselves, and only after posting the receipt
            // to their backend. Draining `Transaction.updates` here would finish a renewal out from
            // under the provider — losing the subscription server-side, which is a far worse bug than
            // the one this class exists to fix. So under `.providerOwned` the observer never consumes
            // updates and never calls `finish()`. It reconciles from `Transaction.currentEntitlements`
            // (read-only, and populated for provider purchases too, since they are still Apple
            // purchases) on: start, every foreground, and every provider subscriber-state callback.
            //
            // `Transaction.updates` is still LISTENED to — read-only, as a signal: each item (a renewal, a
            // refund / revocation, a purchase the provider made) triggers a pass, so entitlement changes
            // report when they happen instead of at the next foreground. The item is never finished and
            // never inspected here; the provider finishes it after posting it to its backend.
            updatesTask = Task { [weak self] in
                await self?.reconcile()
                guard let signals = self?.updateSignals else { return }
                for await _ in signals() {
                    guard let self else { return }
                    await self.reconcile()
                }
            }
        }

        #if canImport(UIKit)
        foregroundToken = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.reconcileNow()
        }
        #endif
    }

    /// One `Transaction.updates` item, or one transaction read from `Transaction.unfinished` at start, under
    /// `.storeKitOwned`: both take this path, one item at a time.
    private func handleUpdate(_ result: VerificationResult<Transaction>) async {
        guard case .verified(let transaction) = result else {
            if case .unverified(let skipped, let error) = result {
                // The customer may have paid: the server decides (`handleUnverifiedUpdate`).
                var update = OwnedTransactionUpdate(transaction: skipped)
                update.signedTransaction = result.jwsRepresentation
                if await handleUnverifiedUpdate(update, deviceError: "\(error)") {
                    await reconcile()
                }
            }
            return
        }
        // Apple redelivers an unfinished transaction on every launch forever. StoreKit2Bridge
        // finishes the ones it purchases; renewals, interrupted / Ask-to-Buy purchases and
        // offer codes arrive here and nothing else would.
        var update = OwnedTransactionUpdate(transaction: transaction)
        update.signedTransaction = result.jwsRepresentation
        await handleOwnedUpdate(update)
        // A renewal, a refund / revocation or a late purchase: the pass below diffs the
        // subscription snapshot and (via `afterPass`) refreshes the entitlements.
        await reconcile()
    }

    /// The first start of the `.storeKitOwned` observer on this device, written now when there is none.
    private func firstStartMs() -> Int64 {
        if let stored = defaults.object(forKey: Self.firstStartKey) as? NSNumber { return stored.int64Value }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        defaults.set(NSNumber(value: now), forKey: Self.firstStartKey)
        return now
    }

    /// Whether an unfinished transaction was requested at or after the SDK's first start (verified or not: the
    /// date is read from the payload either way).
    static func isFromSDKTime(_ result: VerificationResult<Transaction>, firstStartMs: Int64) -> Bool {
        Int64(result.unsafePayloadValue.purchaseDate.timeIntervalSince1970 * 1000) >= firstStartMs
    }

    /// A buffered stream and its continuation: what `listenTask` hands the updates to.
    private static func relayStream() -> (AsyncStream<VerificationResult<Transaction>>, AsyncStream<VerificationResult<Transaction>>.Continuation) {
        var continuation: AsyncStream<VerificationResult<Transaction>>.Continuation!
        let stream = AsyncStream<VerificationResult<Transaction>> { continuation = $0 }
        return (stream, continuation)
    }

    func stop() {
        listenTask?.cancel()
        listenTask = nil
        updatesTask?.cancel()
        updatesTask = nil
        if let token = foregroundToken {
            NotificationCenter.default.removeObserver(token)
            foregroundToken = nil
        }
        chainLock.lock()
        chain = nil
        chainLock.unlock()
    }

    // MARK: - Late purchases ((a))

    /// One verified `Transaction.updates` item under `.storeKitOwned` — the ONLY place this class
    /// finishes a transaction. Revoked → its queue entry is removed, nothing emitted (Q5). Otherwise
    /// `LatePurchaseFilter.decide` classifies it: `report` → one write (reported set + queue entry) →
    /// emit → finish → drain; `deferToOwner` → owner-tagged entry → finish; `finishSilently` (renewals,
    /// family-shared, upgraded, already reported by the purchase path) → finish.
    func handleOwnedUpdate(_ transaction: Transaction) async {
        await handleOwnedUpdate(OwnedTransactionUpdate(transaction: transaction))
    }

    /// The same, on an `OwnedTransactionUpdate` — the seam a unit test drives (a `Transaction` cannot be
    /// constructed there).
    func handleOwnedUpdate(_ update: OwnedTransactionUpdate) async {
        guard mode == .storeKitOwned else { return }
        let transactionId = update.transactionId

        if update.isRevoked {
            await deliveryQueue.removeEntry(transactionId: transactionId)
            await update.finish()
            return
        }

        // While a purchase of the SAME product is in flight, do not finish its update: the purchase path
        // reports and finishes it. Re-check once that purchase has ended.
        await deliveryQueue.waitForPurchaseToEnd(productId: update.productId)

        var facts = update.facts(
            PurchaseOwnerMap.owner(of: update.appAccountToken),
            AppAccountTokenResolver.tokenForCurrentUser(),
            AppDNA.identityManagerRef?.currentIdentity.userId,
            await deliveryQueue.isReported(transactionId)
        )
        facts.isFinishedAndRenewed = await update.isFinishedAndRenewed()
        // #3455 — a purchase a paywall left pending (Ask to Buy) is reported with that paywall, not `""`. Taken only
        // for an update that will be reported, so a renewal or a revocation never consumes the record.
        let attribution = LatePurchaseFilter.decide(facts) == .finishSilently ? nil
            : PendingPurchaseAttribution.take(productId: update.productId, purchaseDate: facts.purchaseDate)
        let decision = await LatePurchaseProcessor.process(
            facts: facts,
            queue: deliveryQueue,
            tracker: eventTracker,
            attribution: attribution
        ) {
            await update.envelope(facts)
        }
        await update.finish()
        // A late purchase is verified by the server like any other (in the background; never
        // awaited). A deferred one is sent as its OWNER's; a renewal (`finishSilently`) is not sent — the
        // store's server notifications carry renewals.
        if decision != .finishSilently, let jws = update.signedTransaction {
            var entry = PendingVerification(
                transactionId: transactionId,
                productId: update.productId,
                signedTransaction: jws,
                productType: facts.productType == "autoRenewable" ? "subs" : "inapp",
                appUserId: decision == .deferToOwner ? facts.ownerUserId : facts.currentUserId,
                queuedAt: Int64(Date().timeIntervalSince1970 * 1000)
            )
            entry.paywallId = attribution?.paywallId
            entry.experimentId = attribution?.experimentId
            let queue = verificationQueue
            Task.detached { await queue.submit(entry) }
        }
        if decision == .report {
            await deliveryQueue.drain()   // trigger (i)
        }
    }

    /// One `Transaction.updates` item StoreKit could not verify, under `.storeKitOwned`. Nothing is granted on it
    /// locally: its signed transaction goes to the server (`UnverifiedTransactionCheck`). Verified there → it is
    /// handled exactly like a verified update (`handleOwnedUpdate`: reported once, finished), without a second
    /// verify. Otherwise it is logged, not reported and not finished. Returns whether the server verified it.
    @discardableResult
    func handleUnverifiedUpdate(_ update: OwnedTransactionUpdate, deviceError: String) async -> Bool {
        guard mode == .storeKitOwned else { return false }
        guard let jws = update.signedTransaction else {
            Log.warning("StoreKit could not verify transaction \(update.transactionId) of \(update.productId) (\(deviceError)) and gave no signed transaction to check. It was not reported and not finished.")
            return false
        }
        // The same user a verified update would be sent as: the owner for a purchase tagged for another user,
        // otherwise whoever is signed in.
        let facts = update.facts(
            PurchaseOwnerMap.owner(of: update.appAccountToken),
            AppAccountTokenResolver.tokenForCurrentUser(),
            AppDNA.identityManagerRef?.currentIdentity.userId,
            false
        )
        let appUserId = LatePurchaseFilter.decide(facts) == .deferToOwner ? facts.ownerUserId : facts.currentUserId
        let entry = StoreKit2Bridge.verificationEntry(
            transactionId: update.transactionId,
            productId: update.productId,
            signedTransaction: jws,
            productType: facts.productType == "autoRenewable" ? "subs" : "inapp",
            appUserId: appUserId
        )
        let verdict = await serverCheck(entry)
        guard verdict == .verified else {
            if let line = UnverifiedTransactionCheck.message(
                productId: update.productId, transactionId: update.transactionId, deviceError: deviceError, verdict: verdict
            ) {
                Log.warning(line)
            }
            return false
        }
        Log.info("StoreKit could not verify transaction \(update.transactionId) of \(update.productId) on this device (\(deviceError)); the server verified it, so it is handled as a purchase.")
        var verified = update
        verified.signedTransaction = nil   // already verified by the server: not sent a second time
        await handleOwnedUpdate(verified)
        return true
    }

    // MARK: - Reconcile

    /// Fire-and-forget reconcile, for callers that are not `async` (the foreground notification, a
    /// provider's subscriber-state callback). Still serialized — it enqueues on the same chain.
    func reconcileNow() {
        _ = enqueueReconcile()
    }

    /// Re-derive the current subscription snapshot, diff it against the persisted one, emit, and
    /// persist. Mirrors Android `reconcileSubscriptionState()`. Serialized against every other caller.
    func reconcile() async {
        await enqueueReconcile().value
    }

    /// Append one pass to the serial chain and return it. The new pass awaits the previous one, so two
    /// triggers firing at the same instant cannot both read the pre-renewal snapshot.
    private func enqueueReconcile() -> Task<Void, Never> {
        chainLock.lock()
        let previous = chain
        let task = Task { [weak self] in
            await previous?.value
            await self?.performReconcile()
        }
        chain = task
        chainLock.unlock()
        return task
    }

    private func performReconcile() async {
        let current = await loadCurrent()
        let previous = loadSnapshot()
        diffAndEmit(previous: previous, current: current)
        saveSnapshot(current)
        if let afterPass {
            // Detached from the chain: the entitlement refresh may make a network call, and the next pass
            // must not wait for it. The refresh has its own serial chain.
            Task.detached { await afterPass() }
        }
    }

    /// The StoreKit half of a pass: build the current snapshot from `Transaction.currentEntitlements`.
    /// Static, because it holds no observer state — only StoreKit's.
    static func storeKitSnapshot() async -> [String: SubSnapshot] {
        // Cross-account-leak guard, resolved ONCE per pass so the decision matrix sees a stable value
        // even if the host identifies a different user mid-iteration (same as `StoreKit2Bridge.restore`).
        let expectedToken = AppAccountTokenResolver.tokenForCurrentUser()
        let firstIdentifier = AppAccountTokenResolver.firstIdentifiedToken()

        var current: [String: SubSnapshot] = [:]
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            guard transaction.productType == .autoRenewable else { continue }
            if transaction.revocationDate != nil { continue }

            switch EntitlementOwnerFilter.decide(
                transactionToken: transaction.appAccountToken,
                expectedToken: expectedToken,
                firstIdentifiedToken: firstIdentifier
            ) {
            case .denyOtherUser, .denyUntaggedOtherUser:
                // A renewal for user A arriving while user B is signed in is not user B's renewal.
                continue
            case .grant, .grantAnonymousPolicy, .grantUntaggedMigration:
                break
            }

            let facts = await productFacts(for: transaction.productID)
            // The CHARGED price, as `purchase_completed` reports it: `transaction.price` (StoreKit's price of
            // this period), else the product's list price; omitted when neither is known.
            var price: Double?
            if let productPrice = facts.price {
                price = chargedPrice(transactionPrice: transaction.price, productPrice: productPrice)
            } else if let transactionPrice = transaction.price {
                price = chargedPrice(transactionPrice: transactionPrice, productPrice: transactionPrice)
            }
            current[transaction.productID] = SubSnapshot(
                productId: transaction.productID,
                purchaseTime: Int64(transaction.purchaseDate.timeIntervalSince1970 * 1000),
                isAutoRenewing: facts.willAutoRenew,
                transactionId: String(transaction.id),
                originalTransactionId: String(transaction.originalID),
                price: price,
                currency: transaction.currency?.identifier ?? facts.currency
            )
        }
        return current
    }

    /// The pure diff. No I/O, no StoreKit — this is the half a unit test can drive.
    ///
    /// Event + property names are Android's, verbatim (`NativeBillingManager.diffAndEmit`): a divergent
    /// property name here would be the same silent-analytics bug in a new place. Both names are spelled
    /// out as literals at the callsite so `check:event-name-parity` can see them.
    func diffAndEmit(previous: [String: SubSnapshot], current: [String: SubSnapshot]) {
        // Suppressed under RevenueCat. `saveSnapshot` still runs.
        guard emitsLifecycleEvents else { return }

        for (productId, prev) in previous where current[productId] == nil {
            // The product VANISHED, so no current transaction exists: the ids
            // are the LAST-SEEN ones from the snapshot (omitted when an older snapshot has none).
            var props: [String: Any] = ["product_id": productId]
            Self.addIds(prev, to: &props)
            if prev.isAutoRenewing {
                eventTracker.track(event: "subscription_renewal_failed", properties: BillingEventProps.marked(props))
            } else {
                // Churn semantics (SDK minor 17): a device cancel means "vanished while not
                // auto-renewing"; a provider cancel means "auto-renew turned off".
                props["cancel_semantics"] = "vanished_not_renewing"
                eventTracker.track(event: "subscription_canceled", properties: BillingEventProps.marked(props))
            }
        }

        for (productId, now) in current {
            guard let prev = previous[productId] else { continue } // new product = purchase, not renewal
            if now.purchaseTime > prev.purchaseTime {
                var props: [String: Any] = [
                    "product_id": productId,
                    "purchase_time": now.purchaseTime,
                ]
                Self.addIds(now, to: &props)   // the CURRENT ids
                // The renewal's revenue, under `purchase_completed`'s names. Both or neither: a price
                // without a currency is not revenue anyone can convert.
                if let price = now.price, let currency = now.currency, !currency.isEmpty {
                    props["price"] = price
                    props["currency"] = currency
                }
                eventTracker.track(event: "subscription_renewed", properties: BillingEventProps.marked(props))
            }
        }
    }

    private static func addIds(_ snapshot: SubSnapshot, to props: inout [String: Any]) {
        if let id = snapshot.transactionId, !id.isEmpty { props["transaction_id"] = id }
        if let original = snapshot.originalTransactionId, !original.isEmpty {
            props["original_transaction_id"] = original
        }
    }

    // MARK: - Auto-renew status

    /// Whether Apple will auto-renew this subscription — the same signal Play exposes as
    /// `Purchase.isAutoRenewing`, and the one that decides `renewal_failed` vs `canceled` when the
    /// product later vanishes. Unknown (offline, unresolvable product) defaults to `true`, which is what
    /// an active subscription normally is; the alternative would mis-label a billing-retry as a
    /// deliberate cancel.
    ///
    /// The same product lookup also yields the list price and currency (the renewal price's fallback).
    private static func productFacts(for productID: String) async -> (willAutoRenew: Bool, price: Decimal?, currency: String?) {
        do {
            let products = try await Product.products(for: [productID])
            let product = products.first
            let price = product?.price
            let currency = product?.priceFormatStyle.currencyCode
            guard let subscription = product?.subscription else { return (true, price, currency) }
            let statuses = try await subscription.status
            guard let status = statuses.first,
                  case .verified(let renewalInfo) = status.renewalInfo else { return (true, price, currency) }
            return (renewalInfo.willAutoRenew, price, currency)
        } catch {
            Log.debug("SubscriptionStatusObserver: could not resolve auto-renew status for \(productID): \(error)")
            return (true, nil, nil)
        }
    }

    // MARK: - Persistence

    func loadSnapshot() -> [String: SubSnapshot] {
        guard let data = defaults.data(forKey: Self.snapshotKey) else { return [:] }
        return (try? JSONDecoder().decode([String: SubSnapshot].self, from: data)) ?? [:]
    }

    func saveSnapshot(_ snapshot: [String: SubSnapshot]) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: Self.snapshotKey)
    }

    /// Clear the persisted subscription snapshot. MUST be called on any identity change — sign-out
    /// (`reset()`) and sign-in to a DIFFERENT user (`identify()`). The snapshot is device-global but the
    /// reconcile filters entitlements to the currently-identified user. Without clearing, user B's first
    /// reconcile after A signs out diffs B's (filtered) entitlements against A's snapshot, sees A's
    /// product "vanish", and fabricates a phantom `subscription_canceled` / `subscription_renewal_failed`
    /// in B's session — corrupting churn/renewal analytics on every account switch. A fresh (empty)
    /// snapshot makes the next reconcile establish a clean baseline and emit nothing.
    static func clearPersistedSnapshot() {
        UserDefaults.standard.removeObject(forKey: snapshotKey)
    }
}
