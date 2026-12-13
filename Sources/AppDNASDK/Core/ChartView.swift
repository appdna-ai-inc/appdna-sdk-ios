import SwiftUI

/**
 a line or bar graph of 2–12 labelled points: the `chart` content block (onboarding steps and in-app message
 content blocks; settings in `field_config`) and the `chart` paywall section (the same keys in its `config`).

 Mirrors `src/lib/chart/chart-model.ts` and Android `ChartModel`, pinned on all three by the shared fixture
 `dto_parsing/chart_model`. The geometry (plot insets, the smooth curve's control points, the bubble, the bars) is
 the console preview's (`ChartPreview.tsx`), so the editor shows what a device draws.
 */
public struct ChartModel: Equatable {
    public struct Point: Equatable {
        public let label: String
        public let value: Double
        /// A bar's own colour (bars only).
        public var color: String? = nil
        /// Text drawn inside a bar near its bottom (above it when the bar is too short).
        public var valueLabel: String? = nil
        public var valueLabelColor: String? = nil
    }

    public static let maxPoints = 12
    public static let minPoints = 2
    public static let defaultColor = "#6366F1"
    public static let defaultLabelColor = "#6B7280"
    public static let defaultCompareColor = "#EF4444"
    public static let defaultHeight: Double = 180
    public static let minHeight: Double = 80
    public static let maxHeight: Double = 400

    public let type: String            // "line" | "bar"
    public let points: [Point]
    public let fractions: [Double]     // 0...1 per point, bottom to top
    public let highlightIndex: Int     // -1 = none
    public let highlightLabel: String
    public let color: String
    public let labelColor: String
    public let showLabels: Bool
    public let showFill: Bool
    public let smooth: Bool
    public let animate: Bool
    public let height: Double
    /// The comparison line's fractions on the shared scale; nil when there is no usable comparison.
    public var compareFractions: [Double]? = nil
    public var compareColor: String = defaultCompareColor
    public var seriesLabel: String = ""
    public var compareLabel: String = ""
    public var showGrid: Bool = false
    public var showEndpoints: Bool = false
    public var showPoints: Bool = false
    public var highlightIcon: String = ""
    public var barTrackColor: String = ""
    public var barWidth: Double = defaultBarWidth
    public var labelPosition: String = "bottom"   // "bottom" | "top" (bars)
    /// "" (none), "below" or "above": a flat fill of `compareColor` between the second line and the plot's
    /// bottom / top, at `compareFillOpacity` (0–1, default 0.15). "above_baseline": only where the second line
    /// rises above its own first value, the band between the line and that value's level.
    public var compareFill: String = ""
    public var compareFillOpacity: Double = 0.15
    /// points added to the second line's caption position (-120–120, default 0).
    public var compareLabelOffsetX: Double = 0
    public var compareLabelOffsetY: Double = 0
    /// with either set, the series label is drawn as a badge at the plot's bottom-left (image, label, pill).
    public var seriesBadgeText: String = ""
    public var seriesBadgeImageUrl: String = ""
    public var hasSeriesBadge: Bool { !seriesBadgeText.isEmpty || !seriesBadgeImageUrl.isEmpty }
    /// `grid_top_value`: the top guide line's position from the plot's top, 0 (the top, today's look) to 1 (the bottom),
    /// on the points' shared scale (`gridTop(type:values:raw:)`). The middle line sits halfway from it to the bottom.
    public var gridTop: Double = 0
    /// The three guide lines' positions from the plot's top (0...1).
    public var gridLines: [Double] { [0, 0.5, 1].map { gridTop + $0 * (1 - gridTop) } }
    /// The badge pill's text colour, read off its fill (the series `color`): dark on a light fill, white on a dark one
    /// (`PaywallTextDefaults.readableHex`). Android `ChartModel.seriesBadgeTextColor`, console `chartSeriesBadgeInk`.
    public var seriesBadgeTextColor: String { PaywallTextDefaults.readableHex(on: color) }

    public static let defaultBarWidth: Double = 0.56
    /// the series badge's row height.
    public static let badgeHeight: CGFloat = 18
    static func barWidth(_ raw: Any?) -> Double {
        guard let n = number(raw) else { return defaultBarWidth }
        return min(0.9, max(0.2, n))
    }

