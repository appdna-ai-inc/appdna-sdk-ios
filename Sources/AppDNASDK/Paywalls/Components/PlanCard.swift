import SwiftUI

/// Individual plan option with radio-style selection.
/// Supports card/badge styling from section data (Gap 11).
struct PlanCard: View {
    let plan: PaywallPlan
    let isSelected: Bool
    let onSelect: () -> Void
    var planIndex: Int = 0
    var loc: ((String, String) -> String)? = nil
    /// Per-section style with element overrides.
    var sectionStyle: SectionStyleConfig? = nil
    /// Gap 11: Card/badge styling from section data.
    var cardStyle: PlanCardStyle = PlanCardStyle()
    /// The page this tile sits on, for the unselected text default.
    // `@SwiftUI.Environment`, qualified: the SDK exports its own `enum Environment`
    // (Configuration.swift) which shadows the property wrapper and fails to compile as
    // "enum 'Environment' cannot be used as an attribute".
    @SwiftUI.Environment(\.paywallBackgroundHex) private var pageBackgroundHex: String?
    private var showIcon: Bool { cardStyle.showIcon }
    private var showImage: Bool { cardStyle.showImage }
    private var showSubtitle: Bool { cardStyle.showSubtitle }
    /// the struck original price drawn at the start of the subtitle line instead of with the price: when the
    /// section asks for it and the subtitle is drawn as text (shown, non-blank, not a pill). Android / console same.
    private var struckInline: String? {
        guard cardStyle.strikethroughBeforeSubtitle, showSubtitle,
              let original = plan.original_price_display, !original.isEmpty,
              let desc = plan.description, !desc.isEmpty,
              plan.description_badge?.enabled != true else { return nil }
        return original
    }
    /// The struck price the price block draws: none when it leads the subtitle line.
    private var struckWithPrice: String? {
        guard struckInline == nil, let original = plan.original_price_display, !original.isEmpty else { return nil }
        return original
    }
    private var showFeatures: Bool { cardStyle.showFeatures }
    private var showSavings: Bool { cardStyle.showSavings }

    /**
     The CONTAINER style an element asks for, which the console has always offered and
     neither platform read.

     Its editor gives every element a TextStylePanel and an ElementStylePanel; the second writes
     `element_style` with a border, a radius, padding, an opacity or a shadow, and the SDK's DTO
     had nowhere to put it. `applyContainerStyle` is the same function a SECTION container uses, so
     an element and its section are styled by one implementation.
     */
    private func elementStyle(_ key: String) -> ElementStyleConfig? {
        sectionStyle?.elements?[key]?.container
    }

    private var planNameTextStyle: TextStyleConfig? {
        sectionStyle?.elements?["plan_name"]?.textStyle ?? sectionStyle?.elements?["label"]?.textStyle
    }
    /// the section's name style with this plan's own name type (`label_color` / `label_font_size` /
    /// `label_font_weight`) merged over it, field by field. Unset: the section style exactly.
    /// the plan's own name type over the section's name type for this card's selection state.
    private var planLook: (color: String?, size: CGFloat?, weight: Int?)? {
        PaywallPurchaseElements.planLabelLook(plan, state: isSelected ? cardStyle.nameSelected : cardStyle.nameUnselected)
    }
    private var planNameStyleWithPlanLook: TextStyleConfig? {
        guard let lk = planLook else { return planNameTextStyle }
        let b = planNameTextStyle
        var m = TextStyleConfig(
            font_family: b?.font_family, font_size: lk.size.map { Double($0) } ?? b?.font_size, font_weight: lk.weight ?? b?.font_weight,
            color: b?.color, alignment: b?.alignment, line_height: b?.line_height, letter_spacing: b?.letter_spacing,
            opacity: b?.opacity, text_transform: b?.text_transform
        )
        if let c = lk.color { m.color = c }
        m.text_decoration = b?.text_decoration
        return m
    }
    /// The section's price style with this plan's own price weight (`price_font_weight`) merged over it. Unset: the
    /// section style exactly.
    private var priceTextStyle: TextStyleConfig? {
        let b = sectionStyle?.elements?["price"]?.textStyle
        guard let w = PaywallPurchaseElements.planPriceWeight(plan) else { return b }
        var m = TextStyleConfig(
            font_family: b?.font_family, font_size: b?.font_size, font_weight: w,
            color: b?.color, alignment: b?.alignment, line_height: b?.line_height, letter_spacing: b?.letter_spacing,
            opacity: b?.opacity, text_transform: b?.text_transform
        )
        m.text_decoration = b?.text_decoration
        return m
    }
    private var periodTextStyle: TextStyleConfig? {
        sectionStyle?.elements?["period"]?.textStyle
    }
    private var featureTextStyle: TextStyleConfig? {
        sectionStyle?.elements?["feature"]?.textStyle
    }
    private var trialTextStyle: TextStyleConfig? {
        sectionStyle?.elements?["trial_label"]?.textStyle
    }

    private var cornerRadius: CGFloat { cardStyle.cardCornerRadius ?? 12 }
    private var cardPadding: CGFloat { cardStyle.cardPadding ?? 16 }
    @SwiftUI.Environment(\.paywallAccentHex) private var paywallAccentHex: String?
    private var selectedBorder: Color { Color(hex: cardStyle.selectedBorderColor ?? (AppDNA.brandAccentHex ?? "#6366F1")) }
    private var selectedBg: Color? {
        cardStyle.selectedBgColor.map { Color(hex: $0) }
    }

