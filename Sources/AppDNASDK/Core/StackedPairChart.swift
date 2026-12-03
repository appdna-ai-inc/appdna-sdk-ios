import SwiftUI

/**
 the before/after chart: `chart_type: "stacked_pair"` on the `chart` content block (`field_config`) and the `chart`
 paywall section (`config`). Two panels side by side, each a title, a caption, a big figure and per-day stacked bars,
 both on ONE vertical scale.

 Mirrors `src/lib/chart/stacked-pair-model.ts` and Android `StackedPairModel`, pinned on all three by the shared
 fixture `dto_parsing/chart_stacked_pair`. The geometry (rows, panel columns, slots, segments) is the console
 preview's (`ChartPreview.tsx` `StackedPairSvg`).
 */
public struct StackedPairModel: Equatable {
    public struct Segment: Equatable {
        public let value: Double
        public let color: String
        /// 0...1 on the shared scale.
        public var fraction: Double
    }

    public struct Day: Equatable {
        public let label: String
        public var segments: [Segment]
    }

    public struct Panel: Equatable {
        public let title: String
        public let label: String
        public let valueText: String
        public var days: [Day]
        /// 0...1 on the shared scale; -1 = no average line.
        public var averageFraction: Double
        /// The readable non-negative average, before scaling.
        let average: Double?
    }

    public static let typeName = "stacked_pair"
    public static let maxDays = 12
    public static let maxSegments = 6
    public static let defaultValueColor = "#111827"
    public static let defaultAverageColor = "#34D399"
    public static let palette = ["#1677FF", "#22B8CF", "#F59F00", "#8E8E99"]

    public let panels: [Panel]
    public let titleColor: String
    public let valueColor: String
    public let labelColor: String
    public let panelColor: String
    /// `panels_joined`: one card behind both panels and a divider down the middle of the gap.
    public let panelsJoined: Bool
    /// `divider_color`; "" = the label colour at 35%.
    public let dividerColor: String
    /// `title_font_weights`: line 1 and line 2's weights, 100–900.
    public let titleWeights: [Int]
    /// `value_font_weight`: the big figures' weight, 100–900 (unset 600).
    public let valueWeight: Int
    public let averageColor: String
    /// `average_line_style`: "dashed" (unset) or "dotted".
    public let averageStyle: String
    public let barWidth: Double
    public let showGrid: Bool
    public let showLabels: Bool
    public let animate: Bool
    public let height: Double

    static func labelText(_ raw: Any?) -> String {
        if let s = raw as? String { return s }
        guard let n = ChartModel.number(raw) else { return "" }
        return n == n.rounded() ? String(Int(n)) : String(n)
    }

    static func day(_ d: [String: Any], palette authored: [String?]) -> (label: String, segments: [(Double, String)]) {
        var segs: [(Double, String)] = []
        let list = d["segments"] as? [Any] ?? []
        for s in list {
            if segs.count >= maxSegments { break }
            guard let m = s as? [String: Any], let v = ChartModel.number(m["value"]), v >= 0 else { continue }
            let i = segs.count
            let fromList: String? = i < authored.count ? authored[i] : nil
            let color = ChartModel.text(m["color"]) ?? fromList ?? palette[i % palette.count]
            segs.append((v, color))
        }
        return (labelText(d["label"]), segs)
    }

