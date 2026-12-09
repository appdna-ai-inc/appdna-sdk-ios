import SwiftUI

/// A button INSIDE an `input_text` field at its trailing edge ("Submit" in a code field). `field_config.trailing_button`:
/// `{ text, action, bg_color, text_color }` — `action` "next" (default) advances the step, "submit" confirms the field
/// (closes the keyboard) and stays. Enabled only while the field holds non-blank text; disabled draws at 35% opacity.
/// Android `InputTrailingButton` and console `src/lib/input-trailing-button.ts` are the same rules, pinned by
/// `dto_parsing/input_trailing_button`.
enum InputTrailingButton {
    static let defaultBg = "#111827"
    static let defaultText = "#FFFFFF"
    static let disabledOpacity = 0.35

    struct Config: Equatable {
        let text: String
        let action: String
        let bgHex: String
        let textHex: String
    }

    private static func string(_ v: Any?) -> String? {
        guard let s = (v as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        return s
    }

    static func resolve(_ fc: [String: Any]?) -> Config? {
        guard let o = fc?["trailing_button"] as? [String: Any], let text = string(o["text"]) else { return nil }
        return Config(text: text,
                      action: (o["action"] as? String) == "submit" ? "submit" : "next",
                      bgHex: string(o["bg_color"]) ?? defaultBg,
                      textHex: string(o["text_color"]) ?? defaultText)
    }

    static func enabled(_ value: String) -> Bool { !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

/// The capsule drawn inside the field: 15pt semibold, 16 × 8 padding.
struct InputTrailingButtonView: View {
    let config: InputTrailingButton.Config
    let enabled: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: { if enabled { onTap() } }) {
            Text(config.text)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(Color(hex: config.textHex))
                .lineLimit(1)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Capsule().fill(Color(hex: config.bgHex)))
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : InputTrailingButton.disabledOpacity)
        .disabled(!enabled)
        .accessibilityIdentifier("input.trailing_button")
    }
}
