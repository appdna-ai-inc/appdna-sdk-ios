import SwiftUI
import UIKit

/**
 Text whose lines sit exactly `pitch` points apart, including a pitch TIGHTER than the font's natural line.

 SwiftUI's `Text` can only add space between lines (`.lineSpacing`), so a display title authored at, say, 1.03 x its
 size drew at the font's natural ~1.19 there, while the console and Android drew it at 1.03. This draws the same
 string through a non-editable, non-scrolling `UITextView` with a paragraph style whose line height is fixed at the
 pitch, sized to the width SwiftUI proposes (`sizeThatFits`, iOS 16) so it wraps and grows like the `Text` it replaces.

 Glyphs are centred in each line the way CSS centres them (half the difference above, half below): TextKit sets a
 short line's glyphs on its bottom, so the baseline is lowered by half of what the line lost. The view does not clip,
 so the tops of the first line's tallest glyphs may draw above its frame, exactly as they do on the console.

 Used only where `LineHeightPitch.isBelowNatural` (paywall header titles); everything else stays on `Text`.
 */
struct ExactLineHeightText: UIViewRepresentable {
    let text: NSAttributedString
    let font: UIFont
    let color: UIColor
    let pitch: CGFloat
    /// "left" | "center" | "right" (as `TextStyleConfig.alignment` spells it); anything else is leading.
    let alignment: String?
    let kern: CGFloat?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.isEditable = false
        view.isScrollEnabled = false
        view.isSelectable = true
        view.backgroundColor = .clear
        view.clipsToBounds = false
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.textContainer.lineBreakMode = .byWordWrapping
        view.linkTextAttributes = [:]
        view.delegate = context.coordinator
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.openURL = context.environment.openURL
        view.attributedText = Self.styled(text, font: font, color: color, pitch: pitch, alignment: alignment, kern: kern)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        // No width proposed: the text's own one-line size (what a balanced wrap measures first).
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? .greatestFiniteMagnitude
        let fitted = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width == .greatestFiniteMagnitude ? ceil(fitted.width) : width, height: ceil(fitted.height))
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var openURL: OpenURLAction?

        @available(iOS 17.0, *)
        func textView(_ textView: UITextView, primaryActionFor textItem: UITextItem, defaultAction: UIAction) -> UIAction? {
            guard case .link(let url) = textItem.content else { return defaultAction }
            return UIAction { [weak self] _ in self?.openURL?(url) }
        }

        func textView(_ textView: UITextView, shouldInteractWith URL: URL, in characterRange: NSRange,
                      interaction: UITextItemInteraction) -> Bool {
            openURL?(URL)
            return false
        }
    }

    /// How far the baseline is lowered so the glyphs sit centred in a line `pitch` tall, as CSS centres them.
    static func baselineShift(font: UIFont, pitch: CGFloat) -> CGFloat {
        -max(0, font.lineHeight - pitch) / 2
    }

    /// The attributed string as drawn: every line exactly `pitch` tall, the base font and colour where a run sets neither.
    static func styled(_ text: NSAttributedString, font: UIFont, color: UIColor, pitch: CGFloat,
                       alignment: String?, kern: CGFloat?) -> NSAttributedString {
        let out = NSMutableAttributedString(attributedString: text)
        let whole = NSRange(location: 0, length: out.length)
        let para = NSMutableParagraphStyle()
        switch alignment {
        case "center": para.alignment = .center
        case "right": para.alignment = .right
        default: para.alignment = .natural
        }
        para.lineBreakMode = .byWordWrapping
        para.minimumLineHeight = pitch
        para.maximumLineHeight = pitch
        out.addAttribute(.paragraphStyle, value: para, range: whole)
        out.addAttribute(.baselineOffset, value: baselineShift(font: font, pitch: pitch), range: whole)
        if let kern, kern != 0 { out.addAttribute(.kern, value: kern, range: whole) }
        out.enumerateAttribute(.foregroundColor, in: whole) { value, range, _ in
            if value == nil { out.addAttribute(.foregroundColor, value: color, range: range) }
        }
        out.enumerateAttribute(.font, in: whole) { value, range, _ in
            if value == nil { out.addAttribute(.font, value: font, range: range) }
        }
        return out
    }
}
