import SwiftUI

/**
 #2429 — a line or bar graph of 2–12 labelled points: the `chart` content block (onboarding steps and in-app message
 content blocks; settings in `field_config`) and the `chart` paywall section (the same keys in its `config`).

 Mirrors `src/lib/chart/chart-model.ts` and Android `ChartModel`, pinned on all three by the shared fixture
 `dto_parsing/chart_model`. The geometry (plot insets, the smooth curve's control points, the bubble, the bars) is
 the console preview's (`ChartPreview.tsx`), so the editor shows what a device draws.
 */
public struct ChartModel: Equatable {
    public struct Point: Equatable {
        public let label: String
        public let value: Double
    }

    public static let maxPoints = 12
    public static let minPoints = 2
    public static let defaultColor = "#6366F1"
    public static let defaultLabelColor = "#6B7280"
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
    static func round3(_ v: Double) -> Double {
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
            out.append(Point(label: label, value: v))
        }
        return out
    }

    public static func fractions(type: String, values: [Double]) -> [Double] {
        guard let mn = values.min(), let hi = values.max() else { return [] }
        let lo = type == "bar" ? min(0, mn) : mn
        if hi - lo == 0 { return values.map { _ in type == "bar" ? (hi > 0 ? 1 : 0) : 0.5 } }
        return values.map { round3(($0 - lo) / (hi - lo)) }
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
        return ChartModel(
            type: type,
            points: pts,
            fractions: fractions(type: type, values: pts.map(\.value)),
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

    var hasBubble: Bool { highlightIndex >= 0 && !highlightLabel.isEmpty }
    var top: CGFloat { hasBubble ? Self.bubbleRoom : Self.topRoom }
    func plotHeight(total: CGFloat) -> CGFloat {
        max(10, total - (showLabels ? Self.labelRow : 0) - top - Self.bottomRoom)
    }

    /// The line's points in a plot `width` wide.
    func linePoints(width: CGFloat, plotHeight: CGFloat) -> [CGPoint] {
        let n = fractions.count
        return fractions.enumerated().map { i, f in
            let x = n == 1 ? width / 2 : Self.inset + CGFloat(i) * (width - 2 * Self.inset) / CGFloat(n - 1)
            return CGPoint(x: x, y: top + (1 - CGFloat(f)) * plotHeight)
        }
    }

    /// The bar rects in a plot `width` wide (each at least 2pt tall).
    func barRects(width: CGFloat, plotHeight: CGFloat) -> [CGRect] {
        let n = CGFloat(fractions.count)
        let slot = width / n, w = slot * 0.56
        return fractions.enumerated().map { i, f in
            let h = max(2, CGFloat(f) * plotHeight)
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
        for i in pts.indices.dropFirst() {
            let a = pts[i - 1], b = pts[i]
            if smooth {
                let mx = (a.x + b.x) / 2
                p.addCurve(to: b, control1: CGPoint(x: mx, y: a.y), control2: CGPoint(x: mx, y: b.y))
            } else {
                p.addLine(to: b)
            }
        }
        return p
    }
}

/// The `chart` content block (onboarding steps and in-app message content blocks).
struct ChartBlockView: View {
    let block: ContentBlock

    var body: some View {
        if let model = ChartModel.from(block.field_config?.mapValues { $0.value }, blockHeight: block.height) {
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
            if m.type == "line" {
                let pts = m.linePoints(width: width, plotHeight: plotH)
                let line = ChartModel.linePath(pts, smooth: m.smooth)
                if m.showFill {
                    ChartModel.areaPath(pts, smooth: m.smooth, bottom: m.top + plotH)
                        .fill(LinearGradient(colors: [color.opacity(0.28), color.opacity(0)], startPoint: .init(x: 0.5, y: m.top / total), endPoint: .init(x: 0.5, y: (m.top + plotH) / total)))
                        .opacity(Double(shown))
                }
                line
                    .trim(from: 0, to: shown)
                    .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                if m.highlightIndex >= 0 {
                    let p = pts[m.highlightIndex]
                    Circle()
                        .fill(color)
                        .overlay(Circle().stroke(Color.white, lineWidth: 2.5))
                        .frame(width: 12, height: 12)
                        .position(p)
                        .opacity(shown >= 1 ? 1 : 0)
                        .accessibilityIdentifier("appdna.chart.highlight")
                    bubble(at: p, width: width, color: color)
                }
            } else {
                let rects = m.barRects(width: width, plotHeight: plotH)
                ForEach(0..<rects.count, id: \.self) { i in
                    let r = rects[i]
                    let dim = m.highlightIndex >= 0 && i != m.highlightIndex
                    TopRoundedRectangle(radius: min(6, r.width / 2))
                        .fill(color.opacity(dim ? 0.35 : 1))
                        .frame(width: r.width, height: r.height)
                        .scaleEffect(x: 1, y: shown, anchor: .bottom)
                        .position(x: r.midX, y: r.midY)
                }
                if m.highlightIndex >= 0 {
                    let r = rects[m.highlightIndex]
                    bubble(at: CGPoint(x: r.midX, y: r.minY), width: width, color: color)
                }
            }
            if m.showLabels {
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
private struct ChartLabelAnchor: ViewModifier {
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