    /// The pair to draw, or nil when the config is not a stacked pair or has fewer than 2 panels.
    public static func from(_ config: [String: Any]?, blockHeight: Any? = nil) -> StackedPairModel? {
        let c = config ?? [:]
        guard (c["chart_type"] as? String) == typeName else { return nil }
        let rawPanels = (c["panels"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }
        guard rawPanels.count >= 2 else { return nil }
        let authored: [String?] = (c["segment_colors"] as? [Any] ?? []).map { ChartModel.text($0) }

        var panels: [Panel] = []
        for p in rawPanels.prefix(2) {
            let rawDays = (p["days"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }
            var days: [Day] = []
            for d in rawDays.prefix(maxDays) {
                let parsed = day(d, palette: authored)
                let segs = parsed.segments.map { Segment(value: $0.0, color: $0.1, fraction: 0) }
                days.append(Day(label: parsed.label, segments: segs))
            }
            var avg: Double? = nil
            if let a = ChartModel.number(p["average"]), a >= 0 { avg = a }
            let title = (p["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            panels.append(Panel(
                title: title,
                label: ChartModel.text(p["label"]) ?? "",
                valueText: ChartModel.text(p["value_text"]) ?? "",
                days: days,
                averageFraction: -1,
                average: avg
            ))
        }

        var top: Double = 0
        for p in panels {
            for d in p.days {
                let sum = d.segments.reduce(0) { $0 + $1.value }
                top = max(top, sum)
            }
            if let a = p.average { top = max(top, a) }
        }
        func frac(_ v: Double) -> Double { top > 0 ? ChartModel.roundTo3(v / top) : 0 }
        for pi in panels.indices {
            for di in panels[pi].days.indices {
                for si in panels[pi].days[di].segments.indices {
                    let v = panels[pi].days[di].segments[si].value
                    panels[pi].days[di].segments[si].fraction = frac(v)
                }
            }
            if let a = panels[pi].average { panels[pi].averageFraction = frac(a) }
        }

        let valueColor = ChartModel.text(c["value_color"]) ?? defaultValueColor
        return StackedPairModel(
            panels: panels,
            titleColor: ChartModel.text(c["title_color"]) ?? valueColor,
            valueColor: valueColor,
            labelColor: ChartModel.text(c["label_color"]) ?? ChartModel.defaultLabelColor,
            panelColor: ChartModel.text(c["panel_color"]) ?? "",
            panelsJoined: ChartModel.flag(c["panels_joined"], false),
            dividerColor: ChartModel.text(c["divider_color"]) ?? "",
            titleWeights: titleWeights(c["title_font_weights"]),
            valueWeight: valueWeight(c["value_font_weight"]),
            averageColor: ChartModel.text(c["average_color"]) ?? defaultAverageColor,
            averageStyle: averageStyle(c["average_line_style"]),
            barWidth: ChartModel.barWidth(c["bar_width"]),
            showGrid: ChartModel.flag(c["show_grid"], false),
            showLabels: ChartModel.flag(c["show_labels"], true),
            animate: ChartModel.flag(c["animate"], true),
            height: ChartModel.height(blockHeight ?? c["height"])
        )
    }

    public static let defaultTitleWeight = 500

    /// `title_font_weights`: [line 1, line 2], each rounded to the nearest 100 and clamped 100–900; a missing or
    /// unreadable entry is 500. Console `stackedPairTitleWeights`, Android `StackedPairModel.titleWeights`.
    static func titleWeights(_ raw: Any?) -> [Int] {
        let list = raw as? [Any] ?? []
        return (0..<2).map { i in
            guard i < list.count, let n = ChartModel.number(list[i]) else { return defaultTitleWeight }
            return min(900, max(100, Int((n / 100).rounded()) * 100))
        }
    }

    public static let defaultValueWeight = 600

    /// `value_font_weight`: rounded to the nearest 100 and clamped 100–900; unset or unreadable = 600. Console
    /// `stackedPairValueWeight`, Android `StackedPairModel.valueWeight`.
    static func valueWeight(_ raw: Any?) -> Int {
        guard let n = ChartModel.number(raw) else { return defaultValueWeight }
        return min(900, max(100, Int((n / 100).rounded()) * 100))
    }

    /// `average_line_style`: "dotted" (trimmed, any case); anything else is "dashed". Console `stackedPairAverageStyle`.
    static func averageStyle(_ raw: Any?) -> String {
        (raw as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "dotted" ? "dotted" : "dashed"
    }

    /// The average line's stroke: a 1.5 dash 4 on 3, or circular 1.5 dots 4 apart (a zero-length dash, round cap).
    static func averageStroke(_ style: String) -> StrokeStyle {
        style == "dotted"
            ? StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [0, 4])
            : StrokeStyle(lineWidth: 1.5, dash: [4, 3])
    }

    /// The SwiftUI weight a title line is drawn at.
    static func fontWeight(_ w: Int) -> Font.Weight {
        switch w {
        case ...100: return .ultraLight
        case ...200: return .thin
        case ...300: return .light
        case ...400: return .regular
        case ...500: return .medium
        case ...600: return .semibold
        case ...700: return .bold
        case ...800: return .heavy
        default: return .black
        }
    }

    /// What VoiceOver reads: "Chart: Before 6h 32m, After 1h 49m."
    public var accessibilityLabel: String {
        var parts: [String] = []
        for p in panels {
            let title = Self.titleLines(p.title).joined(separator: " ")
            let words = [title, p.valueText].filter { !$0.isEmpty }.joined(separator: " ")
            if !words.isEmpty { parts.append(words) }
        }
        return parts.isEmpty ? "Chart" : "Chart: \(parts.joined(separator: ", "))."
    }

    // MARK: geometry (identical to stacked-pair-model.ts)

    public static let gap: CGFloat = 12
    public static let titleLine: CGFloat = 22
    public static let titlePad: CGFloat = 8
    public static let cardPad: CGFloat = 10
    public static let captionRow: CGFloat = 16
    public static let valueRow: CGFloat = 28
    public static let plotGap: CGFloat = 6
    public static let dayRow: CGFloat = 16
    public static let cardRadius: CGFloat = 12

    static func titleLines(_ title: String) -> [String] {
        if title.isEmpty { return [] }
        let lines = title.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        return Array(lines.prefix(2))
    }

    struct Rows {
        let titleH: CGFloat
        let captionH: CGFloat
        let valueH: CGFloat
        let dayH: CGFloat
        let plotTop: CGFloat
        let plotH: CGFloat
        var plotBottom: CGFloat { plotTop + plotH }
    }

    var rows: Rows {
        let lines = panels.map { Self.titleLines($0.title).count }.max() ?? 0
        let titleH: CGFloat = lines > 0 ? CGFloat(lines) * Self.titleLine + Self.titlePad : 0
        let captionH: CGFloat = panels.contains { !$0.label.isEmpty } ? Self.captionRow : 0
        let valueH: CGFloat = panels.contains { !$0.valueText.isEmpty } ? Self.valueRow : 0
        let anyDayLabel = panels.contains { p in p.days.contains { !$0.label.isEmpty } }
        let dayH: CGFloat = showLabels && anyDayLabel ? Self.dayRow : 0
        let gapH: CGFloat = captionH + valueH > 0 ? Self.plotGap : 0
        let plotTop = titleH + Self.cardPad + captionH + valueH + gapH
        let plotBottom = CGFloat(height) - Self.cardPad - dayH
        return Rows(titleH: titleH, captionH: captionH, valueH: valueH, dayH: dayH, plotTop: plotTop, plotH: max(10, plotBottom - plotTop))
    }

    static func panelFrame(width: CGFloat, index: Int) -> (x: CGFloat, w: CGFloat) {
        let w = (width - gap) / 2
        return (CGFloat(index) * (w + gap), w)
    }

    /// Each day's segment rects in panel `index`, bottom segment first; a zero-height segment is left out.
    func segmentRects(width: CGFloat, index: Int) -> [[(rect: CGRect, color: String)]] {
        let r = rows
        let p = panels[index]
        let f = Self.panelFrame(width: width, index: index)
        let innerX = f.x + Self.cardPad
        let innerW = f.w - 2 * Self.cardPad
        let slot = innerW / CGFloat(max(1, p.days.count))
        let bw = slot * CGFloat(barWidth)
        return p.days.enumerated().map { i, d in
            var acc: CGFloat = 0
            let bx = innerX + CGFloat(i) * slot + (slot - bw) / 2
            var out: [(rect: CGRect, color: String)] = []
            for s in d.segments {
                let h = CGFloat(s.fraction) * r.plotH
                if h > 0 {
                    let rect = CGRect(x: bx, y: r.plotBottom - acc - h, width: bw, height: h)
                    out.append((rect: rect, color: s.color))
                }
                acc += h
            }
            return out
        }
    }

    /// The x centre of each day's slot in panel `index`.
    func dayCentres(width: CGFloat, index: Int) -> [CGFloat] {
        let p = panels[index]
        let f = Self.panelFrame(width: width, index: index)
        let slot = (f.w - 2 * Self.cardPad) / CGFloat(max(1, p.days.count))
        return p.days.indices.map { f.x + Self.cardPad + (CGFloat($0) + 0.5) * slot }
    }
}

/// The before/after pair itself.
struct StackedPairView: View {
    let model: StackedPairModel
    /// 0 → 1 as the bars grow in; a chart that does not animate starts drawn.
    @State private var shown: CGFloat

    init(model: StackedPairModel) {
        self.model = model
        _shown = State(initialValue: model.animate ? 0 : 1)
    }
    @SwiftUI.Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            canvas(width: geo.size.width)
        }
        .frame(maxWidth: .infinity)
        .frame(height: CGFloat(model.height))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.accessibilityLabel)
        .accessibilityIdentifier("appdna.chart.pair")
        .onAppear {
            guard shown == 0 else { return }
            if !reduceMotion {
                withAnimation(.easeOut(duration: 0.7)) { shown = 1 }
            } else {
                shown = 1
            }
        }
    }

    @ViewBuilder
    private func canvas(width: CGFloat) -> some View {
        let total = CGFloat(model.height)
        let r = model.rows
        ZStack(alignment: .topLeading) {
            // `panels_joined`: one card behind both panels, and a divider down the middle of the gap, the full height.
            if model.panelsJoined && !model.panelColor.isEmpty {
                RoundedRectangle(cornerRadius: StackedPairModel.cardRadius)
                    .fill(Color(hex: model.panelColor))
                    .frame(width: width, height: total - r.titleH)
                    .position(x: width / 2, y: r.titleH + (total - r.titleH) / 2)
                    .accessibilityIdentifier("appdna.chart.pair.card")
            }
            if model.panelsJoined {
                Path { path in
                    path.move(to: CGPoint(x: width / 2, y: 0))
                    path.addLine(to: CGPoint(x: width / 2, y: total))
                }
                .stroke(model.dividerColor.isEmpty ? Color(hex: model.labelColor).opacity(0.35) : Color(hex: model.dividerColor), lineWidth: 1)
                .accessibilityIdentifier("appdna.chart.pair.divider")
            }
            ForEach(0..<model.panels.count, id: \.self) { pi in
                panel(pi, width: width, total: total)
            }
        }
        .frame(width: width, height: total, alignment: .topLeading)
    }

    @ViewBuilder
    private func panel(_ pi: Int, width: CGFloat, total: CGFloat) -> some View {
        let m = model
        let r = m.rows
        let p = m.panels[pi]
        let f = StackedPairModel.panelFrame(width: width, index: pi)
        let innerX = f.x + StackedPairModel.cardPad
        let innerW = f.w - 2 * StackedPairModel.cardPad
        let lines = StackedPairModel.titleLines(p.title)
        let bars = m.segmentRects(width: width, index: pi)
        let centres = m.dayCentres(width: width, index: pi)
        let cardH = total - r.titleH
        ZStack(alignment: .topLeading) {
            if !m.panelColor.isEmpty && !m.panelsJoined {
                RoundedRectangle(cornerRadius: StackedPairModel.cardRadius)
                    .fill(Color(hex: m.panelColor))
                    .frame(width: f.w, height: cardH)
                    .position(x: f.x + f.w / 2, y: r.titleH + cardH / 2)
                    .accessibilityIdentifier("appdna.chart.pair.card")
            }
            ForEach(lines.indices, id: \.self) { j in
                Text(lines[j])
                    .font(.system(size: 18, weight: StackedPairModel.fontWeight(m.titleWeights[min(j, m.titleWeights.count - 1)])))
                    .foregroundColor(Color(hex: m.titleColor))
                    .lineLimit(1)
                    .fixedSize()
                    .modifier(ChartLabelAnchor(x: f.x + f.w / 2, baseline: CGFloat(j + 1) * StackedPairModel.titleLine - 5, edge: .center))
            }
            if !p.label.isEmpty {
                Text(p.label)
                    .font(.system(size: 11))
                    .foregroundColor(Color(hex: m.labelColor))
                    .lineLimit(1)
                    .fixedSize()
                    .modifier(ChartLabelAnchor(x: innerX, baseline: r.titleH + StackedPairModel.cardPad + 12, edge: .leading))
            }
            if !p.valueText.isEmpty {
                Text(p.valueText)
                    .font(.system(size: 22, weight: StackedPairModel.fontWeight(m.valueWeight)))
                    .foregroundColor(Color(hex: m.valueColor))
                    .lineLimit(1)
                    .fixedSize()
                    .modifier(ChartLabelAnchor(x: innerX, baseline: r.titleH + StackedPairModel.cardPad + r.captionH + 22, edge: .leading))
            }
            if m.showGrid {
                ForEach([CGFloat(0), 0.5, 1], id: \.self) { g in
                    Path { path in
                        let y = r.plotTop + g * r.plotH
                        path.move(to: CGPoint(x: innerX, y: y))
                        path.addLine(to: CGPoint(x: innerX + innerW, y: y))
                    }
                    .stroke(Color(hex: m.labelColor).opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                }
            }
            segments(bars, total: total, plotBottom: r.plotBottom)
            if p.averageFraction >= 0 {
                Path { path in
                    let y = r.plotTop + (1 - CGFloat(p.averageFraction)) * r.plotH
                    path.move(to: CGPoint(x: innerX, y: y))
                    path.addLine(to: CGPoint(x: innerX + innerW, y: y))
                }
                .stroke(Color(hex: m.averageColor), style: StackedPairModel.averageStroke(m.averageStyle))
                .accessibilityIdentifier("appdna.chart.pair.average")
            }
            if r.dayH > 0 {
                ForEach(p.days.indices, id: \.self) { di in
                    Text(p.days[di].label)
                        .font(.system(size: 10))
                        .foregroundColor(Color(hex: m.labelColor))
                        .lineLimit(1)
                        .fixedSize()
                        .modifier(ChartLabelAnchor(x: centres[di], baseline: total - StackedPairModel.cardPad - 3, edge: .center))
                }
            }
        }
        .frame(width: width, height: total, alignment: .topLeading)
    }

    /// Every segment of a panel, grown from the plot's bottom as one group.
    private func segments(_ bars: [[(rect: CGRect, color: String)]], total: CGFloat, plotBottom: CGFloat) -> some View {
        let flat: [(rect: CGRect, color: String)] = bars.flatMap { $0 }
        let anchor = UnitPoint(x: 0.5, y: total > 0 ? plotBottom / total : 1)
        return ZStack(alignment: .topLeading) {
            ForEach(flat.indices, id: \.self) { i in
                let seg = flat[i]
                Rectangle()
                    .fill(Color(hex: seg.color))
                    .frame(width: seg.rect.width, height: seg.rect.height)
                    .position(x: seg.rect.midX, y: seg.rect.midY)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .scaleEffect(x: 1, y: shown, anchor: anchor)
    }
}
