import SwiftUI

/// A message's `content_blocks`, drawn by the same renderer onboarding steps and screens use. A block button's
/// action maps onto the message: `next` / `continue` runs the message's primary action (its CTA), `dismiss` /
/// `skip` / `close` closes it, `link` opens its URL in the in-app browser (scheme-checked) and keeps the message
/// open; any other action does nothing here.
struct MessageBlocksView: View {
    let blocks: [ContentBlock]
    let onCTATap: () -> Void
    let onDismiss: () -> Void
    @State private var toggleValues: [String: Bool] = [:]
    @State private var inputValues: [String: Any] = [:]

    var body: some View {
        ContentBlockRendererView(
            blocks: blocks,
            onAction: { action, value in Self.route(action, value, onCTATap: onCTATap, onDismiss: onDismiss) },
            toggleValues: $toggleValues,
            inputValues: $inputValues
        )
    }

    /// What a block action does inside a message (shared with the render tests).
    static func route(_ action: String, _ value: String?, onCTATap: () -> Void, onDismiss: () -> Void) {
        switch MessageBlockAction.resolve(action) {
        case .primary: onCTATap()
        case .dismiss: onDismiss()
        case .link:
            if let url = value.flatMap({ URLSafety.sanitized($0) }) {
                DispatchQueue.main.async { InAppBrowser.present(url: url, source: "in_app_message") }
            }
        case .ignored: break
        }
    }
}

/// How a block action resolves inside a message. Pinned by the shared `message_content_blocks` fixture.
public enum MessageBlockAction: String {
    case primary, dismiss, link, ignored
    public static func resolve(_ action: String) -> MessageBlockAction {
        switch action {
        case "next", "continue": return .primary
        case "dismiss", "skip", "close": return .dismiss
        case "link", "open_url": return .link
        default: return .ignored
        }
    }
}
