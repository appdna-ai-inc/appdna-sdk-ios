import SwiftUI

/// Maps a console cta_font_weight string (normal | medium | semibold | bold) to a SwiftUI
/// Font.Weight. Falls back to .bold, the console's `font-bold` CTA label (owner, 13 Dec: an unauthored CTA label
/// follows the console; it was the historical .semibold). Shared by CTAButton + both sticky footers.
func resolveCTAFontWeight(_ raw: String?) -> Font.Weight {
    resolvePaywallFontWeight(raw, default: .bold)
}

/// The unauthored CTA label weight as a CSS number, the twin of `resolveCTAFontWeight`'s fallback.
let paywallCTADefaultWeight = 700

/// `resolvePaywallFontWeight`'s CSS-number twin (same spellings, same fallback rule), for an
/// element default a partial `text_style` merges over.
func paywallFontWeightValue(_ raw: String?, default fallback: Int) -> Int {
    switch raw?.lowercased() {
    case "normal", "regular": return 400
    case "medium": return 500
    case "semibold": return 600
    case "bold": return 700
    default: return fallback
    }
}

/// The same mapping with an explicit fallback.
///
/// The fallback is a PARAMETER because the countdown needs two of them: its label has
/// always drawn semibold and its digits bold, so one shared default would have changed the pixels
/// of every countdown already in the field.
func resolvePaywallFontWeight(_ raw: String?, default fallback: Font.Weight) -> Font.Weight {
    switch raw?.lowercased() {
    case "normal", "regular": return .regular
    case "medium": return .medium
    case "semibold": return .semibold
    case "bold": return .bold
    default: return fallback
    }
}

/// Primary purchase CTA button with loading state.
struct CTAButton: View {
    let cta: PaywallCTA?
    let isPurchasing: Bool
    /*
     * 🔴 WHETHER THERE IS ANYTHING TO BUY, which this button used to ignore.
     *
     * It was `.disabled(isPurchasing)` and nothing else, so a paywall whose plans are empty or
     * unresolvable drew a full-strength "Subscribe" that accepted the tap and did nothing:
     * `handleCTATap` returns on its first `guard`. Android has always disabled and dimmed it
     * (`enabled = !isPurchasing && selectedPlanId != null`, `alpha 0.5`), and iOS's OWN root-`cta`
     * fallback already carried `|| selectedPlanId == nil` — so the two iOS renderers of the same
     * control disagreed with each other as well as with Android.
     *
     * Defaulted to `true` so every existing construction keeps its behaviour; the renderer
     * supplies `selectedPlanId != nil`.
     */
    var canPurchase: Bool = true
    let onTap: () -> Void

