import SwiftUI

/// Three paywall elements that sit around the purchase: the consent checkbox that gates the CTA, the CTA's second
/// line, and the timeline's icon-disc look. The decisions live here so the renderer's arms and the shared fixture
/// `dto_parsing/paywall_purchase_elements` read one rule. Mirrors Android `PaywallPurchaseElements.kt` and the console
/// preview.
///
/// Absent keys draw exactly what was drawn before: no checkbox, a one-line CTA, the small dot timeline.
enum PaywallPurchaseElements {
    /// An opaque panel behind the whole pinned group, rounded at the top (`pinned_panel_color`, `pinned_panel_radius`
    /// default 24). Nil = the page shows through, today's look.
    static func pinnedPanel(_ data: PaywallSectionData?) -> (hex: String, radius: CGFloat)? {
        guard let hex = data?.pinnedPanelColor?.trimmingCharacters(in: .whitespaces), !hex.isEmpty else { return nil }
        return (hex, max(0, data?.pinnedPanelRadius ?? 24))
    }
    /// a fade into the pinned group: `pinned_fade_color` (trimmed, non-blank) paints the group on that colour
    /// and a fade from clear to it over `pinned_fade_height` (16-200, default 64) is drawn ABOVE the group, over the
    /// body's last rows. An authored panel wins (nil). Android `PaywallPurchaseElements.pinnedFade`, console `pinnedFade`.
    static func pinnedFade(_ data: PaywallSectionData?) -> (hex: String, height: CGFloat)? {
        guard let hex = data?.pinnedFadeColor?.trimmingCharacters(in: .whitespaces), !hex.isEmpty,
              pinnedPanel(data) == nil else { return nil }
        return (hex, min(max(data?.pinnedFadeHeight ?? 64, 16), 200))
    }
    /// Whether the scrolling body continues UNDER the pinned group (`pinned_overlays_body: true` on the `cta` section),
    /// seen through the group's backdrop (`pinnedOverlayBackdrop`): a translucent `pinned_fade_color` shows the body's
    /// last rows faded. Anything else: the body stops at the group's top edge (the default on every surface).
    /// Android `PaywallPurchaseElements.pinnedOverlaysBody`, console `pinnedOverlaysBody`.
    static func pinnedOverlaysBody(_ data: PaywallSectionData?) -> Bool { data?.pinnedOverlaysBody == true }
    /// What the pinned group is drawn on when the body runs under it: an authored panel, else the fade colour, else the
    /// page's solid colour, else nothing (nil: an image, video or gradient page shows the body through). Nil too when the
    /// body does not run under the group.
    static func pinnedOverlayBackdrop(_ data: PaywallSectionData?, pageHex: String?) -> String? {
        guard pinnedOverlaysBody(data) else { return nil }
        if let p = pinnedPanel(data) { return p.hex }
        if let f = pinnedFade(data) { return f.hex }
        guard let page = pageHex?.trimmingCharacters(in: .whitespaces), !page.isEmpty else { return nil }
        return page
    }
    /// The space between the panel's top edge and the first pinned row, when `pinned_panel_top_inset` is unset.
    static let defaultPinnedPanelTopInset: CGFloat = 20
    /// the space between an authored panel's top edge and the first pinned row: `pinned_panel_top_inset`
    /// clamped 0-40, unset 20. No panel = 0. Console `pinnedPanelTopInset`, Android `PaywallPurchaseElements.pinnedPanelTopInset`.
    static func pinnedPanelTopInset(_ data: PaywallSectionData?) -> CGFloat {
        guard pinnedPanel(data) != nil else { return 0 }
        return min(max(data?.pinnedPanelTopInset ?? defaultPinnedPanelTopInset, 0), 40)
    }

    static let defaultConsentFontSize: CGFloat = 13
    static let defaultSubtitleFontSize: CGFloat = 12
    static let defaultDiscSize: CGFloat = 32
    static let defaultConnectorWidth: CGFloat = 4

    private static func nonBlank(_ s: String?) -> String? {
        guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t
    }

    /// The consent line, or nil for no checkbox.
    static func consentText(_ d: PaywallSectionData?) -> String? { nonBlank(d?.consentText) }

    /// Whether the CTA can be tapped: nothing in flight, a plan to buy, and the consent ticked when there is one.
    static func ctaEnabled(isPurchasing: Bool, hasPlan: Bool, consentRequired: Bool, consentGiven: Bool) -> Bool {
        !isPurchasing && hasPlan && (!consentRequired || consentGiven)
    }

    /// The CTA's second line, or nil for a one-line button.
    static func ctaSubtitle(_ d: PaywallSectionData?) -> String? { nonBlank(d?.ctaSubtitle) }

    static func ctaSubtitleFontSize(_ d: PaywallSectionData?) -> CGFloat {
        min(max(d?.ctaSubtitleFontSize ?? defaultSubtitleFontSize, 8), 24)
    }

    /// where the CTA's second line draws: `inside` the button under its label (unset, today's look) or `below`
    /// the button, outside it, centred. Trimmed, any case; anything else is `inside`. Below the button its default ink
    /// is the surface's readable ink at 60% (the page for the `cta` section, as its Restore link; the footer's fill for
    /// `sticky_footer`). Android `PaywallPurchaseElements.ctaSubtitlePosition`, console `ctaSubtitlePosition`.
    static func ctaSubtitlePosition(_ d: PaywallSectionData?) -> String {
        d?.ctaSubtitlePosition?.trimmingCharacters(in: .whitespaces).lowercased() == "below" ? "below" : "inside"
    }
    /// The space between the button and a `below` second line.
    static let ctaSubtitleBelowGap: CGFloat = 8

    /// the `cta` section button's chunky "3D" bottom edge, by the onboarding button's own rule
    /// (`ChunkyEdge.button`): `border_bottom_width` (> 0, clamped to 16) in `border_bottom_color`, else the fill darkened
    /// 20%; disabled = flat, in the fill colour. Nil = the flat button. Android / console the same.
    static func ctaChunkyEdge(_ d: PaywallSectionData?, fillHex: String, disabled: Bool) -> ChunkyEdge.Resolved? {
        ChunkyEdge.button(chunkyEdgeConfig(width: d?.borderBottomWidth, color: d?.borderBottomColor), fillHex: fillHex, disabled: disabled)
    }
    /// the `cta` section button's outline: `pointed` (trimmed, any case) is a hexagon whose ends are points at half
    /// its height, `ctaPointDepth` in from each side; anything else, or unset, is `rounded` (its corner radius, today's).
    /// Android `PaywallPurchaseElements.ctaShape`, console `ctaShape`.
    static func ctaShape(_ d: PaywallSectionData?) -> String {
        d?.ctaShape?.trimmingCharacters(in: .whitespaces).lowercased() == "pointed" ? "pointed" : "rounded"
    }
    /// How far in from each side a pointed end's point sits.
    static let ctaPointDepthMax: CGFloat = 14
    /// A pointed end's depth for a button this size: 14, never more than half its height or a quarter of its width.
    static func ctaPointDepth(width: CGFloat, height: CGFloat) -> CGFloat {
        max(0, min(ctaPointDepthMax, height / 2, width / 4))
    }
    /// How far a pointed button's six corners are rounded: `cta_point_corner_radius` (0-24); 0 = sharp (unset, or not a pointed
    /// button). `PaywallCTAShape` caps it at what the slanted edges have room for. Android / console same.
    static func ctaPointCornerRadius(_ d: PaywallSectionData?) -> CGFloat {
        guard ctaShape(d) == "pointed", let r = d?.ctaPointCornerRadius, r.isFinite, r > 0 else { return 0 }
        return min(r, 24)
    }
    /// `radius`, or the most a hexagon of this size can round its corners by.
    static func roundableCorner(_ radius: CGFloat, width: CGFloat, height: CGFloat) -> CGFloat {
        let d: CGFloat = ctaPointDepth(width: width, height: height)
        guard d > 0, radius > 0 else { return 0 }
        let half: CGFloat = height / 2
        let slope: CGFloat = atan2(half, d)
        let taken: CGFloat = d / half + tan(slope / 2)
        let edge: CGFloat = hypot(d, half)
        return min(radius, edge / taken)
    }
    /// the close / back control's backing shape: `ring` or `none` (trimmed, any case), else `disc` (today's).
    /// Android `PaywallPurchaseElements.dismissGlyphBackground`, console `dismissGlyphBackground`.
    static func dismissGlyphBackground(_ raw: String?) -> String {
        let s = (raw?.trimmingCharacters(in: .whitespaces).lowercased() ?? "").replacingOccurrences(of: "-", with: "_")
        return s == "ring" || s == "none" || s == "rounded_square" ? s : "disc"
    }
    /// a `rounded_square` backing's corner radius: `glyph_corner_radius` clamped 0-24; unset 10.
    /// Android `PaywallPurchaseElements.dismissCornerRadius`, console `dismissCornerRadius`.
    static func dismissCornerRadius(_ raw: CGFloat?) -> CGFloat {
        guard let r = raw, r.isFinite else { return 10 }
        return min(max(r, 0), 24)
    }
    /// the disc / rounded square's fill: `glyph_bg_color` trimmed when non-blank, else nil (black at 0.3, as before).
    /// Android `PaywallPurchaseElements.dismissFill`, console `dismissFill`.
    static func dismissFill(_ raw: String?) -> String? {
        guard let s = raw?.trimmingCharacters(in: .whitespaces), !s.isEmpty else { return nil }
        return s
    }
    /// a soft shadow / glow under the `cta` section's button: the onboarding button's keys and rule (
    /// `ButtonShadowLook.resolve`): `button_shadow_color` turns it on; blur 0-40 (unset 8); x / y -20-20 (unset 0 / 2).
    /// Android `PaywallPurchaseElements.ctaShadow`, console `ctaShadow`.
    static func ctaShadow(_ d: PaywallSectionData?) -> ButtonShadowLook? {
        var fc: [String: Any] = [:]
        if let v = d?.buttonShadowColor { fc["button_shadow_color"] = v }
        if let v = d?.buttonShadowBlur { fc["button_shadow_blur"] = v }
        if let v = d?.buttonShadowX { fc["button_shadow_x"] = v }
        if let v = d?.buttonShadowY { fc["button_shadow_y"] = v }
        return ButtonShadowLook.resolve(fc)
    }
    /// the close glyph: `ellipsis` (trimmed, any case), else `x`.
    static func dismissGlyph(_ raw: String?) -> String {
        raw?.trimmingCharacters(in: .whitespaces).lowercased() == "ellipsis" ? "ellipsis" : "x"
    }
    /// The ring's stroke width.
    static let dismissRingWidth: CGFloat = 1.5