    /**
     The tile an UNAUTHORED selected plan is painted, and the one place the two platforms
     disagreed about what a plan tile IS.

     This side fell back to the UNSELECTED colour (`isSelected ? (selectedBg ?? unselBg) : unselBg`),
     so with nothing authored the selected and unselected tiles were identical. Android falls back
     to the brand accent at 10% over the page, and so does the server's contrast repair — its own
     log reads `plans.selected_text_color (renderer default, white)->#111827 on #EBF3FE`, and
     #EBF3FE is exactly that tint over white.

     🔴 Two out of three agreeing is what made it dangerous. The repair computes
     `selected_text_color` against the tint, THEN replaces `unselected_bg_color` with #111827 when
     white text fails on it — and because this platform used the unselected colour for the selected
     tile, the selected text became #111827 on a #111827 tile. Measured on a simulator: the whole
     tile band held 5 distinct colours against 325 in the unselected one beside it, which is what
     text at a contrast ratio of 1:1 looks like. The label and the price were simply not there.

     Falling back to the tint here makes the renderer, the other platform and the repair agree, and
     an authored `selected_bg_color` still wins over all of it.
     */
    private var selectedTint: Color {
        let accent = AppDNA.brandAccentHex ?? "#6366F1"
        /*
         * 🔴 The fallback matters as much as the composite. With a known page this returns the
         * OPAQUE hex the repair assumes (#EBF3FE for the default indigo over white), so the text
         * colour it chose is judged against the same colour the eye sees.
         *
         * With NO page — a PlanCard rendered on its own, which is exactly what the visual snapshot
         * tests do — `composite` cannot resolve and the first version of this fell back to the
         * SOLID accent. The snapshot caught it: a card that had been a faint tint came back a block
         * of indigo. Android has always used `brandAccentColor().copy(alpha = 0.1f)`, an alpha
         * colour over whatever is beneath it, so that is the fallback here too.
         */
        return PlanCardTile.color(PlanCardTile.fills(selectedBg: nil, unselectedBg: nil, accent: accent, page: pageBackgroundHex).selected)
    }
    /// Text color applied to plan name / price / subtitle when the card is selected.
    /// Lets you do "white text on a solid green selected card" without overriding
    /// each element's style manually.
    private var selectedTextColor: Color? {
        cardStyle.selectedTextColor.map { Color(hex: $0) }
    }
    /// Border color for non-selected cards. Defaults to a visible light gray
    /// (was white.opacity(0.15) — invisible on light paywall backgrounds).
    private var unselectedBorder: Color {
        if let hex = cardStyle.unselectedBorderColor {
            return Color(hex: hex)
        }
        return Color.gray.opacity(0.3)
    }
    /**
     The unselected tile's text, read off the TILE rather than off the phone.

     It was `.primary`: a system colour, black in light appearance and white in dark, on a paywall
     that forces no colour scheme. A dark-backgrounded paywall opened on a light-appearance phone
     therefore drew black text on a dark tile, while the same document on Android drew white and
     read fine. The author could not see the setting that decided it.

     The tile is `unselected_bg_color`, or white at 10% over the page — so the colour the eye
     actually sees is the composite, and that is what the text is judged against.
     */
    private var unselectedTextColor: Color {
        Color(hex: Self.unselectedTextHex(unselectedBg: cardStyle.unselectedBgColor, pageBackground: pageBackgroundHex))
    }

    /**
     The unselected tile's ink, as a hex.

     🔴 An authored `unselected_bg_color` IS the tile — drawn opaque — so the ink is read off it directly. It used to be
     composited over the page at alpha 1, and over a page with no flat colour (a gradient, an image) `composite`
     returns the page, nil, and `readable(on: nil)` is white: white text on a light authored tile. Android
     reads the authored tile directly (`PaywallTextDefaults.readable(unselectedTileHex)`), and so does the console.
     With no authored tile the tile is white at 10% over the page, as before.
     */
    static func unselectedTextHex(unselectedBg: String?, pageBackground: String?) -> String {
        if let unselectedBg { return PaywallTextDefaults.readableHex(on: unselectedBg) }
        let tile = PaywallTextDefaults.composite(PaywallTextDefaults.light, over: pageBackground, alpha: 0.1)
        return PaywallTextDefaults.readableHex(on: tile)
    }
    /// Resolved text color for the current selection state.
    private var effectiveTextColor: Color {
        if isSelected, let sel = selectedTextColor { return sel }
        return unselectedTextColor
    }
    private var selectedScaleValue: CGFloat { cardStyle.selectedScale ?? 1.0 }

    /// Everything the card gives a plan, deliberately absent: no border, no background, no
    /// badge, no subtitle, no selection control. Just the name and price on one centred line.
    ///
    /// Still a Button, and still calls `onSelect` — the layout this exists for is one prominent
    /// card with "or £4.99/month, cancel anytime" beneath it, and a caption you cannot pick would
    /// be a different thing entirely. Selection is shown by weight rather than a control, because a
    /// radio circle is the card treatment this mode exists to remove.
    @ViewBuilder
    private var textOnlyBody: some View {
        Button(action: onSelect) {
            Text("\(loc?("plan.\(planIndex).name", plan.displayName) ?? plan.displayName) · \(loc?("plan.\(planIndex).price", plan.displayPrice) ?? plan.displayPrice)")
                .font(.system(size: plan.text_only_font_size ?? 13,
                              weight: isSelected ? .semibold : .regular))
                .foregroundColor(Color(hex: plan.text_only_color ?? "#9CA3AF"))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
        }
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .buttonStyle(.plain)
    }

    /// a pack's count, large, over its unit ("15" / "boosts"). The unit falls back to the plan's label.
    @ViewBuilder
    private func packHeader(_ qty: Int) -> some View {
        let unit = plan.unit_label?.trimmingCharacters(in: .whitespaces)
        VStack(alignment: .leading, spacing: 0) {
            Text("\(qty)")
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .foregroundColor(effectiveTextColor)
                .accessibilityIdentifier("paywall.plan.quantity")
            Text(loc?("plan.\(planIndex).unit_label", (unit?.isEmpty == false ? unit! : plan.displayName)) ?? (unit?.isEmpty == false ? unit! : plan.displayName))
                .font(.subheadline.weight(.semibold))
                .foregroundColor(effectiveTextColor.opacity(0.8))
        }
        .accessibilityElement(children: .combine)
    }

    /// The trial / savings colours (`PlanOfferColours`): the authored ones, else the accent and the savings default that
    /// reads at AA on THIS card.
    private var offerColours: (trial: String, savings: String) {
        PlanOfferColours.resolve(trialTextColor: cardStyle.trialTextColor, savingsTextColor: cardStyle.savingsTextColor,
                                 accent: paywallAccentHex ?? (AppDNA.brandAccentHex ?? "#6366F1"),
                                 tile: Self.offerTileHex(selected: isSelected, selectedBg: cardStyle.selectedBgColor,
                                                         unselectedBg: cardStyle.unselectedBgColor, pageBackground: pageBackgroundHex),
                                 page: pageBackgroundHex)
    }

    /**
     The card a savings line is judged against: the authored `selected_bg_color` / `unselected_bg_color`, else the
     page's readable ink at 16% / 10% over the page. That is Android's tile (`selectedTileHex` / `unselectedTileHex`) and
     the console's; on a light page it is darker than this card's own white-10% fill, so a colour that reads on it reads
     here too, and all three renderers pick the same colour.
     */
    static func offerTileHex(selected: Bool, selectedBg: String?, unselectedBg: String?, pageBackground: String?) -> String? {
        if let authored = selected ? selectedBg : unselectedBg { return authored }
        return PaywallTextDefaults.composite(PaywallTextDefaults.readableHex(on: pageBackground), over: pageBackground,
                                             alpha: selected ? 0.16 : 0.1)
    }

