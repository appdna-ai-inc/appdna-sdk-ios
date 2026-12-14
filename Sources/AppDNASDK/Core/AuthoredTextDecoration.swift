import SwiftUI

/**
 A text style's `text_decoration`: `underline` and / or `line-through` (`strikethrough` too), space or comma separated, in any
 case; anything else draws none. One rule on every surface that takes a text style (onboarding, paywalls, surveys, message
 blocks), as the console's text style panel draws it. Android `StyleEngine.textDecoration`; fixture
 `dto_parsing/authored_text_decoration`.
 */
struct AuthoredTextDecoration: Equatable {
    let underline: Bool
    let strike: Bool

    static func resolve(_ raw: String?) -> AuthoredTextDecoration? {
        let separators = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ","))
        let words: [String] = (raw ?? "").lowercased().components(separatedBy: separators).filter { !$0.isEmpty }
        let underline: Bool = words.contains("underline")
        let strike: Bool = words.contains("line-through") || words.contains("strikethrough")
        guard underline || strike else { return nil }
        return AuthoredTextDecoration(underline: underline, strike: strike)
    }

    /// `text` with the style's decoration over all of it: the UIKit-drawn (justified) text takes the key as a SwiftUI one does.
    static func decorate(_ text: NSAttributedString, _ raw: String?) -> NSAttributedString {
        guard let look = resolve(raw), text.length > 0 else { return text }
        let out = NSMutableAttributedString(attributedString: text)
        out.addAttributes(look.attributes, range: NSRange(location: 0, length: out.length))
        return out
    }

    /// The same decoration for text drawn through UIKit.
    var attributes: [NSAttributedString.Key: Any] {
        var a: [NSAttributedString.Key: Any] = [:]
        if underline { a[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        if strike { a[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        return a
    }
}

/// Draws the decoration on a view's text. iOS 15's SwiftUI cannot decorate a view's text: it draws it plain.
struct DrawsTextDecoration: ViewModifier {
    let look: AuthoredTextDecoration

    func body(content: Content) -> some View {
        if #available(iOS 16.0, *) {
            content.underline(look.underline).strikethrough(look.strike)
        } else {
            content
        }
    }
}
