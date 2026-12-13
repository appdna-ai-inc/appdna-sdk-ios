import Foundation
import SwiftUI

/**
 How a plan row splits its price: the same on Android and in the console preview (shared fixture
 `dto_parsing/plan_price_lines`). An author writes two prices in one `price_display` with " · " between them
 ("$44.99/year · $3.75/mo"); the row draws the first large and bold and the rest small underneath.
 */
enum PlanPriceLines {
    static let separator = " · "

    static func split(_ priceDisplay: String?) -> (primary: String, secondary: String?) {
        let s = priceDisplay ?? ""
        guard let r = s.range(of: separator), r.lowerBound > s.startIndex else {
            return (s.trimmingCharacters(in: .whitespaces), nil)
        }
        let secondary = s[r.upperBound...].trimmingCharacters(in: .whitespaces)
        return (s[..<r.lowerBound].trimmingCharacters(in: .whitespaces), secondary.isEmpty ? nil : secondary)
    }
}

/**
 The colours of a plan's trial line and savings line (shared fixture `dto_parsing/plan_offer_colours`): the plans
 section's `trial_text_color` / `savings_text_color`, else the brand accent for the trial and, for the savings, a green
 that reads at WCAG AA on `tile`, the card the line sits on.

 The savings ladder: `defaultSavings` when it reads (every dark tile, so nothing that read before moves); else the
 accent when it reads; else `darkSavings`; when none reads, the one that contrasts most. An unknown tile (a gradient or
 image page) keeps `defaultSavings`, as the unselected ink assumes a dark page there. Android and the console same.
 */
enum PlanOfferColours {
    static let defaultSavings = "#22C55E"
    static let darkSavings = "#166534"

    static func resolve(trialTextColor: String?, savingsTextColor: String?, accent: String, tile: String? = nil, page: String? = nil) -> (trial: String, savings: String) {
        func pick(_ v: String?) -> String? {
            guard let t = v?.trimmingCharacters(in: .whitespaces), !t.isEmpty else { return nil }
            return t
        }
        let t = opaqueTile(tile, over: page)
        return (pick(trialTextColor) ?? defaultTrialColour(accent: accent, tile: t),
                pick(savingsTextColor) ?? defaultSavingsColour(accent: accent, tile: t))
    }

    /// A tile as it is seen: `#RRGGBBAA` composited over `page`, or nil (unknown) when the page has no flat colour.
    static func opaqueTile(_ tile: String?, over page: String?) -> String? {
        func hexOf(_ s: String) -> String {
            let t = s.trimmingCharacters(in: .whitespaces)
            return t.hasPrefix("#") ? String(t.dropFirst()) : t
        }
        guard let tile else { return nil }
        let hex = hexOf(tile)
        guard hex.count == 8 else { return tile }
        guard let v = UInt32(hex, radix: 16) else { return nil }
        let a = Int(v & 0xFF)
        if a == 255 { return "#" + String(hex.prefix(6)) }
        guard let page, hexOf(page).count >= 6, let p = UInt32(hexOf(page).prefix(6), radix: 16) else { return nil }
        func mix(_ shift: UInt32) -> Int {
            // One typed value per channel: the whole sum in one expression is slow for Xcode 16's type checker.
            let over: Int = Int((v >> (shift + 8)) & 0xFF)
            let under: Int = Int((p >> shift) & 0xFF)
            let sum: Int = over * a + under * (255 - a) + 127
            return sum / 255
        }
        return String(format: "#%02X%02X%02X", mix(16), mix(8), mix(0))
    }

    /// the trial line's colour when nobody authored one: the accent when it reads at AA on `tile`; on a light tile
    /// (one #111827 reads on) an accent that does not is darkened, every channel scaled by the largest whole percentage
    /// that reaches 4.5:1. A dark or unknown tile, or an accent that is not a colour, keeps the accent.
    static func defaultTrialColour(accent: String, tile: String?) -> String {
        guard let t = tile, let r = PaywallTextDefaults.contrastRatio(accent, t), r < 4.5,
              (PaywallTextDefaults.contrastRatio(PaywallTextDefaults.dark, t) ?? 0) >= 4.5 else { return accent }
        var h = accent.trimmingCharacters(in: .whitespaces)
        if h.hasPrefix("#") { h = String(h.dropFirst()) }
        if h.count == 3 { h = h.map { "\($0)\($0)" }.joined() }
        guard let v = UInt32(h.prefix(6), radix: 16) else { return accent }
        for k in stride(from: 99, through: 0, by: -1) {
            func ch(_ shift: UInt32) -> Int { (Int((v >> shift) & 0xFF) * k + 50) / 100 }
            let hex = String(format: "#%02X%02X%02X", ch(16), ch(8), ch(0))
            if (PaywallTextDefaults.contrastRatio(hex, t) ?? 0) >= 4.5 { return hex }
        }
        return accent
    }

    /// The savings line's colour when nobody authored one, read off `tile`.
    static func defaultSavingsColour(accent: String, tile: String?) -> String {
        guard let t = tile?.trimmingCharacters(in: .whitespaces), !t.isEmpty,
              PaywallTextDefaults.contrastRatio(defaultSavings, t) != nil else { return defaultSavings }
        var best = defaultSavings
        var bestRatio = -1.0
        for c in [defaultSavings, accent, darkSavings] {
            guard let r = PaywallTextDefaults.contrastRatio(c, t) else { continue }
            if r >= 4.5 { return c }
            if r > bestRatio { best = c; bestRatio = r }
        }
        return best
    }
}

/**
 The fills of a plan CARD, the same on Android (`PlanCardTile`) and in the console preview (shared fixture
 `dto_parsing/plan_card_tile`): the authored `selected_bg_color` / `unselected_bg_color`, else the brand accent (selected)
 or white (unselected) at 10% over the page. Over a flat page each default is an opaque hex; with no flat page it is the
 wash itself, written `#RRGGBB@0.1`, drawn over whatever is beneath.
 */
enum PlanCardTile {
    static let wash = 0.1
    /// What an unselected card washes the page with: white. A constant, not an authorable colour.
    static let unselectedWashHex = "#FFFFFF"

    static func fills(selectedBg: String?, unselectedBg: String?, accent: String?, page: String?) -> (selected: String, unselected: String) {
        func pick(_ v: String?) -> String? {
            guard let t = v?.trimmingCharacters(in: .whitespaces), !t.isEmpty else { return nil }
            return t
        }
        // Only a page that is a flat colour `composite` can read; anything else draws the wash itself.
        let p = pick(page).flatMap { PaywallTextDefaults.isHexColour($0) ? $0 : nil }
        func washed(_ fg: String) -> String {
            if let p, let c = PaywallTextDefaults.composite(fg, over: p, alpha: wash) { return c }
            return "\(fg.uppercased())@\(wash)"
        }
        return (pick(selectedBg) ?? washed(pick(accent) ?? "#6366F1"), pick(unselectedBg) ?? washed(unselectedWashHex))
    }

    /// A fill as a colour: a hex, or `#RRGGBB@alpha`, the wash over whatever is beneath.
    static func color(_ fill: String) -> Color {
        let parts = fill.split(separator: "@", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return Color(hex: fill) }
        return Color(hex: parts[0]).opacity(Double(parts[1]) ?? wash)
    }
}
