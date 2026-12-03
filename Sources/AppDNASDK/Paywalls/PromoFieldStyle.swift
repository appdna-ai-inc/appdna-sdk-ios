import SwiftUI

/**
 the promo-code section's look (`promo_input`): its text field and its Apply button.

 The field painted a fixed `#F9FAFB` and took its text ink from the PAGE (`readable(on: pageBackgroundHex)`), so on a
 dark page — every self-painted paywall in dark appearance since it drew light text on a near-white box. The
 button's label had the same flaw over the accent fill. Each ink is now read off its OWN fill.

 The colours, radius, border and font sizes come from the keys the console's Input / Button Styling already wrote and
 no SDK read (`input_bg_color`, `input_text_color`, `border_radius`, `button_bg`, `button_text_color`,
 `input_font_size`, `button_font_size`, `button_font_weight`), plus the design system's `input_border_color`,
 `input_placeholder_color` and `input_border_width`. Dark through `config.dark` (merged by `PaywallDarkVariant`). Unset
 = the look it always had: a `#F9FAFB` field, the accent button, radius 8, no border.

 Android: `PromoFieldStyle.kt`. Console preview: `promoFieldStyle` (PaywallPreview). Shared fixture
 `dto_parsing/paywall_promo_field_style`.
 */
struct PromoFieldStyle: Equatable {
    static let defaultFill = "#F9FAFB"
    static let defaultRadius: CGFloat = 8

    let fill: String
    let ink: String
    /// nil = the field ink at 50% (drawn by the renderer).
    let placeholder: String?
    /// nil = no border.
    let border: String?
    let borderWidth: CGFloat
    let radius: CGFloat
    let buttonFill: String
    let buttonInk: String
    /// nil = the platform default size (`.subheadline`).
    let inputFontSize: CGFloat?
    let buttonFontSize: CGFloat?
    /// normal | medium | semibold | bold; nil = semibold.
    let buttonFontWeight: String?

    static func resolve(_ data: PaywallSectionData?, brandAccent: String? = AppDNA.brandAccentHex) -> PromoFieldStyle {
        func set(_ s: String?) -> String? { s.flatMap { $0.isEmpty ? nil : $0 } }
        let fill = set(data?.inputBgColor) ?? defaultFill
        let border = set(data?.inputBorderColor)
        let buttonFill = set(data?.buttonBg) ?? set(data?.accentColor) ?? brandAccent ?? "#6366F1"
        return PromoFieldStyle(
            fill: fill,
            ink: set(data?.inputTextColor) ?? PaywallTextDefaults.readableHex(on: fill),
            placeholder: set(data?.inputPlaceholderColor),
            border: border,
            borderWidth: border == nil ? 0 : max(0, data?.inputBorderWidth ?? 1),
            radius: max(0, data?.borderRadius ?? defaultRadius),
            buttonFill: buttonFill,
            buttonInk: set(data?.buttonTextColor) ?? PaywallTextDefaults.readableHex(on: buttonFill),
            inputFontSize: data?.inputFontSize.flatMap { $0 > 0 ? $0 : nil },
            buttonFontSize: data?.buttonFontSize.flatMap { $0 > 0 ? $0 : nil },
            buttonFontWeight: set(data?.buttonFontWeight)
        )
    }
}