    /// The trial line: an authored `trial_text_color` on both rows, unless the selected card flips all its text to
    /// `selected_text_color`; unauthored, the accent (the selected card keeps its text colour, as before).
    private var trialLineColor: Color {
        if isSelected && (selectedTextColor != nil || cardStyle.trialTextColor == nil) { return effectiveTextColor }
        // read off the card as it is drawn here: an unselected card is white at 10% over the page. (A selected card
        // reaches this line only with an authored colour, so its tile decides nothing.)
        let tile = cardStyle.unselectedBgColor ?? PaywallTextDefaults.composite(PaywallTextDefaults.light, over: pageBackgroundHex, alpha: 0.1)
        return Color(hex: PlanOfferColours.resolve(trialTextColor: cardStyle.trialTextColor, savingsTextColor: nil,
                                                   accent: paywallAccentHex ?? (AppDNA.brandAccentHex ?? "#6366F1"),
                                                   tile: tile, page: pageBackgroundHex).trial)
    }

    var body: some View {
        if (plan.display_mode ?? "card") == "text_only" {
            textOnlyBody
        } else {
            cardBody
        }
    }

    // The per-unit, trial and savings lines are their own views. In one closure with the price block, Swift 6.4.2
    // (Xcode 27.2) crashed in a Release (-O) build: SIL CopyPropagation on `cardBody`. Removing any one of the four from
    // the closure compiled. Same views, same order, same modifiers: the VStack flattens them as before.
    @ViewBuilder private var planPerUnitLine: some View {
        if let line = PlanPack.perUnitLine(plan.perUnitPrice, format: loc?("plan.\(planIndex).per_unit_format", plan.per_unit_format ?? PlanPack.defaultPerUnitFormat) ?? plan.per_unit_format) {
            Text(line)
                .font(.caption)
                .foregroundColor(effectiveTextColor.opacity(0.7))
                .accessibilityIdentifier("paywall.plan.per_unit")
        }
    }

    @ViewBuilder private var planTrialLine: some View {
        if let trial = plan.trialLabel {
            // Render `trialLabel` verbatim; the " free trial"
            // suffix for duration-only trials now lives in the computed
            // property (PaywallConfig.swift) so every layout + Android match.
            Group {
                if let ts = trialTextStyle {
                    Text(loc?("plan.\(planIndex).trial", trial) ?? trial)
                        .applyTextStyle(ts, defaults: TextStyleDefaults(
                            font: .caption, size: 12, weight: 400,
                            color: trialLineColor),
                            colorOverride: isSelected && selectedTextColor != nil ? effectiveTextColor : nil)
                } else {
                    Text(loc?("plan.\(planIndex).trial", trial) ?? trial)
                        .font(.caption)
                        .foregroundColor(trialLineColor)
                }
            }
            .paywallTextPitch("plan.trial", fontSize: trialTextStyle?.font_size ?? 12, family: trialTextStyle?.font_family,
                              weight: trialTextStyle?.font_weight ?? 400, authoredLineHeight: trialTextStyle?.line_height)
            // The trial label's authored container.
            .applyElementStyle(elementStyle("trial_label"))
        }
    }

    @ViewBuilder private var planSavingsLine: some View {
        if showSavings, let savings = plan.savings_text, !savings.isEmpty {
            Text(loc?("plan.\(planIndex).savings", savings) ?? savings)
                .font(.caption2.bold())
                .foregroundColor(isSelected && selectedTextColor != nil ? effectiveTextColor : Color(hex: offerColours.savings))
        }
    }

