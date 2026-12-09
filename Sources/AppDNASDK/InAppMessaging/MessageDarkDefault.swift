import Foundation

/// What an in-app message draws in dark appearance for a colour it has no `dark` value for: a colour that already works
/// on a dark surface is kept, and one that does not gets the dark default, so a light message never shows as a white
/// card on a dark phone.
///
/// - background: a light one (or none: a light message draws white) becomes `surface` (#1C1C1E);
/// - text: kept where it reads 4.5:1 on that background, else the readable ink on it;
/// - button: kept unless it would vanish into the background (under 1.5:1), then #F5F5F7;
/// - button label: kept where it reads 3:1 on the button, else the readable ink on the button.
///
/// A colour left unset that still reads stays unset (the views' own fallback draws it). Held identical to Android
/// (`MessageDarkDefault.kt`) and the console preview by the shared fixture `dto_parsing/design_system_dark_pairs`.
enum MessageDarkDefault {
    static let surface = "#1C1C1E"
    static let darkInk = "#F5F5F7"
    static let lightInk = "#111111"
    static let fallbackBackground = "#FFFFFF"
    static let fallbackText = "#111827"
    static let fallbackButton = "#6366F1"
    static let fallbackButtonText = "#FFFFFF"

    struct Colours: Equatable {
        var background: String?
        var text: String?
        var button: String?
        var buttonText: String?
    }

    /// `light` = the message's light colours; `dark` = its own dark values (each nil when unset).
    static func resolve(light: Colours, dark: Colours) -> Colours {
        let lightBg = valid(light.background) ?? fallbackBackground
        let bg = valid(dark.background) ?? (readableInk(on: lightBg) == lightInk ? surface : light.background)
        let drawnBg = bg ?? fallbackBackground
        let text = valid(dark.text)
            ?? (contrast(valid(light.text) ?? fallbackText, drawnBg) >= 4.5 ? light.text : readableInk(on: drawnBg))
        let button = valid(dark.button)
            ?? (contrast(valid(light.button) ?? fallbackButton, drawnBg) < 1.5 ? darkInk : light.button)
        let drawnButton = button ?? fallbackButton
        let label = valid(dark.buttonText)
            ?? (contrast(valid(light.buttonText) ?? fallbackButtonText, drawnButton) >= 3 ? light.buttonText : readableInk(on: drawnButton))
        return Colours(background: bg, text: text, button: button, buttonText: label)
    }

    /// The ink that reads best on `fill`: #111111 or #F5F5F7.
    static func readableInk(on fill: String) -> String {
        contrast(lightInk, fill) >= contrast(darkInk, fill) ? lightInk : darkInk
    }

    private static func valid(_ hex: String?) -> String? {
        guard let h = hex, SurfaceChrome.parse(h) != nil else { return nil }
        return h
    }

    /// WCAG 2 relative luminance (sRGB, 0.03928 knee), as the console's `color.ts`.
    static func luminance(_ hex: String) -> Double {
        guard let c = SurfaceChrome.parse(hex) else { return 1 }
        func ch(_ v: Int) -> Double {
            let s = Double(v) / 255
            return s <= 0.03928 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b)
    }

    static func contrast(_ a: String, _ b: String) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }
}