    var loc: ((String, String) -> String)? = nil
    /// Per-section style with element overrides.
    var sectionStyle: SectionStyleConfig? = nil
    /// CTA gradient (from section data)
    var ctaGradient: PaywallGradient? = nil
    /// Override CTA text (from section config.text)
    var textOverride: String? = nil
    /**
     The selected plan's name, appended AFTER localisation.

     🔴 WHY IT CANNOT BE PART OF `textOverride`. A multi-plan CTA names the plan it will
     buy, and the first version built the whole string ("Subscribe — Annual") and passed it as
     `textOverride` — which is the FALLBACK to `loc("cta.text", …)`. A paywall carrying a translation
     for `cta.text` therefore got the translation and LOST the plan name, so the mitigation vanished
     on exactly the paywalls hardest to check: a device walk in the default locale would never show
     it. Measured when this was found, 0 of 51 multi-plan paywalls were localised, so it was a
     future regression rather than a live one.

     Composing it here, after `loc`, means a localised CTA keeps its translation AND names the plan.
     The caller passes the plan's own localised name (`plan.<idx>.name`), so both halves are
     translated.
    */
    var planNameSuffix: String? = nil
    /// The localised `{cta}` / `{plan}` format; nil = the default.
    var planNameFormat: String? = nil
    /// the selected plan's drawn price, filling a `{price}` in the label ("Get 15 boosts for {price}").
    var selectedPrice: String? = nil
    /// CTA text font size (console "Section Font Size" = cta_font_size). Applied only when no
    /// Style-tab button text_style is set. Parity with Android (PaywallActivity.kt:2548, 17f
    /// baseline) + preview (PaywallPreview.tsx:1385).
    var ctaFontSize: CGFloat? = nil
    /// CTA text font weight (console "Font Weight" = cta_font_weight). Applied only when no
    /// Style-tab button text_style is set. Parity with Android + preview FONT_WEIGHT_MAP.
    var ctaFontWeight: String? = nil
    /// Restore purchase text (from section config)
    var restoreText: String? = nil
    /// Whether to show restore button
    var showRestore: Bool = false
    /// Restore button position relative to Subscribe: "above" or "below" (default: "below")
    var restorePosition: String = "below"
    /// Direct color override for the restore link (takes priority over restore_text element style)
    var restoreTextColor: String? = nil
    /// Direct font size override for the restore link
    var restoreFontSize: CGFloat? = nil
    /// The CTA↔Restore gap. Unset keeps the previous hardcoded 8.
    var restoreGap: CGFloat? = nil
    /// Restore's own fill. Unset renders the plain link exactly as before.
    var restoreBgColor: String? = nil
    /// Radius for that fill; only meaningful with `restoreBgColor`.
    var restoreCornerRadius: CGFloat? = nil
    /// Restore action
    var onRestore: (() -> Void)? = nil
    /// A second, smaller line under the label (`cta_subtitle`, already localised); nil keeps the one-line button.
    var subtitle: String? = nil
    /// Its colour (default: the label's colour at 85%) and size (default 12).
    var subtitleColor: String? = nil
    var subtitleFontSize: CGFloat? = nil
    /// `below` draws `subtitle` under the button, outside it; anything else keeps it inside.
    var subtitlePosition: String = "inside"
    private var subtitleBelow: Bool { subtitlePosition == "below" }
    /// the chunky bottom edge's two authored keys (`border_bottom_width`, `border_bottom_color`); nil = flat.
    var bottomEdgeWidth: Double? = nil
    var bottomEdgeColor: String? = nil
    /// the face height (`PaywallPurchaseElements.ctaHeight`); nil keeps the vertical padding. A minimum when a
    /// second line sits inside the button.
    var faceHeight: CGFloat? = nil
    /// false keeps a disabled button at full strength (`consent_dims_cta: false` while only the consent gates it).
    var dimsWhenDisabled: Bool = true
    /// the gated colours (`cta_disabled_bg_color` / `cta_disabled_text_color`), passed only while the unticked
    /// consent gates the button; nil keeps today's look. Set: the face / label draw in them, unfaded.
    var disabledLook: PaywallPurchaseElements.CtaDisabledLook? = nil
    /// `pointed` draws the button as a hexagon (`PaywallCTAShape`); anything else is its rounded rectangle.
    var shape: String = "rounded"
    /// rounds a pointed button's corners (`PaywallPurchaseElements.ctaPointCornerRadius`); 0 = sharp.
    var pointCornerRadius: CGFloat = 0
    /// a soft shadow / glow under the button's own shape (`PaywallPurchaseElements.ctaShadow`); nil = none.
    var shadow: ButtonShadowLook? = nil
    private var outline: PaywallCTAShape { PaywallCTAShape(pointed: shape == "pointed", cornerRadius: buttonCornerRadius, pointCornerRadius: pointCornerRadius) }