    @ViewBuilder
    private var cardBody: some View {
        Button(action: {
            Log.debug("[PlanCard] tapped plan \(plan.id ?? "nil")")
            onSelect()
        }) {
            VStack(spacing: 0) {
                // `badge_position: top_banner`: the badge as a strip the card's full width across its top,
                // in the card's top radius with square bottom corners.
                if badgeIsBanner, !badgeIsBottomBanner, let badge = PaywallPlanBadge.text(plan.badge) {
                    topBanner(badge)
                }
                // Plan image (if enabled)
                if showImage, let imgUrl = plan.image_url, let url = URL(string: imgUrl) {
                    BundledAsyncImage(url: url) { img in
                        img.resizable().scaledToFill()
                    } placeholder: {
                        Color.gray.opacity(0.1)
                    }
                    .frame(height: 80)
                    .clipped()
                }

                // `price_layout: trailing_stacked`: the price column tops out with the plan's name, as the console's
                // `items-start` row and Android's `Alignment.Top` draw it; it was centred against a two-line name.
                // a LEADING selection circle is centred on the whole row (the console's `self-center`), also when a
                // `trailing_stacked` row tops its name and price out together (G10 round F: it sat on the name's line).
                HStack(alignment: .center) {
                    // `radio_position: leading`: the selection circle before the plan's text (Android / console same).
                    if radioPositionValue == "leading" && plan.packQuantity == nil {
                        selectionCircle
                            .padding(.trailing, 4)
                            .accessibilityIdentifier("paywall.plan.selection_circle.leading")
                    }
                HStack(alignment: PaywallPurchaseElements.planRowAlignment(cardStyle.priceLayout) == "top" ? .top : .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        // Row 1: Name + inline badge. a PACK leads with its count, large, and its unit.
                        HStack(spacing: 8) {
                            if let qty = plan.packQuantity {
                                packHeader(qty)
                            } else {
                            Group {
                                if let ts = planNameStyleWithPlanLook {
                                    Text(loc?("plan.\(planIndex).name", plan.displayName) ?? plan.displayName)
                                        // Merged over the unstyled `.headline` name. A plan's own name colour
                                        // beats the selected colour, as its `price_color` does.
                                        .applyTextStyle(ts, defaults: TextStyleDefaults(
                                            font: .headline, size: 17, weight: 600, color: effectiveTextColor),
                                            colorOverride: planLook?.color == nil && isSelected && selectedTextColor != nil ? effectiveTextColor : nil)
                                } else {
                                    Text(loc?("plan.\(planIndex).name", plan.displayName) ?? plan.displayName)
                                        .font(.headline)
                                        .foregroundColor(effectiveTextColor)
                                }
                            }
                            // an unauthored line height is the console's (plan.name, text-sm 20/14).
                            .paywallTextPitch("plan.name", fontSize: planNameStyleWithPlanLook?.font_size ?? 17,
                                              family: planNameStyleWithPlanLook?.font_family, weight: planNameStyleWithPlanLook?.font_weight ?? 600,
                                              authoredLineHeight: planNameStyleWithPlanLook?.line_height)
                            // `plan_name` falls back to `label`, exactly as its text style does.
                            .applyElementStyle(elementStyle("plan_name") ?? elementStyle("label"))
                            }

                            if let badge = plan.badge, badgePositionValue == "inline" {
                                badgeView(badge)
                            }
                            // `trailing`: at the name row's trailing edge, inside the card (Android / console same).
                            if let badge = plan.badge, badgePositionValue == "trailing" {
                                Spacer(minLength: 8)
                                badgeView(badge)
                                    .accessibilityIdentifier("paywall.plan.badge_trailing")
                            }
                        }

                        // Subtitle above price (if configured)
                        if showSubtitle && cardStyle.subtitlePosition == "above_price",
                           let desc = plan.description, !desc.isEmpty {
                            planSubtitleView(desc)
                        }

                        // Row 2: Price display, in whichever layout preset the author picked (or at the trailing edge)
                        if !priceIsTrailingStacked {
                            priceBlockView
                        }

                        // the per-unit price, in the drawn price's own currency ("$0.67 each").
                        planPerUnitLine

                        planTrialLine

                        // Subtitle below price (default position) or below name
                        if showSubtitle && cardStyle.subtitlePosition != "above_price",
                           let desc = plan.description, !desc.isEmpty {
                            planSubtitleView(desc)
                        }

                        // Divider between price/subtitle and features
                        if cardStyle.showDivider {
                            Divider()
                                .background(Color(hex: cardStyle.dividerColor ?? "#E5E7EB"))
                                .padding(.vertical, 2)
                        }

                        // Savings text
                        planSavingsLine

                        // Per-plan features
                        if showFeatures, let features = plan.features, !features.isEmpty {
                            VStack(alignment: .leading, spacing: 2) {
                                ForEach(features, id: \.self) { feat in
                                    HStack(spacing: 4) {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 9, weight: .bold))
                                            .foregroundColor(isSelected && selectedTextColor != nil ? effectiveTextColor : Color(hex: paywallAccentHex ?? (AppDNA.brandAccentHex ?? "#6366F1")))
                                        // `featureTextStyle` was RESOLVED and never
                                        // applied: the console's Style tab offers a per-plan
                                        // feature text style, the DTO decoded it, and the view
                                        // drew a hardcoded `.caption2`. A computed property that
                                        // nothing reads is not a compile error in Swift, so this
                                        // sat here silently. Its container goes on beside it.
                                        Group {
                                            if let ts = featureTextStyle {
                                                Text(feat)
                                                    .applyTextStyle(ts, defaults: TextStyleDefaults(
                                                        font: .caption2, size: 11, weight: 400,
                                                        color: PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7)),
                                                        colorOverride: isSelected && selectedTextColor != nil ? effectiveTextColor.opacity(0.85) : nil)
                                            } else {
                                                Text(feat)
                                                    .font(.caption2)
                                                    // `.secondary` follows the PHONE; the page
                                                    // is in the document. See `pageBackgroundHex`.
                                                    .foregroundColor(isSelected && selectedTextColor != nil
                                                                     ? effectiveTextColor.opacity(0.85)
                                                                     : PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7))
                                            }
                                        }
                                        .applyElementStyle(elementStyle("feature"))
                                    }
                                }
                            }
                        }
                    }
                    // A trailing badge needs the name row to reach the card's trailing edge.
                    .frame(maxWidth: badgePositionValue == "trailing" ? .infinity : nil, alignment: .leading)

                    Spacer()

