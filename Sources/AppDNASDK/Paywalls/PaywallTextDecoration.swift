import SwiftUI

private struct DrawsTextDecorationKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True inside a paywall: the only surface that draws a text style's `text_decoration`.
    var drawsTextDecoration: Bool {
        get { self[DrawsTextDecorationKey.self] }
        set { self[DrawsTextDecorationKey.self] = newValue }
    }
}

/// `text_decoration` on a paywall's text. An onboarding or survey text style draws as it did, and so does any text on
/// iOS 15, whose SwiftUI cannot decorate a view's text.
struct PaywallTextDecoration: ViewModifier {
    let strikes: Bool
    @SwiftUI.Environment(\.drawsTextDecoration) private var draws

    func body(content: Content) -> some View {
        if draws, #available(iOS 16.0, *) {
            if strikes { content.strikethrough() } else { content.underline() }
        } else {
            content
        }
    }
}
