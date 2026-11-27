import Foundation
import StoreKit

/// One current entitlement as the claim pass sees it: its transaction id and its `appAccountToken`.
struct ClaimCandidate: Equatable {
    let transactionId: String
    let appAccountToken: UUID?
}

/// The pure rules of the existing-purchase claim (the seam the `existing_purchase_claim_*` fixtures drive).
///
/// A subscriber who bought BEFORE the app shipped AppDNA (under another billing provider, or before the SDK was
/// added) owns a StoreKit transaction AppDNA's server has never seen. Before, iOS sent it to `/billing/verify` only on
/// a new purchase or an explicit `restorePurchases()`, so the server kept no row for it: no entitlement on another
/// device, no renewal history, no lifecycle journeys. Android already claimed its owned purchases on `identify`.
///
/// Now, under `storeKit2`, the SDK sends every current entitlement the current user may hold to `/billing/verify`,
/// silently (no delegate callback, no event), ONCE per identity per app session: once at launch for the identity the
/// app starts with, and once more on each `identify` of a user not yet claimed this session.
enum ExistingPurchaseClaimPolicy {
    /// The identity a pass is for: the user id, or `""` while anonymous.
    static func sessionKey(appUserId: String?) -> String {
        guard let id = appUserId, !id.isEmpty else { return "" }
        return id
    }

    /// Which candidates a pass sends — exactly the ones `restorePurchases()` would grant this user
    /// (`EntitlementOwnerFilter`): tagged for this user, untagged history for the device's first identifier, or
    /// everything while anonymous (the server then records the rows unowned and never claims them for nobody).
    static func selected(
        candidates: [ClaimCandidate],
        expectedToken: UUID?,
        firstIdentifiedToken: UUID?
    ) -> [String] {
        candidates.compactMap { candidate in
            switch EntitlementOwnerFilter.decide(
                transactionToken: candidate.appAccountToken,
                expectedToken: expectedToken,
                firstIdentifiedToken: firstIdentifiedToken
            ) {
            case .grant, .grantAnonymousPolicy, .grantUntaggedMigration: return candidate.transactionId
            case .denyOtherUser, .denyUntaggedOtherUser: return nil
            }
        }
    }
}

/// The per-session rate limit of the claim: which identities this app session has already claimed for.
/// Process memory only — a new launch is a new session and claims once again.
actor ExistingPurchaseClaim {
    static let shared = ExistingPurchaseClaim()

    private var claimedKeys: Set<String> = []

    /// Reserve the pass for `appUserId`. True the first time this session asks for that identity, false after.
    func begin(appUserId: String?) -> Bool {
        claimedKeys.insert(ExistingPurchaseClaimPolicy.sessionKey(appUserId: appUserId)).inserted
    }

    /// `AppDNA.shutdown()`: the next `configure` is a new session.
    func reset() {
        claimedKeys.removeAll()
    }

    /// The identities claimed so far (tests).
    func claimed() -> Set<String> {
        claimedKeys
    }
}

extension StoreKit2Bridge {
    /// One claim pass: every verified current entitlement the user may hold goes to `/billing/verify`
    /// (`PurchaseVerificationQueue`, durable and retried). Silent — no `onRestoreCompleted`, no event, no
    /// `finish()`. Returns the transaction ids it queued.
    @discardableResult
    func claimExistingEntitlements(
        appAccountToken: UUID?,
        appUserId: String?,
        queue: PurchaseVerificationQueue = .shared
    ) async -> [String] {
        var found: [(Transaction, String)] = []
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            // A revoked transaction is not an entitlement to claim (the server learns it from the store).
            if transaction.revocationDate != nil { continue }
            found.append((transaction, result.jwsRepresentation))
        }
        let candidates = found.map { ClaimCandidate(transactionId: String($0.0.id), appAccountToken: $0.0.appAccountToken) }
        let chosen = Set(ExistingPurchaseClaimPolicy.selected(
            candidates: candidates,
            expectedToken: appAccountToken,
            firstIdentifiedToken: AppAccountTokenResolver.firstIdentifiedToken()
        ))
        var queued: [String] = []
        for (transaction, jws) in found where chosen.contains(String(transaction.id)) {
            Self.submitForVerification(transaction, signedTransaction: jws, queue: queue, appUserId: appUserId)
            queued.append(String(transaction.id))
        }
        if !queued.isEmpty {
            Log.info("ExistingPurchaseClaim: sent \(queued.count) existing purchase(s) to the server for \(appUserId == nil ? "the anonymous user" : "the identified user").")
        }
        return queued
    }
}
