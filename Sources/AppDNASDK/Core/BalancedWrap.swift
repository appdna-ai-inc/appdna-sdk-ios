import SwiftUI

/// The opt-in `text_wrap` key, one rule for every surface that reads it: the paywall header (`config.text_wrap`), the
/// onboarding `heading` block, a survey's question titles (`theme.text_wrap`) and an in-app message's title
/// (`content.text_wrap`). `balance` (trimmed, any case) wraps balanced; anything else, or nothing, is the platform's
/// greedy wrap. Android `TextWrap` and the console `textWrap` (src/lib/ui/text-wrap.ts) answer the same.
enum TextWrap {
    static func resolve(_ raw: String?) -> String {
        raw?.trimmingCharacters(in: .whitespaces).lowercased() == "balance" ? "balance" : "greedy"
    }

    static func isBalanced(_ raw: String?) -> Bool { resolve(raw) == "balance" }
}

/// A title wraps BALANCED: the narrowest width that keeps the same number of lines, so a two-line
/// title does not leave one word alone on its second line. Android (`LineBreak.Heading`) and the console
/// (`text-wrap: balance`) same. A single line is left at its own width.
struct BalancedWrap: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let sub = subviews.first else { return .zero }
        guard let w = proposal.width, w.isFinite, w > 0 else { return sub.sizeThatFits(proposal) }
        return CGSize(width: BalancedWrap.width(sub, available: w), height: sub.sizeThatFits(ProposedViewSize(width: w, height: nil)).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let sub = subviews.first else { return }
        sub.place(at: CGPoint(x: bounds.midX, y: bounds.minY), anchor: .top, proposal: ProposedViewSize(width: bounds.width, height: nil))
    }

    /// The narrowest width (to half a point) at which the text is no taller than at the full width.
    static func width(_ sub: LayoutSubview, available w: CGFloat) -> CGFloat {
        let full = sub.sizeThatFits(ProposedViewSize(width: w, height: nil))
        let oneLine = sub.sizeThatFits(ProposedViewSize(width: nil, height: nil))
        if oneLine.width <= w { return full.width }
        var lo = w / 2, hi = w
        while hi - lo > 0.5 {
            let mid = (lo + hi) / 2
            if sub.sizeThatFits(ProposedViewSize(width: mid, height: nil)).height <= full.height + 0.5 { hi = mid } else { lo = mid }
        }
        return hi
    }
}

extension View {
    /// Wrap this text balanced (`BalancedWrap`) when `on`; otherwise leave it as it is.
    @ViewBuilder func balancedWrap(_ on: Bool) -> some View {
        if on { BalancedWrap { self } } else { self }
    }
}