    private var buttonElement: SectionElementConfig? {
        sectionStyle?.ctaButton
    }
    private var buttonTextStyle: TextStyleConfig? {
        buttonElement?.textStyle
    }
    /// The button's container half, from either spelling (`element_style` or flattened).
    private var buttonContainer: ElementStyleConfig? { buttonElement?.container }
    private var buttonBgColor: Color {
        if let hex = disabledLook?.bg { return Color(hex: hex) }
        if let hex = buttonContainer?.background?.color {
            return Color(hex: hex)
        }
        return Color(hex: cta?.resolvedBgColor ?? (AppDNA.brandAccentHex ?? "#6366F1"))
    }
    private var buttonTextColor: Color {
        if let hex = disabledLook?.text { return Color(hex: hex) }
        if let ts = buttonTextStyle, let hex = ts.color {
            return Color(hex: hex)
        }
        return Color(hex: cta?.resolvedTextColor ?? "#FFFFFF")
    }
    private var buttonCornerRadius: CGFloat {
        CGFloat(cta?.resolvedCornerRadius ?? 12.0)
    }
    /// The fill's hex, as `buttonBgColor` resolves it: what an unauthored edge colour is darkened from.
    private var buttonBgHex: String {
        disabledLook?.bg ?? buttonContainer?.background?.color ?? cta?.resolvedBgColor ?? (AppDNA.brandAccentHex ?? "#6366F1")
    }
    /// The resolved edge: flat, in the fill, while the button cannot be tapped.
    private var chunkyEdge: ChunkyEdge.Resolved? {
        ChunkyEdge.button(PaywallPurchaseElements.chunkyEdgeConfig(width: bottomEdgeWidth, color: bottomEdgeColor),
                          fillHex: buttonBgHex, disabled: isPurchasing || !canPurchase)
    }

    private var restoreTextStyle: TextStyleConfig? {
        sectionStyle?.elements?["restore_text"]?.textStyle
    }

    /// `@SwiftUI.Environment`, qualified: the SDK exports its own `enum Environment`
    /// (Configuration.swift) which shadows the property wrapper.
    @SwiftUI.Environment(\.paywallBackgroundHex) private var backgroundHex: String?

    /**
     The restore link's default colour, from the BACKGROUND rather than from the theme.

     `.secondary` is a system colour: grey in light appearance, and it does not know what the
     paywall is painted. Android's default was `white @ 60%`, which on the light paywall this was
     walked against drew white-on-white — the link was in the view tree, had its authored border,
     and was invisible. Two platforms, two different wrong answers to the same question.

     So both take the plan tiles' answer: the shared WCAG ladder the console and both SDKs agree on, kept at
     60% so an unauthored restore link still reads as secondary to the CTA.
     */
    private var restoreDefaultColor: Color {
        PaywallTextDefaults.readable(on: backgroundHex).opacity(0.6)
    }

    @ViewBuilder
    /// The label the button draws: localised first, THEN the plan's name appended.
    ///
    /// The already-contains-the-name guard lives here as well, so a translation that happens to
    /// include the plan's name does not receive it twice.
    private var displayText: String {
        let base = loc?("cta.text", textOverride ?? cta?.text ?? "Subscribe")
            ?? textOverride ?? cta?.text ?? "Subscribe"
        // A label carrying `{price}` already says what it buys: it is not also suffixed with the plan's name.
        return CTAPlanName.compose(base: PlanPack.fillCtaPrice(base, price: selectedPrice),
                                   plan: PlanPack.hasToken(base) ? nil : planNameSuffix, format: planNameFormat)
    }