                    // Plan icon
                    if showIcon, let iconName = plan.icon, !iconName.isEmpty {
                        Image(systemName: iconName)
                            .font(.title3)
                            // The plan icon, off the page rather than off the phone.
                            .foregroundColor(isSelected && selectedTextColor != nil
                                             ? effectiveTextColor
                                             : PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7))
                            .padding(.trailing, 4)
                    }

                    if priceIsTrailingStacked {
                        trailingStackedPriceView
                    }

                    // a pack card shows its selection by its border and tint alone: the radio
                    // circle would cost a narrow pack tile the room its count and price need.
                    if radioPositionValue == "trailing" && plan.packQuantity == nil {
                        selectionCircle
                    }
                }
                }
                .padding(cardPadding)
                .contentShape(Rectangle()) // Make entire card area tappable including Spacer gaps

                if badgeIsBottomBanner, let badge = PaywallPlanBadge.text(plan.badge) {
                    bottomBanner(badge)
                }
            }
            // the border sits OUTSIDE the padding, as the console's border-box card draws it (border + card_padding +
            // content + card_padding + border; 2 selected, 1 not); `.strokeBorder` below draws in this band.
            .padding(PlanBorderWidth.width(cardStyle, selected: isSelected))
            .frame(maxWidth: .infinity, alignment: .leading)
            // console card_height → minimum card height (matches Android heightIn(min:)
            // + PaywallPreview minHeight). nil param is unspecified, so it never forces a 0 floor.
            .frame(minHeight: cardStyle.cardHeight)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill({
                        // Default the UNSELECTED card to a subtle translucent overlay
                        // (matches Android PaywallActivity `Color.White.copy(alpha = 0.1f)`), NOT
                        // `Color(.systemBackground)`. systemBackground resolves to solid WHITE under a
                        // light color scheme, so on a dark paywall the unselected card was a glaring
                        // white box that also hid its (white, config-set) text — and made the selected
                        // dark card look *less* prominent than the unselected one. A 10% white overlay
                        // recedes on dark backgrounds and lets the selected card + its border stand out,
                        // matching Android + the console preview. Explicit unselected_bg_color still wins.
                        let unselBg = cardStyle.unselectedBgColor.map { Color(hex: $0) } ?? Color.white.opacity(0.1)
                        // An unauthored SELECTED tile is the accent tint, not the unselected
                        // colour. See `selectedTint`.
                        return isSelected ? (selectedBg ?? selectedTint) : unselBg
                    }())
            )
            .overlay(
                // .strokeBorder draws entirely INSIDE the path so the stroke
                // aligns cleanly with the fill's rounded corners. Previous
                // `.stroke` drew centered on the edge (half outside), which
                // showed up as thicker-looking corners than straight sides.
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(isSelected ? selectedBorder : unselectedBorder, lineWidth: PlanBorderWidth.width(cardStyle, selected: isSelected))
            )
            .shadow(
                color: (cardStyle.cardShadow != nil && cardStyle.cardShadow != "none" && cardStyle.cardShadow != "false")
                    ? .black.opacity(0.1) : .clear,
                radius: cardStyle.cardShadow == "sm" ? 2 : cardStyle.cardShadow == "lg" ? 8 : 4,
                x: 0,
                y: cardStyle.cardShadow == "sm" ? 1 : cardStyle.cardShadow == "lg" ? 4 : 2
            )
            // Badge as .overlay instead of a ZStack sibling — extends beyond the
            // card's bounds without being clipped, and doesn't affect the card's
            // intrinsic size (important in LazyVGrid cells where width is
            // constrained). .allowsHitTesting(false) so tapping the badge still
            // registers as a card tap.
            .overlay(alignment: badgeAlignment) {
                if let badge = plan.badge, badgePositionValue != "inline", badgePositionValue != "trailing", !badgeIsBanner {
                    badgeView(badge)
                        .fixedSize()
                        // Keep the pill sitting ON the card's top edge — half
                        // above, half inside — at any font size. The estimated
                        // badge height is `font + vertical padding` (4 + 4);
                        // offsetting by half of that gives the classic
                        // straddle-the-edge look and scales with bigger fonts
                        // instead of staying stuck at -10pt.
                        .offset(y: -(((cardStyle.badgeFontSize ?? 11) + 8) / 2))
                        .allowsHitTesting(false)
                }
            }
        }
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .contentShape(Rectangle())
        .buttonStyle(.plain)
        // Reserve vertical space for the badge's overhang so it doesn't get
        // clipped by the parent cell / section. Matches the offset above +
        // a small buffer for the border / shadow.
        .padding(.top, plan.badge != nil && badgePositionValue != "inline" && badgePositionValue != "trailing" && !badgeIsBanner
            ? max(12, ((cardStyle.badgeFontSize ?? 11) + 8) / 2 + 2)
            : 0)
        // scaleEffect removed — it created a compositing layer that allowed
        // content to visually overflow cell bounds in grid layouts. Selection
        // emphasis comes from border width (2pt selected vs 1pt unselected),
        // selected_bg_color and selected_text_color.
        .animation(.easeInOut(duration: 0.2), value: isSelected)
    }

    // MARK: - Price block

    private var strikeGap: CGFloat { cardStyle.strikethroughGap ?? 4 }
    private var strikeColor: Color { Color(hex: cardStyle.strikethroughColor ?? "#9CA3AF") }

    /// The struck "was" price. `strikethrough_font_size` is honoured when authored; the
    /// `.caption` fallback is what shipped before, so unauthored paywalls are unchanged.
    @ViewBuilder
    private func struckPriceView(_ original: String) -> some View {
        if let size = cardStyle.strikethroughFontSize {
            Text(original).font(.system(size: size)).strikethrough().foregroundColor(strikeColor)
        } else {
            Text(original).font(.caption).strikethrough().foregroundColor(strikeColor)
        }
    }

    /// This plan's own price colour, which beats BOTH the section's `elements.price` style
    /// and the selected/unselected text colour. Section styling paints every plan the same; the
    /// point of this field is to make one tier's price stand out from the others, so anything that
    /// could override it would defeat it.
    private var planPriceColor: Color? {
        plan.price_color.flatMap { $0.isEmpty ? nil : Color(hex: $0) }
    }

    /**
     The billing period, drawn SMALL beside the price.

     `periodTextStyle` was declared on this view and read by nothing: the period was folded into
     `displayPrice` here while Android rendered `plan.period` at five sites, so one document gave
     two different screens. Nothing could author it either — `PlanSchema` had no `period` and 0 of
     81 production plans carried one — so this ships with its console control and its schema field
     (Rule 8), and every existing paywall is unchanged because every existing paywall leaves it
     empty.

     Deliberately NOT appended to `displayPrice`: an author who writes "$9.99/mo" in the price and
     leaves this empty keeps exactly what they have, and one who wants the period styled smaller
     moves it here.
     */
    @ViewBuilder
    private var periodView: some View {
        // `displayPeriod`: an authored period wins, and a plan that authored
        // none now reads the STORE's, phrased in the device's language.
        if let period = plan.displayPeriod, !period.isEmpty {
            Group {
                if let ts = periodTextStyle {
                    Text(loc?("plan.\(planIndex).period", period) ?? period)
                        .applyTextStyle(ts, defaults: TextStyleDefaults(
                            font: .caption, size: 12, weight: 400,
                            color: isSelected && selectedTextColor != nil
                                ? effectiveTextColor.opacity(0.7) : PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7)))
                } else {
                    Text(loc?("plan.\(planIndex).period", period) ?? period)
                        .font(.caption)
                        .foregroundColor(isSelected && selectedTextColor != nil
                            ? effectiveTextColor.opacity(0.7) : PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7))
                }
            }
            .paywallTextPitch("plan.period", fontSize: periodTextStyle?.font_size ?? 12, family: periodTextStyle?.font_family,
                              weight: periodTextStyle?.font_weight ?? 400, authoredLineHeight: periodTextStyle?.line_height)
            .applyElementStyle(elementStyle("period"))
        }
    }

    @ViewBuilder
    private var currentPriceView: some View {
        Group {
            if let ts = priceTextStyle {
                Text(loc?("plan.\(planIndex).price", plan.displayPrice) ?? plan.displayPrice)
                    // The override goes INTO the style call: chained after it, it never reached the text.
                    .applyTextStyle(ts, defaults: TextStyleDefaults(
                        font: .subheadline.bold(), size: 15, weight: 700, color: effectiveTextColor),
                        colorOverride: planPriceColor ?? (isSelected && selectedTextColor != nil ? effectiveTextColor : nil))
            } else {
                Text(loc?("plan.\(planIndex).price", plan.displayPrice) ?? plan.displayPrice)
                    .font(.subheadline.bold())
                    .foregroundColor(planPriceColor ?? effectiveTextColor)
            }
        }
        .paywallTextPitch("plan.price", fontSize: priceTextStyle?.font_size ?? 15, family: priceTextStyle?.font_family,
                          weight: priceTextStyle?.font_weight ?? 700, authoredLineHeight: priceTextStyle?.line_height)
        .applyElementStyle(elementStyle("price"))
    }

    /// `headline_stacked` mirrors the console preview: the current price large on its own
    /// line, with the struck was-price and the real charged total side by side underneath.
    /// Anything else falls through to the inline arrangement that shipped before, so
    /// existing paywalls render byte-identically.
    @ViewBuilder
    private var priceBlockView: some View {
        if (cardStyle.priceLayout ?? "inline") == "headline_stacked" {
            VStack(alignment: .leading, spacing: 2) {
                // The period rides WITH the price on both layouts, baseline-aligned so a
                // small "/month" sits on the price's baseline rather than centred against it.
                priceAndPeriodView
                if struckWithPrice != nil || plan.price_total_display?.isEmpty == false {
                    HStack(spacing: strikeGap) {
                        if let original = struckWithPrice {
                            struckPriceView(original)
                        }
                        if let total = plan.price_total_display, !total.isEmpty {
                            if let size = cardStyle.strikethroughFontSize {
                                Text(total).font(.system(size: size)).foregroundColor(effectiveTextColor)
                            } else {
                                Text(total).font(.caption).foregroundColor(effectiveTextColor)
                            }
                        }
                    }
                }
            }
        } else {
            HStack(spacing: strikeGap) {
                if let original = struckWithPrice {
                    struckPriceView(original)
                }
                priceAndPeriodView
            }
        }
    }

    /**
     The price and its period, which may wrap BETWEEN each other and never inside the number.

     🔴 They were a bare `HStack`, so when the store's price was longer than the authored one
     ("$14.99" for "$3,99") in a narrow side-by-side card, SwiftUI compressed both texts and the
     price wrapped mid-number: "$14.9 /month" with a stray "9" on the line below — a wrong price,
     on the line a buyer reads before paying.

     Now: side by side when both fit at their natural width (byte-identical to before, which is
     every paywall whose price already fitted). Otherwise the period drops BELOW the price as a
     unit, and the price stays on ONE line, shrinking to fit only if it alone is too wide.
     */
    @ViewBuilder
    private var priceAndPeriodView: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                currentPriceView.fixedSize(horizontal: true, vertical: false)
                periodView.fixedSize(horizontal: true, vertical: false)
            }
            VStack(alignment: .leading, spacing: 0) {
                currentPriceView.lineLimit(1).minimumScaleFactor(0.5)
                periodView.lineLimit(1).minimumScaleFactor(0.7)
            }
        }
    }

    /// The subtitle renders as a coloured pill when the product
    /// authored one, and as plain text otherwise. The pill hugs its text rather than
    /// filling the row, which is what makes it read as a badge instead of a banner.
    // MARK: - Subtitle helper
    @ViewBuilder
    private func planSubtitleView(_ desc: String) -> some View {
        let text = loc?("plan.\(planIndex).description", desc) ?? desc
        if let badge = plan.description_badge, badge.enabled == true {
            Text(text)
                .font(.caption)
                .fontWeight(.medium)
                .foregroundColor(Color(hex: badge.text_color ?? "#FFFFFF"))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color(hex: badge.bg_color ?? "#15803D"))
                .cornerRadius(badge.corner_radius ?? 6)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            // The plan's own subtitle type wins over the section style, for the same reason
            // the price colour does. `fixedSize(vertical:)` is what lets it WRAP to its two lines
            // rather than truncate: `lineLimit(2)` alone caps the count, it does not grant the
            // height, and in a tight card the second line was being clipped away.
            // the struck original price leads the line, in the strikethrough colour (its own colour wins).
            ((struckInline.map { Text($0).strikethrough().foregroundColor(strikeColor) + Text(" ") } ?? Text("")) + Text(text))
                .modifier(PlanSubtitleType(element: sectionStyle?.elements?["description"]?.textStyle, ownSize: plan.subtitle_font_size.map { Double($0) },
                                           ownColor: plan.subtitle_color.flatMap { $0.isEmpty ? nil : Color(hex: $0) },
                                           selectedInk: isSelected && selectedTextColor != nil ? effectiveTextColor.opacity(0.8) : nil,
                                           ink: PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7)))
                .multilineTextAlignment(subtitleAlignment)
                .paywallTextPitch("plan.subtitle", fontSize: plan.subtitle_font_size.map { Double($0) } ?? sectionStyle?.elements?["description"]?.textStyle?.font_size ?? 12,
                                  family: sectionStyle?.elements?["description"]?.textStyle?.font_family,
                                  weight: sectionStyle?.elements?["description"]?.textStyle?.font_weight ?? 400,
                                  authoredLineHeight: sectionStyle?.elements?["description"]?.textStyle?.line_height)
                .frame(maxWidth: .infinity, alignment: subtitleFrameAlignment)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// `subtitle_align` for both the text's own wrapping and the frame it sits in. Setting only
    /// `multilineTextAlignment` centres the SECOND line under the first while the block stays
    /// left-hugging, which reads as a bug rather than a centred subtitle.
    private var subtitleAlignment: TextAlignment {
        switch plan.subtitle_align {
        case "center": return .center
        case "right": return .trailing
        default: return .leading
        }
    }

    private var subtitleFrameAlignment: Alignment {
        switch plan.subtitle_align {
        case "center": return .center
        case "right": return .trailing
        default: return .leading
        }
    }

    // MARK: - Badge helpers

    // The console writes HYPHENATED positions ("top-left"/"top-right"/"top-center"), but
    // the switch matched only UNDERSCORED constants, so every authored value hit the default. Normalize
    // hyphen→underscore. Also: the default was `.topLeading` while the nil-fallback is "top_right"
    // (`.topTrailing`) and Android's `else` is TopEnd (top-right) — so an authored "top-right" landed on
    // the OPPOSITE corner per platform. Default is now `.topTrailing` (top-right) on both; top_center added.
    private var badgePositionValue: String { PaywallPlanBadge.cardPosition(cardStyle.badgePosition) }
    /// `radio_position`: `leading`, `trailing` (default) or `none`.
    private var radioPositionValue: String { PaywallPurchaseElements.radioPosition(raw: cardStyle.radioPosition) }
    /// The selection circle: `radio_color` / `radio_unselected_color` when authored, else the selected text (or border)
    /// colour and the unselected border, as before.
    @ViewBuilder
    private var selectionCircle: some View {
        let sel = cardStyle.radioColor.map { Color(hex: $0) } ?? selectedTextColor ?? selectedBorder
        let unsel = cardStyle.radioUnselectedColor.map { Color(hex: $0) } ?? unselectedBorder
        if let look = cardStyle.indicator {
            // an authored `radio_style` / `radio_unselected_style` / `radio_size`: the drawn indicator, its check
            // inked readable on the selected colour (Android / console same).
            let selHex = cardStyle.radioColor ?? cardStyle.selectedTextColor ?? cardStyle.selectedBorderColor ?? (AppDNA.brandAccentHex ?? "#6366F1")
            PaywallPlanIndicatorView(look: look, selected: isSelected, sel: sel, unsel: unsel,
                                     checkInk: PaywallTextDefaults.readable(on: selHex))
                .accessibilityIdentifier("paywall.plan.indicator")
        } else {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundColor(isSelected ? sel : unsel)
        }
    }
    /// the badge is the full-width strip across the card's top, not a straddling pill.
    private var badgeIsBanner: Bool { badgePositionValue == "top_banner" || badgePositionValue == "bottom_banner" }
    /// `badge_position: bottom_banner`: the badge as a strip across the card's bottom, under a hairline.
    private var badgeIsBottomBanner: Bool { badgePositionValue == "bottom_banner" }
    /// `price_layout: trailing_stacked`: the price at the row's trailing edge with its period on a line beneath it.
    private var priceIsTrailingStacked: Bool { PaywallPurchaseElements.isTrailingStackedPrice(cardStyle.priceLayout) }

    private var badgeAlignment: Alignment {
        switch badgePositionValue {
        case "top_left": return .topLeading
        case "top_center": return .top
        case "top_right": return .topTrailing
        default: return .topTrailing
        }
    }

    /// the full-width badge strip. The badge's own fill and text colour, so it matches the pill it replaces.
    private func topBanner(_ badge: String) -> some View {
        Text(loc?("plan.\(planIndex).badge", badge) ?? badge)
            .font(.system(size: cardStyle.badgeFontSize ?? 12, weight: .bold))
            .foregroundColor(Color(hex: cardStyle.badgeTextColor ?? "#FFFFFF"))
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(PaywallBadgeFill.view(cardStyle))
            .clipShape(TopRoundedRectangle(radius: cornerRadius))
            .accessibilityIdentifier("paywall.plan.badge_banner")
    }

    /// The bottom strip: a hairline, then the section's `badge_icon` and the badge text, centred, across the card. The
    /// badge's fill only when one is authored (else the card's own), its text colour else the card's ink.
    private func bottomBanner(_ badge: String) -> some View {
        let fg = cardStyle.badgeTextColor.map { Color(hex: $0) } ?? effectiveTextColor
        let authoredFill = cardStyle.badgeBgColor != nil || (cardStyle.badgeGradient?.stops?.count ?? 0) >= 2
        return VStack(spacing: 0) {
            Rectangle().fill((isSelected ? selectedBorder : unselectedBorder).opacity(0.6)).frame(height: 1)
            HStack(spacing: 8) {
                if let ref = NamedIcon.reference(cardStyle.badgeIcon, size: Double(cardStyle.badgeFontSize ?? 13) + 4) {
                    IconView(ref: ref, size: (cardStyle.badgeFontSize ?? 13) + 4).foregroundColor(fg)
                }
                Text(loc?("plan.\(planIndex).badge", badge) ?? badge)
                    .font(.system(size: cardStyle.badgeFontSize ?? 13, weight: .bold))
                    .foregroundColor(fg)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Group { if authoredFill { PaywallBadgeFill.view(cardStyle) } else { Color.clear } })
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("paywall.plan.badge_bottom_banner")
    }

    /// The trailing price: the price, with the period on its own line beneath, right-aligned.
    private var trailingStackedPriceView: some View {
        VStack(alignment: .trailing, spacing: 2) {
            if let original = struckWithPrice {
                struckPriceView(original)
            }
            currentPriceView.lineLimit(1).fixedSize()
            periodView
        }
        .multilineTextAlignment(.trailing)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("paywall.plan.price_trailing")
    }

    /// The card's badge: the one shared `PlanBadgeView`, which the plan layouts that are not cards
    /// (`pill_selector`, `segmented_toggle`, `product_as_cta`) draw too.
    private func badgeView(_ badge: String) -> some View {
        PlanBadgeView(text: loc?("plan.\(planIndex).badge", badge) ?? badge, cardStyle: cardStyle, sectionStyle: sectionStyle)
    }
}

