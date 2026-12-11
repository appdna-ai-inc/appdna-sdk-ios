import SwiftUI

/// Paywall header with optional title, subtitle, and background image.
struct HeaderSection: View {
    let data: PaywallSectionData?
    var loc: ((String, String) -> String)? = nil
    /// Per-section style with element overrides.
    var sectionStyle: SectionStyleConfig? = nil
    /**
     The width the floating dismiss control occupies in the top corner, reserved on BOTH
     sides so centred text stays centred.

     The header title is centred across the full width and the dismiss control is an overlay with
     nothing holding space for it, so a title whose first line reaches the edge runs under it. On a
     device, two different generated paywalls both put the ✕ on the word "going". It is a
     generated-content problem meeting a hand-authored default: the prompt asks for an outcome-led
     headline, so a generated title is a full sentence where a hand-authored one is a few words.

     Passed in rather than read here, because this view does not see `config.dismiss` — and the
     caller resolves it with the same arithmetic the control is laid out with.
     */
    var closeInset: CGFloat = 0
    /// The space above the title: 40, or the header's `top_inset` (`PaywallHeaderInset.topInset`).
    var topInset: CGFloat = 40
    /**
     The background this header is drawn on, so an unauthored title colour is readable on
     it. It used `.primary`: black in light appearance, white in dark, on a paywall that forces no
     colour scheme — so a dark-backgrounded paywall opened on a light-appearance phone drew a black
     title on it, and the words were gone.
     */
    // `@SwiftUI.Environment`, qualified: the SDK exports its own `enum Environment`
    // (Configuration.swift) which shadows the property wrapper and fails to compile as
    // "enum 'Environment' cannot be used as an attribute".
    @SwiftUI.Environment(\.paywallBackgroundHex) private var backgroundHex: String?

    private var titleTextStyle: TextStyleConfig? {
        data?.title_style ?? sectionStyle?.elements?["title"]?.textStyle
    }
    private var subtitleTextStyle: TextStyleConfig? {
        data?.subtitle_style ?? sectionStyle?.elements?["subtitle"]?.textStyle
    }

    /// An element's authored container, by key. Every element that offers a text style
    /// offers a container beside it in the same console panel, so the two are read the same way.
    private func elementStyle(_ key: String) -> ElementStyleConfig? {
        sectionStyle?.elements?[key]?.container
    }

    /// Horizontal alignment for the header graphic: leading | center (default) | trailing.
    private var imageAlignment: Alignment {
        switch data?.imageAlignment {
        case "leading":  return .leading
        case "trailing": return .trailing
        default:         return .center
        }
    }

    private var imageMaxHeight: CGFloat { data?.imageMaxHeight ?? 200 }

    /// `text_wrap: balance` — the title and subtitle wrap balanced; unset keeps the platform's greedy wrap.
    private var balanced: Bool { PaywallHeaderInset.textWrap(data?.textWrap) == "balance" }

    @ViewBuilder
    private var titleBlock: some View {
        Group { if let title = data?.title {
            if let ts = titleTextStyle, let tight = exactPitchTitle(ts) {
                // A display title authored tighter than its font's natural line: SwiftUI's Text cannot draw it.
                tight
                    .balancedWrap(balanced)
                    .paywallBlockAlignment(ts.alignment)
            } else if let ts = titleTextStyle {
                // MERGED over the unstyled branch below: a colour-only style — what the
                // server's contrast pass writes — keeps the large bold centred title.
                InlineRichText.text(loc?("section-header.title", title) ?? title)
                    .applyTextStyle(ts, defaults: TextStyleDefaults(
                        font: .title.bold(), size: 28, weight: 700, alignment: "center",
                        color: PaywallTextDefaults.readable(on: backgroundHex)))
                    .balancedWrap(balanced)
                    // A left / right title is a block at that edge, not a centred block of left-aligned lines.
                    .paywallBlockAlignment(ts.alignment)
            } else {
                InlineRichText.text(loc?("section-header.title", title) ?? title)
                    .font(.title.bold())
                    .foregroundColor(PaywallTextDefaults.readable(on: backgroundHex))
                    .multilineTextAlignment(.center)
                    .balancedWrap(balanced)
            }
        } }
        .applyElementStyle(elementStyle("title"))
    }

    /// The title's typography merged over its default (large, bold, centred).
    private var titleDefaults: TextStyleDefaults {
        TextStyleDefaults(font: .title.bold(), size: 28, weight: 700, alignment: "center",
                          color: PaywallTextDefaults.readable(on: backgroundHex))
    }

