// ExistingPurchaseClaimHostedTests.swift
//
// The app-hosted twin of `Tests/AppDNASDKTests/ExistingPurchaseClaimSessionTests.swift`: `SKTestSession.buyProduct`
// fails with an unknown StoreKit error in the package's HOSTLESS target (that file skips there with the reason), and
// succeeds inside an app process (see `StoreTrialEligibilityHostedTests`). 🔴 Run it with its own
// `-only-testing:AppDNAHostTests/ExistingPurchaseClaimHostedTests`: two `SKTestSession`s in one process interfere.
//
// a subscription the device owns but the SDK never bought (it was bought before the app shipped AppDNA, or
// under another provider) reaches `/billing/verify` from the launch / identify claim pass, with no purchase and no
// `restorePurchases()`. Driven by `SKTestSession` over `AppDNATestProducts.storekit`: `session.buyProduct` writes the
// transaction straight into the store, exactly the state a migrated subscriber's device is in, and the REAL
// `StoreKit2Bridge.claimExistingEntitlements` reads `Transaction.currentEntitlements` and queues it into a real
// `PurchaseVerificationQueue` whose verifier records the request bodies.
//
// Negative controls inside the test: before the purchase the pass sends NOTHING (so the harness can tell an empty
// store from a working claim), and a user who is not the device's first identifier gets nothing for an untagged
// transaction (the cross-account rule the pass shares with `restorePurchases()`).

import XCTest
import StoreKit
import StoreKitTest
@testable import AppDNASDK

final class ExistingPurchaseClaimHostedTests: XCTestCase {

