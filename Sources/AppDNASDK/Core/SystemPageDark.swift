import Foundation

/*
 A paywall or onboarding page drawn on the SYSTEM page (no page background authored) on a dark device.

 The device draws the system's dark page, but every colour the author painted for a light page is kept: a navy title on
 near-black, a black button whose label floats. This adds a `dark` entry beside an authored colour ONLY where that colour
 fails against the system page it is drawn on (the in-app message rule):

     text    below 4.5:1      → lifted, its hue kept (`MessageDarkBlocks.darkText`)
     button  within 1.5:1     → the dark ink, and its label re-derived (3:1 on the new fill); an UNSET label is
                                written too (`text_color` = the readable ink), as every renderer's default label is
                                white. An `outline` / `text` button's label sits on the page and is judged as text.
     stroke  within 1.5:1     → the dark stroke

 A colour drawn on its OWN fill (a card, a tile, a field, a painted section, a badge) is kept: it was authored against
 that fill. An existing `dark` value always wins (only absent keys are added). The light document is never changed, so
 the light appearance is unchanged; the result feeds the dark-variant merge (`PaywallDarkVariant`, `OnboardingDarkVariant`).

 The same walk is `system-page-dark.ts` in the console and `SystemPageDark.kt` on Android; shared fixture
 `dto_parsing/design_system_dark_painted_pages`.
 */
enum SystemPageDark {
    /// The text rule's reference: the lighter of the platforms' system dark pages, so what reads on it reads on both.
    static let ref = "#1C1C1E"
    /// The button rule's page: the darker one.
    static let page = "#000000"

    static let fillKeys = ["bg_color", "background_color", "card_bg_color", "unselected_bg_color", "input_bg_color", "pinned_panel_color"]

    static func hexOf(_ v: Any?) -> String? {
        guard let s = v as? String, MessageDarkBlocks.isHex(s), let c = SurfaceChrome.parse(s) else { return nil }
        return SurfaceChrome.hex(c)
    }

    private static func matches(_ k: String, _ pattern: String) -> Bool { k.range(of: pattern, options: .regularExpression) != nil }

    /// What an authored colour key paints: text / button / stroke / fill (defines its own surface) / skip (decorative).
    static func kind(_ key: String, inButton: Bool) -> String {
        let k = key.lowercased()
        if matches(k, "shadow|glow|fade|scrim|overlay|gradient|tint") { return "skip" }
        if matches(k, "^(cta|button)(_bg)?_colou?r$|^cta_bg_colou?r$|^button_bg_colou?r$") { return "button" }
        if inButton && matches(k, "^(bg|background)_colou?r$") { return "button" }
        if matches(k, "border|stroke|outline|divider|track|ring|(^|_)line(_|$)") { return "stroke" }
        if matches(k, "(^|_)(bg|background|fill|surface|panel)(_|$)") { return "fill" }
        return "text"
    }

    private static func ownFill(_ o: [String: Any], inButton: Bool) -> Bool {
        if inButton { return false }
        if fillKeys.contains(where: { hexOf(o[$0]) != nil }) { return true }
        if hexOf((o["block_style"] as? [String: Any])?["background_color"]) != nil { return true } // an onboarding block's own fill
        if let bg = o["background"] as? [String: Any] {
            let t = bg["type"] as? String
            if t == "image" || t == "gradient" || hexOf(bg["color"]) != nil || hexOf(bg["value"]) != nil { return true }
        }
        if let container = (o["style"] as? [String: Any])?["container"] as? [String: Any], container["background"] != nil, !(container["background"] is NSNull) { return true }
        return false
    }

    private static func pairedFill(_ o: [String: Any], _ key: String) -> String? {
        let k = key.lowercased()
        guard let r = k.range(of: "_?(text|label|placeholder|title)_colou?r$", options: .regularExpression) else { return nil }
        let prefix = String(k[k.startIndex..<r.lowerBound])
        if prefix.isEmpty { return nil }
        return ["\(prefix)_bg_color", "\(prefix)_background_color", "\(prefix)_color"].first { $0 != key && hexOf(o[$0]) != nil }
    }

    /// The prefix a button fill key shares with its label (`cta_bg_color` → `cta`; `bg_color` → none).
    private static func buttonPrefix(_ fill: String) -> String {
        let p = fill.lowercased().replacingOccurrences(of: "(_bg|_background)?_colou?r$", with: "", options: .regularExpression)
        return p == "bg" || p == "background" ? "" : p
    }

