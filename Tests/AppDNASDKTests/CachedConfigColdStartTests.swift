import XCTest
import UIKit
@testable import AppDNASDK

/// A launch with a config cached by an earlier session is ready on that cache AT ONCE, as Android's synchronous
/// RemoteConfigManager is, instead of waiting for the bootstrap (up to its 15 s limit offline or on a slow network).
/// When the bootstrap answers, the running SDK is upgraded (its Firestore path is attached) and `onReady` does not fire
/// again. THE CONTROL: without a cache the SDK still waits for the bootstrap, as before.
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

    func testACachedConfigIsReadyAtOnceAndTheBootstrapUpgradesItWithoutASecondReady() throws {
        _ = try XCTUnwrap(server, "could not open a local socket")
        ConfigCache(ttl: 300).markFetched()   // an earlier session's fetch
        var ready = 0
        let start = Date()
        AppDNA.configure(apiKey: "adn_test_placeholder", environment: .sandbox)
        AppDNA.onReady { ready += 1 }
        run(1.5) { ready == 1 }
        let readyAfter = Date().timeIntervalSince(start)
        NSLog("[cold-start] ready=\(ready) after \(readyAfter)s, bootstrap delayed \(gate.seconds)s")
        XCTAssertEqual(ready, 1, "a cached config makes the SDK ready before the slow bootstrap answers")
        XCTAssertLessThan(readyAfter, 1.5)
        XCTAssertTrue(AppDNA.isReadyForTesting)
        run(10) { AppDNA.bootstrapOrgIdForTesting == "org_cold" }
        AppDNA.drainSDKQueueForTesting()
        run(0.3)
        XCTAssertEqual(AppDNA.remoteConfig.manager?.firestorePathForTesting, "orgs/org_cold/apps/app_recovery",
                       "the late bootstrap upgraded the running SDK")
        XCTAssertEqual(ready, 1, "onReady did not fire a second time")
    }

    func testTheControlWithoutACacheTheSDKWaitsForTheBootstrap() throws {
        _ = try XCTUnwrap(server, "could not open a local socket")
        gate.seconds = 2
        var ready = 0
        AppDNA.configure(apiKey: "adn_test_placeholder", environment: .sandbox)
        AppDNA.onReady { ready += 1 }
        run(1.0) { ready > 0 }
        XCTAssertEqual(ready, 0, "control: with nothing cached the SDK is not ready before the bootstrap answers")
        run(10) { ready > 0 }
        XCTAssertEqual(ready, 1)
    }
}
