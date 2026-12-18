import SwiftUI

/**
 A text colour nobody authored, resolved from the BACKGROUND rather than from the phone.

 A paywall's defaults assumed a background instead of reading one. The unselected plan tile used
 `.primary` and the header title used `.primary` too — system colours, black in light appearance
 and white in dark — while the paywall itself forces no colour scheme. So a paywall authored with a
 dark background, opened on a phone set to light appearance, drew BLACK text on it. Android made
 the opposite assumption in the same places (`MaterialTheme.colorScheme.onSurface` for the header,
 a hard-coded `Color.White` on the tiles), so one published document produced two different screens,
 and on one of them the words were gone.

 The rule here is the server's, so the three agree: try `#111827`, then `#FFFFFF`, take the first
 that passes WCAG AA against the background, and if neither does, take whichever is further away.
 `src/lib/ui/editors/design-controls/readable-text.ts` is the same ladder minus the brand palette,
 which an SDK does not have.

 Driven by the `paywall_default_text_colour` shared fixture on both platforms.
 */
enum PaywallTextDefaults {
    static let dark = "#111827"
    static let light = "#FFFFFF"

    /// The hex a default text colour should take on `background`, or `light` when it cannot parse.
    static func readableHex(on background: String?) -> String {
        guard let bg = background, let bgL = luminance(bg) else { return light }
        let darkRatio = contrast(luminance(dark)!, bgL)
        let lightRatio = contrast(luminance(light)!, bgL)
        if darkRatio >= 4.5 { return dark }
        if lightRatio >= 4.5 { return light }
        return lightRatio >= darkRatio ? light : dark
    }

    /// The same answer as a `Color`, for a renderer to apply directly.
    static func readable(on background: String?) -> Color {
        Color(hex: readableHex(on: background))
    }

    /// An unstyled testimonial card's fill and stroke (hex + alpha). The card's text is `readable(on: page)`, so the
    /// card is a faint tint of that same ink: on a light page dark ink at 3% with a 12% stroke (a near-white card), on
    /// a dark, unknown, image or gradient page white at 8% with a 16% stroke. Derived from the ink, so no colour is
    /// invented here. Shared fixture `dto_parsing/paywall_testimonial_card`.
    static func testimonialCard(on page: String?) -> (fill: String, fillAlpha: Double, border: String, borderAlpha: Double) {
        let ink = readableHex(on: page)
        return ink == dark ? (ink, 0.03, ink, 0.12) : (ink, 0.08, ink, 0.16)
    }

    /// The alpha a DECORATIVE control takes when nobody authored its colour.
    ///
    /// An unselected pager dot and a carousel's inactive indicator are meant to be present without
    /// competing. 30% is the figure `PlanCard.unselectedBorder` settled on, so the two agree.
    static let subtleAlpha: Double = 0.3

    /**
     A decorative control's colour, READ OFF THE PAGE instead of assumed.

     `PaywallHelperViews`' unselected review dot was `Color.white.opacity(0.3)`, which over a WHITE
     page is nothing: a carousel on a light paywall showed one dot and no others, so the reader had
     no way to know how many reviews there were. Android carried the identical constant in three
     places, which is why the fix is the same function on both sides.

     🔴 ON A DARK PAGE THIS IS BYTE-IDENTICAL TO THE OLD CONSTANT. `readable(on:)` returns
     `#FFFFFF` for any page dark enough for white to pass AA, so the result is `Color.white` at the
     same 30% — which is what makes this safe to change at all. A default that moved pixels on
     live paywalls would be worse than the inconsistency it fixes; this one moves pixels only
     where the old value drew nothing.
     */
    static func subtle(on background: String?) -> Color {
        readable(on: background).opacity(subtleAlpha)
    }

    /// A translucent tile over a page: what the eye actually sees, so the text is judged on THAT.
    static func composite(_ foreground: String?, over background: String?, alpha: Double) -> String? {
        guard let fg = foreground, let bg = background,
              let f = channels(fg), let b = channels(bg) else { return background }
        let mix = { (a: Double, c: Double) in a * alpha + c * (1 - alpha) }
        return String(
            format: "#%02X%02X%02X",
            Int((mix(f.0, b.0) * 255).rounded()),
            Int((mix(f.1, b.1) * 255).rounded()),
            Int((mix(f.2, b.2) * 255).rounded()),
        )
    }

    /// Whether `hex` is a colour `composite` can read: 3 hex digits, or 6 or more (the first 6 are the colour).
    static func isHexColour(_ hex: String) -> Bool { channels(hex) != nil }

    // MARK: - WCAG

