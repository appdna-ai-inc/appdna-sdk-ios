import Foundation

/// A transaction StoreKit could not verify on the device (`VerificationResult.unverified`), checked by the server.
///
/// StoreKit's local check covers two things: the JWS is signed by Apple, and it was generated for THIS device
/// (`deviceVerification`). The second part can fail for a genuine purchase: Apple's test store reports
/// `invalidDeviceVerification` for some approved Ask to Buy purchases, and Apple does not say how often a real
/// phone does. Skipping such a transaction left a paid purchase unreported, with only a log line.
///
/// So the SDK never grants anything on an unverified transaction by itself. It sends the signed transaction to
/// `POST /billing/verify`, which checks Apple's certificate chain and signature, the app's bundle id and who owns
/// the purchase. Only a 2xx reply makes it a purchase:
///   - `verified`: reported like any other purchase (exactly once), then finished;
///   - `rejected` (a 4xx: the server refused it, or the app has no App Store credentials): not reported, not
///     finished;
///   - `unavailable` (offline, 5xx, 401, 429, SDK not configured): not reported, not finished. StoreKit offers an
///     unfinished transaction again at the next launch, which asks the server again.
enum UnverifiedTransactionCheck {

    enum Verdict: Equatable {
        case verified
        case rejected(String)
        case unavailable(String)
    }

    /// One server check. Injectable: a test cannot reach `/billing/verify`, and a test store's JWS is not signed by
    /// Apple, so a real server would refuse every one of them.
    typealias Check = @Sendable (PendingVerification) async -> Verdict

    /// The production check: one `/billing/verify` call with the SDK's API client.
    static let live: Check = { entry in
        guard let client = AppDNA.billingAPIClient else { return .unavailable("the SDK is not configured yet") }
        do {
            _ = try await ReceiptVerifier(apiClient: client).verify(
                signedTransaction: entry.signedTransaction,
                productType: entry.productType,
                billingOwner: "sdk",
                appUserId: entry.appUserId,
                paywallId: entry.paywallId,
                experimentId: entry.experimentId
            )
            return .verified
        } catch {
            switch VerifyFailureClass.classify(error) {
            case .terminal: return .rejected(error.localizedDescription)
            case .retryable: return .unavailable(error.localizedDescription)
            }
        }
    }

    /// The log line for an outcome that does not report the purchase. Nil for `verified`.
    static func message(productId: String, transactionId: String, deviceError: String, verdict: Verdict) -> String? {
        let head = "StoreKit could not verify transaction \(transactionId) of \(productId) on this device (\(deviceError))"
        switch verdict {
        case .verified:
            return nil
        case .rejected(let reason):
            return head + ", and the server refused it too (\(reason)). It was not reported and not finished."
        case .unavailable(let reason):
            return head + ", and the server could not check it now (\(reason)). It was not reported and stays unfinished: "
                + "StoreKit offers it again at the next launch, and the SDK asks the server again."
        }
    }
}
