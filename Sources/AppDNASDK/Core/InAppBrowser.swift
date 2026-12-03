import SafariServices
import UIKit

/// Opens URLs in an in-app Safari browser instead of leaving the app.
/// Used for terms & conditions, privacy policy, and other legal links.
enum InAppBrowser {
    /// Where a config link goes.
    enum Destination: Equatable {
        /// Not allowed by `URLSafety`: nothing opens.
        case refused
        /// A web page: shown over the app in `SFSafariViewController`.
        case inAppBrowser
        /// A system scheme (`mailto`, `tel`, `sms`, the store): handed to the system.
        case system
        /// Any other scheme: a link to a screen in an app (the host's own `exampleapp://`). It goes through the
        /// deep-link router (SPEC-561): the host's deep-link delegate first, else the system.
        case app
    }

    /// 🔴 `SFSafariViewController` accepts ONLY http(s) and raises `NSInvalidArgumentException` for any other
    /// scheme, which kills the app. `URLSafety` deliberately allows the host's own schemes and `mailto` / `tel`,
    /// so before this an onboarding button linked to a screen in the host app (`exampleapp://settings`), or a
    /// `mailto:` in step text, crashed on tap (#2758).
    /// Schemes that are never a link to an app: script, inline data, local files.
    static let neverSchemes: Set<String> = ["javascript", "data", "file", "about", "blob", "vbscript"]

    static func destination(for url: URL) -> Destination {
        let scheme = url.scheme?.lowercased() ?? ""
        if scheme == "https" || scheme == "http" {
            return URLSafety.isAllowed(url) ? .inAppBrowser : .refused
        }
        if URLSafety.allowedSchemes.contains(scheme) { return .system }
        if scheme.isEmpty || neverSchemes.contains(scheme) { return .refused }
        // An app link goes to the host's delegate even when the host did not declare the scheme in its Info.plist
        // (it may route it itself); the system fallback inside the router is still scheme-checked by `URLSafety`.
        return .app
    }

    /// - Parameter source: the surface, passed to the host as `appdna_source` when the link is an app link.
    static func present(url: URL, source: String) {
        // Every caller here passes a string straight from remote config.
        switch destination(for: url) {
        case .refused:
            Log.warning("InAppBrowser refused a config URL with scheme '\(url.scheme ?? "none")'")
            return
        case .system:
            URLSafety.opener(url)
            return
        case .app:
            AppDNA.deepLinks.route(url, source: source)
            return
        case .inAppBrowser:
            break
        }
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }),
              let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController else {
            // Fallback to external browser if no root VC
            UIApplication.shared.open(url)
            return
        }

        let safari = SFSafariViewController(url: url)
        safari.preferredControlTintColor = UIColor(red: 99/255, green: 102/255, blue: 241/255, alpha: 1) // #6366F1
        safari.modalPresentationStyle = .pageSheet

        // Find the topmost presented VC to present from
        var topVC = root
        while let presented = topVC.presentedViewController {
            topVC = presented
        }
        topVC.present(safari, animated: true)
    }
}