/// Helper to hold plan card styling values extracted from section data.
struct PlanCardStyle {
    var cardCornerRadius: CGFloat? = nil
    var cardPadding: CGFloat? = nil
    var cardGap: CGFloat? = nil
    var cardHeight: CGFloat? = nil  // Minimum plan-card height in pt (console card_height); applied as .frame(minHeight:)
    var cardShadow: String? = nil  // "none", "sm", "md", "lg", or "true"/"false"
    var badgePosition: String? = nil
    var badgeStyle: String? = nil
    var badgeBgColor: String? = nil
    var badgeGradient: PaywallGradient? = nil
    var badgeTextColor: String? = nil
    var selectedBorderColor: String? = nil
    var selectedBgColor: String? = nil
    var selectedTextColor: String? = nil      // Flips plan text colors when selected
    var trialTextColor: String? = nil         // The trial line's colour (`PlanOfferColours`)
    var savingsTextColor: String? = nil       // The savings line's colour (`PlanOfferColours`)
    var unselectedBorderColor: String? = nil  // Default subtle gray when nil
    var unselectedBgColor: String? = nil      // Default system background when nil; supports "transparent"
    var selectedScale: CGFloat? = nil
    // Badge enhancements (#12)
    var badgeBorderColor: String? = nil
    var badgeBorderWidth: CGFloat? = nil
    /// the cards' border widths (`PlanBorderWidth`); unset = 2 selected, 1 not.
    var selectedBorderWidth: CGFloat? = nil
    var unselectedBorderWidth: CGFloat? = nil
    var badgeIcon: String? = nil      // SF Symbol or emoji before badge text
    // Badge font size (pt). Authored flat in the console; the SDK also
    // honors `sectionStyle.elements.badge.textStyle.font_size` via
    // `badgeTextStyle`, but this flat field is simpler for most customers.
    var badgeFontSize: CGFloat? = nil
    // Plan card extras
    var subtitlePosition: String? = nil  // "below_name", "below_price" (default), "above_price"
    var showDivider: Bool = false        // Divider line between price and features
    var dividerColor: String? = nil
    var strikethroughColor: String? = nil  // Color of struck-through original_price_display
    // Size of the struck price and its gap to the current price were
    // hardcoded, so authors could set the colour but nothing else.
    var strikethroughFontSize: CGFloat? = nil
    var strikethroughGap: CGFloat? = nil
    // "inline" (default, unchanged) or "headline_stacked".
    var priceLayout: String? = nil
    /// the struck original price leads the subtitle line (`strikethrough_position: before_subtitle`).
    var strikethroughBeforeSubtitle: Bool = false
    // `radio_position` and the circle's colours (`radio_color`, `radio_unselected_color`).
    var radioPosition: String? = nil
    var radioColor: String? = nil
    var radioUnselectedColor: String? = nil
    /// the drawn indicator (`radio_style` / `radio_unselected_style` / `radio_size`); nil = the SF Symbol circle.
    var indicator: PaywallPlanIndicator? = nil
    // `carousel_card_layout`: `stacked` (default) or `name_row`.
    var carouselCardLayout: String? = nil
    /// `show_page_dots` on a `carousel_cards` section: dots only when exactly `true`.
    var showPageDots: Bool = false
    /// the plan name's colour and size on the selected card and on the others (`planNameState`).
    var nameSelected: (color: String?, size: CGFloat?) = (nil, nil)
    var nameUnselected: (color: String?, size: CGFloat?) = (nil, nil)
    /// `grouped_list` row variant and selection indicator (`PaywallVariantLooks.planRow`).
    var rowStyle: String? = nil
    var selectionIndicator: String? = nil
    // Show flags
    var showIcon: Bool = false
    var showImage: Bool = false
    var showSubtitle: Bool = false
    var showFeatures: Bool = false
    var showSavings: Bool = false

