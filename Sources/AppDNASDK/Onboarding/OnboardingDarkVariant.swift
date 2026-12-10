import SwiftUI

/*
 an onboarding flow's dark appearance.

 The design system writes each dark colour BESIDE the object it pairs, under a `dark` key with the same keys as the
 light object: `settings.dark` (progress colours, `background`), a step's `layout.dark` (`background`), and a `dark` map
 on any block object, nested object or array item (`style.dark`, `block_style.dark`, `field_style.dark`,
 `field_options[i].dark`, …).

 In a flow, unlike a paywall, `dark` is reserved EVERYWHERE: in dark appearance every `dark` map in the document is
 merged over the object that owns it (a null or empty value means "keep the light one"). Rather than teach each colour
 read about a second value, the dark appearance is a second CONFIG, decoded once beside the light one; the host draws
 whichever matches the device (`OnboardingAppearanceResolved`) and re-resolves when the appearance changes.

 A flow with no `dark` map anywhere has no variant and draws in dark appearance exactly as before. Android does the same
 merge (`OnboardingDarkVariant.kt`); the console preview's `darkOverlay` (src/lib/design-system/dark-overlay.ts) too.
 Shared fixture: `dto_parsing/design_system_dark_painted_pages`.
 */
enum OnboardingDarkVariant {
    /// The document with every `dark` map merged over its owner, or nil when it has none.
    static func overlaid(_ doc: [String: Any]) -> [String: Any]? {
        var changed = false
        // A step drawn on the system page first takes a dark entry beside each colour that fails on it (`SystemPageDark`).
        let out = walk(SystemPageDark.flow(doc), &changed)
        return changed ? out as? [String: Any] : nil
    }

    /// Depth first: an object's own `dark` is merged, then every value (the merged ones included) is walked.
    static func walk(_ value: Any, _ changed: inout Bool) -> Any {
        if let array = value as? [Any] {
            var out: [Any] = []
            out.reserveCapacity(array.count)
            for item in array { out.append(walk(item, &changed)) }
            return out
        }
        guard var object = value as? [String: Any] else { return value }
        if let dark = object["dark"] as? [String: Any] {
            object.removeValue(forKey: "dark")
            changed = true
            for (k, v) in dark {
                if v is NSNull { continue }
                if let s = v as? String, s.isEmpty { continue }
                object[k] = v
            }
        }
        var out: [String: Any] = [:]
        out.reserveCapacity(object.count)
        for (k, v) in object { out[k] = walk(v, &changed) }
        return out
    }
}

/// The decoded dark variant, boxed so an `OnboardingFlowConfig` can carry one of its own type.
final class OnboardingDarkVariantBox {
    let config: OnboardingFlowConfig
    init(_ config: OnboardingFlowConfig) { self.config = config }
}

extension OnboardingFlowConfig {
    /// The flow to draw in `scheme`: the dark variant in dark appearance where the flow has one, else itself.
    func resolved(for scheme: ColorScheme) -> OnboardingFlowConfig {
        scheme == .dark ? (darkVariant?.config ?? self) : self
    }

    /// Decode a flow document, and its dark variant beside it. A variant that fails to decode is dropped (logged)
    /// rather than the flow: it then draws its light colours in dark appearance, as before.
    static func decodeWithDarkVariant(_ dict: [String: Any], sanitize: ([String: Any]) throws -> Data, decoder: JSONDecoder) throws -> OnboardingFlowConfig {
        var config = try decoder.decode(OnboardingFlowConfig.self, from: sanitize(dict))
        if var darkDoc = OnboardingDarkVariant.overlaid(dict) {
            // One flow, one id: a document without one decodes to a fresh UUID, and the two halves must not differ.
            darkDoc["id"] = config.id
            do {
                config.darkVariant = OnboardingDarkVariantBox(try decoder.decode(OnboardingFlowConfig.self, from: sanitize(darkDoc)))
            } catch {
                Log.error("Onboarding dark variant decode failed, drawing the light colours in dark appearance: \(error)")
            }
        }
        return config
    }
}

/// Draws `content` with the flow for the device appearance, re-resolving when the appearance changes. The content keeps
/// its identity across the switch, so the flow's state (the current step, the answers) survives it.
struct OnboardingAppearanceResolved<Content: View>: View {
    @SwiftUI.Environment(\.colorScheme) private var scheme
    let flow: OnboardingFlowConfig
    @ViewBuilder let content: (OnboardingFlowConfig) -> Content

    var body: some View { content(flow.resolved(for: scheme)) }
}