    private var subscribeButton: some View {
        Button(action: onTap) {
            HStack(spacing: 8) {
                if isPurchasing {
                    ProgressView()
                        .tint(.white)
                }
                if let ts = buttonTextStyle {
                    // Merged over the unstyled label below: a colour-only button style
                    // keeps the authored/17pt bold label.
                    PaywallCTALabel(
                        title: Text(isPurchasing ? "Processing..." : displayText)
                            .applyTextStyle(ts, defaults: TextStyleDefaults(
                                font: .system(size: ctaFontSize ?? 17, weight: resolveCTAFontWeight(ctaFontWeight)),
                                size: Double(ctaFontSize ?? 17),
                                weight: paywallFontWeightValue(ctaFontWeight, default: paywallCTADefaultWeight),
                                color: buttonTextColor),
                                colorOverride: disabledLook?.text.map { Color(hex: $0) }),
                        subtitle: (isPurchasing || subtitleBelow) ? nil : subtitle,
                        subtitleColor: subtitleColor.map { Color(hex: $0) } ?? buttonTextColor.opacity(0.85),
                        subtitleSize: subtitleFontSize ?? PaywallPurchaseElements.defaultSubtitleFontSize)
                } else {
                    PaywallCTALabel(
                        title: Text(isPurchasing ? "Processing..." : displayText)
                            .font(.system(size: ctaFontSize ?? 17, weight: resolveCTAFontWeight(ctaFontWeight)))
                            .foregroundColor(buttonTextColor),
                        subtitle: (isPurchasing || subtitleBelow) ? nil : subtitle,
                        subtitleColor: subtitleColor.map { Color(hex: $0) } ?? buttonTextColor.opacity(0.85),
                        subtitleSize: subtitleFontSize ?? PaywallPurchaseElements.defaultSubtitleFontSize)
                }
            }
            .frame(maxWidth: .infinity)
            .paywallCTAHeight(faceHeight, twoLines: subtitle != nil && !subtitleBelow && !isPurchasing,
                              padding: CGFloat(cta?.resolvedPaddingVertical ?? 16))
            .background(
                Group {
                    if disabledLook?.bg == nil, let grad = ctaGradient, let stops = grad.stops, stops.count >= 2 {
                        outline
                            .fill(LinearGradient(
                                stops: stops.map { Gradient.Stop(color: Color(hex: $0.color ?? "#000"), location: ($0.position ?? 0) / 100.0) },
                                startPoint: .leading,
                                endPoint: .trailing
                            ))
                    } else {
                        outline
                            .fill(buttonBgColor)
                    }
                }
            )
            // the face sits on a copy of its own shape (the pointed one too), `width` lower, and the row
            // grows by it.
            .paywallCTAChunkyEdge(chunkyEdge?.width, color: Color(hex: chunkyEdge?.color ?? buttonBgHex), shape: outline)
            // the shadow / glow under the composited face (and edge), the onboarding button's modifier.
            .buttonDropShadow(shadow)
        }
        .disabled(isPurchasing || !canPurchase)
        // And it has to LOOK unavailable, not merely behave so. Android's 0.5, because a
        // control that refuses a tap while looking normal is the harder defect to report.
        .opacity(canPurchase || !dimsWhenDisabled || disabledLook != nil ? 1 : 0.5)
        // The rest of the button's authored container. Its background is already resolved
        // into `buttonBgColor` and painted above, so only the other halves are applied here.
        .applyElementStyle(buttonContainer?.withoutBackground)
        .padding(.horizontal)
    }

    /// Restore could be recoloured and resized but never FILLED, so it could not be made to
    /// look like a second button beside the CTA. Applied to the composed label so all three styling
    /// branches below get it, and a nil `restoreBgColor` leaves the view tree byte-identical.
    @ViewBuilder
    private func restoreFill(_ view: some View) -> some View {
        if let hex = restoreBgColor, !hex.isEmpty {
            view
                .frame(maxWidth: .infinity)
                .background(Color(hex: hex))
                .clipShape(RoundedRectangle(cornerRadius: restoreCornerRadius ?? 0))
        } else {
            view
        }
    }