    /// the `cta` section button's face height: `cta_height` clamped to 36-80 (a chunky edge adds below it; a
    /// second line inside makes it a minimum). Nil when unset: the button keeps its 16pt vertical padding.
    /// Android `PaywallPurchaseElements.ctaHeight`, console `ctaHeight`.
    /// An unauthored CTA button's height: 56, as the console draws it (16px padding around a 24px label line) and
    /// Android's 56dp (owner, 13 Dec: phones adopt the console paywall model; it was 16pt padding around a 17pt label
    /// here, ~52pt). Console `CTA_DEFAULT_HEIGHT`.
    static let ctaDefaultHeight: CGFloat = 56

    static func ctaHeight(_ d: PaywallSectionData?) -> CGFloat? {
        guard let h = d?.ctaHeight, h.isFinite else { return nil }
        return min(max(h, 36), 80)
    }

    /// The two keys as the field-config map `ChunkyEdge` reads.
    static func chunkyEdgeConfig(width: Double?, color: String?) -> [String: Any] {
        var fc: [String: Any] = [:]
        if let width { fc["border_bottom_width"] = width }
        if let color { fc["border_bottom_color"] = color }
        return fc
    }

    /// `circle` (trimmed, any case), else `square` (today's 5pt rounded box). Android / console same name.
    static func consentCheckboxShape(_ d: PaywallSectionData?) -> String {
        d?.consentCheckboxShape?.trimmingCharacters(in: .whitespaces).lowercased() == "circle" ? "circle" : "square"
    }
    /// the box's size, clamped 16-40, default 22.
    static func consentCheckboxSize(_ d: PaywallSectionData?) -> CGFloat {
        min(max(d?.consentCheckboxSize ?? 22, 16), 40)
    }
    /// false only when authored false: the gated CTA is then drawn at full strength (still gated).
    static func consentDimsCta(_ d: PaywallSectionData?) -> Bool { d?.consentDimsCta != false }
    /// the UNTICKED ring's colour: `consent_checkbox_border_color` trimmed when non-blank, else nil (the text
    /// ink at 50%, today's). Android / console same name.
    static func consentRingColor(_ d: PaywallSectionData?) -> String? {
        guard let c = d?.consentCheckboxBorderColor?.trimmingCharacters(in: .whitespaces), !c.isEmpty else { return nil }
        return c
    }
    /// the ring's width on both states, clamped 1-4, default 1.5.
    static func consentRingWidth(_ d: PaywallSectionData?) -> CGFloat {
        min(max(d?.consentCheckboxBorderWidth ?? 1.5, 1), 4)
    }
    /// the colours the gated CTA draws in while the unticked consent gates it: `cta_disabled_bg_color` (face) and
    /// `cta_disabled_text_color` (label), each non-blank (trimmed), either alone; with either set the button is drawn in
    /// them unfaded. nil when neither is set (today's fade). Android / console `ctaDisabledLook`.
    struct CtaDisabledLook: Equatable { let bg: String?; let text: String? }
    static func ctaDisabledLook(_ d: PaywallSectionData?) -> CtaDisabledLook? {
        func s(_ v: String?) -> String? {
            guard let t = v?.trimmingCharacters(in: .whitespaces), !t.isEmpty else { return nil }
            return t
        }
        let bg = s(d?.ctaDisabledBgColor), text = s(d?.ctaDisabledTextColor)
        return bg == nil && text == nil ? nil : CtaDisabledLook(bg: bg, text: text)
    }

    static func consentFontSize(_ d: PaywallSectionData?) -> CGFloat {
        min(max(d?.consentFontSize ?? defaultConsentFontSize, 9), 20)
    }

    /// The space between the consent row and the CTA under it: `consent_gap` clamped 0-40; nil when unset (the CTA
    /// group's own spacing: `restore_gap`, default 8). Android / console same (unset 8); pinned by `consent_gap`.
    static func consentGap(_ d: PaywallSectionData?) -> CGFloat? {
        d?.consentGap.flatMap { $0.isFinite ? min(max($0, 0), 40) : nil }
    }

    // MARK: restore placement + footer row