    /// `compare_fill`: "below" | "above" (trimmed, any case), anything else "" (none).
    /// also "above_baseline" (the band above the second line's first value, under the line).
    static func parseCompareFill(_ raw: Any?) -> String {
        let s = (raw as? String)?.trimmingCharacters(in: .whitespaces).lowercased() ?? ""
        return s == "below" || s == "above" || s == "above_baseline" ? s : ""
    }

    static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double { Swift.min(hi, Swift.max(lo, v)) }

    static func number(_ raw: Any?) -> Double? {
        guard let raw, !(raw is Bool), !(raw is NSNull) else { return nil }
        if let d = raw as? Double { return d.isFinite ? d : nil }
        if let i = raw as? Int { return Double(i) }
        if let n = raw as? NSNumber { let d = n.doubleValue; return d.isFinite ? d : nil }
        if let s = raw as? String {
            let t = s.trimmingCharacters(in: .whitespaces)
            guard !t.isEmpty, let d = Double(t), d.isFinite else { return nil }
            return d
        }
        return nil
    }

    static func text(_ raw: Any?) -> String? {
        guard let s = raw as? String else { return nil }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    static func flag(_ raw: Any?, _ fallback: Bool) -> Bool {
        if let b = raw as? Bool { return b }
        return fallback
    }

    /// Rounded half-up to 3 decimals, as the console (`Math.round`) and Android do.
    static func roundTo3(_ v: Double) -> Double {
        let r = (v * 1000 + 0.5).rounded(.down) / 1000
        return r == 0 ? 0 : r
    }

    /// The readable points, in order, at most 12.
    public static func points(_ raw: Any?) -> [Point] {
        guard let list = raw as? [Any] else { return [] }
        var out: [Point] = []
        for p in list {
            if out.count >= maxPoints { break }
            guard let m = p as? [String: Any], let v = number(m["value"]) else { continue }
            let label: String
            if let s = m["label"] as? String { label = s } else if let n = number(m["label"]) { label = n == n.rounded() ? String(Int(n)) : String(n) } else { label = "" }
            var pt = Point(label: label, value: v)
            pt.color = text(m["color"])
            pt.valueLabel = text(m["value_label"])
            pt.valueLabelColor = text(m["value_label_color"])
            out.append(pt)
        }
        return out
    }

    public static func fractions(type: String, values: [Double]) -> [Double] {
        guard let mn = values.min(), let hi = values.max() else { return [] }
        let lo = type == "bar" ? min(0, mn) : mn
        if hi - lo == 0 { return values.map { _ in type == "bar" ? (hi > 0 ? 1 : 0) : 0.5 } }
        return values.map { roundTo3(($0 - lo) / (hi - lo)) }
    }

    /// `grid_top_value` as a fraction of the plot from its top, on the same scale as `fractions` (lo / hi over every
    /// drawn value). Unreadable, or a flat scale, is 0; a value outside the plot clamps to its edge. Console
    /// `chartGridTop`, Android `ChartModel.gridTop`; shared fixture `dto_parsing/chart_grid_top`.
    public static func gridTop(type: String, values: [Double], raw: Any?) -> Double {
        guard let v = number(raw), let mn = values.min(), let hi = values.max() else { return 0 }
        let lo = type == "bar" ? min(0, mn) : mn
        guard hi - lo != 0 else { return 0 }
        return roundTo3(1 - min(1, max(0, (v - lo) / (hi - lo))))
    }

    public static func highlightIndex(_ raw: Any?, count: Int) -> Int {
        if let s = raw as? String, s == "last" { return count > 0 ? count - 1 : -1 }
        guard let n = number(raw), n == n.rounded(), n >= 0, n < Double(count) else { return -1 }
        return Int(n)
    }

    public static func height(_ raw: Any?) -> Double {
        guard let n = number(raw) else { return defaultHeight }
        return min(maxHeight, max(minHeight, n))
    }

    /// The chart to draw, or nil when there is nothing to draw (fewer than 2 readable points).
    public static func from(_ config: [String: Any]?, blockHeight: Any? = nil) -> ChartModel? {
        let c = config ?? [:]
        let type = (c["chart_type"] as? String) == "bar" ? "bar" : "line"
        let pts = points(c["points"])
        guard pts.count >= minPoints else { return nil }
        let compare = type == "line" ? points(c["compare_points"]) : []
        let hasCompare = compare.count == pts.count
        let allValues = pts.map(\.value) + (hasCompare ? compare.map(\.value) : [])
        let both = fractions(type: type, values: allValues)
        var m = ChartModel(
            type: type,
            points: pts,
            fractions: Array(both.prefix(pts.count)),
            highlightIndex: highlightIndex(c["highlight_index"], count: pts.count),
            highlightLabel: text(c["highlight_label"]) ?? "",
            color: text(c["color"]) ?? defaultColor,
            labelColor: text(c["label_color"]) ?? defaultLabelColor,
            showLabels: flag(c["show_labels"], true),
            showFill: flag(c["show_fill"], true),
            smooth: flag(c["smooth"], true),
            animate: flag(c["animate"], true),
            height: height(blockHeight ?? c["height"])
        )
        m.compareFractions = hasCompare ? Array(both.suffix(from: pts.count)) : nil
        m.compareColor = text(c["compare_color"]) ?? defaultCompareColor
        m.seriesLabel = text(c["series_label"]) ?? ""
        m.compareLabel = text(c["compare_label"]) ?? ""
        m.showGrid = flag(c["show_grid"], false)
        m.showEndpoints = flag(c["show_endpoints"], false)
        m.showPoints = flag(c["show_points"], false)
        m.highlightIcon = text(c["highlight_icon"]) ?? ""
        m.barTrackColor = text(c["bar_track_color"]) ?? ""
        m.barWidth = barWidth(c["bar_width"])
        m.labelPosition = (c["label_position"] as? String) == "top" ? "top" : "bottom"
        m.compareFill = parseCompareFill(c["compare_fill"])
        m.compareFillOpacity = clamp(number(c["compare_fill_opacity"]) ?? 0.15, 0, 1)
        m.compareLabelOffsetX = clamp(number(c["compare_label_offset_x"]) ?? 0, -120, 120)
        m.compareLabelOffsetY = clamp(number(c["compare_label_offset_y"]) ?? 0, -120, 120)
        m.seriesBadgeText = text(c["series_badge_text"]) ?? ""
        m.seriesBadgeImageUrl = text(c["series_badge_image_url"]) ?? ""
        m.gridTop = gridTop(type: type, values: allValues, raw: c["grid_top_value"])
        return m
    }

    /// What VoiceOver reads: "Chart: Now 82, Week 8 74. Goal: Week 8."
    public var accessibilityLabel: String {
        func fmt(_ v: Double) -> String { v == v.rounded() ? String(Int(v)) : String((v * 100).rounded() / 100) }
        let pts = points.map { "\($0.label) \(fmt($0.value))".trimmingCharacters(in: .whitespaces) }.joined(separator: ", ")
        var s = "Chart: \(pts)."
        if highlightIndex >= 0, !highlightLabel.isEmpty {
            let p = points[highlightIndex]
            s += " \(highlightLabel): \(p.label.isEmpty ? fmt(p.value) : p.label)."
        }
        return s
    }

    // MARK: geometry (identical to ChartPreview.tsx)

    public static let labelRow: CGFloat = 18
    public static let bubbleRoom: CGFloat = 30
    public static let topRoom: CGFloat = 10
    public static let bottomRoom: CGFloat = 6
    public static let inset: CGFloat = 8
    /// A bar chart with label_position "top": the room each column keeps above its bar for up to 2 label lines.
    public static let topLabelRoom: CGFloat = 40

    var topLabels: Bool { type == "bar" && labelPosition == "top" }

    var hasBubble: Bool { highlightIndex >= 0 && !highlightLabel.isEmpty }
    var top: CGFloat { hasBubble ? Self.bubbleRoom : Self.topRoom }
    func plotHeight(total: CGFloat) -> CGFloat {
        max(10, total - (showLabels && !topLabels ? Self.labelRow : 0) - top - Self.bottomRoom)
    }

    /// The line's points in a plot `width` wide.
    func linePoints(width: CGFloat, plotHeight: CGFloat) -> [CGPoint] {
        points(of: fractions, width: width, plotHeight: plotHeight)
    }

    /// The comparison line's points, on the same geometry (empty without a comparison).
    func comparePoints(width: CGFloat, plotHeight: CGFloat) -> [CGPoint] {
        guard let cf = compareFractions else { return [] }
        return points(of: cf, width: width, plotHeight: plotHeight)
    }

    private func points(of fractions: [Double], width: CGFloat, plotHeight: CGFloat) -> [CGPoint] {
        let n = fractions.count
        return fractions.enumerated().map { i, f in
            let x = n == 1 ? width / 2 : Self.inset + CGFloat(i) * (width - 2 * Self.inset) / CGFloat(n - 1)
            return CGPoint(x: x, y: top + (1 - CGFloat(f)) * plotHeight)
        }
    }

    /// The bar rects in a plot `width` wide (each at least 2pt tall).
    func barRects(width: CGFloat, plotHeight: CGFloat) -> [CGRect] {
        let n = CGFloat(fractions.count)
        let slot = width / n, w = slot * CGFloat(barWidth)
        let barMax = topLabels && showLabels ? max(2, plotHeight - Self.topLabelRoom) : plotHeight
        return fractions.enumerated().map { i, f in
            let h = max(2, CGFloat(f) * barMax)
            return CGRect(x: CGFloat(i) * slot + (slot - w) / 2, y: top + plotHeight - h, width: w, height: h)
        }
    }

    /// The line closed down to the plot's bottom: the gradient fill's shape.
    static func areaPath(_ pts: [CGPoint], smooth: Bool, bottom: CGFloat) -> Path {
        var p = linePath(pts, smooth: smooth)
        guard let first = pts.first, let last = pts.last else { return p }
        p.addLine(to: CGPoint(x: last.x, y: bottom))
        p.addLine(to: CGPoint(x: first.x, y: bottom))
        p.closeSubpath()
        return p
    }

    static func linePath(_ pts: [CGPoint], smooth: Bool) -> Path {
        var p = Path()
        guard let first = pts.first else { return p }
        p.move(to: first)
        let curve: [ChartCurve.Segment] = smooth ? ChartCurve.segments(pts) : []
        for i in pts.indices.dropFirst() {
            let b = pts[i]
            if smooth {
                let s = curve[i - 1]
                p.addCurve(to: b, control1: s.c1, control2: s.c2)
            } else {
                p.addLine(to: b)
            }
        }
        return p
    }
}

/**
 A smooth line's segments as cubic control points: a monotone cubic (Fritsch-Carlson tangents) through the points. It never
 rises above or falls below the two values it runs between, is flat only at a real turning point or along a level run, and
 draws two points as a straight line. Android `ChartCurve`, console `chartCurve`; fixture `dto_parsing/chart_line_curve`.
 */
enum ChartCurve {
    struct Segment: Equatable {
        let c1: CGPoint
        let c2: CGPoint
    }