    /// The WCAG contrast ratio of two hex colours, or nil when either does not parse (`PlanOfferColours`).
    static func contrastRatio(_ a: String, _ b: String) -> Double? {
        guard let x = luminance(a.trimmingCharacters(in: .whitespaces)),
              let y = luminance(b.trimmingCharacters(in: .whitespaces)) else { return nil }
        return contrast(x, y)
    }

    private static func channels(_ hex: String) -> (Double, Double, Double)? {
        var h = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        if h.count == 3 { h = h.map { "\($0)\($0)" }.joined() }
        guard h.count >= 6, let v = UInt32(h.prefix(6), radix: 16) else { return nil }
        return (Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255)
    }

    static func luminance(_ hex: String) -> Double? {
        guard let (r, g, b) = channels(hex) else { return nil }
        let lin = { (c: Double) in c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    private static func contrast(_ a: Double, _ b: Double) -> Double {
        let hi = max(a, b), lo = min(a, b)
        return (hi + 0.05) / (lo + 0.05)
    }
}

/**
 The flat colour a GRADIENT page is read as, for every default that is derived from the page.

 A painted page has no single colour, so it was read as unknown, and unknown takes light ink: on a pale gradient every
 unauthored price, title and label was white on near-white. Onboarding settles the same case the same way (shared fixture
 `unstyled_ink_on_gradient`): a gradient whose EVERY stop is light takes dark ink, one with any dark stop keeps light
 ink. Here a stop is light when `readableHex` alone would pick dark ink on it, and the page is read as the darkest
 such stop, the hardest one for that dark ink. Any other gradient, an image and a video stay unknown, as before.
 The stops are the ones the page is painted with: `gradient.stops` (two or more with a colour), else `colors`.
 Shared fixture `dto_parsing/paywall_page_ink_on_gradient`; Android twin `PaywallPageInk`, console `paywallPageHex`.
 */
enum PaywallPageInk {
    static func paleGradientHex(_ bg: PaywallBackground?) -> String? {
        guard bg?.type == "gradient" else { return nil }
        let fromStops = (bg?.gradient?.stops ?? []).map { $0.color ?? "#000000" }  // the painter draws a colourless stop black
        let painted: [String]
        if (bg?.gradient?.stops?.count ?? 0) >= 2 { painted = fromStops } else { painted = bg?.colors ?? [] }
        guard painted.count >= 2 else { return nil }
        var darkest: (hex: String, l: Double)?
        for hex in painted {
            guard let l = PaywallTextDefaults.luminance(hex), PaywallTextDefaults.readableHex(on: hex) == PaywallTextDefaults.dark else { return nil }
            if darkest == nil || l < darkest!.l { darkest = (hex, l) }
        }
        return darkest?.hex
    }
}


/**
 The colour scheme the native names-only segmented picker draws in: the one whose ink is readable on the paywall's
 flat page (`PaywallTextDefaults.readableHex`: dark ink -> light scheme, light ink -> dark scheme), so its segment names
 stay readable whatever the phone's appearance. With no flat page colour (a gradient, image or video page) it keeps the
 system's. Before, a light page in dark appearance drew white names on the control's pale track.
 */
enum PaywallSegmentedPickerSchemeRule {
    static func scheme(pageBackgroundHex: String?) -> ColorScheme? {
        guard let hex = pageBackgroundHex, PaywallTextDefaults.luminance(hex) != nil else { return nil }
        return PaywallTextDefaults.readableHex(on: hex) == PaywallTextDefaults.dark ? .light : .dark
    }
}

struct PaywallSegmentedPickerScheme: ViewModifier {
    let pageBackgroundHex: String?
    @ViewBuilder
    func body(content: Content) -> some View {
        if let scheme = PaywallSegmentedPickerSchemeRule.scheme(pageBackgroundHex: pageBackgroundHex) {
            content.environment(\.colorScheme, scheme)
        } else {
            content
        }
    }
}

/// The colour of the selected plan's price line under a `segmented_toggle`: the section's authored price colour
/// (`style.elements.price.text_style.color`), else the ink readable on the page. Every surface follows an authored
/// section price colour. Android `PaywallSegmentedPriceInk`, the console
/// `segmentedPriceInk`; shared fixture `paywall_segmented_price_ink`.
enum PaywallSegmentedPriceInk {
    static func hex(sectionStyle: SectionStyleConfig?, pageBackgroundHex: String?) -> String {
        hex(styleColor: sectionStyle?.elements?["price"]?.textStyle?.color, pageBackgroundHex: pageBackgroundHex)
    }

    static func hex(styleColor: String?, pageBackgroundHex: String?) -> String {
        if let c = styleColor?.trimmingCharacters(in: .whitespacesAndNewlines), !c.isEmpty { return c }
        return PaywallTextDefaults.readableHex(on: pageBackgroundHex)
    }
}
