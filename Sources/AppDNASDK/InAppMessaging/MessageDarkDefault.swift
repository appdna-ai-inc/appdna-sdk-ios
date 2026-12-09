import Foundation

/// What an in-app message draws in dark appearance for a colour it has no `dark` value for: a colour that already works
/// on a dark surface is kept, and one that does not gets the dark default, so a light message never shows as a white
/// card on a dark phone.
///
/// - background: a light one (or none: a light message draws white) becomes `surface` (#1C1C1E);
/// - text: kept where it reads 4.5:1 on that background, else the readable ink on it;
/// - button: kept unless it would vanish into the background (under 1.5:1), then #F5F5F7;
/// - button label: kept where it reads 3:1 on the button, else the readable ink on the button.
///
/// A colour left unset that still reads stays unset (the views' own fallback draws it). Held identical to Android
/// (`MessageDarkDefault.kt`) and the console preview by the shared fixture `dto_parsing/design_system_dark_pairs`.
enum MessageDarkDefault {
    static let surface = "#1C1C1E"
    static let darkInk = "#F5F5F7"
    static let lightInk = "#111111"
    static let fallbackBackground = "#FFFFFF"
    static let fallbackText = "#111827"
    static let fallbackButton = "#6366F1"
    static let fallbackButtonText = "#FFFFFF"

    struct Colours: Equatable {
        var background: String?
        var text: String?
        var button: String?
        var buttonText: String?
    }

    /// `light` = the message's light colours; `dark` = its own dark values (each nil when unset).
    static func resolve(light: Colours, dark: Colours) -> Colours {
        let lightBg = valid(light.background) ?? fallbackBackground
        let bg = valid(dark.background) ?? (readableInk(on: lightBg) == lightInk ? surface : light.background)
        let drawnBg = bg ?? fallbackBackground
        let text = valid(dark.text)
            ?? (contrast(valid(light.text) ?? fallbackText, drawnBg) >= 4.5 ? light.text : readableInk(on: drawnBg))
        let button = valid(dark.button)
            ?? (contrast(valid(light.button) ?? fallbackButton, drawnBg) < 1.5 ? darkInk : light.button)
        let drawnButton = button ?? fallbackButton
        let label = valid(dark.buttonText)
            ?? (contrast(valid(light.buttonText) ?? fallbackButtonText, drawnButton) >= 3 ? light.buttonText : readableInk(on: drawnButton))
        return Colours(background: bg, text: text, button: button, buttonText: label)
    }

    /// The ink that reads best on `fill`: #111111 or #F5F5F7.
    static func readableInk(on fill: String) -> String {
        contrast(lightInk, fill) >= contrast(darkInk, fill) ? lightInk : darkInk
    }

    private static func valid(_ hex: String?) -> String? {
        guard let h = hex, SurfaceChrome.parse(h) != nil else { return nil }
        return h
    }

    /// WCAG 2 relative luminance (sRGB, 0.03928 knee), as the console's `color.ts`.
    static func luminance(_ hex: String) -> Double {
        guard let c = SurfaceChrome.parse(hex) else { return 1 }
        func ch(_ v: Int) -> Double {
            let s = Double(v) / 255
            return s <= 0.03928 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b)
    }

    static func contrast(_ a: String, _ b: String) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }
}

/// A message's content blocks in dark appearance, at the document level (before decoding, so a block's `dark` map is
/// still there). Every `dark` map in the blocks is merged over its owner first (the author's own dark value, or the
/// design system's), then every other colour that would not work on the dark message gets a derived dark value:
///
/// - text: kept where it reads 4.5:1 on the lighter of the message surface and `elevated`, else lifted toward white in
///   5% steps until it does (the hue is kept where it can be); a label on its own fill in the same object is judged on
///   that fill (3:1 on a button) and, failing, becomes the readable ink on it;
/// - fill: a light one becomes `elevated` (#2C2C2E); a dark one is kept;
/// - stroke: kept unless it vanishes (under 1.5:1), then #48484A;
/// - button: kept unless it vanishes (under 1.5:1 on the surface), then #F5F5F7.
///
/// The decoded result rides on the message as `content_blocks_dark`; `MessageContent.resolved(for: .dark)` draws it.
/// Held identical to Android (`MessageDarkBlocks` in MessageDarkDefault.kt) and the console preview by the shared
/// fixture `dto_parsing/design_system_dark_pairs`.
enum MessageDarkBlocks {
    static let elevated = "#2C2C2E"
    static let stroke = "#48484A"

    /// A message document (`{content: {...}}`) with `content.content_blocks_dark` added, when it has blocks.
    static func prepare(_ message: [String: Any]) -> [String: Any] {
        guard var content = message["content"] as? [String: Any], let blocks = content["content_blocks"] as? [Any], !blocks.isEmpty else { return message }
        let d = content["dark"] as? [String: Any] ?? [:]
        let colours = MessageDarkDefault.resolve(
            light: .init(background: content["background_color"] as? String, text: content["text_color"] as? String,
                         button: content["button_color"] as? String, buttonText: content["button_text_color"] as? String),
            dark: .init(background: d["background_color"] as? String, text: d["text_color"] as? String,
                        button: d["button_color"] as? String, buttonText: d["button_text_color"] as? String))
        content["content_blocks_dark"] = resolve(blocks, surface: colours.background ?? MessageDarkDefault.fallbackBackground)
        var out = message; out["content"] = content
        return out
    }

