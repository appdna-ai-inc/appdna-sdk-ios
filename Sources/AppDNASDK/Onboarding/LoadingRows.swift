import SwiftUI

/// The `animated_loading` "progress_rows" variant: each `loading_items[]` entry is a labelled row with its own
/// percentage and thin bar, and the rows fill ONE AFTER ANOTHER over their own `duration_ms` (default 1000). For the
/// block's overall progress p, row i = clamp((p × total − start_i) / duration_i, 0, 1). Android `LoadingRows` and
/// console `src/lib/loading-rows.ts` are the same arithmetic, pinned by `dto_parsing/loading_progress_rows`.
enum LoadingRows {
    static let barHeight: CGFloat = 4
    static let labelSize: CGFloat = 17
    static let pendingOpacity: Double = 0.5

    static func durations(_ items: [LoadingItemConfig]) -> [Double] {
        items.map { i in i.duration_ms.map(Double.init).flatMap { $0 > 0 ? $0 : nil } ?? 1000 }
    }

    static func fractions(progress: Double, durations: [Double]) -> [Double] {
        let total = durations.reduce(0, +)
        let p = progress.isFinite ? min(1, max(0, progress)) : 0
        let elapsed = p * total
        var start = 0.0
        return durations.map { d in
            let f = min(1, max(0, (elapsed - start) / d))
            start += d
            return f
        }
    }

    static func percent(_ f: Double) -> String { "\(Int((min(1, max(0, f)) * 100 + 1e-9).rounded(.down)))%" }
}

/// The rows, drawn from the block's overall progress (smooth: read every frame from the time since it appeared).
struct LoadingRowsView: View {
    let block: ContentBlock
    let items: [LoadingItemConfig]
    /// 0…1 at a given moment.
    let progressAt: (Date) -> Double
    let progressCol: Color

    var body: some View {
        let fc = block.field_config?.mapValues { $0.value }
        let durations = LoadingRows.durations(items)
        let barH: CGFloat = {
            if let d = fc?["loading_bar_height"] as? Double { return CGFloat(d) }
            if let i = fc?["loading_bar_height"] as? Int { return CGFloat(i) }
            return LoadingRows.barHeight
        }()
        let labelSize: CGFloat = {
            if let d = fc?["loading_item_size"] as? Double { return CGFloat(d) }
            if let i = fc?["loading_item_size"] as? Int { return CGFloat(i) }
            return LoadingRows.labelSize
        }()
        let percentCol = (fc?["percent_color"] as? String).map { Color(hex: $0) } ?? progressCol
        let labelCol = block.text_color.map { Color(hex: $0) } ?? .primary
        let barGradient = TextGradient.resolve(fc?["loading_bar_gradient"])
        TimelineView(.animation) { ctx in
            let fr = LoadingRows.fractions(progress: progressAt(ctx.date), durations: durations)
            VStack(spacing: 16) {
                ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                    let f = i < fr.count ? fr[i] : 0
                    let started = i == 0 || (i - 1 < fr.count && fr[i - 1] >= 1)
                    VStack(spacing: 8) {
                        HStack {
                            Text(item.label ?? "").font(.system(size: labelSize, weight: .medium)).foregroundColor(labelCol)
                            Spacer(minLength: 8)
                            Text(LoadingRows.percent(f)).font(.system(size: labelSize, weight: .semibold)).monospacedDigit()
                                .foregroundColor(percentCol)
                                .accessibilityIdentifier("animated_loading.row_percent")
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.gray.opacity(0.2))
                                if let barGradient {
                                    Capsule().fill(TextGradient.linear(barGradient)).frame(width: geo.size.width * f)
                                } else {
                                    Capsule().fill(progressCol).frame(width: geo.size.width * f)
                                }
                            }
                        }
                        .frame(height: barH)
                    }
                    .opacity(started ? 1 : LoadingRows.pendingOpacity)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