    /**
     The title drawn at exactly `line_height x size` when that is tighter than the font's natural line
     (`LineHeightPitch.isBelowNatural`), through `ExactLineHeightText`; nil otherwise, so every other title is the
     `Text` it always was. The console and Android draw the authored pitch; SwiftUI's `Text` cannot go below natural.
     */
    private func exactPitchTitle(_ ts: TextStyleConfig) -> AnyView? {
        guard let raw = data?.title else { return nil }
        let t = StyleEngine.resolveTypography(ts, defaults: titleDefaults)
        guard LineHeightPitch.isBelowNatural(lineHeight: ts.line_height, family: t.family, size: t.size, weight: t.weight),
              let pitch = LineHeightPitch.pitch(lineHeight: ts.line_height, size: t.size) else { return nil }
        var shown = loc?("section-header.title", raw) ?? raw
        switch ts.text_transform {
        case "uppercase": shown = shown.uppercased()
        case "lowercase": shown = shown.lowercased()
        default: break
        }
        let font = FontResolver.uiFont(family: t.family, size: t.size, weight: t.weight)
        let ink: Color = ts.color.map { Color(hex: $0) } ?? titleDefaults.color ?? .primary
        let attributed: NSAttributedString = InlineRichText.has(shown)
            ? JustifiedText.nsAttributed(InlineRichText.attributed(shown, linkColor: InlineRichText.defaultLinkColor), base: font)
            : NSAttributedString(string: shown)
        return AnyView(
            ExactLineHeightText(text: attributed, font: font, color: UIColor(ink), pitch: pitch,
                                alignment: t.alignment, kern: ts.letter_spacing.map { CGFloat($0) })
                .opacity(ts.opacity ?? 1.0)
        )
    }

    var body: some View {
        VStack(spacing: 8) {
            if let imageUrl = data?.imageUrl, let url = URL(string: imageUrl) {
                BundledAsyncImage(url: url) { image in
                    // ONE frame for the cap and the edge. With `.frame(maxHeight:)` and then a separate
                    // `.frame(maxWidth: .infinity, alignment:)`, a scroll column (height unproposed) drew a `leading` image
                    // centred (render probe: 136.7 in the scroll column, 20 = the leading edge with one frame).
                    image
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: imageMaxHeight, alignment: imageAlignment)
                } placeholder: {
                    Color.clear.frame(height: imageMaxHeight)
                }
                // the header image's Alt Text (`alt`), read by the same rule as an image section's
                // (`PaywallImageAccessibility`): one element read as its description, or decorative and hidden when
                // blank. On the image itself, so it holds while the image loads as well as once it has drawn.
                .authoredImageAccessibility(PaywallImageAccessibility.label(data))
                .frame(maxWidth: .infinity, alignment: imageAlignment)
            }

            // a tier badge on its own row above the title, at the left, centre or right.
            if let badge = PaywallHeaderBadge.resolve(data), badge.position != "inline" {
                PaywallHeaderBadgeView(badge: badge, text: loc?("section-header.badge_text", badge.text) ?? badge.text)
                    .frame(maxWidth: .infinity, alignment: badge.position == "top_left" ? .leading : badge.position == "top_right" ? .trailing : .center)
                    // The stack's own 8 is part of the gap.
                    .padding(.bottom, CGFloat(badge.gap) - 8)
            }

            // The title's authored container style, applied to the whole branch. `inline`: the badge after it.
            if let badge = PaywallHeaderBadge.resolve(data), badge.position == "inline" {
                HStack(alignment: .center, spacing: CGFloat(badge.gap)) {
                    titleBlock
                    PaywallHeaderBadgeView(badge: badge, text: loc?("section-header.badge_text", badge.text) ?? badge.text)
                        .fixedSize()
                }
            } else {
                titleBlock
            }

            // The subtitle's authored container, applied to the whole branch exactly as
            // the title's is.
            Group { if let subtitle = data?.subtitle {
                if let ts = subtitleTextStyle {
                    InlineRichText.text(loc?("section-header.subtitle", subtitle) ?? subtitle)
                        .applyTextStyle(ts, defaults: TextStyleDefaults(
                            font: .body, size: 17, weight: 400, alignment: "center",
                            color: Color(hex: "#6B7280")))
                        .balancedWrap(balanced)
                        .paywallBlockAlignment(ts.alignment)
                } else {
                    InlineRichText.text(loc?("section-header.subtitle", subtitle) ?? subtitle)
                        .font(.body)
                        // Shared cross-platform default: muted grey that reads on both light and
                        // dark backgrounds (Android uses the same #6B7280). Was white@0.6 which
                        // vanished on light paywalls.
                        .foregroundColor(Color(hex: "#6B7280"))
                        .multilineTextAlignment(.center)
                        .balancedWrap(balanced)
                }
            } }
            // SPEC-569: an unauthored subtitle line is the console's (header.subtitle, 1.3).
            .paywallTextPitch("header.subtitle", fontSize: subtitleTextStyle?.font_size ?? 17, family: subtitleTextStyle?.font_family,
                              weight: subtitleTextStyle?.font_weight ?? 400, authoredLineHeight: subtitleTextStyle?.line_height)
            .applyElementStyle(elementStyle("subtitle"))
        }
        .padding(.top, topInset)
        // Only the close control's footprint on each side, inside the page's own padding, as Android lays it out. An
        // extra 16pt here narrowed every header by 32pt, so a large title wrapped a line earlier than on Android.
        .padding(.horizontal, closeInset)
    }
}