    static func segments(_ pts: [CGPoint]) -> [Segment] {
        let n: Int = pts.count
        guard n >= 2 else { return [] }
        var slope: [CGFloat] = []
        for i in 0..<(n - 1) {
            let dx: CGFloat = pts[i + 1].x - pts[i].x
            let dy: CGFloat = pts[i + 1].y - pts[i].y
            slope.append(dx == 0 ? 0 : dy / dx)
        }
        var m: [CGFloat] = Array(repeating: 0, count: n)
        m[0] = slope[0]
        m[n - 1] = slope[n - 2]
        for i in 1..<max(1, n - 1) where slope[i - 1] * slope[i] > 0 {
            m[i] = (slope[i - 1] + slope[i]) / 2
        }
        for i in 0..<(n - 1) {
            let d: CGFloat = slope[i]
            if d == 0 {
                m[i] = 0
                m[i + 1] = 0
                continue
            }
            let a: CGFloat = m[i] / d
            let b: CGFloat = m[i + 1] / d
            let s: CGFloat = a * a + b * b
            if s > 9 {
                let t: CGFloat = 3 / s.squareRoot()
                m[i] = t * a * d
                m[i + 1] = t * b * d
            }
        }
        return (0..<(n - 1)).map { i in
            let from = pts[i], to = pts[i + 1]
            let h: CGFloat = (to.x - from.x) / 3
            return Segment(c1: CGPoint(x: from.x + h, y: from.y + m[i] * h), c2: CGPoint(x: to.x - h, y: to.y - m[i + 1] * h))
        }
    }
}

/// The `chart` content block (onboarding steps and in-app message content blocks).
struct ChartBlockView: View {
    let block: ContentBlock

