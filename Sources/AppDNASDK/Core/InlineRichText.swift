import SwiftUI

/// Inline rich text in a paywall, message or survey string: the same markup the `rich_text` block draws
/// (`MarkdownText`) — `**bold**`, `*italic*`, `++underline++`, `~~strike~~`, `[word](color:HEX)` for a
/// run in its own colour and `[label](https://…)` for a tappable link.
///
/// Only a string that CONTAINS such markup goes through the parser, so every existing title, body or
/// question — whatever stray `*`, `_` or brackets it holds — draws exactly as before. Pinned, with the
/// Android `InlineRichText`, by the shared `inline_rich_text` fixture.
public enum InlineRichText {
    private static let triggers: [String] = [
        // A valid colour run (6 or 8 hex digits).
        #"\[[^\]\n]+\]\(color:(?:[0-9A-Fa-f]{6}|[0-9A-Fa-f]{8})\)"#,
        // A link to an http(s) / mailto / tel target.
        #"\[[^\]\n]+\]\((?:https?://|mailto:|tel:)[^)\s]+\)"#,
        // **bold**, with no space just inside the markers.
        #"\*\*[^\s*](?:[^*\n]*[^\s*])?\*\*"#,
        // *italic*, not part of ** and with no space just inside: "5 * 3" is not italic.
        #"(?<![*\w])\*[^\s*](?:[^*\n]*[^\s*])?\*(?![*\w])"#,
        // ++underline++ and ~~strike~~.
        #"\+\+[^\s+](?:[^+\n]*[^\s+])?\+\+"#,
        #"~~[^\s~](?:[^~\n]*[^\s~])?~~"#,
    ]

    /// Whether the string carries inline markup the renderer draws (and so goes through the parser).
    public static func has(_ text: String) -> Bool {
        triggers.contains { text.range(of: $0, options: [.regularExpression, .caseInsensitive]) != nil }
    }

    /// The markup as drawn: runs carry their own colour / weight / link; the caller's `.font` and
    /// `.foregroundColor` style every other run.
    public static func attributed(_ text: String, linkColor: Color, linkUnderline: Bool = true) -> AttributedString {
        MarkdownText.attributed(text, linkColor: linkColor, textColor: nil, underlineMarkers: true, linkUnderline: linkUnderline)
    }

    /// The plain characters a reader sees (markers removed), for a string with markup; else the string.
    public static func plain(_ text: String) -> String {
        guard has(text) else { return text }
        return String(attributed(text, linkColor: .accentColor).characters)
    }

    /// A `Text` drawing the string: parsed when it carries markup, verbatim otherwise.
    public static func text(_ text: String, linkColor: Color? = nil) -> Text {
        guard has(text) else { return Text(text) }
        return Text(attributed(text, linkColor: linkColor ?? defaultLinkColor))
    }

    /// The brand accent, else indigo — the same default a heading's links take.
    static var defaultLinkColor: Color { Color(hex: AppDNA.brandAccentHex ?? "#6366F1") }
}
