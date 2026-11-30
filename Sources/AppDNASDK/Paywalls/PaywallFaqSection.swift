import SwiftUI

/// #2433 — the paywall `faq` section: an optional title over question rows that expand to their answer (an FAQ
/// accordion). Tapping a question toggles it; several can be open at once; `expand_first` opens the first on appear.
/// Rows are separated by hairlines. The question draws in `question_color` (default: the ink that reads on the page),
/// the answer in `answer_color` (default: the question colour at 70%). Android: `PaywallFaqSection` in
/// PaywallActivity.kt; console: `PaywallPreview` `case 'faq'`. Pinned by `dto_parsing/paywall_faq_section`.
struct PaywallFaqSection: View {
    let title: String?
    let items: [(String, String)]
    let expandFirst: Bool
    let questionColor: Color
    let answerColor: Color?
    let dividerColor: Color?

    /// The rows to draw: each item's trimmed question and its answer; an item with no question is dropped.
    static func items(_ data: PaywallSectionData?) -> [(String, String)] {
        (data?.faqItems ?? []).compactMap { item in
            guard let q = item.question?.trimmingCharacters(in: .whitespacesAndNewlines), !q.isEmpty else { return nil }
            return (q, item.answer ?? "")
        }
    }

    @State private var open: Set<Int> = []
    @State private var seeded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title, !title.isEmpty {
                Text(title)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(questionColor)
                    .padding(.bottom, 8)
            }
            ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                let isOpen = open.contains(i)
                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            if isOpen { open.remove(i) } else { open.insert(i) }
                        }
                    } label: {
                        HStack(alignment: .center, spacing: 12) {
                            Text(item.0)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(questionColor)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(questionColor.opacity(0.6))
                                .rotationEffect(.degrees(isOpen ? 180 : 0))
                                .accessibilityHidden(true)
                        }
                        .padding(.vertical, 14)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("paywall.faq.\(i)")
                    .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
                    if isOpen, !item.1.isEmpty {
                        Text(item.1)
                            .font(.system(size: 15))
                            .foregroundColor(answerColor ?? questionColor.opacity(0.7))
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.bottom, 14)
                            .transition(.opacity)
                    }
                    if i < items.count - 1 {
                        Rectangle().fill(dividerColor ?? questionColor.opacity(0.12)).frame(height: 1)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            if !seeded { seeded = true; if expandFirst, !items.isEmpty { open = [0] } }
        }
    }
}