/// The block edge a text's authored alignment names: left / right put the whole block at that edge (full width, aligned),
/// anything else (centre, unset) leaves the view exactly as it was. Mirrors Android `PaywallHeaderAlignment`.
enum PaywallBlockAlignment {
    static func edge(_ alignment: String?) -> Alignment? {
        switch alignment?.trimmingCharacters(in: .whitespaces).lowercased() {
        case "left", "leading", "start": return .leading
        case "right", "trailing", "end": return .trailing
        default: return nil
        }
    }
}

extension View {
    @ViewBuilder
    func paywallBlockAlignment(_ alignment: String?) -> some View {
        if let edge = PaywallBlockAlignment.edge(alignment) {
            self.frame(maxWidth: .infinity, alignment: edge)
        } else {
            self
        }
    }
}


/// A header title / subtitle wraps BALANCED: the narrowest width that keeps the same number of lines, so a two-line
/// title does not leave one word alone on its second line. Android (`LineBreak.Heading`) and the console
/// (`text-wrap: balance`) same. A single line is left at its own width.
struct BalancedWrap: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let sub = subviews.first else { return .zero }
        guard let w = proposal.width, w.isFinite, w > 0 else { return sub.sizeThatFits(proposal) }
        return CGSize(width: BalancedWrap.width(sub, available: w), height: sub.sizeThatFits(ProposedViewSize(width: w, height: nil)).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let sub = subviews.first else { return }
        sub.place(at: CGPoint(x: bounds.midX, y: bounds.minY), anchor: .top, proposal: ProposedViewSize(width: bounds.width, height: nil))
    }

    /// The narrowest width (to half a point) at which the text is no taller than at the full width.
    static func width(_ sub: LayoutSubview, available w: CGFloat) -> CGFloat {
        let full = sub.sizeThatFits(ProposedViewSize(width: w, height: nil))
        let oneLine = sub.sizeThatFits(ProposedViewSize(width: nil, height: nil))
        if oneLine.width <= w { return full.width }
        var lo = w / 2, hi = w
        while hi - lo > 0.5 {
            let mid = (lo + hi) / 2
            if sub.sizeThatFits(ProposedViewSize(width: mid, height: nil)).height <= full.height + 0.5 { hi = mid } else { lo = mid }
        }
        return hi
    }
}

extension View {
    /// Wrap this text balanced (`BalancedWrap`) when `on`; otherwise leave it as it is.
    @ViewBuilder func balancedWrap(_ on: Bool) -> some View {
        if on { BalancedWrap { self } } else { self }
    }
}

/**
 a header's tier badge: nil without `badge_text` (blank or absent: the header as it shipped). Drawn heavy in
 `badge_text_color` (default white) at `badge_font_size` (8–32, default 14), italic with `badge_italic`, on a pill filled
 like a plan badge (`PaywallBadgeFill`: `badge_gradient`, else `badge_bg_color`, else #6366F1). `badge_position` (trimmed,
 any case, `-` = `_`) is `top_left` / `top_center` (default) / `top_right` above the title or `inline` after it;
 `badge_gap` (0–120, default 8) between it and the title. Console `resolveHeaderBadge`, Android `PaywallHeaderBadge`;
 fixture `dto_parsing/paywall_header_badge`.
 */
enum PaywallHeaderBadge {
    struct Resolved: Equatable {
        let text: String
        let position: String
        let fontSize: Double
        let italic: Bool
        let textColor: String
        let fill: PaywallBadgeFill.Resolved
        let gap: Double
        let padV: Double
        let padH: Double
    }

    static func resolve(_ d: PaywallSectionData?) -> Resolved? {
        guard let text = d?.badgeText?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        let p = (d?.badgePosition ?? "").trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: "-", with: "_")
        let position = ["top_left", "top_center", "top_right", "inline"].contains(p) ? p : "top_center"
        let size = min(max(Double(d?.badgeFontSize ?? 14), 8), 32)
        let ink = d?.badgeTextColor?.trimmingCharacters(in: .whitespaces)
        return Resolved(
            text: text, position: position, fontSize: size, italic: d?.badgeItalic == true,
            // `badge_text_color`, else white: written as a coalesce so the default reads as that field's.
            textColor: ink.flatMap { $0.isEmpty ? nil : $0 } ?? "#FFFFFF",
            fill: PaywallBadgeFill.resolve(bgColor: d?.badgeBgColor, gradient: d?.badgeGradient, accent: nil),
            gap: min(max(d?.badgeGap ?? 8, 0), 120),
            padV: (size * 0.35).rounded(), padH: (size * 0.75).rounded())
    }
}

/// the badge itself: the words on its fill, fully rounded.
struct PaywallHeaderBadgeView: View {
    let badge: PaywallHeaderBadge.Resolved
    let text: String

    var body: some View {
        let t = Text(text).font(.system(size: CGFloat(badge.fontSize), weight: .heavy))
        (badge.italic ? t.italic() : t)
            .foregroundColor(Color(hex: badge.textColor))
            .lineLimit(1)
            .padding(.vertical, CGFloat(badge.padV))
            .padding(.horizontal, CGFloat(badge.padH))
            .background(PaywallBadgeFill.view(badge.fill))
            .clipShape(Capsule())
            .accessibilityIdentifier("paywall.header.badge")
    }
}