    init() {}

    init(from data: PaywallSectionData?) {
        self.rowStyle = data?.rowStyle
        self.selectionIndicator = data?.selectionIndicator
        self.cardCornerRadius = data?.cardCornerRadius
        self.cardPadding = data?.cardPadding
        self.cardGap = data?.cardGap
        self.cardHeight = data?.cardHeight
        // card_shadow can be Bool or String ("none", "sm", "md", "lg")
        if let val = data?.cardShadow?.value {
            if let b = val as? Bool { self.cardShadow = b ? "md" : "none" }
            else if let s = val as? String { self.cardShadow = s }
        }
        self.badgePosition = data?.badgePosition
        self.badgeStyle = data?.badgeStyle
        self.badgeBgColor = data?.badgeBgColor
        self.badgeGradient = data?.badgeGradient
        self.badgeTextColor = data?.badgeTextColor
        self.selectedBorderColor = data?.selectedBorderColor
        self.selectedBgColor = data?.selectedBgColor
        self.selectedTextColor = data?.selectedTextColor
        self.trialTextColor = data?.trialTextColor
        self.savingsTextColor = data?.savingsTextColor
        self.unselectedBorderColor = data?.unselectedBorderColor
        self.unselectedBgColor = data?.unselectedBgColor
        self.selectedScale = data?.selectedScale
        self.badgeBorderColor = data?.badgeBorderColor
        self.badgeBorderWidth = data?.badgeBorderWidth
        self.selectedBorderWidth = data?.selectedBorderWidth
        self.unselectedBorderWidth = data?.unselectedBorderWidth
        self.badgeIcon = data?.badgeIcon
        self.badgeFontSize = data?.badgeFontSize
        self.subtitlePosition = data?.subtitlePosition
        self.showDivider = data?.showDivider ?? false
        self.dividerColor = data?.dividerColor
        self.strikethroughColor = data?.strikethroughColor
        self.strikethroughFontSize = data?.strikethroughFontSize
        self.strikethroughGap = data?.strikethroughGap
        self.priceLayout = data?.priceLayout
        self.strikethroughBeforeSubtitle = PaywallPurchaseElements.strikethroughPosition(data) == "before_subtitle"
        self.radioPosition = data?.radioPosition
        self.radioColor = PaywallPurchaseElements.radioColors(data).selected
        self.radioUnselectedColor = PaywallPurchaseElements.radioColors(data).unselected
        self.indicator = PaywallPlanIndicator.resolve(data)
        self.carouselCardLayout = data?.carouselCardLayout
        self.showPageDots = PaywallCarouselLook.showsDots(data?.showPageDots?.value)
        self.nameSelected = PaywallPurchaseElements.planNameState(data, selected: true)
        self.nameUnselected = PaywallPurchaseElements.planNameState(data, selected: false)
        self.showIcon = data?.showPlanIcons ?? false
        self.showImage = data?.showPlanImages ?? false
        self.showSubtitle = data?.showPlanSubtitles ?? false
        self.showFeatures = data?.showPlanFeatures ?? false
        self.showSavings = data?.showSavings ?? false
    }
}

