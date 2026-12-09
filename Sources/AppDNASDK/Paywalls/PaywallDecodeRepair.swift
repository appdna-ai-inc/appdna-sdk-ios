import Foundation

extension CodingUserInfoKey {
    /// Set only by `PaywallDecodeRepair`: a `LenientArray` rethrows its element's error, with its full coding path,
    /// instead of dropping the element, so the repair can remove just the value at fault.
    static let appdnaPaywallRepairPass = CodingUserInfoKey(rawValue: "ai.appdna.paywall.repairPass")!
}

/**
 A paywall document whose value has the wrong type (a number where a string goes, a string where a flag goes, a
 scalar where an object goes) decodes with THAT value unset, so the setting takes its default, as Android reads it.

 Before, a wrong type in a section's config dropped the whole section (`layout.sections`) or the whole paywall (root
 `sections`, `dismiss`, `layout.scroll_cue`), because the DTOs decode with synthesised, strict `Codable`. The repair
 decodes the document strictly; each `DecodingError` names the value at fault by its coding path, that value is
 removed from the document, and the decode runs again (at most `maxRepairs` times):

 - a value of the wrong type, or null where one is required: that value is removed;
 - a REQUIRED key missing (after a removal, or as written): the nearest array element that holds it is removed, the
   element-level leniency `LenientArray` already gave a section;
 - anything else (not JSON at all, a required key outside any array): the document fails as it always did.

 A document with nothing wrong decodes on the first pass, unchanged. Shared fixture
 `dto_parsing/paywall_wrong_type_falls_back.fixture.json`.
 */
enum PaywallDecodeRepair {
    static let maxRepairs = 64

    struct Outcome<T> {
        let value: T
        /// The coding paths removed, in order (`layout.sections[0].config.consent_font_size`).
        let removed: [String]
    }

    static func decode<T: Decodable>(
        _ type: T.Type,
        _ dict: [String: Any],
        sanitize: ([String: Any]) throws -> Data,
        decoder: JSONDecoder
    ) throws -> Outcome<T> {
        let strict = JSONDecoder()
        strict.userInfo = decoder.userInfo
        strict.userInfo[.appdnaPaywallRepairPass] = true
        strict.keyDecodingStrategy = decoder.keyDecodingStrategy
        strict.dateDecodingStrategy = decoder.dateDecodingStrategy
        strict.dataDecodingStrategy = decoder.dataDecodingStrategy
        var doc: Any = dict
        var removed: [String] = []
        for _ in 0..<maxRepairs {
            guard let current = doc as? [String: Any] else { break }
            do {
                return Outcome(value: try strict.decode(T.self, from: sanitize(current)), removed: removed)
            } catch let error as DecodingError {
                guard let path = faultPath(error), !path.isEmpty,
                      let next = removing(path[...], from: doc) else { break }
                doc = next
                removed.append(describe(path))
            }
        }
        // Nothing more to remove: the ordinary decode of what is left decides, as before the repair existed.
        let rest = (doc as? [String: Any]) ?? dict
        return Outcome(value: try decoder.decode(T.self, from: sanitize(rest)), removed: removed)
    }

    /// The coding path of the value to remove for `error`, or nil when no removal can help.
    static func faultPath(_ error: DecodingError) -> [CodingKey]? {
        switch error {
        case let .typeMismatch(_, context), let .valueNotFound(_, context):
            return context.codingPath
        case let .dataCorrupted(context):
            // An empty path is the document itself (not JSON): nothing to remove.
            return context.codingPath.isEmpty ? nil : context.codingPath
        case let .keyNotFound(_, context):
            // A required key is missing: the element that needed it goes, as `LenientArray` dropped it.
            guard let i = context.codingPath.lastIndex(where: { $0.intValue != nil }) else { return nil }
            return Array(context.codingPath[...i])
        @unknown default:
            return nil
        }
    }

    /// `value` without the node at `path`, or nil when the path does not lead to a node (nothing changed).
    static func removing(_ path: ArraySlice<CodingKey>, from value: Any) -> Any? {
        guard let head = path.first else { return nil }
        let rest = path.dropFirst()
        if var dict = value as? [String: Any] {
            guard let child = dict[head.stringValue] else { return nil }
            if rest.isEmpty { dict.removeValue(forKey: head.stringValue); return dict }
            guard let next = removing(rest, from: child) else { return nil }
            dict[head.stringValue] = next
            return dict
        }
        if var array = value as? [Any], let i = head.intValue, array.indices.contains(i) {
            if rest.isEmpty { array.remove(at: i); return array }
            guard let next = removing(rest, from: array[i]) else { return nil }
            array[i] = next
            return array
        }
        return nil
    }

    static func describe(_ path: [CodingKey]) -> String {
        path.map { $0.intValue.map { "[\($0)]" } ?? ".\($0.stringValue)" }.joined()
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
    }
}
