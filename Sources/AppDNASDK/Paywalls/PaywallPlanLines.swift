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
 section's `trial_text_color` / `savings_text_color`, else the brand accent and green.
 */
enum PlanOfferColours {
    static let defaultSavings = "#22C55E"

    static func resolve(trialTextColor: String?, savingsTextColor: String?, accent: String) -> (trial: String, savings: String) {
        func pick(_ v: String?) -> String? {
            guard let t = v?.trimmingCharacters(in: .whitespaces), !t.isEmpty else { return nil }
            return t
        }
        return (pick(trialTextColor) ?? accent, pick(savingsTextColor) ?? defaultSavings)
    }
}
