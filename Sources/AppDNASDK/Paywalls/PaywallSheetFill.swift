import Foundation

/**
 The colour a bottom-sheet or card paywall's sheet is filled with: the band above the content (where the grab handle
 sits) and anything the content does not cover. It matches the console preview's sheet fill.

 In order:
 1. `color`, when set (the legacy key; a paywall that carries it draws exactly as it always did);
 2. `value`, when the background is a colour (`type` unset or `color`) and `value` is a `#RRGGBB` / `#RRGGBBAA` hex —
    the shape the console editor and the generator write (`{ "type": "color", "value": "#0B1026" }`);
 3. for a gradient, its first stop's colour (`gradient.stops`, else the legacy `colors` list);
 4. white, as before.

 Was: `color` only, so a dark paywall styled through `value` drew a white band with the grab handle above its content.
 Android `PaywallSheetFill`; fixture `dto_parsing/paywall_sheet_fill`.
 */
enum PaywallSheetFill {
    static let defaultHex = "#FFFFFF"

    static func hex(_ bg: PaywallBackground?) -> String {
        guard let bg else { return defaultHex }
        if let c = nonBlank(bg.color) { return c }
        let type = bg.type?.trimmingCharacters(in: .whitespaces).lowercased()
        if type == nil || type == "color", let v = nonBlank(bg.value), isHex(v) { return v }
        if type == "gradient" {
            if let stop = bg.gradient?.stops?.lazy.compactMap({ nonBlank($0.color) }).first { return stop }
            if let first = bg.colors?.lazy.compactMap({ nonBlank($0) }).first { return first }
        }
        return defaultHex
    }

    /// The sheet fill for a paywall: the page background (`background`, else `layout.background`), as the renderer reads it.
    static func hex(for config: PaywallConfig) -> String {
        hex(config.background ?? config.layout?.background)
    }

    private static func nonBlank(_ s: String?) -> String? {
        guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t
    }

    /// `#` and 6 or 8 hex digits: the lengths both SDKs' colour parsers draw (anything else draws transparent).
    static func isHex(_ s: String) -> Bool {
        guard s.hasPrefix("#") else { return false }
        let digits = s.dropFirst()
        return (digits.count == 6 || digits.count == 8) && digits.allSatisfy { $0.isHexDigit }
    }
}