    @ViewBuilder
    private var restoreButton: some View {
        if showRestore, let text = restoreText, !text.isEmpty {
            Button(action: { onRestore?() }) {
              restoreFill(Group {
                // Priority order:
                // 1. Direct restoreTextColor/restoreFontSize from section data (console Content tab)
                // 2. restore_text element style (console Style tab)
                // 3. Default: .secondary gray at 12 (the console's text-xs; owner decision 10 Dec)
                let directColor: Color? = restoreTextColor.map { Color(hex: $0) }
                let directFont: Font = .system(size: restoreFontSize ?? PaywallPurchaseElements.restoreLineDefaultSize)
                if let directColor = directColor, let ts = restoreTextStyle {
                    // The element's style under the direct colour and size, as Android and the console merge them.
                    Text(text)
                        .applyTextStyle({ var m = ts; if let s = restoreFontSize { m.font_size = Double(s) }; return m }(), defaults: TextStyleDefaults(
                            font: directFont, size: Double(restoreFontSize ?? PaywallPurchaseElements.restoreLineDefaultSize), weight: 400, color: directColor), colorOverride: directColor)
                        // the console's line (cta.restore); the old 6pt band above and below is now only touch area.
                        .paywallTextPitch("cta.restore", fontSize: restoreFontSize.map { Double($0) } ?? restoreTextStyle?.font_size,
                                          family: restoreTextStyle?.font_family, weight: restoreTextStyle?.font_weight ?? 400,
                                          authoredLineHeight: restoreTextStyle?.line_height)
                        .padding(.horizontal, 12)
                        .contentShape(Rectangle().inset(by: -6))
                } else if let directColor = directColor {
                    Text(text)
                        .font(directFont)
                        .foregroundColor(directColor)
                        // the console's line (cta.restore); the old 6pt band above and below is now only touch area.
                        .paywallTextPitch("cta.restore", fontSize: restoreFontSize.map { Double($0) } ?? restoreTextStyle?.font_size,
                                          family: restoreTextStyle?.font_family, weight: restoreTextStyle?.font_weight ?? 400,
                                          authoredLineHeight: restoreTextStyle?.line_height)
                        .padding(.horizontal, 12)
                        .contentShape(Rectangle().inset(by: -6))
                } else if let ts = restoreTextStyle {
                    Text(text)
                        .applyTextStyle(ts, defaults: TextStyleDefaults(
                            font: directFont, size: Double(restoreFontSize ?? PaywallPurchaseElements.restoreLineDefaultSize), weight: 400,
                            color: restoreDefaultColor))
                        // the console's line (cta.restore); the old 6pt band above and below is now only touch area.
                        .paywallTextPitch("cta.restore", fontSize: restoreFontSize.map { Double($0) } ?? restoreTextStyle?.font_size,
                                          family: restoreTextStyle?.font_family, weight: restoreTextStyle?.font_weight ?? 400,
                                          authoredLineHeight: restoreTextStyle?.line_height)
                        .padding(.horizontal, 12)
                        .contentShape(Rectangle().inset(by: -6))
                } else {
                    Text(text)
                        .font(directFont)
                        .foregroundColor(restoreDefaultColor)
                        // the console's line (cta.restore); the old 6pt band above and below is now only touch area.
                        .paywallTextPitch("cta.restore", fontSize: restoreFontSize.map { Double($0) } ?? restoreTextStyle?.font_size,
                                          family: restoreTextStyle?.font_family, weight: restoreTextStyle?.font_weight ?? 400,
                                          authoredLineHeight: restoreTextStyle?.line_height)
                        .padding(.horizontal, 12)
                        .contentShape(Rectangle().inset(by: -6))
                }
              })
              // The restore link's authored container.
              .applyElementStyle(sectionStyle?.elements?["restore_text"]?.container)
            }
        }
    }

    /// The button, and under it, outside it, a `below` second line at the page's readable ink x 60% unless
    /// authored, the Restore link's default.
    private var subscribeGroup: some View {
        VStack(spacing: PaywallPurchaseElements.ctaSubtitleBelowGap) {
            subscribeButton
            if subtitleBelow, let line = subtitle, !isPurchasing {
                Text(line)
                    .font(.system(size: subtitleFontSize ?? PaywallPurchaseElements.defaultSubtitleFontSize))
                    .foregroundColor(subtitleColor.map { Color(hex: $0) } ?? restoreDefaultColor)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                    .accessibilityIdentifier("paywall.cta.subtitle.below")
            }
        }
    }

    var body: some View {
        VStack(spacing: restoreGap ?? 8) {
            if restorePosition == "above" {
                restoreButton
                subscribeGroup
            } else {
                subscribeGroup
                restoreButton
            }
        }
    }
}

/// Restore-purchase link rendered outside the CTA section's container so its
/// background is always the page background (transparent) — even when the
/// CTA section uses a solid container color for the subscribe button.
struct RestoreLinkView: View {
    let text: String?
    let show: Bool
    var textColor: String? = nil
    var fontSize: CGFloat? = nil
    /// The size with nothing authored: 15 in the footer row and the top corner; 12 for a line above / below the CTA
    /// (`PaywallPurchaseElements.restoreLineDefaultSize`).
    var defaultSize: CGFloat = 15
    var style: TextStyleConfig? = nil
    /// The `restore_text` element's container half. This view is the SECOND renderer of the
    /// restore link (CTAButton has the other), and the console has ONE control for both, so a
    /// container wired to only one of them is invisible on whichever layout the host happens to
    /// take — a defect that has already hit other duplicated render sites.
    var elementStyle: ElementStyleConfig? = nil
    /// Same default as `CTAButton.restoreDefaultColor`; the console has ONE control.
    var backgroundHex: String? = nil
    /// Restore's own fill + radius, the pair the CTA already has. Unset = the plain link.
    var bgColor: String? = nil
    var cornerRadius: CGFloat? = nil
    let onRestore: (() -> Void)?