    private var session: SKTestSession!
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        try super.setUpWithError()
        // Not `Bundle.module`: an app-hosted bundle has no SPM resource bundle; the catalogue ships in the host.
        guard let url = Bundle(for: Self.self).url(forResource: "AppDNATestProducts", withExtension: "storekit")
            ?? Bundle.main.url(forResource: "AppDNATestProducts", withExtension: "storekit") else {
            throw XCTSkip("AppDNATestProducts.storekit is in neither the test nor the host bundle")
        }
        do {
            session = try SKTestSession(contentsOf: url)
        } catch {
            throw XCTSkip("SKTestSession cannot run in this (hostless) test target: \(error)")
        }
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        suiteName = "ai.appdna.sdk.test.claim.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        AppAccountTokenResolver.setDefaultsForTesting(defaults)
    }

    override func tearDown() {
        session?.clearTransactions()
        AppAccountTokenResolver.resetDefaultsForTesting()
        defaults?.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    private static let okReply = Data(#"{"data":{"entitled":true,"product_id":"ai.appdna.test.monthly","store":"app_store","status":"active"}}"#.utf8)

    /// A real queue whose verifier records every `/billing/verify` body.
    private final class Recorder: @unchecked Sendable {
        private let lock = NSLock()
        private var _bodies: [[String: Any]] = []
        var bodies: [[String: Any]] { lock.lock(); defer { lock.unlock() }; return _bodies }
        func append(_ b: [String: Any]) { lock.lock(); _bodies.append(b); lock.unlock() }
    }

    private func queue(_ recorder: Recorder) -> PurchaseVerificationQueue {
        PurchaseVerificationQueue(environment: .init(
            defaults: defaults, now: Date.init,
            verifier: {
                ReceiptVerifier(send: { endpoint in
                    if case .verifyReceipt(let body) = endpoint { recorder.append(body) }
                    return Self.okReply
                })
            }
        ))
    }

    /// The submit runs in a detached task: wait (bounded) until `count` bodies arrived.
    private func waitForBodies(_ recorder: Recorder, count: Int, timeout: TimeInterval = 10) async {
        let deadline = Date().addingTimeInterval(timeout)
        while recorder.bodies.count < count && Date() < deadline {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
    }

    func testAPreExistingSubscriptionIsSentToVerifyWithoutAPurchaseOrRestore() async throws {
        guard #available(iOS 17.0, macOS 14.0, *) else {
            throw XCTSkip("SKTestSession.buyProduct needs iOS 17; this runner is older")
        }
        let bridge = StoreKit2Bridge()

        // Control: an empty store — the pass sends nothing.
        let empty = Recorder()
        let none = await bridge.claimExistingEntitlements(appAccountToken: nil, appUserId: nil, queue: queue(empty))
        XCTAssertEqual(none, [], "the store holds nothing yet — a pass that sends something here proves nothing below")

        // The migrated subscriber's state: a subscription bought outside the SDK.
        do {
            try await session.buyProduct(identifier: "ai.appdna.test.monthly")
        } catch {
            throw XCTSkip("SKTestSession.buyProduct is unavailable in this target: \(error)")
        }

        // The transaction store does not settle the moment buyProduct returns: wait until StoreKit itself lists it.
        let deadline = Date().addingTimeInterval(15)
        var listed = false
        while !listed && Date() < deadline {
            for await r in Transaction.currentEntitlements { if case .verified(let t) = r, t.productID == "ai.appdna.test.monthly" { listed = true } }
            if !listed { try? await Task.sleep(nanoseconds: 250_000_000) }
        }
        XCTAssertTrue(listed, "StoreKit never listed the bought subscription — the claim below would prove nothing")
        print("currentEntitlements lists the pre-existing subscription = \(listed)")

        // Launch, anonymous: sent, unowned (no app_user_id) — the server records the row.
        let anon = Recorder()
        let sentAnon = await bridge.claimExistingEntitlements(appAccountToken: nil, appUserId: nil, queue: queue(anon))
        XCTAssertEqual(sentAnon.count, 1, "the pre-existing subscription must reach /billing/verify at launch")
        await waitForBodies(anon, count: 1)
        XCTAssertEqual(anon.bodies.count, 1)
        let body = try XCTUnwrap(anon.bodies.first)
        XCTAssertEqual(body["platform"] as? String, "ios")
        XCTAssertEqual(body["product_type"] as? String, "subs")
        XCTAssertNil(body["app_user_id"] as? String, "anonymous: the server must not claim it for anyone")
        let jws = try XCTUnwrap(body["transaction"] as? String)
        print("launch claim sent \(sentAnon) product_type=\(body["product_type"] ?? "-") app_user_id=\(body["app_user_id"] ?? "nil") jws_parts=\(jws.split(separator: ".").count)")
        XCTAssertEqual(jws.split(separator: ".").count, 3, "the signed transaction (JWS) is what /billing/verify takes")

        // Identify: the device's first identifier claims its untagged history.
        AppAccountTokenResolver.recordFirstIdentifiedUserIdIfNeeded("user_a")
        let a = Recorder()
        let sentA = await bridge.claimExistingEntitlements(
            appAccountToken: AppAccountTokenResolver.token(forUserId: "user_a"), appUserId: "user_a", queue: queue(a))
        XCTAssertEqual(sentA.count, 1)
        await waitForBodies(a, count: 1)
        XCTAssertEqual(a.bodies.first?["app_user_id"] as? String, "user_a", "identify sends the purchase for the identified user")

        // Control: another user on the same device does not inherit the untagged history.
        let b = Recorder()
        let sentB = await bridge.claimExistingEntitlements(
            appAccountToken: AppAccountTokenResolver.token(forUserId: "user_b"), appUserId: "user_b", queue: queue(b))
        XCTAssertEqual(sentB, [], "an untagged purchase is the first identifier's, never a later user's")
    }

    func testTheGateRunsOncePerIdentityPerSession() async {
        let gate = ExistingPurchaseClaim()
        let first = await gate.begin(appUserId: nil)
        let again = await gate.begin(appUserId: nil)
        let user = await gate.begin(appUserId: "user_a")
        let userAgain = await gate.begin(appUserId: "user_a")
        let empty = await gate.begin(appUserId: "")
        XCTAssertEqual([first, again, user, userAgain, empty], [true, false, true, false, false],
                       "an empty user id is the anonymous identity")
        await gate.reset()
        let afterReset = await gate.begin(appUserId: "user_a")
        XCTAssertTrue(afterReset, "a new session claims again")
    }
}
