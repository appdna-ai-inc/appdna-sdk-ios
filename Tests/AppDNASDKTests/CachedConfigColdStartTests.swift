import XCTest
import UIKit
@testable import AppDNASDK

/// A launch with a config cached by an earlier session builds its managers on that cache AT ONCE, as Android's
/// synchronous RemoteConfigManager does, so present* works before the bootstrap answers (up to its 15 s limit offline or
/// on a slow network). `onReady` keeps Android's contract: it fires once, when the bootstrap completes, and the answer
/// upgrades the running managers (its Firestore path is attached). THE CONTROL: without a cache nothing is built before
/// the bootstrap, as before.
final class CachedConfigColdStartTests: XCTestCase {
    final class Gate: @unchecked Sendable {
        private let lock = NSLock(); private var delay: TimeInterval = 4
        var seconds: TimeInterval { get { lock.lock(); defer { lock.unlock() }; return delay } set { lock.lock(); delay = newValue; lock.unlock() } }
    }

    private var server: LoopbackHTTPServer?
    private let gate = Gate()
    private var savedDropped = 0
    private let suite = "ai.appdna.sdk.config"

    override func setUp() {
        super.setUp()
        savedDropped = ShutdownUploadIsolation.save()
        AppDNA.resetInitStateForTesting()
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        let gate = self.gate
        server = LoopbackHTTPServer { label in
            guard label.hasPrefix("GET /api/v1/sdk/bootstrap") else { return .init(status: 401, headers: [:], body: "{}") }
            Thread.sleep(forTimeInterval: gate.seconds)   // a slow network: the bootstrap answers late
            return BootstrapRecoveryTests.body("org_cold")
        }
        if let server {
            APIBaseURL.infoPlistReaderForTesting = { $0 == APIBaseURL.infoPlistKey ? server.baseURL : nil }
            APIBaseURL.gateForTesting = { true }
        }
        APIClient.requestRetryDelaysForTesting = [0.01]
    }

    override func tearDown() {
        AppDNA.shutdown()
        AppDNA.drainSDKQueueForTesting()
        ShutdownUploadIsolation.restore(savedDropped)
        APIClient.requestRetryDelaysForTesting = nil
        AppDNA.resetInitStateForTesting()
        server?.stop(); server = nil
        APIBaseURL.infoPlistReaderForTesting = nil
        APIBaseURL.gateForTesting = nil
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func run(_ seconds: TimeInterval, until cond: () -> Bool = { false }) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end && !cond() { RunLoop.current.run(until: Date().addingTimeInterval(0.02)) }
    }

    func testACachedConfigBuildsTheManagersAtOnceAndOnReadyStillWaitsForTheBootstrap() throws {
        _ = try XCTUnwrap(server, "could not open a local socket")
        ConfigCache(ttl: 300).markFetched()   // an earlier session's fetch
        var ready = 0
        let start = Date()
        AppDNA.configure(apiKey: "adn_test_placeholder", environment: .sandbox)
        AppDNA.onReady { ready += 1 }
        run(1.5) { AppDNA.remoteConfig.manager != nil }
        let builtAfter = Date().timeIntervalSince(start)
        NSLog("[cold-start] managers after \(builtAfter)s, ready=\(ready), bootstrap delayed \(gate.seconds)s")
        XCTAssertNotNil(AppDNA.remoteConfig.manager, "a cached config builds the managers before the slow bootstrap answers")
        XCTAssertLessThan(builtAfter, 1.5)
        XCTAssertEqual(ready, 0, "onReady still waits for the bootstrap (Android's contract)")
        run(10) { ready > 0 }
        AppDNA.drainSDKQueueForTesting()
        run(0.3)
        XCTAssertEqual(ready, 1, "onReady fired once, when the bootstrap completed")
        XCTAssertEqual(AppDNA.bootstrapOrgIdForTesting, "org_cold")
        XCTAssertEqual(AppDNA.remoteConfig.manager?.firestorePathForTesting, "orgs/org_cold/apps/app_recovery",
                       "the bootstrap upgraded the managers built on the cache")
    }

    /// #3222: after `shutdown()` has run, no manager of the ended session is still alive. Every module reference is weak,
    /// so a manager that survives is held by something else (a cycle, a closure, a listener). PROBE: logs which ones.
    func testShutdownReleasesTheSessionsManagers() throws {
        _ = try XCTUnwrap(server, "could not open a local socket")
        ConfigCache(ttl: 300).markFetched()
        AppDNA.configure(apiKey: "adn_test_placeholder", environment: .sandbox)
        run(1.5) { AppDNA.remoteConfig.manager != nil }
        XCTAssertNotNil(AppDNA.remoteConfig.manager, "CONTROL: the cached config built the managers")
        AppDNA.shutdown()
        AppDNA.drainSDKQueueForTesting()
        run(2.0) { AppDNA.remoteConfig.manager == nil }
        let alive = [("remoteConfig", AppDNA.remoteConfig.manager != nil), ("features", AppDNA.features.manager != nil),
                     ("experiments", AppDNA.experiments.manager != nil), ("paywall", AppDNA.paywall.paywallManager != nil),
                     ("onboarding", AppDNA.onboarding.manager != nil), ("messages", AppDNA.inAppMessages.manager != nil),
                     ("surveys", AppDNA.surveys.manager != nil)].filter { $0.1 }.map { $0.0 }
        NSLog("[g10-3222] alive after shutdown: \(alive)")
        XCTAssertNil(AppDNA.remoteConfig.manager, "shutdown releases the session's RemoteConfigManager (alive: \(alive))")
    }

    func testTheControlWithoutACacheTheSDKWaitsForTheBootstrap() throws {
        _ = try XCTUnwrap(server, "could not open a local socket")
        gate.seconds = 2
        var ready = 0
        // A manager from an earlier test can outlive its shutdown (hold 5b: the weak reference was still set; tracked
        // separately), so the control asserts that THIS configure built none before the bootstrap.
        let before = AppDNA.remoteConfig.manager.map(ObjectIdentifier.init)
        AppDNA.configure(apiKey: "adn_test_placeholder", environment: .sandbox)
        AppDNA.onReady { ready += 1 }
        run(1.0) { ready > 0 }
        XCTAssertEqual(AppDNA.remoteConfig.manager.map(ObjectIdentifier.init), before,
                       "control: with nothing cached no manager is built before the bootstrap")
        XCTAssertEqual(ready, 0, "control: with nothing cached the SDK is not ready before the bootstrap answers")
        run(10) { ready > 0 }
        XCTAssertEqual(ready, 1)
    }
}