    /// The label key the renderers read beside a button fill: `text_color` beside `bg_color`, `cta_text_color` beside `cta_bg_color`.
    static func buttonLabelKey(_ fill: String) -> String {
        let p = buttonPrefix(fill)
        return p.isEmpty ? "text_color" : "\(p)_text_color"
    }

    /// Any authored label key for that fill (`text_color` / `label_color`, with the fill's prefix).
    private static func labelPattern(_ fill: String) -> String {
        let p = buttonPrefix(fill)
        return p.isEmpty ? "^(text|label)_colou?r$" : "^\(p)_(text|label)_colou?r$"
    }

    static func walk(_ v: Any, inButton inButton0: Bool) -> Any {
        if let a = v as? [Any] { return a.map { walk($0, inButton: inButton0) } }
        guard let o = v as? [String: Any] else { return v }
        let inButton = inButton0 || (o["type"] as? String) == "button"
        if ownFill(o, inButton: inButton) { return o }
        let own = o["dark"] as? [String: Any] ?? [:]
        var add: [String: String] = [:]
        let keys = o.keys.sorted().filter { $0 != "dark" && hexOf(o[$0]) != nil && own[$0] == nil }
        for k in keys where kind(k, inButton: inButton) == "button" {
            if MessageDarkDefault.contrast(hexOf(o[k])!, page) < 1.5 { add[k] = MessageDarkDefault.darkInk }
        }
        func current(_ k: String) -> String? { hexOf(own[k]) ?? add[k].flatMap { hexOf($0) } ?? hexOf(o[k]) }
        let buttonFillKey = o.keys.sorted().first { kind($0, inButton: inButton) == "button" && current($0) != nil }
        let buttonFill = buttonFillKey.flatMap { current($0) }
        // An `outline` or `text` button draws no fill: its "fill" colour is its outline and default label, both on the
        // page, so its label is judged on the page like any text, never on the fill.
        let variant = o["variant"] as? String
        let labelsOnPage = inButton && (variant == "outline" || variant == "text")
        for k in keys {
            let hex = hexOf(o[k])!
            switch kind(k, inButton: inButton) {
            case "text":
                if !labelsOnPage, let pair = pairedFill(o, k) {
                    // Re-derived only when THIS walk moved that fill; an author's own fill keeps the author's label.
                    if kind(pair, inButton: inButton) == "button", add[pair] != nil, let fill = current(pair), MessageDarkDefault.contrast(hex, fill) < 3 {
                        add[k] = MessageDarkDefault.readableInk(on: fill)
                    }
                } else if !labelsOnPage, let fill = buttonFill, matches(k.lowercased(), "^(cta_|button_)?(text|label)_colou?r$") {
                    if let bk = buttonFillKey, add[bk] != nil, MessageDarkDefault.contrast(hex, fill) < 3 { add[k] = MessageDarkDefault.readableInk(on: fill) }
                } else if MessageDarkDefault.contrast(hex, ref) < 4.5 {
                    add[k] = MessageDarkBlocks.darkText(hex, ref)
                }
            case "stroke":
                if MessageDarkDefault.contrast(hex, page) < 1.5 { add[k] = MessageDarkBlocks.stroke }
            default: break
            }
        }
        // A fill this walk moved whose label is NOT authored: the renderer would draw its default label (white) on the
        // new light ink, where it cannot be read. Write the label it will draw: the readable ink on the new fill.
        if !labelsOnPage {
            for f in add.keys.filter({ kind($0, inButton: inButton) == "button" }).sorted() {
                let label = buttonLabelKey(f)
                let pattern = labelPattern(f)
                let authored = o.keys.contains { matches($0.lowercased(), pattern) && hexOf(o[$0]) != nil }
                    || own.keys.contains { matches($0.lowercased(), pattern) && own[$0] != nil && !(own[$0] is NSNull) }
                if !authored, add[label] == nil, let fill = hexOf(add[f]) { add[label] = MessageDarkDefault.readableInk(on: fill) }
            }
        }
        var out: [String: Any] = [:]
        for (k, x) in o where k != "dark" {
            if x is [String: Any] || x is [Any] {
                out[k] = walk(x, inButton: inButton || k == "cta" || (k == "style" && inButton))
            } else { out[k] = x }
        }
        var dark: [String: Any] = add
        for (k, x) in own { dark[k] = x }
        if !dark.isEmpty { out["dark"] = dark }
        return out
    }