    /// Where the CTA section's Restore link goes: `above` / `below` the CTA (today), `top_right` (the top corner, beside a
    /// top-right close) or `footer_row` (the right of the row under the CTA). Anything else is `below`.
    static func restorePlacement(_ d: PaywallSectionData?) -> String {
        switch d?.restorePosition?.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: "-", with: "_") {
        case "above": return "above"
        case "top_right", "top": return "top_right"
        case "footer_row", "footer": return "footer_row"
        default: return "below"
        }
    }

    /// The size of a Restore line above / below the CTA when no size is authored (neither `restore_font_size` nor the
    /// `restore_text` element's `font_size`): 12, the console's `text-xs` (owner decision 10 Dec, "phones adopt
    /// console"). An authored `restore_font_size` wins. Android same; fixture `dto_parsing/paywall_restore_font_size`.
    static let restoreLineDefaultSize: CGFloat = 12

    /// The Restore line's size for an above / below placement: the authored `restore_font_size`, else 12.
    static func restoreLineFontSize(_ d: PaywallSectionData?) -> CGFloat {
        d?.restoreFontSize.map { CGFloat($0) } ?? restoreLineDefaultSize
    }

    /// The top-corner Restore's distance from the trailing edge: the close button's width beside it when that is
    /// top-right too (its side inset + its box + an 8pt gap), else 16.
    static func topRestoreTrailingInset(closeOnRight: Bool, close: PaywallCloseGeometry) -> CGFloat {
        closeOnRight ? close.side + close.box + 8 : 16
    }

    /// The footer note chip's text ("Pay with qualifying FSA/HSA"), or nil for none.
    static func footerNoteText(_ d: PaywallSectionData?) -> String? { nonBlank(d?.footerNoteText) }

    /// `segmented_toggle`'s width: `hug` sizes the control to its plan names and centres it; anything else (or nothing)
    /// is `fill`, the full row it has always taken. Pinned by `dto_parsing/paywall_purchase_elements` (`segmented_width`).
    static func segmentedWidth(_ d: PaywallSectionData?) -> String {
        d?.segmentedWidth?.trimmingCharacters(in: .whitespaces).lowercased() == "hug" ? "hug" : "fill"
    }

    /// the segmented capsule control's size: `segmented_height` 24-64 (the whole control; each segment fills it
    /// inside the 3pt track inset) and `segmented_font_size` 10-24 (the plan names). Nil each when unset. The native
    /// picker is not resized. Android / console same; pinned by `paywall_purchase_elements` (`segmented_size`).
    static func segmentedSize(_ d: PaywallSectionData?) -> (height: CGFloat?, fontSize: CGFloat?) {
        let h = d?.segmentedHeight.flatMap { $0.isFinite ? min(max($0, 24), 64) : nil }
        let f = d?.segmentedFontSize.flatMap { $0.isFinite ? min(max($0, 10), 24) : nil }
        return (h, f)
    }

    /// the plan NAME's type for a selection state, from the plans section: `selected_name_color` /
    /// `selected_name_font_size` on the selected plan, `unselected_name_color` / `unselected_name_font_size` on the
    /// others (colour trimmed, non-blank; size clamped 8-48). Nil each when unset (today's name). A plan's own
    /// `label_color` / `label_font_size` still wins (`planLabelLook`). Android / console same; pinned by
    /// `paywall_purchase_elements` (`plan_name_state`).
    static func planNameState(_ d: PaywallSectionData?, selected: Bool) -> (color: String?, size: CGFloat?) {
        let raw = selected ? d?.selectedNameColor : d?.unselectedNameColor
        let color = raw.map { $0.trimmingCharacters(in: .whitespaces) }.flatMap { $0.isEmpty ? nil : $0 }
        let s = selected ? d?.selectedNameFontSize : d?.unselectedNameFontSize
        let size = s.flatMap { $0.isFinite ? min(max($0, 8), 48) : nil }
        return (color, size)
    }

    /// the review stars' look on a `social_proof` (app rating) or `reviews_carousel` section: `star_size`
    /// clamped 8-40 (nil = each surface's own size) and `star_style` `outline` (trimmed, any case) drawing every earned
    /// star as an outline in the star colour; anything else = today's filled stars. Android / console same; pinned by
    /// `paywall_purchase_elements` (`review_stars`).
    static func reviewStarLook(_ d: PaywallSectionData?) -> (size: CGFloat?, outline: Bool) {
        let size = d?.starSize.flatMap { $0.isFinite ? min(max($0, 8), 40) : nil }
        let outline = d?.starStyle?.trimmingCharacters(in: .whitespaces).lowercased() == "outline"
        return (size, outline)
    }

    /// a plan's own name type on its card: `label_color` (trimmed, non-blank), `label_font_size` (8-48) and
    /// `label_font_weight` (`regular`/`normal` 400, `medium` 500, `semibold` 600, `bold` 700, any case; anything else is
    /// ignored). Each wins over the section's `elements.label` style and the selected / unselected text colour. Nil when
    /// none resolves (today's name). Android / console same; pinned by `paywall_purchase_elements` (`plan_label`).
    /// `state` is the section's name type for the plan's selection state (`planNameState`); the plan's own
    /// colour and size win over it.
    static func planLabelLook(_ p: PaywallPlan?, state: (color: String?, size: CGFloat?)? = nil) -> (color: String?, size: CGFloat?, weight: Int?)? {
        let color = p?.label_color.map { $0.trimmingCharacters(in: .whitespaces) }.flatMap { $0.isEmpty ? nil : $0 } ?? state?.color
        let size = p?.label_font_size.flatMap { $0.isFinite ? CGFloat(min(max($0, 8), 48)) : nil } ?? state?.size
        let w = paywallFontWeightValue(p?.label_font_weight, default: 0)
        let weight: Int? = w > 0 ? w : nil
        if color == nil && size == nil && weight == nil { return nil }
        return (color, size, weight)
    }

    /// a plan's own PRICE weight on its card: `price_font_weight` (`regular`/`normal` 400, `medium` 500, `semibold` 600,
    /// `bold` 700, any case). It wins over the section's `elements.price` weight, as `price_color` wins over its colour.
    /// Nil when unset or unknown (today's price). Android / console same; pinned by `paywall_purchase_elements`
    /// (`plan_price_weight`).
    static func planPriceWeight(_ p: PaywallPlan?) -> Int? {
        let w = paywallFontWeightValue(p?.price_font_weight, default: 0)
        return w > 0 ? w : nil
    }

    /// a `hug` capsule control's per-segment padding: `segmented_padding` (4-32) on each side of a plan name, so
    /// the control is as wide as the names plus twice it. Nil when unset (18). A `fill` control shares the row and has
    /// none. Android / console same; pinned by `paywall_purchase_elements` (`segmented_padding`).
    static func segmentedPadding(_ d: PaywallSectionData?) -> CGFloat? {
        d?.segmentedPadding.flatMap { $0.isFinite ? min(max($0, 4), 32) : nil }
    }

    /// `segmented_font_weight` (`regular`/`normal` 400, `medium` 500, `semibold` 600, `bold` 700, any case) draws
    /// EVERY plan name on the capsule control at that weight; nil when unset or unknown (selected semibold, others
    /// medium, as before). Android / console same; pinned by `paywall_purchase_elements` (`segmented_weight`).
    static func segmentedFontWeight(_ d: PaywallSectionData?) -> Int? {
        let w = paywallFontWeightValue(d?.segmentedFontWeight, default: 0)
        return w == 0 ? nil : w
    }

    /// A `guarantee` section's look. `guarantee_layout` (trimmed, any case): `stacked` (unset, today's look) is the 28pt
    /// icon in the accent above a tinted capsule; `inline` is ONE centred row: the icon at `font_size + 4` in
    /// `icon_color` (else the accent), then the text at `font_size` (8-40, default 13) in `text_color` (else the page
    /// ink), no capsule. Accent `accent_color`, default #22C55E. Android / console same; pinned by
    /// `paywall_purchase_elements` (`guarantee_look`).
    struct GuaranteeLook: Equatable {
        let inline: Bool
        let symbol: String
        let iconSize: CGFloat
        let iconHex: String
        let fontSize: CGFloat
        let textHex: String?
    }
    static func guaranteeLook(_ d: PaywallSectionData?) -> GuaranteeLook {
        let raw = d?.guaranteeLayout?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        func nonBlank(_ s: String?) -> String? {
            guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
            return t
        }
        let accent = nonBlank(d?.accentColor) ?? "#22C55E"
        let symbol = GuaranteeIcon.symbol(d?.icon)
        guard raw == "inline" else {
            return GuaranteeLook(inline: false, symbol: symbol, iconSize: 28, iconHex: accent, fontSize: 12, textHex: nil)
        }
        let size = d?.fontSize.flatMap { $0.isFinite ? min(max($0, 8), 40) : nil } ?? 13
        return GuaranteeLook(inline: true, symbol: symbol, iconSize: size + 4, iconHex: nonBlank(d?.iconColor) ?? accent,
                             fontSize: size, textHex: nonBlank(d?.textColor))
    }

    /// an icon-disc timeline step's body size: `item_subtitle_font_size` clamped 10-24; unset = 14, as before.
    static func timelineSubtitleSize(_ d: PaywallSectionData?) -> CGFloat {
        d?.itemSubtitleFontSize.flatMap { $0.isFinite ? min(max($0, 10), 24) : nil } ?? 14
    }

    /// Whether the row under the CTA draws: a note chip, or Restore placed there.
    static func hasFooterRow(_ d: PaywallSectionData?) -> Bool {
        footerNoteText(d) != nil || (restorePlacement(d) == "footer_row" && (d?.showRestore ?? false))
    }

    /// `price_layout: trailing_stacked` (plans section): the price at the row's trailing edge, its period beneath.
    static func isTrailingStackedPrice(_ layout: String?) -> Bool {
        layout?.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: "-", with: "_") == "trailing_stacked"
    }

    // MARK: plan-bound features

    /// A features section's rows for the selected plan. `plan_filter: included` keeps the rows whose text the plan's
    /// `features` names (trimmed, any case); `excluded` keeps the others and marks them excluded (a cross). No filter, or
    /// a plan with no `features` list, returns the rows as authored.
    static func planFeatureRows(features: [String], items: [PaywallGenericItem]?, filter: String?,
                                planFeatures: [String]?) -> (features: [String], items: [PaywallGenericItem]?) {
        let mode = filter?.trimmingCharacters(in: .whitespaces).lowercased()
        guard mode == "included" || mode == "excluded", let named = planFeatures, !named.isEmpty else { return (features, items) }
        let key: (String?) -> String = { ($0 ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        let set = Set(named.map(key))
        let wantIn = mode == "included"
        let keptStrings = features.filter { set.contains(key($0)) == wantIn }
        var keptItems = (items ?? []).filter { set.contains(key($0.displayText)) == wantIn }
        if !wantIn {
            keptItems = keptItems.map { var c = $0; c.included = false; return c }
            // A plain string row has no "excluded" look: it joins the rich rows as one.
            keptItems = keptStrings.map { PaywallGenericItem(excludedText: $0) } + keptItems
            return ([], keptItems)
        }
        return (keptStrings, items == nil ? nil : keptItems)
    }

    /// Whether the `text_link` dismiss ("No thanks") draws: the style is `text_link` and no CTA section already offers a
    /// dismiss of its own (an extra button with `action: dismiss`) — one paywall, one "No thanks". Android / console same.
    static func drawsTextLinkDismiss(style: String?, config: PaywallConfig) -> Bool {
        guard style == "text_link" else { return false }
        return !config.sections.filter { $0.type == "cta" }.contains { s in
            (s.data?.extraButtons ?? []).contains { $0.action == "dismiss" }
        }
    }

    // MARK: plan selection circle, badge, testimonial author, text_link ink

    /// Plans `radio_position`: `leading` draws the selection circle before the plan's text, centred on the row, in the
    /// layouts that draw it at a row end (`vertical_stack`, `grouped_list`); `none` draws none (the card shows the
    /// selection); anything else trails, as before. Android / console same.
    static func radioPosition(_ d: PaywallSectionData?) -> String { radioPosition(raw: d?.radioPosition) }
    static func radioPosition(raw: String?) -> String {
        switch raw?.trimmingCharacters(in: .whitespaces).lowercased() {
        case "leading": return "leading"
        case "none": return "none"
        default: return "trailing"
        }
    }

    /// The circle's authored colours: `radio_color` fills the selected one, `radio_unselected_color` rings the rest.
    static func radioColors(_ d: PaywallSectionData?) -> (selected: String?, unselected: String?) {
        (nonBlank(d?.radioColor), nonBlank(d?.radioUnselectedColor))
    }

    /// The `text_link` dismiss's words: the authored `dismiss.text` (trimmed), else "No thanks". Android / console same.
    static func textLinkDismissText(_ text: String?) -> String { nonBlank(text) ?? "No thanks" }

    /// A `minimal` testimonial's author pill colour (`author_bg_color`), or nil for the "— name" caption.
    static func testimonialAuthorPill(_ d: PaywallSectionData?) -> String? { nonBlank(d?.authorBgColor) }

    /// Where the `text_link` dismiss ink comes from: the authored `dismiss.color` ("authored"); else, with a pinned panel
    /// on the cta section, read off that PANEL ("panel", its colour); else off the page ("page", nil).
    static func textLinkDismissInk(dismissColor: String?, cta: PaywallSectionData?) -> (kind: String, hex: String?) {
        if let c = nonBlank(dismissColor) { return ("authored", c) }
        if let p = pinnedPanel(cta) { return ("panel", p.hex) }
        return ("page", nil)
    }

    /// `carousel_cards` `carousel_card_layout: name_row`: the plan's image (else icon) beside a large name, its description
    /// under them, left-aligned; no price and no selection circle. Anything else is the centred `stacked` card.
    /// How a plan card's row lines its columns up: `top` when the price is `trailing_stacked` (its column tops out with
    /// the plan's name, as the console's `items-start` row and Android's `Alignment.Top`), else `center`. Fixture
    /// `dto_parsing/paywall_plan_price_alignment`.
    static func planRowAlignment(_ priceLayout: String?) -> String { isTrailingStackedPrice(priceLayout) ? "top" : "center" }

    static func carouselCardLayout(raw: String?) -> String {
        raw?.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: "-", with: "_") == "name_row" ? "name_row" : "stacked"
    }

    // MARK: features title + chips

    /// A features section's heading ("What's included"), or nil for none.
    static func featuresTitle(_ d: PaywallSectionData?) -> String? { nonBlank(d?.title) }

    /// `layout_type: chips`: the rows as wrapping pills.
    static func isChipsLayout(_ d: PaywallSectionData?) -> Bool { featuresListLayout(d) == "chips" }

    /// A features chip's box (`layout_type: chips`): ONE line of its text (1.2 x the item size, 14 unset; the system
    /// font's own line is ~1.19) with 8 above and below and 14 each side, the ring drawn on its edge, chips 8 apart both
    /// ways. Android / console the same; pinned by `paywall_purchase_elements` (`feature_chip_box`).
    static func featureChipBox(_ size: Double?) -> (line: Double, height: Double, padV: CGFloat, padH: CGFloat, gap: CGFloat) {
        let s = size.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? 14
        let line = (s * 1.2 * 100).rounded() / 100
        return (line, ((line + 16) * 100).rounded() / 100, 8, 14, 8)
    }

    /// a features section's `layout_type`, trimmed and case-folded: `chips`, `centered` (also `center` /
    /// `centred`: every row centred in the section, its text centre-aligned), else `list`. Console `featuresListLayout`;
    /// shared fixture `dto_parsing/paywall_features_list_layout`.
    static func featuresListLayout(_ d: PaywallSectionData?) -> String {
        switch d?.layoutType?.trimmingCharacters(in: .whitespaces).lowercased() {
        case "chips": return "chips"
        case "centered", "center", "centred": return "centered"
        default: return "list"
        }
    }

    // MARK: timeline

    static func isIconDisc(_ d: PaywallSectionData?) -> Bool {
        d?.markerStyle?.trimmingCharacters(in: .whitespaces).lowercased() == "icon_disc"
    }

    static func discSize(_ d: PaywallSectionData?) -> CGFloat { min(max(d?.discSize ?? defaultDiscSize, 16), 72) }

    static func connectorWidth(_ d: PaywallSectionData?) -> CGFloat {
        min(max(d?.connectorWidth ?? defaultConnectorWidth, 1), 16)
    }

    /// The solid connector colour: `line_color`, else the console's `connector_color`; nil = the page's ink.
    static func connectorHex(_ d: PaywallSectionData?) -> String? { nonBlank(d?.lineColor) ?? nonBlank(d?.connectorColor) }

    /// The connector's gradient stops (colour, 0…1), top to bottom, when two or more are coloured; else nil.
    static func connectorStops(_ d: PaywallSectionData?) -> [(String, Double)]? {
        let stops = (d?.connectorGradient?.stops ?? []).compactMap { s -> (String, Double)? in
            guard let c = nonBlank(s.color) else { return nil }
            return (c, min(max((s.position ?? 0) / 100.0, 0), 1))
        }
        return stops.count >= 2 ? stops : nil
    }

    /// the rail's tail below the last disc: `connector_tail` clamped 0-120 (unset 0 = none).
    static func connectorTail(_ d: PaywallSectionData?) -> CGFloat {
        d?.connectorTail.flatMap { $0.isFinite ? min(max($0, 0), 120) : nil } ?? 0
    }

    /// the icon-disc glyphs' style: `icon_style: outline` (trimmed, any case) draws each item's outline symbol;
    /// anything else or unset is `filled` (today's `.fill` symbols). Android / console same; pinned by
    /// `paywall_purchase_elements` (`timeline_icon_style`).
    static func timelineIconStyle(_ d: PaywallSectionData?) -> String { iconStyle(d?.iconStyle) }

    /// What a timeline disc's icon draws: `lucide` (an `outline` section and a name Lucide has: Lucide's own outline, as
    /// the console draws it), `outline` (an outline name Lucide lacks: the outlined twin) or `filled` (the default).
    /// Android same; fixture `dto_parsing/paywall_purchase_elements` (`timeline_icon_glyph`).
    static func timelineIconGlyph(_ icon: String?, _ d: PaywallSectionData?) -> String {
        guard timelineIconStyle(d) == "outline" else { return "filled" }
        return lucideNodes(icon) != nil ? "lucide" : "outline"
    }

    static func lucideNodes(_ icon: String?) -> [LucideNode]? {
        guard let name = icon?.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: "_", with: "-"),
              !name.isEmpty else { return nil }
        return LucideGlyphs.nodes[name]
    }

    /// the cta footer note chip icon, the same choice: `footer_note_icon_style: outline` draws its outline symbol.
    /// Pinned by `paywall_purchase_elements` (`footer_note_icon_style`).
    static func footerNoteIconStyle(_ d: PaywallSectionData?) -> String { iconStyle(d?.footerNoteIconStyle) }

    /// A help glyph after the footer note chip: `footer_note_help_icon` (trimmed, non-blank) in `footer_note_help_color`
    /// (nil = the chip's text colour), drawn in the chip icon's style; `footer_note_help_url` (non-blank) makes a tap open
    /// it as a `link` action. Nil without an icon. Android / console same; pinned by `footer_note_help`.
    static func footerNoteHelp(_ d: PaywallSectionData?) -> (icon: String, colorHex: String?, url: String?)? {
        guard let icon = nonBlank(d?.footerNoteHelpIcon) else { return nil }
        return (icon, nonBlank(d?.footerNoteHelpColor), nonBlank(d?.footerNoteHelpUrl))
    }
    static let footerNoteHelpSize: CGFloat = 16
    static let footerNoteHelpGap: CGFloat = 10

    /// `outline` (trimmed, any case), else `filled`: the one rule both icon-style keys use.
    static func iconStyle(_ raw: String?) -> String {
        raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "outline" ? "outline" : "filled"
    }

    /// the tail's colour (it fades from this to transparent): the gradient's last stop, else the solid
    /// connector, else nil (the faint ink, as the rail). Android / console same; pinned by `timeline_tail`.
    static func connectorTailHex(_ d: PaywallSectionData?) -> String? {
        connectorStops(d)?.last?.0 ?? connectorHex(d)
    }

    /// `title_inline: true` draws an icon-disc item's title and subtitle as one paragraph (Android / console same).
    static func timelineTitleInline(_ d: PaywallSectionData?) -> Bool { d?.titleInline == true }

    /// where a stacked plan card draws its struck original price: `before_subtitle` (trimmed, any case, hyphens
    /// normalised) when the section's `plan_display_style` is unset, `vertical_stack` or `stack`; else `with_price`.
    static func strikethroughPosition(_ d: PaywallSectionData?) -> String {
        let p = (d?.strikethroughPosition ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased().replacingOccurrences(of: "-", with: "_")
        let style = (d?.planDisplayStyle ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return p == "before_subtitle" && (style.isEmpty || style == "vertical_stack" || style == "stack") ? "before_subtitle" : "with_price"
    }

    /// The status colour both timeline looks use.
    static func statusHex(_ status: String?, _ d: PaywallSectionData?) -> String {
        switch status {
        case "completed": return d?.completedColor ?? "#22C55E"
        case "current": return d?.currentColor ?? (AppDNA.brandAccentHex ?? "#6366F1")
        default: return d?.upcomingColor ?? "#666666"
        }
    }

    /// A disc's fill: the item's `icon_bg_color`, else its `color`, else its status colour.
    static func discFillHex(_ item: PaywallGenericItem, _ d: PaywallSectionData?) -> String {
        nonBlank(item.icon_bg_color) ?? nonBlank(item.color) ?? statusHex(item.status, d)
    }

    /// The glyph's colour on the disc (default white).
    static func discIconHex(_ item: PaywallGenericItem) -> String { nonBlank(item.icon_color) ?? "#FFFFFF" }

    /// An icon-disc timeline's step gap: `step_gap` clamped 0-48; unset = 18, or 10 with `compact: true`.
    /// Android / console same; pinned by `paywall_purchase_elements` (`timeline_step_gap`).
    /// The extra leading of a timeline step's subtitle over the system font's natural line (~1.2): the console draws it
    /// at the body line height 1.5, so each line is 0.3 x its size taller. Fixture `dto_parsing/paywall_timeline_pitch`.
    static let timelineSubtitleExtraLeading: CGFloat = 0.3

    static func timelineStepGap(_ d: PaywallSectionData?) -> CGFloat {
        if let g = d?.stepGap, g.isFinite { return min(max(g, 0), 48) }
        return (d?.compact ?? false) ? 10 : 18
    }

    /// A disc's ring: the item's `icon_border_color` (trimmed, non-blank) drawn inside the disc's edge, the section's
    /// `disc_border_width` wide (clamped 0.5-4, unset 1); nil = no ring. Android / console same; pinned by `timeline_disc_ring`.
    static func discRing(_ item: PaywallGenericItem, _ d: PaywallSectionData?) -> (hex: String, width: CGFloat)? {
        guard let hex = nonBlank(item.icon_border_color) else { return nil }
        let w = d?.discBorderWidth.flatMap { $0.isFinite ? $0 : nil } ?? 1
        return (hex, min(max(w, 0.5), 4))
    }
}

/// The checkbox row above the CTA. The box toggles; with no link in the text the whole row toggles, with a link the
/// link opens and only the box toggles (a tap on the words must not do two things).
struct PaywallConsentRow: View {
    let text: String
    @Binding var checked: Bool
    let data: PaywallSectionData?
    let accentHex: String
    let pageBackgroundHex: String?

    private var hasLink: Bool { text.range(of: #"\[[^\]]+\]\([^)]+\)"#, options: .regularExpression) != nil }

    var body: some View {
        let ink = data?.consentTextColor.map { Color(hex: $0) } ?? PaywallTextDefaults.readable(on: pageBackgroundHex)
        let boxHex = data?.consentCheckboxColor ?? accentHex
        let size = PaywallPurchaseElements.consentFontSize(data)
        let boxSize = PaywallPurchaseElements.consentCheckboxSize(data)
        HStack(alignment: .top, spacing: 10) {
            Button { checked.toggle() } label: {
                // the authored shape (a circle, or the 5pt rounded square) and size (default 22).
                let box = RoundedRectangle(cornerRadius: PaywallPurchaseElements.consentCheckboxShape(data) == "circle" ? boxSize / 2 : 5)
                ZStack {
                    box.fill(checked ? Color(hex: boxHex) : Color.clear)
                    // the authored ring: the unticked colour (else the ink at 50%) and the width on both states.
                    box.stroke(checked ? Color(hex: boxHex) : (PaywallPurchaseElements.consentRingColor(data).map { Color(hex: $0) } ?? ink.opacity(0.5)),
                               lineWidth: PaywallPurchaseElements.consentRingWidth(data))
                    if checked {
                        Image(systemName: "checkmark")
                            .font(.system(size: boxSize * 12 / 22, weight: .bold))
                            .foregroundColor(PaywallTextDefaults.readable(on: boxHex))
                    }
                }
                .frame(width: boxSize, height: boxSize)
                .accessibilityIdentifier("paywall.consent.box")
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(text.replacingOccurrences(of: #"\[([^\]]+)\]\([^)]+\)"#, with: "$1", options: .regularExpression)))
            .accessibilityAddTraits(checked ? [.isSelected] : [])

            Text(legalMarkdownLinks(text, linkColor: Color(hex: data?.consentLinkColor ?? accentHex)))
                .font(.system(size: size))
                .foregroundColor(ink)
                .tint(Color(hex: data?.consentLinkColor ?? accentHex))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture { if !hasLink { checked.toggle() } }
        }
        .padding(.horizontal)
        .padding(.bottom, 4)
    }
}

/// The CTA's label with its optional second line, centred.
struct PaywallCTALabel<Title: View>: View {
    let title: Title
    let subtitle: String?
    let subtitleColor: Color
    let subtitleSize: CGFloat

    var body: some View {
        if let subtitle {
            VStack(spacing: 2) {
                title
                Text(subtitle)
                    .font(.system(size: subtitleSize))
                    .foregroundColor(subtitleColor)
                    .multilineTextAlignment(.center)
            }
        } else {
            title
        }
    }
}

/// The timeline's `icon_disc` look: each item an icon in a filled disc, joined by a solid or gradient connector, with
/// its title and subtitle beside it. Vertical only (`orientation` is not read in this look).
struct PaywallIconDiscTimeline: View {
    let items: [PaywallGenericItem]
    let data: PaywallSectionData?
    let pageBackgroundHex: String?
    /// Localises (and fills plan tokens in) an item's text: (key, fallback).
    let text: (String, String) -> String

    var body: some View {
        let disc = PaywallPurchaseElements.discSize(data)
        let width = PaywallPurchaseElements.connectorWidth(data)
        let showLine = data?.showLine ?? true
        let gap: CGFloat = PaywallPurchaseElements.timelineStepGap(data)
        let ink = PaywallTextDefaults.readable(on: pageBackgroundHex)
        let titleColor = data?.titleTextColor.flatMap { $0.isEmpty ? nil : Color(hex: $0) } ?? ink
        let subtitleColor = data?.subtitleTextColor.flatMap { $0.isEmpty ? nil : Color(hex: $0) } ?? ink.opacity(0.7)
        let titleSize = data?.titleFontSize ?? 16
        let segments = max(items.count - 1, 1)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 0) {
                        ZStack {
                            Circle().fill(Color(hex: PaywallPurchaseElements.discFillHex(item, data)))
                            // The item's ring, inside the disc's edge (Android / console same).
                            if let ring = PaywallPurchaseElements.discRing(item, data) {
                                Circle().strokeBorder(Color(hex: ring.hex), lineWidth: ring.width)
                                    .accessibilityIdentifier("paywall.timeline.disc_ring")
                            }
                            if PaywallPurchaseElements.timelineIconGlyph(item.icon, data) == "lucide",
                               let nodes = PaywallPurchaseElements.lucideNodes(item.icon) {
                                LucideGlyphView(nodes: nodes, size: disc * 0.5)
                                    .foregroundColor(Color(hex: PaywallPurchaseElements.discIconHex(item)))
                                    .accessibilityIdentifier("paywall.timeline.lucide")
                            } else if let ref = NamedIcon.reference(item.icon, color: PaywallPurchaseElements.discIconHex(item),
                                                             size: Double(disc * 0.5)) {
                                IconView(ref: ref, size: disc * 0.5,
                                         outline: PaywallPurchaseElements.timelineIconStyle(data) == "outline")
                                    .foregroundColor(Color(hex: PaywallPurchaseElements.discIconHex(item)))
                            }
                        }
                        .frame(width: disc, height: disc)
                        if showLine && index < items.count - 1 {
                            connector(index: index, segments: segments)
                                .frame(width: width)
                                .frame(maxHeight: .infinity)
                        }
                        // the rail continues below the last disc, fading out (Android / console same).
                        if showLine && index == items.count - 1 && PaywallPurchaseElements.connectorTail(data) > 0 {
                            let tailColor = PaywallPurchaseElements.connectorTailHex(data).map { Color(hex: $0) }
                                ?? PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.25)
                            Rectangle()
                                .fill(LinearGradient(colors: [tailColor, tailColor.opacity(0)], startPoint: .top, endPoint: .bottom))
                                .frame(width: width, height: PaywallPurchaseElements.connectorTail(data))
                                .accessibilityIdentifier("paywall.timeline.tail")
                        }
                    }
                    .frame(width: disc)
                    VStack(alignment: .leading, spacing: 2) {
                        let titleText = item.title.flatMap { $0.isEmpty ? nil : Text(text("timeline.\(index).title", $0))
                            .font(.system(size: titleSize, weight: resolvePaywallFontWeight(data?.titleFontWeight, default: .semibold)))
                            .foregroundColor(titleColor) }
                        let subtitleText = item.subtitle.flatMap { $0.isEmpty ? nil : Text(text("timeline.\(index).subtitle", $0))
                            .font(.system(size: PaywallPurchaseElements.timelineSubtitleSize(data)))
                            .foregroundColor(subtitleColor) }
                        if PaywallPurchaseElements.timelineTitleInline(data) {
                            // one paragraph: the title, then the subtitle after it, wrapping together.
                            if titleText != nil || subtitleText != nil {
                                ((titleText.map { $0 + Text(subtitleText != nil ? " " : "") } ?? Text("")) + (subtitleText ?? Text("")))
                                    .accessibilityIdentifier("paywall.timeline.inline")
                            }
                        } else {
                            // the title on the console's 1.25 line (`lineHeight: 1.25`), not the font's natural ~1.19
                            if let titleText { titleText.paywallTextPitch("timeline.title@icon_disc", fontSize: Double(titleSize), weight: 600) }
                            // The subtitle is set at the console's (and Android's) body line height, 1.5 x its size: the
                            // system's natural ~1.2 packed each two-line step ~15pt tighter than the console and the source.
                            if let subtitleText {
                                let sub = PaywallPurchaseElements.timelineSubtitleSize(data)
                                subtitleText
                                    .lineSpacing(sub * PaywallPurchaseElements.timelineSubtitleExtraLeading)
                                    .padding(.vertical, sub * PaywallPurchaseElements.timelineSubtitleExtraLeading / 2)
                            }
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, max(0, (disc - titleSize * 1.25) / 2))
                    .padding(.bottom, index < items.count - 1 ? gap : 0)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Segment `index` of the rail: a gradient shows only its own slice, so the segments read as one rail.
    @ViewBuilder
    private func connector(index: Int, segments: Int) -> some View {
        if let stops = PaywallPurchaseElements.connectorStops(data) {
            Rectangle().fill(LinearGradient(
                stops: stops.map { Gradient.Stop(color: Color(hex: $0.0), location: $0.1) },
                startPoint: UnitPoint(x: 0.5, y: -CGFloat(index)),
                endPoint: UnitPoint(x: 0.5, y: CGFloat(segments - index))))
        } else {
            Rectangle().fill(PaywallPurchaseElements.connectorHex(data).map { Color(hex: $0) }
                ?? PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.25))
        }
    }
}

/// The note chip on the left of the footer row: an optional icon and a short line on a soft fill.
struct PaywallFooterNoteChip: View {
    let text: String
    let data: PaywallSectionData?
    let pageBackgroundHex: String?

    var body: some View {
        let ink = PaywallTextDefaults.readable(on: pageBackgroundHex)
        let textColor = data?.footerNoteTextColor.flatMap { $0.isEmpty ? nil : Color(hex: $0) } ?? ink.opacity(0.85)
        HStack(spacing: 6) {
            if let ref = NamedIcon.reference(data?.footerNoteIcon, size: 16) {
                IconView(ref: ref, size: 16, outline: PaywallPurchaseElements.footerNoteIconStyle(data) == "outline")
                    .foregroundColor(textColor)
            }
            // One line that hugs its text, as the chip is drawn in the original pattern; it never wraps or squeezes.
            Text(text).font(.system(size: 14)).foregroundColor(textColor).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 6).fill(
            data?.footerNoteBgColor.flatMap { $0.isEmpty ? nil : Color(hex: $0) } ?? ink.opacity(0.06)))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("paywall.footer.note")
    }
}

extension PaywallGenericItem {
    /// A plain feature string as an excluded rich row.
    init(excludedText text: String) {
        self.init(id: nil, title: nil, subtitle: nil, icon: nil, status: nil, label: nil, description: nil, text: text,
                  image_url: nil, included: false, emoji: nil, color: nil, icon_color: nil, icon_bg_color: nil,
                  icon_border_color: nil)
    }
}

/// A features section's heading: 15 semibold in the page's ink at 70%, unless `title_style` says otherwise.
struct PaywallFeaturesTitle: View {
    let text: String
    let style: TextStyleConfig?
    let pageBackgroundHex: String?

    var body: some View {
        let ink = PaywallTextDefaults.readable(on: pageBackgroundHex)
        Text(text)
            .applyTextStyle(style, defaults: TextStyleDefaults(font: .system(size: 15, weight: .semibold), size: 15, weight: 600,
                                                               alignment: "left", color: ink.opacity(0.7)))
            // an unauthored heading is on the console's line (features.title, inherited 1.5).
            .paywallTextPitch("features.title", fontSize: style?.font_size ?? 15, family: style?.font_family,
                              weight: style?.font_weight ?? 600, authoredLineHeight: style?.line_height)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("paywall.features.title")
    }
}

/// `layout_type: chips`: the heading, then every row as a pill that hugs its text, wrapping onto new lines.
struct PaywallFeatureChips: View {
    let title: String?
    let chips: [String]
    let data: PaywallSectionData?
    let titleStyle: TextStyleConfig?
    let pageBackgroundHex: String?

    var body: some View {
        let ink = PaywallTextDefaults.readable(on: pageBackgroundHex)
        let textColor = data?.itemTextColor.flatMap { $0.isEmpty ? nil : Color(hex: $0) } ?? ink
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                PaywallFeaturesTitle(text: title, style: titleStyle, pageBackgroundHex: pageBackgroundHex)
            }
            // A width to wrap at even when asked for an ideal size: the screen less the page's and this row's padding.
            let box = PaywallPurchaseElements.featureChipBox(data?.itemFontSize.map { Double($0) })
            ChipFlowLayout(spacing: box.gap, unknownWidthFallback: UIScreen.main.bounds.width - 72) {
                ForEach(Array(chips.enumerated()), id: \.offset) { _, chip in
                    Text(chip)
                        .font(.system(size: data?.itemFontSize ?? 14))
                        .foregroundColor(textColor)
                        .lineLimit(1)
                        .padding(.horizontal, box.padH)
                        .padding(.vertical, box.padV)
                        .background(Capsule().fill(ink.opacity(0.06)))
                        .overlay(Capsule().stroke(ink.opacity(0.25), lineWidth: 1))
                        .accessibilityIdentifier("paywall.features.chip")
                }
            }
            .padding(.horizontal)
        }
    }
}

/// The `segmented_toggle` plan control's colours. With none of `selected_bg_color`, `selected_text_color`,
/// `selected_border_color` or `unselected_bg_color` set, iOS draws the native segmented picker as it always has.
/// With any of them, a capsule track with a sliding selected pill, coloured the way Android's segmented row resolves
/// the same keys: the pill is `selected_bg_color` (else the accent at 20%), its edge `selected_border_color` (else the
/// accent), the track `unselected_bg_color` (else clear), and the selected label `selected_text_color` (else read off
/// the pill). Pinned by the shared fixture `dto_parsing/paywall_purchase_elements` (`segmented_look` cases).
enum PaywallSegmentedLook {
    struct Resolved: Equatable {
        let custom: Bool
        let trackHex: String?
        let pillHex: String
        let pillAlpha: Double
        let selectedTextHex: String?
        let borderHex: String
    }

    private static func nonBlank(_ s: String?) -> String? {
        guard let t = s?.trimmingCharacters(in: .whitespaces), !t.isEmpty else { return nil }
        return t
    }

    static func resolve(_ d: PaywallSectionData?, accent: String) -> Resolved {
        let bg = nonBlank(d?.selectedBgColor), text = nonBlank(d?.selectedTextColor)
        let border = nonBlank(d?.selectedBorderColor), track = nonBlank(d?.unselectedBgColor)
        return Resolved(custom: bg != nil || text != nil || border != nil || track != nil,
                        trackHex: track, pillHex: bg ?? accent, pillAlpha: bg != nil ? 1 : 0.2,
                        selectedTextHex: text, borderHex: border ?? accent)
    }
}

/// The custom segmented control: plan names on a capsule track, the selected one on a pill that slides between them.
struct PaywallSegmentedControl: View {
    let plans: [PaywallPlan]
    let selectedPlanId: String?
    let select: (String) -> Void
    let label: (Int, PaywallPlan) -> String
    let look: PaywallSegmentedLook.Resolved
    let pageBackgroundHex: String?
    /// `segmented_width: hug`: each name is padded to its own width and the control is as wide as they are.
    var hug: Bool = false
    /// `segmented_height` / `segmented_font_size`; nil = the padding-driven height and `.subheadline`.
    var height: CGFloat? = nil
    var fontSize: CGFloat? = nil
    /// `segmented_padding`: the space on each side of a name in a `hug` control; nil = 18.
    var segmentPadding: CGFloat? = nil
    /// `segmented_font_weight` (100-900); nil = selected semibold, others medium.
    var nameWeight: Int? = nil
    @Namespace private var pill

    /// the authored weight for every name, else selected semibold / others medium.
    private func nameFontWeight(_ selected: Bool) -> Font.Weight {
        switch nameWeight {
        case .some(let w) where w >= 700: return .bold
        case .some(let w) where w >= 600: return .semibold
        case .some(let w) where w >= 500: return .medium
        case .some: return .regular
        case .none: return selected ? .semibold : .medium
        }
    }

    var body: some View {
        let trackHex = look.trackHex.flatMap { $0.lowercased() == "transparent" ? nil : $0 }
        let under = trackHex ?? pageBackgroundHex
        let pillSurface = look.pillAlpha < 1 ? (PaywallTextDefaults.composite(look.pillHex, over: under, alpha: look.pillAlpha) ?? look.pillHex) : look.pillHex
        let selectedInk = look.selectedTextHex.map { Color(hex: $0) } ?? PaywallTextDefaults.readable(on: pillSurface)
        let ink = PaywallTextDefaults.readable(on: under)
        HStack(spacing: 0) {
            ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                let selected = plan.id == selectedPlanId
                Button { withAnimation(.easeInOut(duration: 0.2)) { select(plan.id) } } label: {
                    Text(label(index, plan))
                        .font(fontSize.map { Font.system(size: $0, weight: nameFontWeight(selected)) } ?? Font.subheadline.weight(nameFontWeight(selected)))
                        .foregroundColor(selected ? selectedInk : ink.opacity(0.8))
                        .lineLimit(1)
                        .padding(.horizontal, hug ? (segmentPadding ?? 18) : 0)
                        .frame(maxWidth: hug ? nil : .infinity)
                        .padding(.vertical, height == nil ? 9 : 0)
                        .frame(height: height.map { max(0, $0 - 6) })
                        .background {
                            if selected {
                                Capsule().fill(Color(hex: look.pillHex).opacity(look.pillAlpha))
                                    .overlay(Capsule().stroke(Color(hex: look.borderHex), lineWidth: 1))
                                    .matchedGeometryEffect(id: "pill", in: pill)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? [.isSelected] : [])
                .accessibilityIdentifier("paywall.plans.segment")
            }
        }
        .padding(3)
        .fixedSize(horizontal: hug, vertical: false)
        .background(Capsule().fill(trackHex.map { Color(hex: $0) } ?? Color.clear))
        .overlay(Capsule().stroke(ink.opacity(trackHex == nil ? 0.15 : 0), lineWidth: 1))
        // A CONTAINER of the segment buttons, not one element: an identifier on a plain container is pushed down onto
        // every child and replaced each segment's own `paywall.plans.segment`, so nothing could find a segment by id.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("paywall.plans.segmented_custom")
    }
}


/// A `carousel_cards` card with `carousel_card_layout: name_row`: the plan's image (else its icon) beside a large name,
/// the description under them, left-aligned, in the card's selected / unselected fill and border. Android / console same.
struct PaywallNameRowPlanCard: View {
    /// The name's line, as a multiple of its size: the console's `lineHeight: 1.15` on that span.
    static let nameLine: CGFloat = 1.15
    /// The page's inherited line (CSS `line-height: 1.5` on the paywall), which the name takes in the console once the
    /// section styles its `label`: the console spreads the label's text style over the span's own `lineHeight: 1.15`,
    /// and an unauthored `line_height` arrives as `undefined`, so the span inherits the page's 1.5 (26 -> 39). Unauthored
    /// line heights follow the console; an authored `line_height` wins.
    static let inheritedLine: CGFloat = 1.5
    /// The selected card's border width, kept outside the card's padding on every card.
    static let borderBox: CGFloat = 2

    /// The name's line multiple as the console draws it: 1.15 with no `label` text style, the authored `line_height`
    /// when the label sets one, else the page's 1.5.
    static func nameLineMultiple(labelStyled: Bool, labelLineHeight: Double?) -> CGFloat {
        guard labelStyled else { return nameLine }
        if let lh = labelLineHeight, lh > 0 { return CGFloat(lh) }
        return inheritedLine
    }

    let plan: PaywallPlan
    let index: Int
    let selected: Bool
    let cardStyle: PlanCardStyle
    let nameSize: CGFloat?
    /// `nameLineMultiple(labelStyled:labelLineHeight:)`; 1.15 when the caller does not say.
    var nameLineMultiple: CGFloat = PaywallNameRowPlanCard.nameLine
    let pageBackgroundHex: String?
    let loc: (String, String) -> String

    var body: some View {
        let fillHex = selected ? cardStyle.selectedBgColor : cardStyle.unselectedBgColor
        let ink: Color = selected ? (cardStyle.selectedTextColor.map { Color(hex: $0) } ?? PaywallTextDefaults.readable(on: pageBackgroundHex))
                                  : PaywallTextDefaults.readable(on: pageBackgroundHex)
        let border = Color(hex: (selected ? cardStyle.selectedBorderColor : cardStyle.unselectedBorderColor) ?? (selected ? (AppDNA.brandAccentHex ?? "#6366F1") : "#00000022"))
        let radius = cardStyle.cardCornerRadius ?? 16
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                if let s = plan.image_url, let url = URL(string: s) {
                    BundledAsyncImage(url: url) { img in img.resizable().scaledToFit() } placeholder: { Color.clear }
                        .frame(width: 32, height: 32)
                } else if let icon = plan.icon, !icon.isEmpty {
                    Image(systemName: icon).font(.title2).foregroundColor(ink)
                }
                Text(loc("plan.\(index).name", plan.displayName))
                    .font(.system(size: nameSize ?? 26, weight: .bold))
                    .foregroundColor(ink)
                    .lineLimit(1)
                    // the console's own line for the name (`lineHeight: 1.15`), glyphs centred in it as CSS centres
                    // them, not the font's natural ~1.19 line. Android `NAME_ROW_NAME_LINE`.
                    .frame(height: (nameSize ?? 26) * nameLineMultiple)
            }
            if let desc = plan.description, !desc.isEmpty {
                // on the page's inherited 1.5 (13 -> 19.5), as the console draws it (plan.subtitle).
                Text(loc("plan.\(index).description", desc)).font(.system(size: 13)).foregroundColor(ink.opacity(0.7))
                    .paywallTextPitch("plan.subtitle", fontSize: 13)
            }
        }
        .padding(cardStyle.cardPadding ?? 16)
        // the border sits OUTSIDE the padding, as the console's border-box card draws it (2 + 12 + content + 12 + 2);
        // the selected card's 2 on every card, so a 1pt unselected border keeps the same box, as the console's
        // stretched flex row does.
        .padding(PlanBorderWidth.nameRowBox(cardStyle))
        // every card in the pager is as tall as the tallest one (the console's flex row stretches them)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: radius).fill(fillHex.map { Color(hex: $0) } ?? Color.clear))
        .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(border, lineWidth: PlanBorderWidth.width(cardStyle, selected: selected)))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("paywall.plans.carousel_name_row")
    }
}

