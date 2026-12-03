import Foundation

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
 that reads at WCAG AA on `tile`, the card the line sits on (#2913).

 The savings ladder: `defaultSavings` when it reads (every dark tile, so nothing that read before moves); else the
 accent when it reads; else `darkSavings`; when none reads, the one that contrasts most. An unknown tile (a gradient or
 image page) keeps `defaultSavings`, as the unselected ink assumes a dark page there. Android and the console same.
 */
enum PlanOfferColours {
    static let defaultSavings = "#22C55E"
    static let darkSavings = "#166534"

    static func resolve(trialTextColor: String?, savingsTextColor: String?, accent: String, tile: String? = nil) -> (trial: String, savings: String) {
        func pick(_ v: String?) -> String? {
            guard let t = v?.trimmingCharacters(in: .whitespaces), !t.isEmpty else { return nil }
            return t
        }
        return (pick(trialTextColor) ?? accent, pick(savingsTextColor) ?? defaultSavingsColour(accent: accent, tile: tile))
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