    static func paywallOnSystemPage(_ doc: [String: Any]) -> Bool {
        let layout = doc["layout"] as? [String: Any] ?? [:]
        let bg = layout["background"]
        let darkBg = (layout["dark"] as? [String: Any])?["background"]
        return (bg == nil || bg is NSNull) && (darkBg == nil || darkBg is NSNull)
    }

    /// The paywall document with `dark` entries added where its authored colours fail on the system dark page.
    static func paywall(_ doc: [String: Any]) -> [String: Any] {
        guard paywallOnSystemPage(doc) else { return doc }
        var out = doc
        if let cta = doc["cta"] { out["cta"] = walk(cta, inButton: true) }
        if let dismiss = doc["dismiss"] { out["dismiss"] = walk(dismiss, inButton: false) }
        if var layout = doc["layout"] as? [String: Any], let sections = layout["sections"] as? [Any] {
            layout["sections"] = sections.map { s in walk(s, inButton: ((s as? [String: Any])?["type"] as? String) == "cta") }
            out["layout"] = layout
        }
        // A plan's own text colour is drawn on BOTH tiles: lifted for the dark (unselected) tile, it would sit light on a
        // light selected tile, which then takes the readable ink on its own fill unless the author set one. Plans live
        // at the root and/or in the plans section's `config.plans`.
        func hasDark(_ p: Any) -> Bool { !(((p as? [String: Any])?["dark"] as? [String: Any]) ?? [:]).isEmpty }
        var rootLifted = false
        if let plans = doc["plans"] as? [Any] {
            let walked = plans.map { walk($0, inButton: false) }
            out["plans"] = walked
            rootLifted = walked.contains(where: hasDark)
        }
        if var layout = out["layout"] as? [String: Any], let sections = layout["sections"] as? [Any] {
            layout["sections"] = sections.map { s -> Any in
                guard var sec = s as? [String: Any], (sec["type"] as? String) == "plans", var cfg = sec["config"] as? [String: Any] else { return s }
                let lifted = rootLifted || ((cfg["plans"] as? [Any])?.contains(where: hasDark) ?? false)
                let own = cfg["dark"] as? [String: Any] ?? [:]
                let set = cfg["selected_text_color"]
                guard lifted, let fill = hexOf(cfg["selected_bg_color"]), set == nil || set is NSNull, own["selected_text_color"] == nil,
                      MessageDarkDefault.readableInk(on: fill) == MessageDarkDefault.lightInk else { return s }
                var d = own; d["selected_text_color"] = MessageDarkDefault.readableInk(on: fill)
                cfg["dark"] = d; sec["config"] = cfg
                return sec
            }
            out["layout"] = layout
        }
        return out
    }

    static func stepOnSystemPage(_ step: [String: Any], settings: [String: Any]?) -> Bool {
        let layout = step["layout"] as? [String: Any] ?? [:]
        func none(_ v: Any?) -> Bool { v == nil || v is NSNull }
        let own = layout["background"] ?? step["background"]
        let flow = settings?["background"]
        let darkPage = (layout["dark"] as? [String: Any])?["background"] ?? (settings?["dark"] as? [String: Any])?["background"]
        return none(own) && none(flow) && none(darkPage)
    }

    /// The onboarding flow document with `dark` entries added on every step drawn on the system dark page.
    static func flow(_ doc: [String: Any]) -> [String: Any] {
        guard let steps = doc["steps"] as? [Any] else { return doc }
        let settings = doc["settings"] as? [String: Any]
        var out = doc
        out["steps"] = steps.map { raw -> Any in
            guard var step = raw as? [String: Any], stepOnSystemPage(step, settings: settings) else { return raw }
            if let blocks = step["content_blocks"] as? [Any] { step["content_blocks"] = walk(blocks, inButton: false) }
            if var layout = step["layout"] as? [String: Any], let blocks = layout["content_blocks"] as? [Any] {
                layout["content_blocks"] = walk(blocks, inButton: false); step["layout"] = layout
            }
            return step
        }
        return out
    }
}
