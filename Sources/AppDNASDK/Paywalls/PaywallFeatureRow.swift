import Foundation

/**
 A paywall features row's type (every layout but chips): the `item_text` element's text style, else the `item` element's,
 with the section's `item_font_size`, `item_text_color` and `item_font_weight` on top, field by field. Android
 `PaywallFeatureRow`; fixture `dto_parsing/paywall_feature_row_style`.
 */
enum PaywallFeatureRow {
    static func weight(_ raw: String?) -> Int? {
        guard let v = raw?.trimmingCharacters(in: .whitespaces).lowercased(), !v.isEmpty else { return nil }
        return ["normal": 400, "medium": 500, "semibold": 600, "bold": 700][v] ?? 400
    }

    static func merge(_ element: TextStyleConfig?, size: Double?, color: String?, weight raw: String?) -> TextStyleConfig? {
        let size = size.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        let color = color.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
        let weight = weight(raw)
        if size == nil && color == nil && weight == nil { return element }
        var merged = element ?? TextStyleConfig(font_family: nil, font_size: nil, font_weight: nil, color: nil, alignment: nil,
                                                line_height: nil, letter_spacing: nil, opacity: nil, text_transform: nil)
        if let size { merged.font_size = size }
        if let color { merged.color = color }
        if let weight { merged.font_weight = weight }
        return merged
    }
}
