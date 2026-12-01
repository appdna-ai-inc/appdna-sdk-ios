import Foundation

/// The `animated_loading` linear variant's big percentage headline ("18%" over a title, the thin bar under the text).
/// Every key rides in `field_config`: `loading_order` may include "percent"; `percent_font_size` (24–96, default 52),
/// `percent_color` (else the block's `text_color`, else the primary text colour), `loading_text_weight` (100–900 to
/// the nearest 100, default 400). Absent keys = today's look. Android `LoadingPercent` and console
/// `src/lib/loading-percent.ts` are the same rules, pinned by `dto_parsing/animated_loading_percent`.
enum LoadingPercent {
    static let defaultSize: Double = 52

    private static func number(_ v: Any?) -> Double? {
        if v is Bool { return nil }
        if let d = v as? Double, d.isFinite { return d }
        if let i = v as? Int { return Double(i) }
        return nil
    }

    private static func string(_ v: Any?) -> String? {
        guard let s = (v as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        return s
    }

    /// The linear parts top to bottom: the authored `loading_order` (strings only), else today's default.
    /// Whether the small "NN%" caption under a linear loader is drawn: `show_percentage`, unless the authored order
    /// already draws the big percentage headline (`loading_order` contains `percent`) — the same number twice.
    static func drawsSmallPercent(showPercentage: Bool?, authoredOrder: [String]?) -> Bool {
        showPercentage == true && !(authoredOrder ?? []).contains("percent")
    }

    static func order(_ fc: [String: Any]?, messagePosition: String?) -> [String] {
        if let raw = fc?["loading_order"] as? [Any] { return raw.compactMap { $0 as? String } }
        return messagePosition == "above" ? ["message", "bar", "items"] : ["bar", "items", "message"]
    }

    static func fontSize(_ fc: [String: Any]?) -> Double {
        guard let n = number(fc?["percent_font_size"]) else { return defaultSize }
        return min(96, max(24, n))
    }

    /// The headline colour hex, or nil for the primary text colour.
    static func colorHex(_ fc: [String: Any]?, textColor: String?) -> String? {
        string(fc?["percent_color"]) ?? string(textColor)
    }

    /// The message's weight, 100–900, default 400.
    /// Weight words a flow may carry instead of a number (the console schema's FONT_WEIGHT_WORDS).
    static let weightWords: [String: Double] = [
        "thin": 100, "extralight": 200, "light": 300, "regular": 400, "normal": 400, "medium": 500,
        "semibold": 600, "bold": 700, "extrabold": 800, "heavy": 800, "black": 900,
    ]

    static func messageWeight(_ fc: [String: Any]?) -> Int {
        let raw = fc?["loading_text_weight"]
        let word = (raw as? String).flatMap { weightWords[$0.trimmingCharacters(in: .whitespaces).lowercased()] }
        guard let n = word ?? number(raw) else { return 400 }
        return Int(min(900, max(100, (n / 100).rounded() * 100)))
    }

    static func text(_ progress: Double) -> String {
        let p = progress.isFinite ? min(1, max(0, progress)) : 0
        return "\(Int((p * 100 + 1e-9).rounded(.down)))%"
    }
}