/// the CTA's outline: its rounded rectangle, or (`pointed`) a hexagon whose left and right ends are points at
/// half its height, `PaywallPurchaseElements.ctaPointDepth` in from each side. The fill, a gradient and a chunky edge
/// all draw this one shape.
struct PaywallCTAShape: Shape {
    let pointed: Bool
    let cornerRadius: CGFloat
    /// rounds the pointed outline's corners (`cta_point_corner_radius`); 0 = sharp.
    var pointCornerRadius: CGFloat = 0

    func path(in r: CGRect) -> Path {
        guard pointed else { return RoundedRectangle(cornerRadius: cornerRadius).path(in: r) }
        let d = PaywallPurchaseElements.ctaPointDepth(width: r.width, height: r.height)
        let round = PaywallPurchaseElements.roundableCorner(pointCornerRadius, width: r.width, height: r.height)
        if round > 0 { return roundedPath(in: r, depth: d, radius: round) }
        var p = Path()
        p.move(to: CGPoint(x: r.minX + d, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - d, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
        p.addLine(to: CGPoint(x: r.maxX - d, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + d, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.midY))
        p.closeSubpath()
        return p
    }

    /// The same hexagon with every corner an arc of `radius`.
    private func roundedPath(in r: CGRect, depth d: CGFloat, radius: CGFloat) -> Path {
        let corners: [CGPoint] = [
            CGPoint(x: r.maxX - d, y: r.minY), CGPoint(x: r.maxX, y: r.midY), CGPoint(x: r.maxX - d, y: r.maxY),
            CGPoint(x: r.minX + d, y: r.maxY), CGPoint(x: r.minX, y: r.midY), CGPoint(x: r.minX + d, y: r.minY),
        ]
        var p = Path()
        // Starts midway along the top edge, so each corner is reached on a straight line.
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        for (i, corner) in corners.enumerated() {
            p.addArc(tangent1End: corner, tangent2End: corners[(i + 1) % corners.count], radius: radius)
        }
        p.closeSubpath()
        return p
    }
}

/// `ChunkyBottomEdge` (the onboarding button's) for any CTA outline: the face's own shape `width` lower, behind it, only
/// the part not under the face (a CSS hard shadow, as the console draws it), plus that much room below.
struct PaywallCTAChunkyEdge: ViewModifier {
    let width: CGFloat
    let color: Color
    let shape: PaywallCTAShape

    func body(content: Content) -> some View {
        content
            .background(
                shape
                    .fill(color)
                    .mask {
                        ZStack {
                            Rectangle()
                            shape
                                .offset(y: -width)
                                .blendMode(.destinationOut)
                        }
                        .compositingGroup()
                    }
                    .offset(y: width)
            )
            .padding(.bottom, width)
    }
}

extension View {
    /// `PaywallCTAChunkyEdge` when an edge is resolved, else the view untouched (an unauthored CTA keeps its view tree).
    @ViewBuilder
    func paywallCTAChunkyEdge(_ width: Double?, color: Color, shape: PaywallCTAShape) -> some View {
        if let width, width > 0 {
            modifier(PaywallCTAChunkyEdge(width: CGFloat(width), color: color, shape: shape))
        } else {
            self
        }
    }
}


/// the plan selection indicator's drawn look on `vertical_stack` and `grouped_list`: `radio_style` `check` (a
/// filled disc with a check, today's look) or `dot` (a ring with a centre dot); `radio_unselected_style` `ring` (today)
/// or `filled` (a filled disc in the unselected colour, which a selected `dot` sits on); `radio_size` 12-48 (default 22).
/// Nil when none of the three is authored, and each layout draws its SF Symbol circle as before. Android `PlanIndicator`
/// and the console `planIndicator` resolve the same; pinned by `dto_parsing/paywall_purchase_elements` (`plans_indicator`).
struct PaywallPlanIndicator: Equatable {
    let style: String        // "check" | "dot"
    let unselected: String   // "ring" | "filled"
    let size: CGFloat
    /// The ring's stroke: max(1.5, round(size / 5) / 2).
    let ring: CGFloat
    /// The centre dot's diameter: size / 2.
    let dot: CGFloat

    /// The check's polyline in a 100 x 100 box over the disc (stroke size x 0.1, round caps). Console / Android same.
    static let checkPoints: [CGPoint] = [CGPoint(x: 28, y: 52), CGPoint(x: 44, y: 67), CGPoint(x: 73, y: 36)]

    static func resolve(_ d: PaywallSectionData?) -> PaywallPlanIndicator? {
        func word(_ s: String?) -> String { s?.trimmingCharacters(in: .whitespaces).lowercased() ?? "" }
        let st = word(d?.radioStyle), un = word(d?.radioUnselectedStyle)
        let style: String? = st == "dot" ? "dot" : st == "check" ? "check" : nil
        let unselected: String? = un == "filled" ? "filled" : un == "ring" ? "ring" : nil
        let raw = d?.radioSize.flatMap { $0.isFinite ? $0 : nil }
        if style == nil && unselected == nil && raw == nil { return nil }
        let size = min(max(raw ?? 22, 12), 48)
        return PaywallPlanIndicator(style: style ?? "check", unselected: unselected ?? "ring", size: size,
                                    ring: max(1.5, (size / 5).rounded() / 2), dot: size / 2)
    }

    /// What one plan's indicator draws, in the caller's colours: a filled `disc`, a stroked `ring`, the centre `dot`,
    /// and the `check`'s ink.
    func parts<T>(selected: Bool, sel: T, unsel: T, checkInk: T) -> (disc: T?, ring: T?, dot: T?, check: T?) {
        let filled = unselected == "filled"
        if !selected { return filled ? (unsel, nil, nil, nil) : (nil, unsel, nil, nil) }
        if style == "check" { return (sel, nil, nil, checkInk) }
        return filled ? (unsel, nil, sel, nil) : (nil, sel, sel, nil)
    }
}

/// The indicator `PaywallPlanIndicator` describes, drawn at its size.
struct PaywallPlanIndicatorView: View {
    let look: PaywallPlanIndicator
    let selected: Bool
    let sel: Color
    let unsel: Color
    let checkInk: Color

    var body: some View {
        let p = look.parts(selected: selected, sel: sel, unsel: unsel, checkInk: checkInk)
        let s = look.size
        ZStack {
            if let disc = p.disc { Circle().fill(disc) }
            if let ring = p.ring { Circle().inset(by: look.ring / 2).stroke(ring, lineWidth: look.ring) }
            if let dot = p.dot { Circle().fill(dot).frame(width: look.dot, height: look.dot) }
            if let check = p.check {
                Path { path in
                    let pts = PaywallPlanIndicator.checkPoints.map { CGPoint(x: $0.x * s / 100, y: $0.y * s / 100) }
                    path.move(to: pts[0]); pts.dropFirst().forEach { path.addLine(to: $0) }
                }
                .stroke(check, style: StrokeStyle(lineWidth: s * 0.1, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(width: s, height: s)
        .accessibilityHidden(true)
    }
}

extension View {
    /// the CTA face's height: `height` (a minimum when a second line sits inside), else the vertical padding as
    /// before (an unauthored CTA keeps its view tree's sizing).
    @ViewBuilder
    func paywallCTAHeight(_ height: CGFloat?, twoLines: Bool, padding: CGFloat) -> some View {
        if let height {
            if twoLines { frame(minHeight: height) } else { frame(height: height) }
        } else {
            // unauthored: the console's button (16px padding around a 24px label line = 56) and Android's 56dp; a
            // taller label (a second line, a large font) still grows it by its padding.
            self.padding(.vertical, padding).frame(minHeight: PaywallPurchaseElements.ctaDefaultHeight)
        }
    }
}

extension View {
    /// the close / back glyph's backing: `disc` the black-30% circle (today's), `ring` a 1.5pt outline circle
    /// in the glyph's own ink, `none` the bare glyph.
    @ViewBuilder
    func paywallDismissBacking(_ backing: String, ink: Color, cornerRadius: CGFloat = 10, fill: String? = nil) -> some View {
        switch backing {
        case "none": self
        case "ring": overlay(Circle().stroke(ink, lineWidth: PaywallPurchaseElements.dismissRingWidth))
        // a rounded square, in the authored fill or the disc's translucent black.
        case "rounded_square":
            background(fill.map { Color(hex: $0) } ?? Color.black.opacity(0.3))
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        default: background(fill.map { Color(hex: $0) } ?? Color.black.opacity(0.3)).clipShape(Circle())
        }
    }
}

/// Where the paywall body stops being drawn when it does not run on under the pinned group: the group's top edge.
enum PaywallBodyClip {
    /// How far the mask reaches past the content's own frame (up, left and right), so a `bleed_top` hero and a section
    /// that bleeds sideways are not cut by it.
    static let overscan: CGFloat = 4000
    /// The height (from the content's top) that stays visible: down to the pinned group's top. Unmeasured (0) keeps
    /// everything visible until the group has been laid out.
    static func visibleHeight(contentTop: CGFloat, pinnedTop: CGFloat) -> CGFloat {
        guard pinnedTop > 0 else { return 100_000 }
        return max(0, pinnedTop - contentTop)
    }
}

/**
 `segmented_toggle`: what each segment holds. `segment_contents: "full"` (an opt-in) draws a card per segment: the plan's
 name, its struck original price, its price, its trial, its savings (with `show_savings`) and its subtitle (with
 `show_plan_subtitles`), and no price line under the control. Anything else, or unset, keeps the plan names with the
 selected price under the control. Android and the console preview same; shared fixture
 `dto_parsing/paywall_segment_contents`.
 */
enum PaywallSegmentContents {
    static func isFull(_ d: PaywallSectionData?) -> Bool {
        d?.segmentContents?.trimmingCharacters(in: .whitespaces).lowercased() == "full"
    }

    /// the trial and savings colours of an UNSELECTED segment: the authored ones, else read off the track the
    /// segment sits on (`unselected_bg_color`, else the page's readable ink at 8% over the page), as a plan card's are
    /// (`PlanOfferColours`). Console `segmentOfferColours`, Android `PaywallSegmentContents.offer`.
    static func offer(_ d: PaywallSectionData?, accentHex: String, pageBackgroundHex: String?) -> (trial: String, savings: String) {
        let own = d?.unselectedBgColor?.trimmingCharacters(in: .whitespaces)
        let track = (own?.isEmpty == false ? own : nil)
            ?? PaywallTextDefaults.composite(PaywallTextDefaults.readableHex(on: pageBackgroundHex), over: pageBackgroundHex, alpha: 0.08)
        return PlanOfferColours.resolve(trialTextColor: d?.trialTextColor, savingsTextColor: d?.savingsTextColor,
                                        accent: accentHex, tile: track, page: pageBackgroundHex)
    }

    /// The segment's lines, in drawing order, as (kind, text): `name`, `original`, `price`, `trial`, `savings`, `subtitle`.
    static func parts(_ d: PaywallSectionData?, plan: PaywallPlan, index: Int,
                      loc: (String, String) -> String = { _, v in v }) -> [(kind: String, text: String)] {
        func has(_ s: String?) -> String? { guard let s, !s.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }; return s }
        var out: [(kind: String, text: String)] = [("name", loc("plan.\(index).name", plan.displayName))]
        guard isFull(d) else { return out }
        if let o = has(plan.original_price_display) { out.append(("original", o)) }
        out.append(("price", loc("plan.\(index).price", plan.displayPrice)))
        if let t = has(plan.trialLabel) { out.append(("trial", loc("plan.\(index).trial", t))) }
        if d?.showSavings == true, let s = has(plan.savings_text) { out.append(("savings", loc("plan.\(index).savings", s))) }
        if d?.showPlanSubtitles == true, let s = has(plan.description) { out.append(("subtitle", loc("plan.\(index).description", s))) }
        return out
    }
}

/// The `segment_contents: full` control: a rounded track of equal-width segment cards, the selected one filled with
/// `selected_bg_color` (else the brand accent) and its text in `selected_text_color` (else the ink readable on the fill).
struct PaywallSegmentedFullRow: View {
    let plans: [PaywallPlan]
    let selectedPlanId: String?
    let select: (String) -> Void
    let data: PaywallSectionData?
    let loc: (String, String) -> String
    let pageBackgroundHex: String?
    let accentHex: String

    var body: some View {
        let inkHex = PaywallTextDefaults.readableHex(on: pageBackgroundHex)
        let fillHex = nonBlank(data?.selectedBgColor) ?? accentHex
        let onFillHex = nonBlank(data?.selectedTextColor) ?? PaywallTextDefaults.readableHex(on: fillHex)
        // an unselected segment's trial / savings lines are read off the track they sit on.
        let offer = PaywallSegmentContents.offer(data, accentHex: accentHex, pageBackgroundHex: pageBackgroundHex)
        let trialHex = offer.trial
        let savingsHex = offer.savings
        let strikeHex = nonBlank(data?.strikethroughColor) ?? "#9CA3AF"
        HStack(spacing: 3) {
            ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                let sel = plan.id == selectedPlanId
                let text = Color(hex: sel ? onFillHex : inkHex)
                Button { select(plan.id) } label: {
                    VStack(spacing: 2) {
                        ForEach(Array(PaywallSegmentContents.parts(data, plan: plan, index: index, loc: loc).enumerated()), id: \.offset) { _, part in
                            switch part.kind {
                            case "name": Text(part.text).font(.system(size: 13, weight: .semibold)).foregroundColor(text)
                            case "original": Text(part.text).font(.system(size: 11)).strikethrough()
                                .foregroundColor(sel ? text.opacity(0.7) : Color(hex: strikeHex))
                            case "price": Text(part.text).font(.system(size: 15, weight: .bold)).foregroundColor(text)
                            case "trial": Text(part.text).font(.system(size: 10)).foregroundColor(sel ? text.opacity(0.85) : Color(hex: trialHex))
                            case "savings": Text(part.text).font(.system(size: 10, weight: .semibold))
                                .foregroundColor(sel ? text.opacity(0.85) : Color(hex: savingsHex))
                            default: Text(part.text).font(.system(size: 10)).foregroundColor(text.opacity(0.7))
                            }
                        }
                    }
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(.vertical, 10).padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: 9).fill(sel ? Color(hex: fillHex) : Color.clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("paywall.plans.segment.\(index)")
                .accessibilityAddTraits(sel ? [.isSelected] : [])
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 12).fill(nonBlank(data?.unselectedBgColor).map { Color(hex: $0) } ?? Color(hex: inkHex).opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: inkHex).opacity(0.12), lineWidth: 1))
        // A CONTAINER of the segment buttons (as `PaywallSegmentedControl`): an identifier on a plain container is pushed
        // down onto every child and replaces each card's own `paywall.plans.segment.<i>`, so no segment could be found.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("paywall.plans.segmented_full")
    }

    private func nonBlank(_ s: String?) -> String? {
        guard let s = s?.trimmingCharacters(in: .whitespaces), !s.isEmpty else { return nil }
        return s
    }
}

/**
 A plan card's border width: `selected_border_width` / `unselected_border_width` on the plans section (clamped 0-8), else
 2 on the selected card and 1 on the others. Android / console same; fixture `dto_parsing/paywall_plan_border_width`.
 */
enum PlanBorderWidth {
    static func authored(_ style: PlanCardStyle, selected: Bool) -> CGFloat? {
        let raw: CGFloat? = selected ? style.selectedBorderWidth : style.unselectedBorderWidth
        guard let raw, raw.isFinite else { return nil }
        return min(max(raw, 0), 8)
    }

    static func width(_ style: PlanCardStyle, selected: Bool) -> CGFloat {
        authored(style, selected: selected) ?? (selected ? 2 : 1)
    }

    /// The band every `name_row` card keeps for its border: the selected card's width, or the wider authored one.
    static func nameRowBox(_ style: PlanCardStyle) -> CGFloat {
        let own: CGFloat = authored(style, selected: true) ?? PaywallNameRowPlanCard.borderBox
        return max(own, authored(style, selected: false) ?? 0)
    }
}

extension View {
    /// The plan styles whose border is stroked on the card's edge. An authored width is drawn inside the edge (its band
    /// added by `planEdgeBand`); unset keeps the centred 2 / 1 stroke as it shipped.
    @ViewBuilder
    func planEdge(_ style: PlanCardStyle, selected: Bool, radius: CGFloat, color: Color) -> some View {
        if let w = PlanBorderWidth.authored(style, selected: selected) {
            overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(color, lineWidth: w))
        } else {
            overlay(RoundedRectangle(cornerRadius: radius).stroke(color, lineWidth: selected ? 2 : 1))
        }
    }

    /// Room for an authored border outside the card's padding; none when unset.
    func planEdgeBand(_ style: PlanCardStyle, selected: Bool) -> some View {
        padding(PlanBorderWidth.authored(style, selected: selected) ?? 0)
    }
}
