import Foundation

/// #3455 — a paywall purchase StoreKit left PENDING (Ask to Buy waiting for a parent, a payment that needs
/// approval) completes later through `Transaction.updates`, after the paywall's `purchase()` has returned and on
/// the late path (`SubscriptionStatusObserver.handleOwnedUpdate`), which knows no paywall: it reported
/// `purchase_completed` with `paywall_id: ""` and sent `/billing/verify` with no paywall or experiment, so the
/// revenue was lost to the paywall and experiment that sold it. The same defect as Android's Play `PENDING`.
///
/// So the paywall records here, durably, which paywall (experiment, content stamp) a pending purchase of a
/// product came from, and the late path takes it — once — for the next first purchase of that product made
/// after the record. Durable (UserDefaults), because an approval can arrive after the app was killed.
/// StoreKit 2 gives a pending purchase no transaction id, so the key is the product id; only a FIRST purchase
/// reaches the late report (renewals are filtered out before), and only one made after the record matches.
enum PendingPurchaseAttribution {
    static let storageKey = "appdna.pending_purchase_attribution_v1"
    /// An Ask to Buy request lapses after a few days; a week bounds the wait and keeps a stale record from
    /// attributing an unrelated later purchase of the same product.
    static let ttlMs: Int64 = 7 * 24 * 60 * 60 * 1000
    /// A transaction's `purchaseDate` and the device clock can disagree by a little.
    static let clockSlackMs: Int64 = 5 * 60 * 1000
    static let cap = 20

    struct Entry: Codable, Equatable {
        let productId: String
        let paywallId: String
        let experimentId: String?
        /// `content_version` (Int) / `content_source_id` (String) of the paywall that sold it.
        var contentVersion: Int? = nil
        var contentSourceId: String? = nil
        let recordedAtMs: Int64

        /// The content stamp as event properties.
        var contentStamp: [String: Any] {
            var p: [String: Any] = [:]
            if let contentVersion { p[ContentStamp.versionKey] = contentVersion }
            if let contentSourceId, !contentSourceId.isEmpty { p[ContentStamp.sourceIdKey] = contentSourceId }
            return p
        }
    }

    private static let lock = NSLock()
    /// Where records live. `.standard` in production (the paywall records and the observer takes from the same
    /// store); a unit test points it at a throwaway suite.
    static var store: UserDefaults = .standard

    static func record(productId: String, paywallId: String, experimentId: String?, contentStamp: [String: Any],
                       defaults: UserDefaults? = nil, now: Date = Date()) {
        let defaults = defaults ?? store
        guard !productId.isEmpty, !paywallId.isEmpty else { return }
        lock.lock(); defer { lock.unlock() }
        var all = load(defaults).filter { $0.productId != productId }
        all.append(Entry(productId: productId, paywallId: paywallId, experimentId: experimentId,
                         contentVersion: contentStamp[ContentStamp.versionKey] as? Int,
                         contentSourceId: contentStamp[ContentStamp.sourceIdKey] as? String,
                         recordedAtMs: ms(now)))
        save(Array(all.suffix(cap)), defaults)
    }

    /// The attribution for a late FIRST purchase of `productId` made at `purchaseDate`, removed on read. Nil when
    /// no paywall left a purchase of that product pending, when the record has expired, or when the purchase was
    /// made before the record (it is not the purchase the paywall was waiting on).
    static func take(productId: String, purchaseDate: Date, defaults: UserDefaults? = nil, now: Date = Date()) -> Entry? {
        let defaults = defaults ?? store
        lock.lock(); defer { lock.unlock() }
        let nowMs = ms(now)
        var all = load(defaults).filter { nowMs - $0.recordedAtMs <= ttlMs }
        guard let i = all.lastIndex(where: { $0.productId == productId }),
              ms(purchaseDate) >= all[i].recordedAtMs - clockSlackMs else {
            save(all, defaults)
            return nil
        }
        let hit = all.remove(at: i)
        save(all, defaults)
        return hit
    }

    static func resetForTesting() {
        lock.lock(); store.removeObject(forKey: storageKey); lock.unlock()
    }

    private static func ms(_ d: Date) -> Int64 { Int64((d.timeIntervalSince1970 * 1000).rounded()) }

    private static func load(_ defaults: UserDefaults) -> [Entry] {
        guard let data = defaults.data(forKey: storageKey) else { return [] }
        return (try? JSONDecoder().decode([Entry].self, from: data)) ?? []
    }

    private static func save(_ entries: [Entry], _ defaults: UserDefaults) {
        if entries.isEmpty { defaults.removeObject(forKey: storageKey); return }
        if let data = try? JSONEncoder().encode(entries) { defaults.set(data, forKey: storageKey) }
    }
}
