import SwiftUI

/// The comparison table (free vs premium, with check / cross / partial cells), drawn from `PaywallSectionData`'s
/// `table_columns` / `rows` and resolved by `PaywallComparisonTableStyle`. Used by the paywall `comparison_table` section
/// and, since #2433, by the onboarding / message `comparison_table` content block (same keys under `field_config`).
struct ComparisonTableView: View {
    let data: PaywallSectionData?
    let pageBackgroundHex: String?

    var body: some View { table }

    private var table: AnyView {
        // every colour, size and label comes from the one resolver; nothing here is a constant. The header row
        // was a fixed `#F9FAFB` under page-coloured text, so a dark paywall drew its headers white on near-white.
        let t = PaywallComparisonTableStyle.resolve(data, pageBackground: pageBackgroundHex)
        // The cells are positional: with no columns there is nothing to line them up against (docs, both platforms).
        if t.columns.isEmpty { return AnyView(EmptyView()) }
        let rows = data?.tableRows ?? []
        let ink = Color(hex: t.headerTextHex)
        let highlightClr = Color(hex: t.highlightHex ?? (AppDNA.brandAccentHex ?? "#6366F1"))
        let borderClr = Color(hex: t.borderHex)
        let headerBg = t.headerBgHex.map { Color(hex: $0) }
            ?? PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(PaywallComparisonTableStyle.defaultHeaderAlpha)
        let weight: (Int) -> Font.Weight = { $0 >= 700 ? .bold : $0 >= 600 ? .semibold : $0 >= 500 ? .medium : .regular }
        let headerWeight = weight(t.headerFontWeight)
        let cellWeight = weight(t.cellFontWeight)
        let columnCount = t.columns.count

        return AnyView(VStack(spacing: 0) {
            // Header row
            HStack(spacing: 0) {
                Text(t.featureHeader)
                    .font(.system(size: t.headerFontSize, weight: headerWeight))
                    .foregroundColor(ink.opacity(0.7))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)

                ForEach(Array(t.columns.enumerated()), id: \.offset) { _, col in
                    Text(col.label)
                        .font(.system(size: t.headerFontSize, weight: headerWeight))
                        .foregroundColor(Color(hex: col.headerTextHex))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(col.highlighted ? highlightClr.opacity(0.15) : Color.clear)
                }
            }
            .background(headerBg)

            Rectangle().fill(borderClr).frame(height: 1)

            // Data rows
            ForEach(Array(rows.enumerated()), id: \.offset) { rowIdx, row in
                HStack(spacing: 0) {
                    Text(row.feature ?? "")
                        .font(.system(size: t.cellFontSize, weight: cellWeight))
                        .foregroundColor(Color(hex: t.cellTextHex).opacity(t.featureTextAlpha))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 8)

                    // Every column gets a cell, so a row with fewer values keeps its cells under their headers.
                    ForEach(0..<columnCount, id: \.self) { valIdx in
                        let values = row.values ?? []
                        let value = valIdx < values.count ? values[valIdx] : ""
                        let col = t.columns[valIdx]
                        Group {
                            switch PaywallComparisonTableStyle.cellKind(value) {
                            case "check":
                                Image(systemName: "checkmark")
                                    .foregroundColor(Color(hex: col.checkHex))
                                    .font(.system(size: t.cellFontSize, weight: .bold))
                            case "cross":
                                Image(systemName: "xmark")
                                    .foregroundColor(Color(hex: t.crossHex))
                                    .font(.system(size: t.cellFontSize, weight: .bold))
                            case "partial":
                                Image(systemName: "minus")
                                    .foregroundColor(Color(hex: t.partialHex))
                                    .font(.system(size: t.cellFontSize, weight: .bold))
                            default:
                                Text(value)
                                    .font(.system(size: t.cellFontSize, weight: cellWeight))
                                    .foregroundColor(Color(hex: t.cellTextHex))
                                    .multilineTextAlignment(.center)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(col.highlighted ? highlightClr.opacity(0.08) : Color.clear)
                    }
                }
                .background(rowIdx % 2 == 1 ? (t.rowAltBgHex.map { Color(hex: $0) } ?? Color.clear) : Color.clear)

                if rowIdx < rows.count - 1 {
                    Rectangle().fill(borderClr.opacity(0.3)).frame(height: 0.5)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: t.cornerRadius))
        .overlay(
            RoundedRectangle(cornerRadius: t.cornerRadius)
                .stroke(borderClr, lineWidth: 1)
        )
        .accessibilityIdentifier("paywall-comparison-table"))
    }
}

/// #2433 — a `comparison_table` content block's `field_config`, read as the paywall section's data (same keys).
enum ComparisonTableBlock {
    static func data(_ block: ContentBlock) -> PaywallSectionData? {
        // Re-encoded through AnyCodable's own Codable, so nested arrays / objects survive as they were decoded.
        guard let fc = block.field_config, let json = try? JSONEncoder().encode(fc) else { return nil }
        return try? JSONDecoder().decode(PaywallSectionData.self, from: json)
    }

    /// The colour the table reads its default ink against: the step's own surface (white when none is authored, black
    /// in dark mode), white on a light gradient, black on an image / dark gradient.
    static func pageHex(_ backdrop: GoogleMapsAttribution.Backdrop, dark: Bool) -> String {
        switch backdrop {
        case .plain(let hex): return hex ?? (dark ? "#000000" : "#FFFFFF")
        case .busyLight: return "#FFFFFF"
        case .busy: return "#000000"
        }
    }
}