    static func resolve(_ blocks: [Any], surface: String) -> [Any] {
        let ref = MessageDarkDefault.luminance(surface) >= MessageDarkDefault.luminance(elevated) ? surface : elevated
        func walk(_ v: Any) -> Any {
            if let a = v as? [Any] { return a.map(walk) }
            guard let o = v as? [String: Any] else { return v }
            var out = o; out.removeValue(forKey: "dark")
            var settled = Set<String>()
            for (k, x) in (o["dark"] as? [String: Any] ?? [:]) {
                if x is NSNull { continue }
                if let s = x as? String, s.isEmpty { continue }
                out[k] = x; settled.insert(k)
            }
            let type = o["type"] as? String
            let keys = out.keys.filter { !settled.contains($0) && isColourKey($0) && isHex(out[$0]) }.sorted()
            let first = keys.filter { ["fill", "button"].contains(kind($0, type)) }
            let rest = keys.filter { !["fill", "button"].contains(kind($0, type)) }
            for k in first + rest {
                guard let hex = out[k] as? String else { continue }
                switch kind(k, type) {
                case "fill": if MessageDarkDefault.readableInk(on: hex) == MessageDarkDefault.lightInk { out[k] = elevated }
                case "stroke": if MessageDarkDefault.contrast(hex, surface) < 1.5 { out[k] = stroke }
                case "button": if MessageDarkDefault.contrast(hex, surface) < 1.5 { out[k] = MessageDarkDefault.darkInk }
                default:
                    if let fk = ["bg_color", "background_color"].first(where: { $0 != k && isHex(out[$0]) }), let fill = out[fk] as? String {
                        let floor = kind(fk, type) == "button" ? 3.0 : 4.5
                        if MessageDarkDefault.contrast(hex, fill) < floor { out[k] = MessageDarkDefault.readableInk(on: fill) }
                    } else if MessageDarkDefault.contrast(hex, ref) < 4.5 {
                        out[k] = darkText(hex, ref)
                    }
                }
            }
            for (k, x) in out where x is [String: Any] || x is [Any] { out[k] = walk(x) }
            return out
        }
        return blocks.map(walk)
    }

    /// The dark counterpart of a text colour that does not read: a near-neutral ink (chroma at most 30 of 255) becomes
    /// the grey of mirrored lightness (`255 - mid`), lifted further if that still does not read; a coloured text keeps
    /// its hue and is lifted toward white.
    static func darkText(_ hex: String, _ ref: String) -> String {
        guard let c = SurfaceChrome.parse(hex) else { return "#FFFFFF" }
        let mx = max(c.r, c.g, c.b), mn = min(c.r, c.g, c.b)
        if mx - mn > 30 { return lift(hex, ref) }
        let g = 255 - (mx + mn + 1) / 2
        let grey = SurfaceChrome.hex((g, g, g))
        return MessageDarkDefault.contrast(grey, ref) >= 4.5 ? grey : lift(grey, ref)
    }

    /// `hex` mixed toward white in 5% steps until it reads 4.5:1 on `ref` (white at worst).
    static func lift(_ hex: String, _ ref: String) -> String {
        guard let c = SurfaceChrome.parse(hex) else { return "#FFFFFF" }
        for i in 1...20 {
            let m = SurfaceChrome.hex(SurfaceChrome.mix(c, (255, 255, 255), Double(i) / 20))
            if MessageDarkDefault.contrast(m, ref) >= 4.5 { return m }
        }
        return "#FFFFFF"
    }

    static func isColourKey(_ k: String) -> Bool {
        k.range(of: "(?i)(colou?r$|^(bg|fill)$|_bg$)", options: .regularExpression) != nil
    }
    static func isHex(_ v: Any?) -> Bool {
        guard let s = v as? String else { return false }
        return s.trimmingCharacters(in: .whitespaces).range(of: "^#?([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$", options: .regularExpression) != nil
    }
    static func kind(_ key: String, _ ownerType: String?) -> String {
        let k = key.lowercased()
        func m(_ p: String) -> Bool { k.range(of: p, options: .regularExpression) != nil }
        if m("^(cta|button)(_bg)?_colou?r$|^cta_bg_colou?r$") || (ownerType == "button" && m("^(bg_color|background_color)$")) { return "button" }
        if m("border|stroke|outline|divider|track|ring") { return "stroke" }
        if m("text|title|label|ink|subtitle|caption|icon|placeholder|heading|checkmark|thumb") { return "text" }
        if m("(^|_)(bg|background|fill|surface|overlay)(_|$)") { return "fill" }
        return "text"
    }
}
