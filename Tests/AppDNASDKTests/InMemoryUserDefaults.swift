import Foundation

/// A `UserDefaults` whose values live in this object only: every read sees the last write, on any thread, at once.
///
/// #3478: tests that set a value in a brand-new `UserDefaults(suiteName:)`, removed it, and read it back sometimes read
/// the removed value again (`KeychainFallbackTests` "a cleared user stays cleared" got "user-a";
/// `AppAccountTokenResolverTests` re-anchor got the cleared "alice"), on the self-hosted Mac's iOS 27.2 simulator, quiet
/// or loaded, about once in several full runs. Nothing but the preferences store sat between the remove and the read.
/// Those tests are about the SDK's logic (the keychain fallback, the first-identifier anchor), not about the platform's
/// preferences daemon, so they run on this store: the same `UserDefaults` API the SDK calls, without a second process
/// in the path. Production code keeps `.standard` / its suites; only the seams the SDK already exposes take this.
final class InMemoryUserDefaults: UserDefaults {
    private let lock = NSLock()
    private var values: [String: Any] = [:]

    init() {
        // A unique, never-written suite name: the superclass needs one, and nothing is ever stored under it.
        super.init(suiteName: "ai.appdna.tests.inmemory.\(UUID().uuidString)")!
    }

    override func object(forKey defaultName: String) -> Any? {
        lock.lock(); defer { lock.unlock() }
        return values[defaultName]
    }

    override func set(_ value: Any?, forKey defaultName: String) {
        lock.lock(); defer { lock.unlock() }
        if let value { values[defaultName] = value } else { values.removeValue(forKey: defaultName) }
    }

    override func removeObject(forKey defaultName: String) {
        lock.lock(); defer { lock.unlock() }
        values.removeValue(forKey: defaultName)
    }

    override func string(forKey defaultName: String) -> String? { object(forKey: defaultName) as? String }
    override func data(forKey defaultName: String) -> Data? { object(forKey: defaultName) as? Data }
    override func array(forKey defaultName: String) -> [Any]? { object(forKey: defaultName) as? [Any] }
    override func dictionary(forKey defaultName: String) -> [String: Any]? { object(forKey: defaultName) as? [String: Any] }
    override func stringArray(forKey defaultName: String) -> [String]? { object(forKey: defaultName) as? [String] }
    override func integer(forKey defaultName: String) -> Int { (object(forKey: defaultName) as? NSNumber)?.intValue ?? 0 }
    override func double(forKey defaultName: String) -> Double { (object(forKey: defaultName) as? NSNumber)?.doubleValue ?? 0 }
    override func bool(forKey defaultName: String) -> Bool { (object(forKey: defaultName) as? NSNumber)?.boolValue ?? false }
    override func set(_ value: Int, forKey defaultName: String) { set(NSNumber(value: value), forKey: defaultName) }
    override func set(_ value: Double, forKey defaultName: String) { set(NSNumber(value: value), forKey: defaultName) }
    override func set(_ value: Bool, forKey defaultName: String) { set(NSNumber(value: value), forKey: defaultName) }

    override func dictionaryRepresentation() -> [String: Any] {
        lock.lock(); defer { lock.unlock() }
        return values
    }

    /// Empties the store (what `removePersistentDomain` did for the suite this replaces).
    func removeAll() {
        lock.lock(); values.removeAll(); lock.unlock()
    }
}
