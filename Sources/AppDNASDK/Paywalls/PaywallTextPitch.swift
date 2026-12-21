import SwiftUI

/**
 the line height of UNAUTHORED paywall text (an author sets a font size, or nothing, but no line height). The
 console draws it from CSS, which both SDKs adopt (owner, 10 Dec: "Phones adopt console"): inherited 1.5, a Tailwind
 size class's own ratio (`text-xs` 16/12, `text-sm` 20/14, `text-lg` 28/18, `text-2xl` 32/24, `text-3xl` 36/30), and a
 few elements' own (`leading-tight` 1.25, `leading-snug` 1.375, `leading-relaxed` 1.625, 1.2 / 1.3 on the header).

 A role is `<element>` or `<element>@<variant>`; an unknown variant falls back to the element. `cta.restore` with an
 authored size inherits 1.5, as the preview does. Console `src/lib/paywall/text-pitch.ts`; Android `PaywallTextPitch`;
 shared fixture `dto_parsing/paywall_text_pitch`.
 */
enum PaywallTextPitch {
    /// role -> (default font size, line-height ratio).
    static let table: [String: (size: Double, ratio: Double)] = [
        "header.title": (28, 1.2),
        "header.subtitle": (17, 1.3),
        "header.badge": (12, 1.2),
        "features.title": (15, 1.5),
        "features.item": (14, 20.0 / 14),
        "features.subtitle": (12, 1.5),
        "plan.name": (14, 20.0 / 14),
        "plan.name@grid": (12, 16.0 / 12),
        "plan.name@pill_selector": (12, 16.0 / 12),
        "plan.name@tab_groups": (12, 16.0 / 12),
        "plan.name@single_hero": (12, 16.0 / 12),
        "plan.name@radio_list": (16, 1.5),
        "plan.name@segmented_toggle": (15, 1.5),
        "plan.price": (18, 28.0 / 18),
        "plan.price@radio_list": (17, 1.5),
        "plan.price@segmented_toggle": (20, 1.5),
        "plan.price@tab_groups": (24, 32.0 / 24),
        "plan.price@carousel_cards": (24, 32.0 / 24),
        "plan.price@single_hero": (30, 36.0 / 30),
        "plan.price@grid": (14, 20.0 / 14),
        "plan.price@timeline_reveal": (14, 20.0 / 14),
        "plan.price@accordion": (14, 20.0 / 14),
        "plan.price@grouped_list": (14, 20.0 / 14),
        "plan.price@product_as_cta": (16, 1.5),
        "plan.period": (12, 16.0 / 12),
        "plan.period@segmented_toggle": (15, 1.5),
        "plan.period@radio_list": (13, 1.5),
        "plan.strikethrough": (11, 1.5),
        "plan.trial": (12, 16.0 / 12),
        "plan.trial@horizontal_scroll": (10, 1.5),
        "plan.trial@radio_list": (13, 1.5),
        "plan.subtitle": (10, 1.5),
        "plan.savings": (10, 1.5),
        "plan.feature": (10, 1.5),
        "cta.label": (16, 1.5),
        "cta.subtitle": (12, 1.5),
        "cta.restore": (12, 16.0 / 12),
        "cta.consent": (13, 1.2),
        "cta.extra_button": (16, 1.5),
        "cta.footer_note": (14, 1.5),
        "legal.text": (11, 1.25),
        "legal.links": (10, 1.5),
        "testimonial.quote": (14, 20.0 / 14),
        "testimonial.quote@quote": (16, 1.625),
        "testimonial.quote@minimal": (12, 1.5),
        "testimonial.author": (12, 1.5),
        "testimonial.role": (10, 1.5),
        "guarantee.title": (15, 1.5),
        "guarantee.text": (12, 1.5),
        "guarantee.text@inline": (13, 1.5),
        "countdown.label": (14, 1.5),
        "countdown.digits": (22, 1.5),
        "timeline.title": (12, 16.0 / 12),
        "timeline.title@horizontal": (10, 1.5),
        "timeline.title@icon_disc": (16, 1.25),
        "timeline.subtitle@icon_disc": (14, 1.5),
        "card.title": (14, 20.0 / 14),
        "card.body": (12, 16.0 / 12),
        "faq.title": (20, 1.5),
        "faq.question": (16, 1.5),
        "faq.answer": (15, 1.5),
        "toggle.label": (14, 20.0 / 14),
        "review.text": (11, 1.375),
    ]

    /// The role's ratio (an unknown variant falls back to its element); nil for an unknown role.
    static func ratio(_ role: String, fontSize: Double? = nil) -> Double? {
        guard let e = table[role] ?? table[String(role.split(separator: "@").first ?? "")] else { return nil }
        let sized = fontSize.map { $0.isFinite && $0 > 0 } ?? false
        return role.hasPrefix("cta.restore") && sized ? 1.5 : e.ratio
    }

    /// The line height (pt, 2 decimals) of an unauthored text: the role's ratio x the authored size, else its default.
    static func lineHeight(_ role: String, fontSize: Double? = nil) -> Double? {
        guard let e = table[role] ?? table[String(role.split(separator: "@").first ?? "")],
              let r = ratio(role, fontSize: fontSize) else { return nil }
        let size = fontSize.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? e.size
        return (size * r * 100).rounded() / 100
    }
}

extension PaywallTextPitch {
    /// The `.lineSpacing` and the half-leading above and below that put an unauthored text's lines `pitch` apart and
    /// make its box `lines x pitch`, as CSS draws it (half-leading centres the glyphs). nil when the author set a line
    /// height (that text keeps its own path) or the role is unknown.
    static func spacing(role: String, fontSize: Double?, family: String? = nil, weight: Int = 400,
                        authoredLineHeight: Double? = nil) -> (lineSpacing: CGFloat, halfLeading: CGFloat)? {
        if let a = authoredLineHeight, a > 0 { return nil }
        guard let pitch = lineHeight(role, fontSize: fontSize) else { return nil }
        // Typed steps, not one `??` chain: the chain took ~0.8 s to type-check, close to Xcode 16's limit.
        let authored: Double? = fontSize.flatMap { $0 > 0 ? $0 : nil }
        let baseRole: String = String(role.split(separator: "@").first ?? "")
        let fromTable: Double? = table[role]?.size ?? table[baseRole]?.size
        let size: Double = authored ?? fromTable ?? 16
        let extra = CGFloat(pitch) - LineHeightPitch.natural(family: family, size: size, weight: weight)
        return (max(0, extra), extra / 2)
    }
}

private struct PaywallTextPitchModifier: ViewModifier {
    let spacing: (lineSpacing: CGFloat, halfLeading: CGFloat)?
    func body(content: Content) -> some View {
        if let s = spacing {
            content.lineSpacing(s.lineSpacing).padding(.vertical, s.halfLeading)
        } else {
            content
        }
    }
}

extension View {
    /// draw an unauthored paywall text on the console's line (`PaywallTextPitch`), by role. A text whose
    /// author set `line_height` is left alone.
    func paywallTextPitch(_ role: String, fontSize: Double?, family: String? = nil, weight: Int = 400,
                          authoredLineHeight: Double? = nil) -> some View {
        modifier(PaywallTextPitchModifier(spacing: PaywallTextPitch.spacing(role: role, fontSize: fontSize, family: family,
                                                                            weight: weight, authoredLineHeight: authoredLineHeight)))
    }
}