    /// Mirrors `CTAButton.restoreFill` — the two restore renderers must agree, because the console
    /// has one control and a host sees whichever path its layout happens to take.
    @ViewBuilder
    private func restoreFill(_ view: some View) -> some View {
        if let hex = bgColor, !hex.isEmpty {
            view
                .frame(maxWidth: .infinity)
                .background(Color(hex: hex))
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius ?? 0))
        } else {
            view
        }
    }

    var body: some View {
        if show, let text = text, !text.isEmpty {
            Button(action: { onRestore?() }) {
              restoreFill(Group {
                let directColor: Color? = textColor.map { Color(hex: $0) }
                let directFont: Font = fontSize.map { .system(size: $0) } ?? (defaultSize == 15 ? .subheadline : .system(size: defaultSize))
                if let directColor = directColor, let ts = style {
                    // The element's style under the direct colour and size, as Android and the console merge them.
                    Text(text)
                        .applyTextStyle({ var m = ts; if let s = fontSize { m.font_size = Double(s) }; return m }(), defaults: TextStyleDefaults(
                            font: directFont, size: Double(fontSize ?? defaultSize), weight: 400, color: directColor), colorOverride: directColor)
                        // the console's line (cta.restore); the old 6pt band above and below is now only touch area.
                        .paywallTextPitch("cta.restore", fontSize: fontSize.map { Double($0) } ?? style?.font_size ?? Double(defaultSize),
                                          family: style?.font_family, weight: style?.font_weight ?? 400,
                                          authoredLineHeight: style?.line_height)
                        .padding(.horizontal, 12)
                        .contentShape(Rectangle().inset(by: -6))
                } else if let directColor = directColor {
                    Text(text)
                        .font(directFont)
                        .foregroundColor(directColor)
                        // the console's line (cta.restore); the old 6pt band above and below is now only touch area.
                        .paywallTextPitch("cta.restore", fontSize: fontSize.map { Double($0) } ?? style?.font_size ?? Double(defaultSize),
                                          family: style?.font_family, weight: style?.font_weight ?? 400,
                                          authoredLineHeight: style?.line_height)
                        .padding(.horizontal, 12)
                        .contentShape(Rectangle().inset(by: -6))
                } else if let ts = style {
                    Text(text)
                        .applyTextStyle(ts, defaults: TextStyleDefaults(
                            font: directFont, size: Double(fontSize ?? defaultSize), weight: 400,
                            color: PaywallTextDefaults.readable(on: backgroundHex).opacity(0.6)))
                        // the console's line (cta.restore); the old 6pt band above and below is now only touch area.
                        .paywallTextPitch("cta.restore", fontSize: fontSize.map { Double($0) } ?? style?.font_size ?? Double(defaultSize),
                                          family: style?.font_family, weight: style?.font_weight ?? 400,
                                          authoredLineHeight: style?.line_height)
                        .padding(.horizontal, 12)
                        .contentShape(Rectangle().inset(by: -6))
                } else {
                    Text(text)
                        .font(directFont)
                        .foregroundColor(PaywallTextDefaults.readable(on: backgroundHex).opacity(0.6))
                        // the console's line (cta.restore); the old 6pt band above and below is now only touch area.
                        .paywallTextPitch("cta.restore", fontSize: fontSize.map { Double($0) } ?? style?.font_size ?? Double(defaultSize),
                                          family: style?.font_family, weight: style?.font_weight ?? 400,
                                          authoredLineHeight: style?.line_height)
                        .padding(.horizontal, 12)
                        .contentShape(Rectangle().inset(by: -6))
                }
              })
              .applyElementStyle(elementStyle)
            }
        }
    }
}
