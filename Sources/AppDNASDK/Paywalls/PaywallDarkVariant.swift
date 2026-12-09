import SwiftUI

/*
 a paywall's dark appearance.

 The design system writes each dark colour BESIDE the light object it pairs, with the same keys:

     cta.style.dark                         { bg_color, text_color }
     <section>.config.dark                  { cta_bg_color, cta_text_color, selected_border_color, … }
     <section>.config.cta.style.dark        { bg_color, text_color }

 for every section under `sections` and `layout.sections`. Rather than teach each of the renderer's many colour reads
 about a second value, the dark appearance is a second CONFIG: the same document with each of those `dark` maps merged
 over its owner, decoded once at the same time as the light one. The renderer then draws whichever matches the device
 (`resolved(for:)`), so every read site sees one value, exactly as it did before.

 Only those three places are merged. `dark` is not a reserved word anywhere else in a paywall, so a key of that name
 elsewhere is left alone. A paywall with no `dark` map has no variant, and draws in dark appearance exactly as before.
 Android does the same merge (`PaywallDarkVariant.kt`); fixture `dto_parsing/paywall_dark_variant`.
 */
enum PaywallDarkVariant {
    /// The document with every `dark` map merged over its owner, or nil when it has none.
    static func overlaid(_ doc: [String: Any]) -> [String: Any]? {
        var changed = false
        var out = doc
        if var cta = out["cta"] as? [String: Any], let style = cta["style"] as? [String: Any], let merged = merge(style) {
            cta["style"] = merged
            out["cta"] = cta
            changed = true
        }
        if let sections = out["sections"] as? [Any], let merged = mergeSections(sections) {
            out["sections"] = merged
            changed = true
        }
        if var layout = out["layout"] as? [String: Any], let sections = layout["sections"] as? [Any], let merged = mergeSections(sections) {
            layout["sections"] = merged
            out["layout"] = layout
            changed = true
        }
        return changed ? out : nil
    }

    private static func mergeSections(_ sections: [Any]) -> [Any]? {
        var changed = false
        let out: [Any] = sections.map { item in
            guard var section = item as? [String: Any], var config = section["config"] as? [String: Any] else { return item }
            var touched = false
            if let merged = merge(config) { config = merged; touched = true }
            if var cta = config["cta"] as? [String: Any], let style = cta["style"] as? [String: Any], let merged = merge(style) {
                cta["style"] = merged
                config["cta"] = cta
                touched = true
            }
            guard touched else { return item }
            changed = true
            section["config"] = config
            return section
        }
        return changed ? out : nil
    }

    /// `object` with its `dark` map's set keys written over it (a null or empty value is "use the light one"), or nil
    /// when it has no `dark` map.
    private static func merge(_ object: [String: Any]) -> [String: Any]? {
        guard let dark = object["dark"] as? [String: Any] else { return nil }
        var out = object
        out.removeValue(forKey: "dark")
        for (k, v) in dark {
            if v is NSNull { continue }
            if let s = v as? String, s.isEmpty { continue }
            out[k] = v
        }
        return out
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
    /// A value of the wrong type costs that value only (`PaywallDecodeRepair`): the setting takes its default.
    /// Both are decoded with the rules of the document's `render_revision` applied (`PaywallRenderRevision`).
    static func decodeWithDarkVariant(_ dict: [String: Any], sanitize: ([String: Any]) throws -> Data, decoder: JSONDecoder) throws -> PaywallConfig {
        func repaired(_ doc: [String: Any]) throws -> PaywallConfig {
            let out = try PaywallDecodeRepair.decode(PaywallConfig.self, doc, sanitize: sanitize, decoder: decoder)
            if !out.removed.isEmpty {
                let detail = out.removed.joined(separator: ", ")
                Log.error("[Decode] paywall \(doc["id"] as? String ?? "?"): \(out.removed.count) value(s) of the wrong type unset, each setting takes its default: \(detail)")
                ConfigurationIssueReporter.report(surface: "paywall", id: doc["id"] as? String, detail: detail, dropped: out.removed.count, total: out.removed.count)
            }
            return out.value
        }
        var config = try repaired(PaywallRenderRevision.applied(dict))
        if let darkDoc = PaywallDarkVariant.overlaid(dict) {
            do {
                config.darkVariant = PaywallDarkVariantBox(try repaired(PaywallRenderRevision.applied(darkDoc)))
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