    var body: some View {
        let fc = block.field_config?.mapValues { $0.value }
        if let pair = StackedPairModel.from(fc, blockHeight: block.height) {
            StackedPairView(model: pair)
        } else if let model = ChartModel.from(fc, blockHeight: block.height) {
            ChartView(model: model)
        }
    }
}

/// The chart itself.
struct ChartView: View {
    let model: ChartModel
    /// 0 → 1 as it draws in; a chart that does not animate starts drawn.
    @State private var shown: CGFloat

    init(model: ChartModel) {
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
        .accessibilityIdentifier("appdna.chart")
        .onAppear {
            guard shown == 0 else { return }
            if !reduceMotion {
                withAnimation(.easeOut(duration: model.type == "line" ? 0.9 : 0.7)) { shown = 1 }
            } else {
                shown = 1
            }
        }
    }

    @ViewBuilder
    private func canvas(width: CGFloat) -> some View {
        let m = model
        let total = CGFloat(m.height)
        let plotH = m.plotHeight(total: total)
        let color = Color(hex: m.color)
        let n = m.points.count
        ZStack(alignment: .topLeading) {
            if m.showGrid {
                ForEach(m.gridLines.map { CGFloat($0) }, id: \.self) { g in
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: m.top + g * plotH))
                        p.addLine(to: CGPoint(x: width, y: m.top + g * plotH))
                    }
                    .stroke(Color(hex: m.labelColor).opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                }
                .accessibilityIdentifier("appdna.chart.grid")
            }
            if m.type == "line" {
                let pts = m.linePoints(width: width, plotHeight: plotH)
                let cmp = m.comparePoints(width: width, plotHeight: plotH)
                let line = ChartModel.linePath(pts, smooth: m.smooth)
                if m.showFill {
                    ChartModel.areaPath(pts, smooth: m.smooth, bottom: m.top + plotH)
                        .fill(LinearGradient(colors: [color.opacity(0.28), color.opacity(0)], startPoint: .init(x: 0.5, y: m.top / total), endPoint: .init(x: 0.5, y: (m.top + plotH) / total)))
                        .opacity(Double(shown))
                }
                if !cmp.isEmpty, m.compareFill == "above_baseline", let cf = cmp.first, let cl = cmp.last {
                    // the band between the comparison line and its first value's level, only where the line
                    // rises above it: the area closed to that level, clipped to the plot above it.
                    Path { p in
                        p.addPath(ChartModel.linePath(cmp, smooth: m.smooth))
                        p.addLine(to: CGPoint(x: cl.x, y: cf.y))
                        p.addLine(to: CGPoint(x: cf.x, y: cf.y))
                        p.closeSubpath()
                    }
                    .fill(Color(hex: m.compareColor).opacity(m.compareFillOpacity))
                    .clipShape(ChartBandAbove(y: cf.y))
                    .opacity(Double(shown))
                    .accessibilityIdentifier("appdna.chart.compare_fill")
                } else if !cmp.isEmpty, !m.compareFill.isEmpty, let cf = cmp.first, let cl = cmp.last {
                    // the comparison fill, between its line and the plot's bottom or top.
                    let edge = m.compareFill == "above" ? m.top : m.top + plotH
                    Path { p in
                        p.addPath(ChartModel.linePath(cmp, smooth: m.smooth))
                        p.addLine(to: CGPoint(x: cl.x, y: edge))
                        p.addLine(to: CGPoint(x: cf.x, y: edge))
                        p.closeSubpath()
                    }
                    .fill(Color(hex: m.compareColor).opacity(m.compareFillOpacity))
                    .opacity(Double(shown))
                    .accessibilityIdentifier("appdna.chart.compare_fill")
                }
                if !cmp.isEmpty {
                    ChartModel.linePath(cmp, smooth: m.smooth)
                        .trim(from: 0, to: shown)
                        .stroke(Color(hex: m.compareColor), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                        .accessibilityIdentifier("appdna.chart.compare")
                }
                line
                    .trim(from: 0, to: shown)
                    .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                let rings: [CGPoint] = m.showPoints ? pts : (m.showEndpoints && !pts.isEmpty ? [pts[0], pts[pts.count - 1]] : [])
                ForEach(rings.indices, id: \.self) { i in
                    Circle()
                        .fill(Color.white)
                        .overlay(Circle().stroke(color, lineWidth: 2.5))
                        .frame(width: 10, height: 10)
                        .position(rings[i])
                }
                if !m.seriesLabel.isEmpty, !m.hasSeriesBadge, let last = pts.last {
                    caption(m.seriesLabel, color: color, endX: last.x, baseline: last.y - 10)
                }
                if m.hasSeriesBadge, let first = pts.first {
                    seriesBadge(color: color)
                        .offset(x: first.x, y: m.top + plotH - 10 - ChartModel.badgeHeight / 2)
                }
                if !m.compareLabel.isEmpty, let cl = cmp.last, let last = pts.last {
                    caption(m.compareLabel, color: Color(hex: m.compareColor), endX: cl.x + CGFloat(m.compareLabelOffsetX),
                            baseline: cl.y + (cl.y < last.y ? 20 : -10) + CGFloat(m.compareLabelOffsetY))
                }
                if m.highlightIndex >= 0 {
                    let p = pts[m.highlightIndex]
                    if m.highlightIcon.isEmpty {
                        Circle()
                            .fill(color)
                            .overlay(Circle().stroke(Color.white, lineWidth: 2.5))
                            .frame(width: 12, height: 12)
                            .position(p)
                            .opacity(shown >= 1 ? 1 : 0)
                            .accessibilityIdentifier("appdna.chart.highlight")
                    } else {
                        Circle()
                            .fill(color)
                            .overlay(Circle().stroke(Color.white, lineWidth: 2))
                            .overlay(Text(m.highlightIcon).font(.system(size: 13)))
                            .frame(width: 24, height: 24)
                            .position(p)
                            .opacity(shown >= 1 ? 1 : 0)
                            .accessibilityIdentifier("appdna.chart.highlight")
                    }
                    bubble(at: p, width: width, color: color)
                }
            } else {
                let rects = m.barRects(width: width, plotHeight: plotH)
                let tracked = !m.barTrackColor.isEmpty
                ForEach(0..<rects.count, id: \.self) { i in
                    let r = rects[i]
                    let pt = m.points[i]
                    let dim = m.highlightIndex >= 0 && i != m.highlightIndex
                    let fill = (pt.color.map { Color(hex: $0) } ?? color).opacity(dim ? 0.35 : 1)
                    if tracked {
                        let radius = min(12, r.width / 4)
                        RoundedRectangle(cornerRadius: radius)
                            .fill(Color(hex: m.barTrackColor))
                            .frame(width: r.width, height: plotH)
                            .position(x: r.midX, y: m.top + plotH / 2)
                        RoundedRectangle(cornerRadius: min(radius, r.height / 2))
                            .fill(fill)
                            .frame(width: r.width, height: r.height)
                            .scaleEffect(x: 1, y: shown, anchor: .bottom)
                            .position(x: r.midX, y: r.midY)
                    } else {
                        TopRoundedRectangle(radius: min(6, r.width / 2))
                            .fill(fill)
                            .frame(width: r.width, height: r.height)
                            .scaleEffect(x: 1, y: shown, anchor: .bottom)
                            .position(x: r.midX, y: r.midY)
                    }
                    if let vl = pt.valueLabel {
                        let inside = r.height >= 30
                        Text(vl)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Color(hex: pt.valueLabelColor ?? (inside ? "#FFFFFF" : m.labelColor)))
                            .lineLimit(1)
                            .fixedSize()
                            .modifier(ChartLabelAnchor(x: r.midX, baseline: inside ? r.maxY - 12 : r.minY - 6, edge: .center))
                            .opacity(shown >= 1 ? 1 : 0)
                    }
                    if m.topLabels && m.showLabels {
                        let lines = Array(pt.label.components(separatedBy: "\n").prefix(2))
                        ForEach(lines.indices, id: \.self) { j in
                            Text(lines[j])
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(Color(hex: m.labelColor))
                                .lineLimit(1)
                                .fixedSize()
                                .modifier(ChartLabelAnchor(x: r.midX, baseline: m.top + 18 + 16 * CGFloat(j), edge: .center))
                        }
                    }
                }
                if m.highlightIndex >= 0 {
                    let r = rects[m.highlightIndex]
                    bubble(at: CGPoint(x: r.midX, y: r.minY), width: width, color: color)
                }
            }
            if m.showLabels && !m.topLabels {
                let xs: [CGFloat] = m.type == "line"
                    ? m.linePoints(width: width, plotHeight: plotH).map(\.x)
                    : (0..<n).map { (CGFloat($0) + 0.5) * (width / CGFloat(n)) }
                ForEach(0..<n, id: \.self) { i in
                    Text(m.points[i].label)
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: m.labelColor))
                        .lineLimit(1)
                        .fixedSize()
                        .modifier(ChartLabelAnchor(x: xs[i], baseline: total - 4, edge: m.type == "line" ? (i == 0 ? .leading : i == n - 1 ? .trailing : .center) : .center))
                }
            }
        }
        .frame(width: width, height: total, alignment: .topLeading)
    }

    /// A line's caption: 12pt semibold, its trailing edge at `endX`, its baseline at `baseline` (the console's
    /// `textAnchor="end"` text).
    /// the series as a badge: its image (14pt), its label (12 semibold) and a pill in the series colour.
    private func seriesBadge(color: Color) -> some View {
        HStack(spacing: 4) {
            if let url = URL(string: model.seriesBadgeImageUrl), !model.seriesBadgeImageUrl.isEmpty {
                BundledAsyncImage(url: url) { img in img.resizable().scaledToFit() } placeholder: { Color.clear }
                    .frame(width: 14, height: 14)
            }
            if !model.seriesLabel.isEmpty {
                Text(model.seriesLabel).font(.system(size: 12, weight: .semibold)).foregroundColor(color).lineLimit(1)
            }
            if !model.seriesBadgeText.isEmpty {
                Text(model.seriesBadgeText).font(.system(size: 10, weight: .semibold)).foregroundColor(Color(hex: model.seriesBadgeTextColor)).lineLimit(1)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Capsule().fill(color))
            }
        }
        .frame(height: ChartModel.badgeHeight)
        .fixedSize()
        .opacity(shown >= 1 ? 1 : 0)
        .accessibilityIdentifier("appdna.chart.series_badge")
    }

    private func caption(_ s: String, color: Color, endX: CGFloat, baseline: CGFloat) -> some View {
        Text(s)
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(color)
            .lineLimit(1)
            .fixedSize()
            .modifier(ChartLabelAnchor(x: endX, baseline: baseline, edge: .trailing))
            .opacity(shown >= 1 ? 1 : 0)
    }

    @ViewBuilder
    private func bubble(at p: CGPoint, width: CGFloat, color: Color) -> some View {
        if model.hasBubble {
            let w = max(36, CGFloat(model.highlightLabel.count) * 7 + 20)
            let x = min(max(w / 2, p.x), width - w / 2)
            Text(model.highlightLabel)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
                .frame(width: w, height: 22)
                .background(Capsule().fill(color))
                .position(x: x, y: max(11, p.y - 34 + 11))
                .opacity(shown >= 1 ? 1 : 0)
                .accessibilityIdentifier("appdna.chart.bubble")
        }
    }
}

/// Places a label so its baseline sits at `baseline`, centred on `x` or pinned to it by its leading / trailing edge.
struct ChartLabelAnchor: ViewModifier {
    let x: CGFloat
    let baseline: CGFloat
    let edge: HorizontalAlignment

    func body(content: Content) -> some View {
        content
            .alignmentGuide(.leading) { d in
                let ax: CGFloat = edge == .leading ? 0 : edge == .trailing ? d.width : d.width / 2
                return ax - x
            }
            .alignmentGuide(.top) { d in d[.firstTextBaseline] - baseline }
    }
}

/// the part of a chart's frame above a level `y` (a comparison fill drawn only where its line rises above it).
struct ChartBandAbove: Shape {
    let y: CGFloat
    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: Swift.max(0, y - rect.minY)))
    }
}
