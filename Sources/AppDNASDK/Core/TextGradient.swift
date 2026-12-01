import SwiftUI

/// A heading / text block filled with a linear gradient: `style.text_gradient = { type, angle, stops: [{ color,
/// position }] }`. At least two stops with a colour, else the flat colour (today's look). The angle follows the
/// background-gradient convention (0 = bottom → top, 90 = left → right, default 90) and the gradient spans the
/// text's own bounds. Android `TextGradient` and console `src/lib/text-gradient.ts` are the same rules, pinned by
/// `dto_parsing/text_gradient`.
enum TextGradient {
    struct Resolved: Equatable {
        let angle: Double
        let stops: [(color: String, position: Double, opacity: Double)]
        static func == (a: Resolved, b: Resolved) -> Bool {
            a.angle == b.angle && a.stops.map(\.color) == b.stops.map(\.color) && a.stops.map(\.position) == b.stops.map(\.position)
                && a.stops.map(\.opacity) == b.stops.map(\.opacity)
        }
    }

    private static func number(_ v: Any?) -> Double? {
        if v is Bool { return nil }
        if let d = v as? Double, d.isFinite { return d }
        if let i = v as? Int { return Double(i) }
        return nil
    }

    /// `direction` words used when there is no numeric `angle`.
    static let directionAngle: [String: Double] = ["to_top": 0, "to_right": 90, "to_bottom": 180, "to_left": 270]

    /// `defaultAngle` is 90 for a text fill, 180 (top → bottom) for an `overlay_gradient` scrim. Each stop may carry
    /// `opacity` 0–1 (default 1), multiplying its colour's own alpha.
    static func resolve(_ raw: Any?, defaultAngle: Double = 90) -> Resolved? {
        guard let o = raw as? [String: Any] else { return nil }
        var kept: [(String, Double?, Double)] = []
        for s in (o["stops"] as? [Any]) ?? [] {
            guard let r = s as? [String: Any],
                  let c = (r["color"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !c.isEmpty else { continue }
            let p = number(r["position"]).map { min(1, max(0, $0 > 1 ? $0 / 100 : $0)) }
            let op = number(r["opacity"]).map { min(1, max(0, $0)) } ?? 1
            kept.append((c, p, op))
        }
        guard kept.count >= 2 else { return nil }
        let a = number(o["angle"]) ?? (o["direction"] as? String).flatMap { directionAngle[$0] } ?? defaultAngle
        let angle = (a.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        let n = Double(kept.count - 1)
        return Resolved(angle: angle, stops: kept.enumerated().map { i, k in (k.0, k.1 ?? Double(i) / n, k.2) })
    }

    /// Start and end in the text's unit box: start = (0.5 − dx/2, 0.5 − dy/2), dx = sin, dy = −cos.
    static func points(_ angle: Double) -> (start: UnitPoint, end: UnitPoint) {
        let r = angle * .pi / 180
        let dx = sin(r), dy = -cos(r)
        return (UnitPoint(x: 0.5 - dx / 2, y: 0.5 - dy / 2), UnitPoint(x: 0.5 + dx / 2, y: 0.5 + dy / 2))
    }

    static func linear(_ g: Resolved) -> LinearGradient {
        let p = points(g.angle)
        return LinearGradient(stops: g.stops.map { Gradient.Stop(color: Color(hex: $0.color).opacity($0.opacity), location: CGFloat($0.position)) },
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

/// flows10 #2600 — the scrim over an image block (`field_config.overlay_gradient`) and over a step's photo background
/// (`background.overlay_gradient`): the same gradient shape, default top → bottom, drawn over the photo and under the
/// content. Absent or unusable (< 2 stops) = no scrim, today's look.
struct OverlayGradientScrim: View {
    let raw: Any?

    var body: some View {
        if let g = TextGradient.resolve(raw, defaultAngle: 180) {
            TextGradient.linear(g).allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}
