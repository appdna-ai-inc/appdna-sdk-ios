import Foundation
import SwiftUI

/// Inline `[label](url)` links in paywall **legal** text.
///
/// This lived as a `private func` on `PaywallRenderer`, so the OTHER legal renderer —
/// `LegalSectionView` in `Screens/Sections/PaywallSectionWrapperImpl.swift`, used when a paywall
/// section is embedded in a Screen module — could not reach it and rendered a plain `Text` instead.
/// A legal line reading "see our [Terms](https://…)" therefore showed the literal brackets on that
/// path while working on the other, and the console could neither author nor preview it.
///
/// Both iOS renderers now call this one function. Android has the mirror of exactly the same split
/// (`PaywallActivity` parsed links, `ModuleSectionWrappers` did not), fixed the same way.
///
/// `linkUnderline` false (a legal section's `link_underline: false`) draws the links with no underline: the
/// rich-text path drops the underline it draws. The links-only path below sets no underline on a link run either way
/// (whether SwiftUI underlines a `.link` run there when unset is an open question).
func legalMarkdownLinks(_ text: String, linkColor: Color? = nil, linkUnderline: Bool = true) -> AttributedString {
    // Emphasis (`**bold**`, `*italic*`, `++underline++`, `~~strike~~`, a colour run) goes through the inline rich
    // text every other paywall string uses, links included; a line with links alone keeps the parser below, which
    // also takes a link target that is not http(s). Mirrors Android `buildAnnotatedStringWithLinks` and the console.
    if legalHasEmphasis(text) {
        return InlineRichText.attributed(text, linkColor: linkColor ?? InlineRichText.defaultLinkColor, linkUnderline: linkUnderline)
    }
    let fallback = AttributedString(text)
    // Simple markdown link parser: [label](url)
    let pattern = "\\[([^\\]]+)\\]\\(([^)]+)\\)"
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return fallback }
    var attrStr = AttributedString()
    var remaining = text
    while let match = regex.firstMatch(in: remaining, range: NSRange(remaining.startIndex..., in: remaining)) {
        guard let labelRange = Range(match.range(at: 1), in: remaining),
              let urlRange = Range(match.range(at: 2), in: remaining),
              let fullRange = Range(match.range, in: remaining) else { break }
        // Text before the match
        attrStr.append(AttributedString(String(remaining[remaining.startIndex..<fullRange.lowerBound])))
        // The link itself
        var linkAttr = AttributedString(String(remaining[labelRange]))
        if let url = URL(string: String(remaining[urlRange])) {
            linkAttr.link = url
        }
        // A plain-link line underlines its links unless `link_underline: false` says not to, as the emphasis path
        // above, Android and the console do (SwiftUI draws a `.link` run without an underline of its own).
        if linkUnderline { linkAttr.underlineStyle = .single }
        attrStr.append(linkAttr)
        remaining = String(remaining[fullRange.upperBound...])
    }
    if !remaining.isEmpty {
        attrStr.append(AttributedString(remaining))
    }
    return attrStr.characters.isEmpty ? fallback : attrStr
}

/// Whether legal text carries inline emphasis beyond plain links (which the legal parser has always drawn).
func legalHasEmphasis(_ text: String) -> Bool {
    let withoutLinks = text.replacingOccurrences(
        of: #"\[([^\]\n]+)\]\((?:https?://|mailto:|tel:)[^)\s]+\)"#, with: "$1", options: [.regularExpression, .caseInsensitive])
    return InlineRichText.has(withoutLinks)
}
