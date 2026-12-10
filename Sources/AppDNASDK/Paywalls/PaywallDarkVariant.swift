import SwiftUI

/*
 a paywall's dark appearance.

 The design system writes each dark colour BESIDE the light object it pairs, with the same keys:

     cta.style.dark                         { bg_color, text_color }
     <section>.config.dark                  { cta_bg_color, cta_text_color, selected_border_color, … }
     <section>.config.cta.style.dark        { bg_color, text_color }
     layout.dark                            { background }   (the dark page of a self-painted paywall)

 and a `dark` map on any nested object: a text style (`title_style`, `style.elements.title.text_style`), an item, a plan.
 Rather than teach each of the renderer's many colour reads about a second value, the dark appearance is a second
 CONFIG: the same document with each of those `dark` maps merged over its owner, decoded once at the same time as the
 light one. The renderer then draws whichever matches the device (`resolved(for:)`), so every read site sees one value.

 Only an object is a `dark` map; a string or boolean of that name is left alone. A paywall with no `dark` map has no variant, and draws in dark appearance exactly as before.
 Android does the same merge (`PaywallDarkVariant.kt`); fixtures `dto_parsing/design_system_dark_surfaces` and
 `dto_parsing/design_system_dark_painted_pages`.
 */
enum PaywallDarkVariant {
    /// Where a paywall authors what it draws. `dark` is merged anywhere inside these, and nowhere else.
    static let drawnKeys = ["cta", "sections", "layout", "plans", "background", "dismiss"]

    /// The document with every `dark` map inside its drawn parts merged over its owner, or nil when it has none.
    static func overlaid(_ doc: [String: Any]) -> [String: Any]? {
        var changed = false
        // A paywall drawn on the system page first takes a dark entry beside each colour that fails on it (`SystemPageDark`).
        let base = SystemPageDark.paywall(doc)
        var out = base
        for key in drawnKeys {
            guard let value = base[key] else { continue }
            out[key] = OnboardingDarkVariant.walk(value, &changed)
        }
        return changed ? out : nil
    }
}

/// The decoded dark variant, boxed so a `PaywallConfig` can carry one of its own type.
final class PaywallDarkVariantBox {
    let config: PaywallConfig
    init(_ config: PaywallConfig) { self.config = config }
}

extension PaywallConfig {
    /// The config to draw in `scheme`: the dark variant in dark appearance where the paywall has one, else itself.
    func resolved(for scheme: ColorScheme) -> PaywallConfig {
        scheme == .dark ? (darkVariant?.config ?? self) : self
    }

    /// Decode a paywall document, and its dark variant beside it. A variant that fails to decode is
    /// dropped (logged) rather than the paywall: it then draws its light colours in dark appearance, as before.
    static func decodeWithDarkVariant(_ dict: [String: Any], sanitize: ([String: Any]) throws -> Data, decoder: JSONDecoder) throws -> PaywallConfig {
        var config = try decoder.decode(PaywallConfig.self, from: sanitize(dict))
        if let darkDoc = PaywallDarkVariant.overlaid(dict) {
            do {
                config.darkVariant = PaywallDarkVariantBox(try decoder.decode(PaywallConfig.self, from: sanitize(darkDoc)))
            } catch {
                Log.error("Paywall dark variant decode failed, drawing the light colours in dark appearance: \(error)")
            }
        }
        return config
    }
}

/// Draws `content` with the paywall config for the device appearance, re-resolving when the appearance changes.
struct PaywallAppearanceResolved<Content: View>: View {
    @SwiftUI.Environment(\.colorScheme) private var scheme
    let config: PaywallConfig
    @ViewBuilder let content: (PaywallConfig) -> Content

    var body: some View { content(config.resolved(for: scheme)) }
}