/// Type-erased AnyShape for badge styling.
struct AnyShape: Shape {
    private let _path: (CGRect) -> Path

    init<S: Shape>(_ shape: S) {
        _path = { rect in shape.path(in: rect) }
    }

    func path(in rect: CGRect) -> Path {
        _path(rect)
    }
}

/// Conditional view modifier helper.
extension View {
    @ViewBuilder
    func `if`<Transform: View>(_ condition: Bool, transform: (Self) -> Transform) -> some View {
        if condition {
            transform(self)
        } else {
            self
        }
    }
}

/// The selection circle a plan card draws at its top trailing corner, in the layouts whose cards stack
/// their content down the middle (mini cards, single hero, carousel cards) and so have no row end for
/// the circle `PlanCard` draws. The colours are `PlanCard`'s. Android `PlanCard` draws the same.
struct PlanSelectionCircle: View {
    let isSelected: Bool
    let cardStyle: PlanCardStyle

    var body: some View {
        let selected = Color(hex: cardStyle.selectedTextColor ?? cardStyle.selectedBorderColor ?? (AppDNA.brandAccentHex ?? "#6366F1"))
        let unselected = cardStyle.unselectedBorderColor.map { Color(hex: $0) } ?? Color.gray.opacity(0.3)
        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
            .font(.system(size: 20))
            .foregroundColor(isSelected ? selected : unselected)
            .padding(8)
            .accessibilityHidden(true)
    }
}

/// A plan subtitle's type: the plans section's `description` element under the plan's own size and colour (Android
/// `PlanSubtitleText`, the console's `renderSubtitle`). With no element it is the caption it always was.
struct PlanSubtitleType: ViewModifier {
    let element: TextStyleConfig?
    let ownSize: Double?
    let ownColor: Color?
    let selectedInk: Color?
    let ink: Color

    func body(content: Content) -> some View {
        if let element {
            var style = element
            if let ownSize { style.font_size = ownSize }
            return AnyView(content.applyTextStyle(style, defaults: TextStyleDefaults(font: .caption, size: 12, weight: 400, color: ink),
                                                  colorOverride: ownColor ?? selectedInk))
        }
        return AnyView(content.font(ownSize.map { Font.system(size: $0) } ?? .caption).foregroundColor(ownColor ?? selectedInk ?? ink))
    }
}
