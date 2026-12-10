import XCTest
@testable import AppDNASDK

/// A keychain that refuses every call (an unsigned simulator build, a missing entitlement) must not drop the
/// identity. Before, every `KeychainStore` read and write was `try?` with nothing behind it: the anonymous id and the
/// identified user were lost at each relaunch, so a returning user was bucketed on a new id and changed experiment
/// arm on every launch (measured on a simulator walk: 7 of 11 users flipped). Synthetic ids only.
final class KeychainFallbackTests: XCTestCase {
    private struct BrokenKeychain: KeychainBackend {
        struct Refused: Error {}
        func get(_ key: String) throws -> String? { throw Refused() }
        func getData(_ key: String) throws -> Data? { throw Refused() }
        func set(_ value: String, key: String) throws { throw Refused() }
        func set(_ value: Data, key: String) throws { throw Refused() }
        func remove(_ key: String) throws { throw Refused() }
    }

    private var suite: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suite = "ai.appdna.sdk.test.identity.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    /// A new store over the same (broken) keychain and the same on-device copy: what a relaunch sees.
    private func launch() -> KeychainStore { KeychainStore(keychain: BrokenKeychain(), fallback: defaults) }

    func testTheAnonymousIdSurvivesARelaunchWhenTheKeychainFails() {
        let first = IdentityManager(keychainStore: launch()).currentIdentity.anonId
        let second = IdentityManager(keychainStore: launch()).currentIdentity.anonId
        XCTAssertFalse(first.isEmpty)
        XCTAssertEqual(first, second, "a relaunch keeps the anonymous id")
    }

    func testTheIdentifiedUserSurvivesARelaunchAndResetClearsIt() {
        IdentityManager(keychainStore: launch()).identify(userId: "user-a")
        XCTAssertEqual(IdentityManager(keychainStore: launch()).currentIdentity.userId, "user-a")
        launch().clearUserId()
        XCTAssertNil(IdentityManager(keychainStore: launch()).currentIdentity.userId, "a cleared user stays cleared")
    }

    func testAValueThatExistsOnlyInTheOnDeviceCopyIsRead() {
        defaults.set("anon-from-copy", forKey: "anon_id")
        defaults.set("user-from-copy", forKey: "user_id")
        let store = launch()
        XCTAssertEqual(store.getAnonId(), "anon-from-copy")
        XCTAssertEqual(IdentityManager(keychainStore: store).currentIdentity.userId, "user-from-copy")
    }

    func testAFailingKeychainIsLogged() {
        var lines: [String] = []
        Log.testSink = { lines.append($0) }
        defer { Log.testSink = nil }
        launch().setUserId("user-b")
        XCTAssertTrue(lines.contains { $0.contains("[WARN]") && $0.contains("user_id") }, "logged: \(lines)")
    }
}
