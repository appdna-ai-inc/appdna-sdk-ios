import SwiftUI

/// the ruler-style value picker (`input_slider` with `field_config.slider_style: "ruler"`): a large selected value
/// over a tick ruler that slides under a fixed centre marker ("72 kg", "170 cm").
///
/// The arithmetic is shared with Android (`RulerSlider` in `RulerSlider.kt`) and the console preview
/// (`src/lib/ui/ruler-slider.ts`), pinned by the fixture `dto_parsing/ruler_slider_model`: a drag of `dx` points moves
/// the value by `-dx / pointsPerStep` steps (dragging left increases it, as the ruler moves under the marker), snapped
/// to `min + k·step` and clamped to `min…max`; a major, labelled tick falls every `majorEvery` steps from `min`.
enum RulerSlider {
    static let pointsPerStep: Double = 12
    static let majorEvery = 10
    static let height: CGFloat = 64

    static func isRuler(_ block: ContentBlock) -> Bool {
        (block.field_config?["slider_style"]?.value as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "ruler"
    }

    /// `value` snapped to `min + k·step` and clamped.
    static func snap(_ value: Double, min lo: Double, max hi: Double, step: Double) -> Double {
        let s = step > 0 ? step : 1
        let k = ((value - lo) / s).rounded()
        return Swift.max(lo, Swift.min(hi, lo + k * s))
    }

    /// The value after a drag of `dx` points that started at `start`.
    static func value(start: Double, dragX dx: Double, min lo: Double, max hi: Double, step: Double) -> Double {
        let s = step > 0 ? step : 1
        return snap(start - dx / pointsPerStep * s, min: lo, max: hi, step: s)
    }

    /// The major-tick values within `halfWidth` points either side of `value`, in order.
    static func majorTicks(value: Double, min lo: Double, max hi: Double, step: Double, halfWidth: Double) -> [Double] {
        let s = step > 0 ? step : 1
        // Typed sub-expressions and a plain loop: the chained filter/map/filter form exceeded Xcode 16.4's
        // type-checker time limit ("unable to type-check this expression in reasonable time").
        let reach: Double = halfWidth / pointsPerStep * s
        let firstK: Double = ((value - reach - lo) / s).rounded(.up)
        let lastK: Double = ((value + reach - lo) / s).rounded(.down)
        let first = Int(firstK)
        let last = Int(lastK)
        guard first <= last else { return [] }
        let ceiling: Double = hi + s / 1000
        var ticks: [Double] = []
        for k in first...last where k >= 0 && k % majorEvery == 0 {
            let v: Double = lo + Double(k) * s
            if v <= ceiling { ticks.append(v) }
        }
        return ticks
    }

    /// A tick label: whole numbers without a decimal point, else one decimal (as the slider's value label).
    static func label(_ v: Double, step: Double) -> String {
        (step > 0 && step.truncatingRemainder(dividingBy: 1) != 0) ? String(format: "%.1f", v) : "\(Int((v + 0.5).rounded(.down)))"
    }
}

/// The ruler body. `value` is the slider's own state, so persistence, defaults and VoiceOver are the slider's.
struct RulerSliderBody: View {
    @Binding var value: Double
    let minVal: Double
    let maxVal: Double
    let step: Double
    let unit: String
    let accent: Color
    let tickColor: Color
    let label: AnyView
    var onStep: () -> Void = {}

    @State private var dragStart: Double? = nil

    var body: some View {
        VStack(spacing: 8) {
            label.frame(maxWidth: .infinity, alignment: .leading)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(RulerSlider.label(value, step: step))
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .foregroundColor(accent)
                    .monospacedDigit()
                if !unit.isEmpty {
                    Text(unit.trimmingCharacters(in: .whitespaces))
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(tickColor)
                }
            }
            .accessibilityIdentifier("ruler.value")
            GeometryReader { geo in
                let w = geo.size.width
                Canvas { ctx, size in
                    let mid = size.width / 2
                    let s = step > 0 ? step : 1
                    let span = Int((Double(mid) / RulerSlider.pointsPerStep).rounded(.up)) + 1
                    let centreK = (value - minVal) / s
                    for k in (Int(centreK.rounded()) - span)...(Int(centreK.rounded()) + span) {
                        let v = minVal + Double(k) * s
                        guard k >= 0, v <= maxVal + s / 1000 else { continue }
                        let x = mid + CGFloat((Double(k) - centreK) * RulerSlider.pointsPerStep)
                        let major = k % RulerSlider.majorEvery == 0
                        let half = k % (RulerSlider.majorEvery / 2) == 0
                        let h: CGFloat = major ? 30 : (half ? 22 : 14)
                        var p = Path()
                        p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: h))
                        ctx.stroke(p, with: .color(tickColor.opacity(major ? 0.9 : 0.45)), lineWidth: major ? 2 : 1)
                        if major {
                            ctx.draw(Text(RulerSlider.label(v, step: s)).font(.system(size: 12, weight: .medium)).foregroundColor(tickColor),
                                     at: CGPoint(x: x, y: h + 12))
                        }
                    }
                    var marker = Path()
                    marker.addRoundedRect(in: CGRect(x: mid - 1.5, y: 0, width: 3, height: 40), cornerSize: CGSize(width: 1.5, height: 1.5))
                    ctx.fill(marker, with: .color(accent))
                }
                .frame(width: w, height: RulerSlider.height)
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.18),
                                             .init(color: .black, location: 0.82), .init(color: .clear, location: 1)],
                                     startPoint: .leading, endPoint: .trailing))
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { g in
                            let start = dragStart ?? value
                            if dragStart == nil { dragStart = value }
                            let next = RulerSlider.value(start: start, dragX: Double(g.translation.width), min: minVal, max: maxVal, step: step)
                            if next != value { value = next; onStep() }
                        }
                        .onEnded { _ in dragStart = nil }
                )
            }
            .frame(height: RulerSlider.height)
            .accessibilityIdentifier("ruler.track")
            .accessibilityRepresentation {
                Slider(value: $value, in: minVal...maxVal, step: step > 0 ? step : 1)
            }
        }
    }
}
