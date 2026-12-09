import Foundation
import KeychainAccess

/// The identity-persistence surface `IdentityManager` depends on.
///
/// It exists so a test can inject an in-memory double, and that is not a stylistic preference — it
/// is the fix for a test that could not fail.
///
/// `IdentityManagerTests` used to guard its two persistence tests with:
///
///     try XCTSkipIf(keychainStore.getString(key: "anon_id") == nil, "Keychain not available")
///
/// THE SKIP CONDITION WAS THE BUG. If the SDK failed to persist `anon_id`, `getString` returns nil —
/// and the test that exists to catch exactly that SKIPPED instead of failing. The skip is
/// indistinguishable from "this CI runner has no keychain entitlements", which is the normal
/// SwiftPM-simulator path, so the skip was the EXPECTED outcome and nobody looked twice. The two
/// tests standing between us and "identity does not survive a relaunch" were switched off by the
/// very condition they were meant to detect.
///
/// With an injected in-memory store there is no environment to be unavailable, so there is nothing
/// to skip: the persistence assertion runs, always, and fails when persistence breaks.
protocol KeychainStoring: AnyObject {
    func getAnonId() -> String?
    func setAnonId(_ id: String)

    func getUserId() -> String?
    func setUserId(_ id: String)
    func clearUserId()

    func getUserTraits() -> [String: Any]?
    func setUserTraits(_ traits: [String: Any])
    func clearUserTraits()

    /// Generic Keychain strings: the consent signal's ack record lives here, beside `anon_id`.
    func getString(key: String) -> String?
    func setString(key: String, value: String)
}

extension KeychainStoring {
    /// Default for identity-only doubles: no generic storage.
    func getString(key: String) -> String? { nil }
    func setString(key: String, value: String) {}
}

/// The keychain calls `KeychainStore` makes, so a test can inject one that fails.
protocol KeychainBackend {
    func get(_ key: String) throws -> String?
    func getData(_ key: String) throws -> Data?
    func set(_ value: String, key: String) throws
    func set(_ value: Data, key: String) throws
    func remove(_ key: String) throws
}

/// The real keychain (KeychainAccess), behind `KeychainBackend`.
struct KeychainAccessBackend: KeychainBackend {
    let keychain: Keychain
    func get(_ key: String) throws -> String? { try keychain.get(key) }
    func getData(_ key: String) throws -> Data? { try keychain.getData(key) }
    func set(_ value: String, key: String) throws { try keychain.set(value, key: key) }
    func set(_ value: Data, key: String) throws { try keychain.set(value, key: key) }
    func remove(_ key: String) throws { try keychain.remove(key) }
}

/// Identity persistence: the Keychain first, with a UserDefaults copy so an identity is never dropped silently.
///
/// Every read and write used to be `try?` with nothing behind it. When the keychain refused (an unsigned simulator
/// build, a missing entitlement, a locked device before first unlock), `anon_id` and `user_id` were simply not
/// stored. The next launch made a new anonymous id and forgot the identified user, so a returning user changed
/// experiment arm on every launch, silently. Now a keychain error is logged once per key, and the value is kept in
/// a dedicated UserDefaults suite (`<service>.identity`). `anon_id` and `user_id` are always mirrored there. Reads
/// try the keychain first, so a keychain value still survives a reinstall as before, and fall back to the copy.
final class KeychainStore: KeychainStoring {
    private let keychain: KeychainBackend
    private let fallback: UserDefaults
    private var warned = Set<String>()
    private let warnedLock = NSLock()

    private enum Keys {
        static let anonId = "anon_id"
        static let userId = "user_id"
        static let userTraits = "user_traits"
    }

    init(service: String = "ai.appdna.sdk") {
        self.keychain = KeychainAccessBackend(keychain: Keychain(service: service).accessibility(.afterFirstUnlock))
        self.fallback = UserDefaults(suiteName: service + ".identity") ?? .standard
    }

    /// Test seam: inject the keychain and the fallback store.
    init(keychain: KeychainBackend, fallback: UserDefaults) {
        self.keychain = keychain
        self.fallback = fallback
    }

    private func warnOnce(_ op: String, _ key: String, _ error: Error) {
        warnedLock.lock(); let first = warned.insert(op + ":" + key).inserted; warnedLock.unlock()
        if first { Log.warning("Keychain \(op) of '\(key)' failed (\(error)); using the on-device copy instead") }
    }

    private func readString(_ key: String) -> String? {
        do {
            if let v = try keychain.get(key) { return v }
        } catch { warnOnce("read", key, error) }
        return fallback.string(forKey: key)
    }

    /// `mirror`: also keep the UserDefaults copy when the keychain write succeeds (anon_id, user_id).
    private func writeString(_ value: String, _ key: String, mirror: Bool) {
        do {
            try keychain.set(value, key: key)
            if mirror { fallback.set(value, forKey: key) } else { fallback.removeObject(forKey: key) }
        } catch {
            warnOnce("write", key, error)
            fallback.set(value, forKey: key)
        }
    }

    private func remove(_ key: String) {
        do { try keychain.remove(key) } catch { warnOnce("remove", key, error) }
        fallback.removeObject(forKey: key)
    }

    // MARK: - Anonymous ID

    func getAnonId() -> String? { readString(Keys.anonId) }

    func setAnonId(_ id: String) { writeString(id, Keys.anonId, mirror: true) }

    // MARK: - User ID

    func getUserId() -> String? { readString(Keys.userId) }

    func setUserId(_ id: String) { writeString(id, Keys.userId, mirror: true) }

    func clearUserId() { remove(Keys.userId) }

    // MARK: - User Traits

    func getUserTraits() -> [String: Any]? {
        var data: Data?
        do { data = try keychain.getData(Keys.userTraits) } catch { warnOnce("read", Keys.userTraits, error) }
        guard let d = data ?? fallback.data(forKey: Keys.userTraits) else { return nil }
        return try? JSONSerialization.jsonObject(with: d) as? [String: Any]
    }

    func setUserTraits(_ traits: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: traits) else { return }
        do {
            try keychain.set(data, key: Keys.userTraits)
            fallback.removeObject(forKey: Keys.userTraits)
        } catch {
            warnOnce("write", Keys.userTraits, error)
            fallback.set(data, forKey: Keys.userTraits)
        }
    }

    func clearUserTraits() { remove(Keys.userTraits) }

    // MARK: - Generic string storage

    func getString(key: String) -> String? { readString(key) }

    func setString(key: String, value: String) { writeString(value, key, mirror: false) }
}
