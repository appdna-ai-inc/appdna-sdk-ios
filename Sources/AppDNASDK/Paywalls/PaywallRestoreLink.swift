import Foundation

/**
 A markdown link in a paywall's legal text that names `appdna://restore` is the restore action, not a web address.

 An author who writes "Already subscribed? [Restore](appdna://restore)" means the Restore Purchases control. The link
 used to be handed to the in-app browser like any other URL, so the tap opened nothing and restored nothing. The legal
 section now runs its restore for it, as it does for a legal link `{ "action": "restore" }`. Any case, an optional
 trailing slash; every other URL opens as before. Android `PaywallRestoreLink`; shared fixture
 `dto_parsing/paywall_restore_link`.
 */
enum PaywallRestoreLink {
    static func isRestore(_ url: URL?) -> Bool {
        guard let url, url.scheme?.lowercased() == "appdna" else { return false }
        let host = (url.host ?? "").lowercased()
        let path = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return host == "restore" && path.isEmpty
    }

    static func isRestore(_ raw: String?) -> Bool {
        guard let s = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return false }
        return isRestore(URL(string: s))
    }
}
