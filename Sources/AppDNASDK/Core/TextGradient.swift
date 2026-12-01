import SwiftUI

/// A heading / text block filled with a linear gradient: `style.text_gradient = { type, angle, stops: [{ color,
/// position }] }`. At least two stops with a colour, else the flat colour (today's look). The angle follows the
/// background-gradient convention (0 = bottom → top, 90 = left → right, default 90) and the gradient spans the
/// text's own bounds. Android `TextGradient` and console `src/lib/text-gradient.ts` are the same rules, pinned by
/// `dto_parsing/text_gradient`.
enum TextGradient {
    struct Resolved: Equatable {
        let angle: Double
        let stops: [(color: String, position: Double)]
        static func == (a: Resolved, b: Resolved) -> Bool {
            a.angle == b.angle && a.stops.map(\.color) == b.stops.map(\.color) && a.stops.map(\.position) == b.stops.map(\.position)
        }
    }

    private static func number(_ v: Any?) -> Double? {
        if v is Bool { return nil }
        if let d = v as? Double, d.isFinite { return d }
        if let i = v as? Int { return Double(i) }
        return nil
    }

    static func resolve(_ raw: Any?) -> Resolved? {
        guard let o = raw as? [String: Any] else { return nil }
        var kept: [(String, Double?)] = []
        for s in (o["stops"] as? [Any]) ?? [] {
            guard let r = s as? [String: Any],
                  let c = (r["color"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !c.isEmpty else { continue }
            let p = number(r["position"]).map { min(1, max(0, $0 > 1 ? $0 / 100 : $0)) }
            kept.append((c, p))
        }
        guard kept.count >= 2 else { return nil }
        let a = number(o["angle"]) ?? 90
        let angle = (a.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        let n = Double(kept.count - 1)
        return Resolved(angle: angle, stops: kept.enumerated().map { i, k in (k.0, k.1 ?? Double(i) / n) })
    }

    /// Start and end in the text's unit box: start = (0.5 − dx/2, 0.5 − dy/2), dx = sin, dy = −cos.
    static func points(_ angle: Double) -> (start: UnitPoint, end: UnitPoint) {
        let r = angle * .pi / 180
        let dx = sin(r), dy = -cos(r)
        return (UnitPoint(x: 0.5 - dx / 2, y: 0.5 - dy / 2), UnitPoint(x: 0.5 + dx / 2, y: 0.5 + dy / 2))
    }

    static func linear(_ g: Resolved) -> LinearGradient {
        let p = points(g.angle)
        return LinearGradient(stops: g.stops.map { Gradient.Stop(color: Color(hex: $0.color), location: CGFloat($0.position)) },
                              startPoint: p.start, endPoint: p.end)
    }
}

/// Fills text with `style.text_gradient` when it resolves, else with the flat `fallback` colour (today's path).
struct TextGradientFill: ViewModifier {
    let gradient: TextGradient.Resolved?
    let fallback: Color

    @ViewBuilder
    func body(content: Content) -> some View {
        if let gradient {
            content.foregroundStyle(TextGradient.linear(gradient))
        } else {
            content.foregroundColor(fallback)
        }
    }
}
