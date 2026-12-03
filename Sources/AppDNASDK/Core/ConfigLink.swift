import Foundation

/// SPEC-561: how a link an author configured leaves an SDK surface.
///
/// - a web page (http/https) opens with the system, scheme-checked, as it always has — unless the author marked it a
///   deep link (`forceRouter`), when it is a universal link to a screen in the app;
/// - a system scheme (`mailto`, `tel`, `sms`, the store) opens with the system;
/// - anything else is a link to a screen in an app (`exampleapp://settings`) and goes through the deep-link router:
///   the host's `AppDNADeepLinkDelegate` first, with `appdna_source`, else the system.
enum ConfigLink {
    static func open(_ raw: String, source: String, forceRouter: Bool = false) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed) else {
            Log.warning("A \(source) link is not a URL; nothing opened")
            return
        }
        let scheme = url.scheme?.lowercased() ?? ""
        if InAppBrowser.neverSchemes.contains(scheme) {
            Log.warning("Refusing to open a \(source) link with scheme '\(scheme)'")
            return
        }
        if forceRouter {
            AppDNA.deepLinks.route(url, source: source)
            return
        }
        if scheme == "https" || scheme == "http" || URLSafety.allowedSchemes.contains(scheme) || scheme.isEmpty {
            if !URLSafety.open(trimmed) { Log.warning("A \(source) link was refused: scheme '\(scheme)'") }
            return
        }
        AppDNA.deepLinks.route(url, source: source)
    }
}
