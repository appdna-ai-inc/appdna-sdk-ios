import XCTest
import UIKit
@testable import AppDNASDK

/// A launch with a config cached by an earlier session builds its managers on that cache AT ONCE, as Android's
/// synchronous RemoteConfigManager does, so present* works before the bootstrap answers (up to its 15 s limit offline or
/// on a slow network). `onReady` keeps Android's contract: it fires once, when the bootstrap completes, and the answer
/// upgrades the running managers (its Firestore path is attached). THE CONTROL: without a cache nothing is built before
/// the bootstrap, as before.
final class CachedConfigColdStartTests: XCTestCase {
    /// The bootstrap's answer is HELD until the test releases it (#3478: it used to be a fixed 4 s sleep, and the
    /// assertions raced it on wall-clock windows, so a loaded machine built the managers "late" and failed). Holding the
    /// answer makes "built before the bootstrap answered" a fact of ordering, not of timing. `answered` records whether
    /// the bootstrap had been answered at a given moment, so a test can assert it had NOT.
    final class Gate: @unchecked Sendable {
        private let lock = NSLock()
        private let released = DispatchSemaphore(value: 0)
        private var _arrived = 0, _answered = 0, _open = false
        var arrived: Int { lock.lock(); defer { lock.unlock() }; return _arrived }
        var answered: Int { lock.lock(); defer { lock.unlock() }; return _answered }
        /// Server thread: wait for `release()` (a 60 s safety cap so a failed test cannot wedge the server).
        func hold() {
            lock.lock(); _arrived += 1; let open = _open; lock.unlock()
            if !open { _ = released.wait(timeout: .now() + 60) ; released.signal() }
            lock.lock(); _answered += 1; lock.unlock()
        }
        func release() { lock.lock(); let was = _open; _open = true; lock.unlock(); if !was { released.signal() } }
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
            gate.hold()   // a slow network: the bootstrap answers only when the test says so
            return BootstrapRecoveryTests.body("org_cold")
        }
        if let server {
            APIBaseURL.infoPlistReaderForTesting = { $0 == APIBaseURL.infoPlistKey ? server.baseURL : nil }
            APIBaseURL.gateForTesting = { true }
        }
        APIClient.requestRetryDelaysForTesting = [0.01]
    }

    override func tearDown() {
        gate.release()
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
        // The bootstrap is held unanswered for as long as this takes, so a manager seen here was built on the cache.
        run(30) { AppDNA.remoteConfig.manager != nil }
        let builtAfter = Date().timeIntervalSince(start)
        NSLog("[cold-start] managers after \(builtAfter)s, ready=\(ready), bootstrap answered=\(gate.answered)")
        XCTAssertNotNil(AppDNA.remoteConfig.manager, "a cached config builds the managers before the slow bootstrap answers")
        XCTAssertEqual(gate.answered, 0, "the managers were built while the bootstrap was still unanswered")
        AppDNA.drainSDKQueueForTesting()
        run(0.3)
        XCTAssertEqual(ready, 0, "onReady still waits for the bootstrap (Android's contract)")
        gate.release()
        run(60) { ready > 0 }
        AppDNA.drainSDKQueueForTesting()
        run(0.3)
        XCTAssertEqual(ready, 1, "onReady fired once, when the bootstrap completed")
        XCTAssertEqual(AppDNA.bootstrapOrgIdForTesting, "org_cold")
        XCTAssertEqual(AppDNA.remoteConfig.manager?.firestorePathForTesting, "orgs/org_cold/apps/app_recovery",
                       "the bootstrap upgraded the managers built on the cache")
    }

    /// after `shutdown()` has run, no manager of the ended session is still alive. Every module reference is weak,
    /// so a manager that survives is held by something else (a cycle, a closure, a listener). PROBE: logs which ones.
    func testShutdownReleasesTheSessionsManagers() throws {
        _ = try XCTUnwrap(server, "could not open a local socket")
        ConfigCache(ttl: 300).markFetched()
        AppDNA.configure(apiKey: "adn_test_placeholder", environment: .sandbox)
        // Wait for the event (the managers exist), not for a wall-clock window: the bootstrap is held, so they come
        // from the cache however slow the machine is.
        run(30) { AppDNA.remoteConfig.manager != nil }
        XCTAssertNotNil(AppDNA.remoteConfig.manager, "CONTROL: the cached config built the managers")
        AppDNA.shutdown()
        AppDNA.drainSDKQueueForTesting()
        run(30) { AppDNA.remoteConfig.manager == nil }
        let alive = [("remoteConfig", AppDNA.remoteConfig.manager != nil), ("features", AppDNA.features.manager != nil),
                     ("experiments", AppDNA.experiments.manager != nil), ("paywall", AppDNA.paywall.paywallManager != nil),
                     ("onboarding", AppDNA.onboarding.manager != nil), ("messages", AppDNA.inAppMessages.manager != nil),
                     ("surveys", AppDNA.surveys.manager != nil)].filter { $0.1 }.map { $0.0 }
        NSLog("[g10-3222] alive after shutdown: \(alive)")
        XCTAssertNil(AppDNA.remoteConfig.manager, "shutdown releases the session's RemoteConfigManager (alive: \(alive))")
    }

    func testTheControlWithoutACacheTheSDKWaitsForTheBootstrap() throws {
        _ = try XCTUnwrap(server, "could not open a local socket")
        var ready = 0
        // A manager from an earlier test can outlive its shutdown (hold 5b: the weak reference was still set; tracked
        // separately), so the control asserts that THIS configure built none before the bootstrap.
        let before = AppDNA.remoteConfig.manager.map(ObjectIdentifier.init)
        AppDNA.configure(apiKey: "adn_test_placeholder", environment: .sandbox)
        AppDNA.onReady { ready += 1 }
        // configure() has run to the point of asking for the bootstrap, and everything it queued has run: anything a
        // cache would have built is built by now. The bootstrap is still held.
        run(30) { self.gate.arrived > 0 }
        XCTAssertGreaterThan(gate.arrived, 0, "control: the bootstrap request was made")
        AppDNA.drainSDKQueueForTesting()
        run(0.3)
        XCTAssertEqual(gate.answered, 0)
        XCTAssertEqual(AppDNA.remoteConfig.manager.map(ObjectIdentifier.init), before,
                       "control: with nothing cached no manager is built before the bootstrap")
        XCTAssertEqual(ready, 0, "control: with nothing cached the SDK is not ready before the bootstrap answers")
        gate.release()
        run(60) { ready > 0 }
        XCTAssertEqual(ready, 1)
    }
}
