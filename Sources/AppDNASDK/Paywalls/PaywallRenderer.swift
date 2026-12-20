import SwiftUI

/// Schema-driven SwiftUI view that renders a PaywallConfig.
struct PaywallRenderer: View {
    @SwiftUI.Environment(\.colorScheme) private var colorScheme
    let config: PaywallConfig
    let onPlanSelected: (PaywallPlan, _ metadata: [String: Any]) -> Void
    let onRestore: () -> Void
    let onDismiss: (DismissReason) -> Void
    /// Callback for promo code validation. Returns true if code is valid, false otherwise.
    var onPromoCodeSubmit: ((String, @escaping (Bool) -> Void) -> Void)? = nil

    /*
     * WHAT THE USER DID, reported separately from what it achieved.
     *
     * `AppDNAPaywallDelegate.onPaywallAction` was declared on iOS and called from nowhere, while
     * Android fired `CTA_TAPPED` — so a host implementing it heard the tap on one platform and
     * silence on the other, from the same published paywall.
     *
     * Optional with a default so every existing construction of this view keeps compiling; the
     * manager supplies it.
     */
    var onAction: ((PaywallAction) -> Void)? = nil

    @State private var selectedPlanId: String?
    /// a plans section collapsed behind its `more_plans_label` link has been revealed.
    @State private var morePlansRevealed = false
    /// the `single_hero` layout's "More options" toggle.
    @State private var singleHeroExpanded = false
    /// The pinned group's measured height, the viewport's, and the latched verdict.
    @State private var pinnedZoneHeight: CGFloat = 0
    @State private var paywallViewportHeight: CGFloat = 0
    /// the top safe-area inset (the status bar), which a `bleed_top` hero reaches up through.
    @State private var paywallSafeTop: CGFloat = 0
    /// How far the pinned group has degraded (`PaywallBottomZone.nextLevel`): 0 as authored, 1 the sections
    /// above the CTA back in the body, 2 only the CTA pinned. Latched upwards.
    @State private var bottomZoneLevel = 0
    /// The level the group was built at when it reported `pinnedZoneHeight`.
    @State private var pinnedZoneHeightLevel = 0
    @State private var showDismiss = false
    /// The Back button has its OWN delay, so it cannot ride on `showDismiss`.
    @State private var showBack = false
    @State private var isPurchasing = false
    /// Whether the CTA section's consent checkbox is ticked (`consent_text`); it starts unticked, every time.
    @State private var consentGiven = false
    @State private var isDismissing = false
    @State private var dragOffset: CGFloat = 0
    // Particle effect state
    @State private var showConfetti = false
    // Post-purchase overlay state
    @State private var showSuccessOverlay = false
    @State private var successMessage = ""
    @State private var showErrorBanner = false
    @State private var errorMessage = ""
    @State private var errorRetryText = ""
    @State private var errorAllowRetry = false
    /// The post-purchase observer tokens, owned for exactly the life of this
    /// view and removed in the holder's `deinit` (not `.onDisappear`, which also fires under a host's
    /// full-screen cover and so lost a purchase-ended post, leaving the CTA spinning).
    @StateObject private var purchaseObservers = PaywallPurchaseObservers()

    // Localization helper: Template variable interpolation
    private func loc(_ key: String, _ fallback: String) -> String {
        let localized = LocalizationEngine.resolve(key: key, localizations: config.localizations, defaultLocale: config.default_locale, fallback: fallback)
        // `{{plan.*}}` from the SELECTED plan first: the template engine reads an unknown namespace as remote config.
        return TemplateEngine.shared.interpolate(PaywallPlanTokens.fill(localized, plan: selectedPlan), context: templateContext)
    }

    // Cached template context (built once per render cycle)
    private var templateContext: TemplateContext {
        TemplateEngine.shared.buildContext(surface: .other)
    }

    // Extract sticky_footer section if present
    private var stickyFooterSection: PaywallSection? {
        config.sections.first(where: { $0.type == "sticky_footer" })
    }

    // Extract CTA section if present (for bottom pinning outside scroll)
    /// The `text_link` dismiss ink: the authored `dismiss.color`; else read off the pinned panel it sits on; else off
    /// the page, as before (Android / console same).
    private var textLinkDismissInk: Color {
        let ink = PaywallPurchaseElements.textLinkDismissInk(dismissColor: config.dismiss?.color, cta: ctaSection?.data)
        switch ink.kind {
        case "authored": return Color(hex: ink.hex ?? "#FFFFFF")
        case "panel": return PaywallTextDefaults.readable(on: ink.hex).opacity(0.7)
        default: return PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7)
        }
    }

    private var ctaSection: PaywallSection? {
        config.sections.first(where: { $0.type == "cta" })
    }

    /// The plans this paywall offers, in the order they draw — the ONE resolution every site shares.
    ///
    /// There used to be four copies of these three lines, drifting apart: two applied the authored rank and
    /// two did not, and the one that drew was among those that did not.
    private var resolvedPlans: [PaywallPlan] {
        let sectionPlans = config.sections.first(where: { $0.type == "plans" })?.data?.plans ?? []
        // The authored rank, which both platforms decoded and neither read.
        return PaywallPlanOrder.sorted(sectionPlans.isEmpty ? (config.plans ?? []) : sectionPlans)
    }

    /// The currently selected plan (matches `onAppear`'s resolution: section plans, then top-level).
    private var selectedPlan: PaywallPlan? {
        resolvedPlans.first(where: { $0.id == selectedPlanId })
    }

    /// The selected plan's per-plan CTA text, when non-empty. Wired into the pinned CTA + sticky
    /// footer so a plan can override the section/top-level CTA label (e.g. "Start 7-day trial").
    /// Basic wire only — a full selected-plan template-variable namespace ({{plan.*}}) is deferred.
    private var selectedPlanCtaText: String? {
        guard let t = selectedPlan?.cta_text, !t.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return t
    }

    /**
     The CTA's label, resolved once for all three places a CTA is drawn.

     🔴 WHY THE BUTTON NAMES THE PLAN. A tap on a plan row that drifts ~14pt is claimed by the
     `ScrollView` the rows live in, so the selection does not change and the CTA buys the plan chosen
     BEFORE it — measured, and iOS's own convention, so the tolerance is deliberately
     left alone. What made that a wrong purchase rather than a visible mistake is that nothing on
     screen named what was about to be bought. A button reading "Subscribe — Annual" shows a stale
     selection before the money moves instead of on the receipt after.

     An author can already say it exactly, per plan, with `plans[].cta_text`, and that still wins.
     This is the default for the paywalls where nobody did: measured on dev when this was written,
     6 of 129 plans carried the field and 27 of 30 ACTIVE multi-plan paywalls had none.

     Deliberately conservative, because it changes copy on live paywalls:
       - a single-plan paywall is never touched — there is no choice to get wrong;
       - an authored per-plan label wins outright, untouched;
       - a CTA whose own text already contains the plan's name is left alone, so "Start Annual" does
         not become "Start Annual — Annual";
       - the plan's `displayName` is `label ?? name`, which is the short word an author typed
         ("Annual"), not a price string.

     It is one function rather than three because three copies HAVE drifted apart: the section arm
     resolved the per-plan label, the root arm did not, and the same authored field worked or did
     nothing depending on the layout.
     */
    private func ctaLabel(_ authored: String?) -> String? {
        selectedPlanCtaText ?? authored
    }

    /**
     The selected plan's name to append to the CTA, or nil to leave the CTA alone.

     🔴 IT IS A SUFFIX RATHER THAN PART OF THE LABEL. The label is the FALLBACK to
     `loc("cta.text", …)`, so a paywall with a translation got the translation and lost the appended
     name — the mitigation disappearing on exactly the paywalls hardest to check, since a device walk
     in the default locale would never show it. The suffix is composed AFTER localisation instead
     (`CTAButton.displayText`, and the two sites that draw their own `Text`), and the name itself
     goes through `loc("plan.<idx>.name", …)`, the key Android's plan rows already use, so both
     halves are translated.

     Three guards, the same three on every surface:
       - nil for a SINGLE-plan paywall — there is no choice to get wrong;
       - nil when the plan carries its own `cta_text`, which wins outright and says it exactly;
       - the already-contains-the-name check lives with the composition, so "Start Annual" cannot
         become "Start Annual — Annual" whichever string localisation produced.
    */
    private var planNameSuffix: String? {
        // The author can switch naming off for the whole paywall (it defaults on).
        guard config.cta?.name_plan != false else { return nil }
        guard selectedPlanCtaText == nil else { return nil }
        let plans = resolvedPlans
        guard plans.count > 1,
              let idx = plans.firstIndex(where: { $0.id == selectedPlanId }) else { return nil }
        let name = loc("plan.\(idx).name", plans[idx].displayName)
            .trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }

    /// Localise `authored` as the CTA, then append the plan's name — for the two sites that draw
    /// their own `Text` instead of going through `CTAButton`.
    private func ctaDisplayText(_ authored: String?, locKey: String = "cta.text", fallback: String) -> String {
        let base = loc(locKey, ctaLabel(authored) ?? fallback)
        // A label carrying `{price}` already says what it buys: it is not also suffixed with the plan's name.
        return CTAPlanName.compose(base: PlanPack.fillCtaPrice(base, price: selectedPlan?.displayPrice),
                                   plan: PlanPack.hasToken(base) ? nil : planNameSuffix, format: planNameFormat)
    }

    /// True while the CTA section carries a consent line that is not yet ticked.
    private var consentPending: Bool {
        PaywallPurchaseElements.consentText(ctaSection?.data) != nil && !consentGiven
    }

    /// The restore link the CTA section authors, for the footer row and the top corner.
    private func restoreLink(_ data: PaywallSectionData?) -> RestoreLinkView {
        RestoreLinkView(
            text: loc("cta.restore_text", data?.restoreText ?? "Restore"),
            show: true,
            textColor: data?.restoreTextColor,
            fontSize: data?.restoreFontSize.map { CGFloat($0) },
            style: ctaSection?.style?.elements?["restore_text"]?.textStyle,
            elementStyle: ctaSection?.style?.elements?["restore_text"]?.container,
            backgroundHex: pageBackgroundHex,
            onRestore: { performButtonAction(data?.restoreAction, url: nil, default: "restore") }
        )
    }

    /// Restore in the top corner, at the close button's height; just left of the close when that is top-right too.
    private func topRestoreLink(_ data: PaywallSectionData?) -> some View {
        let close = PaywallCloseGeometry.of(config.dismiss)
        let style = config.dismiss?.style ?? "x_button"
        let neverDismissable = !(config.dismiss?.isAllowed ?? true) && (config.dismiss?.delaySeconds ?? 0) <= 0
        let closeOnRight = showDismiss && !neverDismissable && (style == "x_button" || style == "back_button")
            && (config.dismiss?.position ?? "top_right") != "top_left"
        return VStack {
            restoreLink(data)
                .frame(height: close.box)
                .accessibilityIdentifier("paywall.restore.top")
            Spacer()
        }
        .padding(.top, close.top)
        .padding(.trailing, PaywallPurchaseElements.topRestoreTrailingInset(closeOnRight: closeOnRight, close: close) - 12)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    /// The row under the CTA: a note chip on the left (`footer_note_text`) and, with `restore_position: footer_row`,
    /// Restore on the right.
    private func footerRow(_ data: PaywallSectionData?, restore: RestoreLinkView) -> some View {
        HStack(spacing: 8) {
            if let note = PaywallPurchaseElements.footerNoteText(data) {
                PaywallFooterNoteChip(text: loc("cta.footer_note", note), data: data, pageBackgroundHex: pageBackgroundHex)
                if let help = PaywallPurchaseElements.footerNoteHelp(data) {
                    footerHelpGlyph(help, data: data)
                }
            }
            Spacer(minLength: 8)
            if PaywallPurchaseElements.restorePlacement(data) == "footer_row" && (data?.showRestore ?? false) {
                // One line, never wrapped: Restore takes its ideal width and the note gives way first.
                restore.fixedSize().layoutPriority(1).accessibilityIdentifier("paywall.restore.footer")
            }
        }
        .padding(.horizontal)
    }

    /// The help glyph after the footer note chip; with a URL, a tap opens it as a `link` action (Android / console same).
    @ViewBuilder
    private func footerHelpGlyph(_ help: (icon: String, colorHex: String?, url: String?), data: PaywallSectionData?) -> some View {
        let ink = PaywallTextDefaults.readable(on: pageBackgroundHex)
        let chipInk = data?.footerNoteTextColor.flatMap { $0.isEmpty ? nil : Color(hex: $0) } ?? ink.opacity(0.85)
        let color = help.colorHex.map { Color(hex: $0) } ?? chipInk
        let size = PaywallPurchaseElements.footerNoteHelpSize
        let glyph = Group {
            if let ref = NamedIcon.reference(help.icon, size: Double(size)) {
                IconView(ref: ref, size: size, outline: PaywallPurchaseElements.footerNoteIconStyle(data) == "outline")
                    .foregroundColor(color)
            }
        }
        .padding(.leading, PaywallPurchaseElements.footerNoteHelpGap - 8)
        if let url = help.url {
            Button { performButtonAction("link", url: url, default: "link") } label: { glyph }
                .buttonStyle(.plain)
                .accessibilityLabel("More information")
                .accessibilityIdentifier("paywall.footer.help")
        } else {
            glyph.accessibilityHidden(true).accessibilityIdentifier("paywall.footer.help")
        }
    }

    /// The CTA's second line, localised (plan tokens follow the selection); nil for a one-line button.
    private func ctaSubtitleText(_ data: PaywallSectionData?, locKey: String) -> String? {
        guard let raw = PaywallPurchaseElements.ctaSubtitle(data) else { return nil }
        let text = loc(locKey, raw).trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    /// The consent checkbox above the CTA, its text localised (`cta.consent_text`) with plan tokens filled.
    private func consentRow(_ text: String, data: PaywallSectionData?) -> some View {
        PaywallConsentRow(
            text: loc("cta.consent_text", text),
            checked: $consentGiven,
            data: data,
            accentHex: config.cta?.resolvedBgColor ?? (AppDNA.brandAccentHex ?? "#6366F1"),
            pageBackgroundHex: pageBackgroundHex)
    }

    /// Where the CTA text and the plan's name go, localised so a locale can reorder them.
    private var planNameFormat: String {
        loc("cta.plan_format", config.cta?.plan_format ?? CTAPlanName.defaultFormat)
    }

    /// Sections that should render INSIDE the pinned bottom area, BELOW the
    /// CTA + restore button. Currently only applies to `legal` sections that
    /// appear AFTER the cta section in the original `config.sections` array.
    /// This lets users put "Terms & Conditions" text directly below the
    /// Restore Purchase button by placing the legal section after the CTA
    /// in the flow editor, instead of having it float between plans and CTA.
    private var pinnedFooterLegalSections: [PaywallSection] {
        guard let ctaIdx = config.sections.firstIndex(where: { $0.type == "cta" }) else {
            return []
        }
        return config.sections.enumerated()
            .filter { $0.offset > ctaIdx && $0.element.type == "legal" }
            .map { $0.element }
    }

    /**
     Sections an author pinned to the bottom zone.

     > Owner, 2026-10-16: *"don't you think this whole section should be tied to low zone not to
     > top to look better in therms of UI/UX?"* — about the plan tiles.

     Before this only the `cta` section (and a `legal` placed after it) could be pinned, so the
     plans scrolled away while the button that buys them stayed. A section authored
     `zone: "bottom"` now joins the pinned group, in authored order, ABOVE the CTA — choose, then
     confirm, which is the order a reader expects.

     The CTA and `sticky_footer` are excluded because they are pinned by their own rules already;
     adding them here would render them twice.
     */
    private func bottomZoneSections(level: Int) -> [PaywallSection] {
        PaywallBottomZone.pinnedIndices(
            types: config.sections.map(\.type),
            zones: config.sections.map(\.zone),
            level: level
        ).map { config.sections[$0] }
    }

    /**
     The pinned group, capped against the viewport.

     Pinning the plans and the CTA is what the zone is for; pinning the header, the features and a
     table as well turns the body into a sliver, which is the defect the zone fixed, arriving from
     the other direction. Past `PaywallBottomZone.maxFraction` everything except the CTA goes back to the
     body in its authored position — degrade, never clip, because a group that hides the button is
     worse than a scrolling one.

     🔴 LATCHED in `bottomZoneLevel`, because the decision feeds back into what it measures:
     unpinning shrinks the group below the threshold, which would re-pin it, which would exceed the
     threshold again. The first full measurement decides and the decision holds.
     */
    private var bottomZoneSections: [PaywallSection] {
        bottomZoneSections(level: bottomZoneLevel)
    }

    /**
     Record the pinned group's height and latch the verdict once it is known.

     🔴 THE GROUP'S OWN SIZE, in the same space as the viewport. This used to subtract the group's
     GLOBAL top edge from the viewport's LOCAL height. On a phone with a status bar those two spaces
     differ by the top inset, so the group measured ~60 pt shorter than it was, stayed pinned past
     the cap, and the scroll body above it was left too short for its own content: a paywall's
     feature rows sat behind the pinned plans. Android measures the group's own size and never had it.
     */
    private func recordPinnedHeight(_ height: CGFloat, measuredAt level: Int? = nil) {
        // Only a height measured on THIS level's group may step it. Right after 0 -> 1 the level-0 group (plans
        // included) reported once more before the new group was laid out, and that stale height stepped the level again
        // to 2, unpinning the after-CTA line the level-1 group keeps; the console's review frame measures after layout
        // and stays at 1. `level` is the level the measuring view was built at; nil = a viewport change (re-judge the
        // last height, only if it was measured at the current level).
        if let level, level != bottomZoneLevel { return }
        if level == nil, pinnedZoneHeightLevel != bottomZoneLevel { return }
        if let level { pinnedZoneHeightLevel = level }
        pinnedZoneHeight = height
        let next = PaywallBottomZone.nextLevel(bottomZoneLevel, pinned: Double(height), viewport: Double(paywallViewportHeight))
        if next != bottomZoneLevel { bottomZoneLevel = next }
    }

    /// IDs of the sections pinned by `zone: "bottom"`, to exclude them from the scroll body.
    private var bottomZoneIds: Set<String> {
        Set(bottomZoneSections.map { $0.id ?? "" })
    }

    /// IDs of legal sections that have been moved to the pinned footer —
    /// used to exclude them from the scrollable content so they don't render twice.
    private var pinnedFooterLegalIds: Set<String> {
        Set(pinnedFooterLegalSections.map { $0.id ?? "" })
    }

    /// Sections sorted by `style.position.vertical_align` — top bucket first, then middle
    /// (unspecified / center), then bottom. Within each bucket, original array order is preserved.
    /// This makes the console's "Position → Vertical Align" actually move sections within the layout.
    /// The pitch (indexes into `orderedSections`) and whether the paywall has two
    /// panes' worth of content. Pinned exactly as the scroll below pins.
    private var paywallSplit: (pitch: [Int], splits: Bool) {
        let sections = orderedSections
        let pinned = sections.map { section -> Bool in
            section.type == "cta" || section.type == "sticky_footer"
                || (section.type == "legal" && pinnedFooterLegalIds.contains(section.id ?? ""))
                || (bottomZoneIds.contains(section.id ?? "") && section.zone == "bottom")
        }
        return SurfaceLayout.paywallSplit(types: sections.map(\.type), pinned: pinned)
    }

    /// The sections with `vertical_align: top` first and `bottom` last, each group in authored order. Three filters
    /// rather than one loop with three buckets: the loop kept a copy of a whole section per temporary, a ~74 KB Debug
    /// (-Onone) frame on the device's 1 MB main-thread stack, where each filter's closure has a frame of its own.
    private var orderedSections: [PaywallSection] {
        let sections = config.sections
        let top = sections.filter { $0.style?.position?.vertical_align == "top" }
        let mid = sections.filter { let va = $0.style?.position?.vertical_align; return va != "top" && va != "bottom" }
        let bottom = sections.filter { $0.style?.position?.vertical_align == "bottom" }
        return top + mid + bottom
    }

    // Toggle state for toggle sections
    @State private var toggleStates: [String: Bool] = [:]
    // Scroll offset for collapse-on-scroll sections
    @State private var scrollOffset: CGFloat = 0
    /// The scroll body's content bottom and its visible bottom (both in the scroll view's own space), so the
    /// overflow scroll cue knows how much body is still below the pinned zone (`PaywallScrollCue`).
    @State private var scrollContentBottom: CGFloat = 0
    @State private var scrollVisibleBottom: CGFloat = 0
    private var showsScrollCue: Bool {
        PaywallScrollCue.enabled(config.layout?.scroll_cue)
            && PaywallScrollCue.visible(remainingBelow: Double(scrollContentBottom - scrollVisibleBottom))
    }
    // Promo input state
    @State private var promoCode: String = ""
    @State private var promoState: PromoState = .idle

    /// The paywall's own accent: its CTA's colour when authored, else the brand accent.
    private var paywallAccentHex: String { PaywallAccent.ctaHex(config.cta) ?? (AppDNA.brandAccentHex ?? "#6366F1") }
    /// The social-proof trial badge's colour: its own `badge_color`, else the paywall's accent, else the brand accent.
    private func trialBadgeHex(_ data: PaywallSectionData?) -> String {
        PaywallAccent.trialBadgeHex(data, cta: config.cta) ?? (AppDNA.brandAccentHex ?? "#6366F1")
    }

    var body: some View {
        // The page's background travels down the hierarchy, so every default text colour is
        // chosen against the surface it is drawn on. Through the ENVIRONMENT rather than a
        // parameter: `PlanCard` alone has five call sites, and five places to forget one is how
        // the screens surface once lost its styling.
        content
            .environment(\.paywallBackgroundHex, pageBackgroundHex)
            .environment(\.paywallAccentHex, PaywallAccent.ctaHex(config.cta))
            // The viewport the pinned-zone cap is measured against.
            .background(GeometryReader { geo in
                Color.clear.onAppear { paywallViewportHeight = geo.size.height; recordPinnedHeight(pinnedZoneHeight) }
                    .onChange(of: geo.size.height) { paywallViewportHeight = $0; recordPinnedHeight(pinnedZoneHeight) }
            })
            // the status bar's height, for a `bleed_top` hero to reach up through: how far a reader that extends into
            // the top inset reaches above one that stays inside it. (A reader that ignores the inset reports it as 0.)
            .background(GeometryReader { inside in
                GeometryReader { outside in
                    let inset = max(0, inside.frame(in: .global).minY - outside.frame(in: .global).minY)
                    Color.clear.onAppear { paywallSafeTop = inset }
                        .onChange(of: inset) { paywallSafeTop = $0 }
                }.ignoresSafeArea(.container, edges: .top)
            })
    }

    /// The type of the first section the scrolling body draws (the same filter as its `ForEach`).
    private func firstBodySectionType(splits: Bool) -> String? {
        for (idx, section) in orderedSections.enumerated() {
            let isPinnedLegal = section.type == "legal" && pinnedFooterLegalIds.contains(section.id ?? "")
            let isBottomZone = bottomZoneIds.contains(section.id ?? "") && section.zone == "bottom"
            let inLeadPane = splits && paywallSplit.pitch.contains(idx)
            if section.type != "cta" && section.type != "sticky_footer" && !isPinnedLegal && !isBottomZone && !inLeadPane {
                return section.type
            }
        }
        return nil
    }

    // MARK: - Pinned CTA pieces, each in its own function
    //
    // A Debug (-Onone) build gives every temporary in a function its own stack slot for the whole call, and SwiftUI
    // builder closures nest: the pinned group's CTA branch, inlined in `content`, held about 350 KB of main-thread
    // stack at once, and on a real iPhone (whose main thread has far less stack than the Simulator's) opening a
    // paywall overflowed it. Each piece is built in its own function and type-erased, so only one piece's
    // temporaries are on the stack at a time. Release (-O) builds were never affected.
    private func pinnedCtaSection(_ ctaSec: PaywallSection) -> AnyView {
        let sd = ctaSec.data   // read once: `data` is computed and the struct is large, so each read is a full copy
        let topLevelText = config.cta?.text
        let sectionText = sd?.ctaText ?? sd?.text
        // One resolution for all three CTA sites: the plan's own label,
        // else the authored text, else the authored text naming the plan.
        let ctaText = ctaLabel(topLevelText ?? sectionText)
        // `top_right` and `footer_row` draw Restore elsewhere (the top corner, the footer row).
        let restorePlacement = PaywallPurchaseElements.restorePlacement(sd)
        let showRestore = (sd?.showRestore ?? false) && (restorePlacement == "above" || restorePlacement == "below")
        let restorePosition = restorePlacement
        // Restore button rendered OUTSIDE `.applyContainerStyle`
        // so the CTA section's container bg/shadow doesn't extend
        // under it — restore is effectively a text link and
        // should always show through to the page background,
        // regardless of what container styling the subscribe
        // button has.
        // The CTA↔Restore gap on the path where the restore link is
        // rendered OUTSIDE the CTA button. Hoisted into a typed local: inlining
        // `sd?.restoreGap ?? 8` here made the whole `body` exceed Swift's type-check
        // budget ("unable to type-check this expression in reasonable time"), which is the same
        // reason this file already type-erases its 45-case section switch with AnyView.
        let restoreGapOuter: CGFloat = sd?.restoreGap ?? 8
        let consentLine = PaywallPurchaseElements.consentText(sd)
        // An authored `consent_gap` replaces the group's spacing under the consent row (typed local: see above).
        let consentPad: CGFloat = (PaywallPurchaseElements.consentGap(sd) ?? restoreGapOuter) - restoreGapOuter
        // Built before the VStack, not inside its builder, so its frame is gone when the builder runs
        let ctaButton = pinnedCtaButton(ctaSec, ctaText: ctaText, consentLine: consentLine)
        // The other pieces too, each in its own frame (`erasedInOwnFrame`): the VStack's builder closure holding them
        // and their copies of the section data was ~70 KB in a Debug build.
        let restoreView = erasedInOwnFrame { pinnedRestoreView(ctaSec, show: showRestore) }
        let consentView: AnyView? = consentLine.map { line in
            erasedInOwnFrame { consentRow(line, data: sd).padding(.bottom, consentPad) }
        }
        let extrasView: AnyView? = {
            if let extras = sd?.extraButtons, !extras.isEmpty { return erasedInOwnFrame { extraButtonsView(extras) } }
            return nil
        }()
        let footerView: AnyView? = PaywallPurchaseElements.hasFooterRow(sd)
            ? erasedInOwnFrame { footerRow(sd, restore: restoreLink(sd)) } : nil
        return AnyView(
            VStack(spacing: restoreGapOuter) {
                if showRestore && restorePosition == "above" {
                    restoreView
                }
                if let consentView {
                    consentView
                }
                ctaButton
                // Extra buttons sit between the CTA and the restore link.
                if let extrasView {
                    extrasView
                }
                if showRestore && restorePosition != "above" {
                    restoreView
                }
                if let footerView {
                    footerView
                }
            }
            // The cta section's own box, as everywhere else: 16 above it, also when it is the first pinned
            // section (on top of an authored `pinned_panel_top_inset`). Below, 8 here and the footer's 8.
            .padding(.top, PaywallSectionBox.pinnedCtaTop)
            .padding(.bottom, 8)
        )
    }

    /// The pinned CTA's restore link, in its own frame (`pinnedCtaSection` stayed ~70 KB in a Debug build with it inline).
    private func pinnedRestoreView(_ ctaSec: PaywallSection, show showRestore: Bool) -> RestoreLinkView {
        let sd = ctaSec.data   // read once: `data` is computed and the struct is large, so each read is a full copy
        return RestoreLinkView(
            text: sd?.restoreText,
            show: showRestore,
            textColor: sd?.restoreTextColor,
            fontSize: sd?.restoreFontSize.map { CGFloat($0) },
            // above / below the CTA: 12 unauthored, as the console's line (owner decision 10 Dec).
            defaultSize: PaywallPurchaseElements.restoreLineDefaultSize,
            style: ctaSec.style?.elements?["restore_text"]?.textStyle,
            // And its container half, so both restore renderers agree.
            elementStyle: ctaSec.style?.elements?["restore_text"]?.container,
            backgroundHex: pageBackgroundHex,
            // Restore's own fill + radius.
            bgColor: sd?.restoreBgColor,
            cornerRadius: sd?.restoreCornerRadius.map { CGFloat($0) },
            // The restore link's action is authorable too; unset restores.
            onRestore: { performButtonAction(sd?.restoreAction, url: sd?.restoreUrl, default: "restore") }
        )
    }

    private func pinnedCtaButton(_ ctaSec: PaywallSection, ctaText: String?, consentLine: String?) -> AnyView {
        let sd = ctaSec.data   // read once: `data` is computed and the struct is large, so each read is a full copy
        return AnyView(CTAButton(
            cta: config.cta,
            isPurchasing: isPurchasing,
            // The same condition the root-`cta` fallback has always
            // carried, and the one Android has always carried. Without it this
            // button accepted a tap it could do nothing with. And a consent line
            // gates it until ticked.
            canPurchase: PaywallPurchaseElements.ctaEnabled(
                isPurchasing: false, hasPlan: selectedPlanId != nil,
                consentRequired: consentLine != nil, consentGiven: consentGiven),
            // The CTA's action is authorable; unset still purchases.
            onTap: { performButtonAction(sd?.ctaAction, url: sd?.ctaUrl, default: "purchase") },
            loc: loc,
            sectionStyle: ctaSec.style,
            ctaGradient: sd?.ctaGradient,
            textOverride: ctaText,
            planNameSuffix: planNameSuffix,
            planNameFormat: planNameFormat,
            selectedPrice: selectedPlan?.displayPrice,
            ctaFontSize: sd?.ctaFontSize,
            ctaFontWeight: sd?.ctaFontWeight,
            restoreText: nil,          // rendered outside
            showRestore: false,        // rendered outside
            onRestore: nil,
            subtitle: ctaSubtitleText(sd, locKey: "cta.subtitle"),
            subtitleColor: sd?.ctaSubtitleColor,
            subtitleFontSize: PaywallPurchaseElements.ctaSubtitleFontSize(sd),
            subtitlePosition: PaywallPurchaseElements.ctaSubtitlePosition(sd),
            bottomEdgeWidth: sd?.borderBottomWidth,
            bottomEdgeColor: sd?.borderBottomColor,
            faceHeight: PaywallPurchaseElements.ctaHeight(sd),
            // unfaded only when the unticked consent is the one thing gating it.
            dimsWhenDisabled: !(consentLine != nil && !consentGiven && selectedPlanId != nil
                                && !PaywallPurchaseElements.consentDimsCta(sd)),
            // the authored gated colours, while the unticked consent is what gates it.
            disabledLook: consentLine != nil && !consentGiven && selectedPlanId != nil
                ? PaywallPurchaseElements.ctaDisabledLook(sd) : nil,
            shape: PaywallPurchaseElements.ctaShape(sd),
            pointCornerRadius: PaywallPurchaseElements.ctaPointCornerRadius(sd),
            shadow: PaywallPurchaseElements.ctaShadow(sd)
        )
        .ctaAnimation(config.animation?.cta_animation)
        .applyContainerStyle(ctaSec.style?.container)
        )
    }

    /// Fallback: the top-level CTA button, when the layout has no `cta` section (see the comment inside).
    private func fallbackCtaButton(_ cta: PaywallCTA) -> AnyView {
        return AnyView(
            /*
             * Fallback: top-level CTA button (when no CTA section exists in layout).
             *
             * 🔴 `selectedPlanCtaText` FIRST, because this arm used to ignore it
             * and that made an authored label work or not depending on the layout. The
             * SECTION arm above resolves `selectedPlanCtaText ?? topLevelText ??
             * sectionText`; this one read `cta.text ?? "Continue"`, so a paywall whose
             * plans carry a per-plan `cta_text` and whose layout has no `cta` SECTION
             * drew the generic label. Android has never had the split: it synthesises a
             * `__root_cta__` section for exactly this case, so the root CTA goes through
             * its one resolution chain and the per-plan label wins there too.
             *
             * It matters for a drifting tap specifically. A tap that drifts far enough for the
             * scroll view to claim it does not change the selection, and the CTA then
             * buys the plan selected BEFORE it — silently, because nothing on screen
             * names what is about to be bought. A CTA that reads "Start Annual — $34.99"
             * makes a stale selection visible before the purchase instead of after, and
             * this is the arm where that was impossible to author.
             */
            Button(action: handleCTATap) {
                if isPurchasing {
                    ProgressView().tint(.white)
                } else {
                    Text(ctaDisplayText(cta.text, fallback: "Continue"))
                        .font(cta.resolvedFontSize.map { .system(size: CGFloat($0), weight: .semibold) } ?? .headline)
                        .foregroundColor(Color(hex: cta.resolvedTextColor))
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: CGFloat(cta.resolvedHeight))
            .background(Color(hex: cta.resolvedBgColor))
            .cornerRadius(CGFloat(cta.resolvedCornerRadius))
            .padding(.horizontal, config.layout?.padding ?? PaywallPage.defaultPadding)
            .padding(.bottom, 8)
            .disabled(isPurchasing || selectedPlanId == nil)
        )
    }

    private var content: some View {
        ZStack(alignment: .topTrailing) {
            // Scrollable content with pinned bottom CTA
            // On a wide window the pitch (everything above the plans) takes the leading
            // pane; the plans and the pinned CTA keep the trailing one, which is the SAME view in both
            // modes, so the scroll position and the pinned zone survive a fold or an unfold.
            SurfaceSplitStack(canSplit: paywallSplit.splits) {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        ForEach(Array(paywallSplit.pitch.enumerated()), id: \.element) { n, idx in
                            sectionView(for: orderedSections[idx], after: n > 0 ? orderedSections[paywallSplit.pitch[n - 1]] : nil)
                        }
                    }
                    .padding(config.layout?.padding ?? PaywallPage.defaultPadding)
                }
            } main: { splits in
            ScrollView(showsIndicators: false) {
                // spacing: 0 — per-section margins handle all spacing
                VStack(spacing: 0) {
                    // Scroll offset tracker (invisible)
                    GeometryReader { geo in
                        Color.clear.preference(
                            key: PaywallScrollOffsetPrefKey.self,
                            value: -geo.frame(in: .named("paywallScroll")).minY
                        )
                    }
                    .frame(height: 0)

                    // the close control floats over the top corner; when the first section does not own
                    // the top (a plan card first, on a sheet), the body starts below the control, not under it.
                    // A nav-row title owns the top row whatever the first section is: the body starts below it.
                    if !splits, navTitle != nil {
                        Color.clear
                            .frame(height: PaywallVariantLooks.navTitleReserve(config.dismiss, layoutPadding: config.layout?.padding ?? PaywallPage.defaultPadding))
                    } else if !splits, PaywallHeaderInset.reservesTopForFirstSection(config.dismiss, firstSectionType: firstBodySectionType(splits: splits)) {
                        Color.clear
                            .frame(height: max(0, PaywallHeaderInset.closeControlBottom(config.dismiss) + 8 - (config.layout?.padding ?? PaywallPage.defaultPadding)))
                    }

                    // CTA and sticky_footer are pinned outside scroll via safeAreaInset.
                    // Sections are bucket-sorted by position.vertical_align so
                    // "top" renders first, "bottom" renders last within the scroll area.
                    ForEach(Array(orderedSections.enumerated()), id: \.offset) { idx, section in
                        // CTA and sticky_footer are pinned via safeAreaInset.
                        // Legal sections that come AFTER cta in the original
                        // section array are pinned INSIDE the bottom inset
                        // below the CTA, so skip them here too.
                        // A section pinned to the bottom zone renders there, not here; in a split, the pitch is drawn in the leading pane.
                        if drawnInScrollBody(idx, splits: splits) {
                            let above = (0..<idx).last { drawnInScrollBody($0, splits: splits) }.map { orderedSections[$0] }
                            let shouldCollapse = section.collapse_on_scroll == true
                            let collapseProgress = shouldCollapse ? min(max(scrollOffset / 50, 0), 1) : 0

                            if shouldCollapse {
                                sectionView(for: section, after: above)
                                    .opacity(Double(1 - collapseProgress))
                                    .frame(maxHeight: collapseProgress >= 1 ? 0 : .infinity)
                                    .clipped()
                                    .animation(.easeInOut(duration: 0.15), value: collapseProgress >= 1)
                            } else {
                                sectionView(for: section, after: above)
                            }
                        }
                    }
                }
                // The body is the column's width, whatever its sections measure: a VStack is only as wide as its widest
                // child, so a page of content-sized sections was a narrow, centred column and a section's own
                // `maxWidth: .infinity` alignment (a `leading` header image, a left title) had no room to move in.
                .frame(maxWidth: .infinity)
                .padding(config.layout?.padding ?? PaywallPage.defaultPadding)
                // Where the body ends (window coordinates), for the overflow scroll cue. Read INSIDE the scroll
                // content; nothing is wrapped around the ScrollView itself, which must stay the direct child of
                // `.safeAreaInset` below or it stops insetting the scroll content for the pinned group.
                .background(GeometryReader { geo in
                    let bottom = geo.frame(in: .global).maxY
                    Color.clear.onAppear { scrollContentBottom = bottom }
                        .onChange(of: bottom) { scrollContentBottom = $0 }
                })
                // The body stops at the pinned group's top edge, as Android and the console draw it: the group floats
                // over the scroll view (`safeAreaInset`), so without this the rows scrolled UNDER it and showed through a
                // translucent group backdrop or an image page. Masked here, on the content, so the ScrollView itself
                // stays the direct child of `.safeAreaInset`. `pinned_overlays_body: true` keeps the rows under the group.
                .mask(alignment: .topLeading) {
                    if bodyStopsAtPinnedGroup {
                        GeometryReader { geo in
                            let o = PaywallBodyClip.overscan
                            Rectangle()
                                .frame(width: geo.size.width + 2 * o,
                                       height: PaywallBodyClip.visibleHeight(contentTop: geo.frame(in: .global).minY, pinnedTop: scrollVisibleBottom) + o)
                                .offset(x: -o, y: -o)
                        }
                    } else {
                        Rectangle().padding(-PaywallBodyClip.overscan)
                    }
                }
            }
            .coordinateSpace(name: "paywallScroll")
            .onPreferenceChange(PaywallScrollOffsetPrefKey.self) { value in
                scrollOffset = value
            }
            .safeAreaInset(edge: .bottom) {
                // Bottom-pinned CTA + sticky footer (Apple HIG pattern)
                VStack(spacing: 0) {
                    // Measure this group and latch the verdict. The reader sits INSIDE the
                    // group so it measures what is pinned, including the CTA, which is what the
                    // user actually loses body height to.
                    // The authored bottom-zone sections, above the CTA, in authored order.
                    ForEach(Array(bottomZoneSections.enumerated()), id: \.offset) { n, pinned in
                        // the pinned group stacks edge to edge too; each section's own box is the space.
                        sectionView(for: pinned, after: n > 0 ? bottomZoneSections[n - 1] : nil)
                            .padding(.horizontal, config.layout?.padding ?? PaywallPage.defaultPadding)
                    }
                    // CTA section from layout — pinned to bottom, outside scroll
                    if let ctaSec = ctaSection {
                        pinnedCtaSection(ctaSec)
                    } else if let cta = config.cta {
                        fallbackCtaButton(cta)
                    }

                    // Pinned legal sections — rendered INSIDE the bottom inset
                    // below the CTA + restore button. Activated when a legal
                    // section appears AFTER the cta section in the original
                    // sections array. Uses the horizontal padding from layout
                    // so it matches the CTA's alignment.
                    if !pinnedFooterLegalSections.isEmpty {
                        VStack(spacing: 4) {
                            ForEach(Array(pinnedFooterLegalSections.enumerated()), id: \.offset) { _, legalSec in
                                legalSectionView(data: legalSec.data, style: legalSec.style)
                                    .applyContainerStyle(legalSec.style?.container)
                            }
                        }
                        .padding(.horizontal, CGFloat(config.layout?.padding ?? PaywallPage.defaultPadding))
                        .padding(.top, 4)
                    }

                    // Sticky footer pinned to bottom
                    if let footer = stickyFooterSection {
                        stickyFooterView(data: footer.data, style: footer.style)
                    }

                    // The `text_link` dismiss ("No thanks"), the LAST row of the pinned group: it floated over the CTA
                    // zone, and a CTA section that already offers a dismiss button gets no second one (Android same).
                    // a force-choice paywall (allowed false, no delayed reveal) draws no text link either, as Android
                    // and the console: `showDismiss` is true at once whenever there is no delay, whatever `allowed` says.
                    if showDismiss && !(!(config.dismiss?.isAllowed ?? true) && (config.dismiss?.delaySeconds ?? 0) <= 0)
                        && PaywallPurchaseElements.drawsTextLinkDismiss(style: config.dismiss?.style, config: config) {
                        Button { triggerDismiss() } label: {
                            Text(loc("dismiss.text", PaywallPurchaseElements.textLinkDismissText(config.dismiss?.text)))
                                // the authored weight (a bold "NO THANKS"); unset regular, as before.
                                .font(.subheadline.weight(resolvePaywallFontWeight(config.dismiss?.fontWeight, default: .regular)))
                                .foregroundColor(textLinkDismissInk)
                                .padding(.vertical, 8)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("paywall.dismiss.text_link")
                    }
                }
                // Inside an authored panel the group starts a little below the panel's rounded top edge.
                .padding(.top, pinnedPanelTopInset)
                // The pinned group's own height: what the user loses body height to, and what the
                // cap is measured on.
                .background(GeometryReader { geo in
                    // …and where the visible body ends: this group's top edge (window coordinates).
                    let top = geo.frame(in: .global).minY
                    let measuredLevel = bottomZoneLevel
                    Color.clear.onAppear { recordPinnedHeight(geo.size.height, measuredAt: measuredLevel); scrollVisibleBottom = top }
                        .onChange(of: geo.size.height) { recordPinnedHeight($0, measuredAt: measuredLevel) }
                        .onChange(of: top) { scrollVisibleBottom = $0 }
                }
                // A fresh reader per level, so the group drawn at a new level reports its own height (onAppear)
                // under that level; the old reader's last reports carry the old level and are ignored.
                .id(bottomZoneLevel))
                .padding(.bottom, config.layout?.footer_padding ?? 8)
                // A short fade from the page colour above the pinned group, so a body row that
                // continues under it reads as "more below" rather than as a row cut in half.
                // The overflow scroll cue: drawn only while the body continues below (`PaywallScrollCue`), with a small
                // chevron, so a paywall whose author content outgrows one screen says so instead of looking finished.
                .overlay(alignment: .top) {
                    if showsScrollCue {
                        ZStack(alignment: .bottom) {
                            if pinnedZoneBackdrop != .clear && pinnedPanel == nil && pinnedFadeLook == nil {
                                // Fade, then solid page colour under the chevron (`PaywallScrollCue.solidHeight`): the
                                // chevron drew straight onto a half-faded body line ("you'll") cut by the pinned group.
                                LinearGradient(stops: [
                                    .init(color: pinnedZoneBackdrop.opacity(0), location: 0),
                                    .init(color: pinnedZoneBackdrop, location: PaywallScrollCue.fadeHeight / PaywallScrollCue.bandHeight),
                                    .init(color: pinnedZoneBackdrop, location: 1),
                                ], startPoint: .top, endPoint: .bottom)
                            }
                            Image(systemName: "chevron.down")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(PaywallScrollCue.inkAlpha))
                                .padding(.bottom, 2)
                                .accessibilityIdentifier("paywall-scroll-cue")
                                .accessibilityHidden(true)
                        }
                        .frame(height: PaywallScrollCue.bandHeight)
                        .offset(y: -PaywallScrollCue.bandHeight)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                    }
                }
                .animation(.easeInOut(duration: 0.2), value: showsScrollCue)
                // an authored fade above the group, over the body's last rows (clear → the fade colour).
                .overlay(alignment: .top) {
                    if let fade = pinnedFadeLook {
                        LinearGradient(colors: [Color(hex: fade.hex).opacity(0), Color(hex: fade.hex)], startPoint: .top, endPoint: .bottom)
                            .frame(height: fade.height)
                            .offset(y: -fade.height)
                            .allowsHitTesting(false)
                            .accessibilityIdentifier("paywall.pinned.fade")
                    }
                }
                // The page's colour behind the pinned group, edge to edge and under the home indicator. A
                // `safeAreaInset` floats over the scroll body, so without it the body scrolled UNDER the pinned plans
                // and showed through them: a generated paywall drew its feature rows through the gap between the plan
                // tiles and inside the unselected one (walked on a simulator). Android lays the body
                // out above the pinned column and never had it. Nil (an image or a video page) keeps today's look.
                // An authored panel (`pinned_panel_color` on the cta section) replaces it: opaque, rounded at the top.
                .background { pinnedZoneBackground }
            }
            // In a split the trailing pane's top is the paywall's top corner, where the dismiss
            // control is drawn: start below it.
            .padding(.top, splits ? 44 : 0)
            }
            // The sections and the pinned zone lay out in the surface column; on a wide window
            // they stop stretching edge to edge, while the background below still fills it.
            .appdnaSurfaceColumn()
            // Background as modifier — does NOT corrupt safe area (Apple HIG)
            .background { backgroundView.allowsHitTesting(false) }

            // Confetti/particle overlay
            if showConfetti, let effect = config.particle_effect {
                ConfettiOverlay(effect: effect)
            }

            // Post-purchase success overlay
            if showSuccessOverlay {
                ZStack {
                    Color.black.opacity(0.6).ignoresSafeArea()
                    VStack(spacing: 16) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 56))
                            .foregroundColor(Color(hex: "#22C55E"))
                        Text(successMessage)
                            .font(.title3.weight(.semibold))
                            .foregroundColor(.white)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                }
                .transition(.opacity)
            }

            // Post-purchase error banner
            if showErrorBanner {
                VStack {
                    Spacer()
                    VStack(spacing: 12) {
                        Text(errorMessage)
                            .font(.subheadline)
                            .foregroundColor(.white)
                            .multilineTextAlignment(.center)
                        if errorAllowRetry {
                            Button {
                                /*
                                 The retry RETRIES. It used to hide the banner and stop
                                 there, so a user who tapped "Try Again" saw the banner vanish and
                                 nothing else happen, while Android started the purchase again. It
                                 now runs the CTA's own path — the selected plan, the in-progress
                                 state, the same metadata — exactly as a second tap on the CTA would.
                                */
                                showErrorBanner = false
                                handleCTATap()
                            } label: {
                                Text(errorRetryText)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 24)
                                    .padding(.vertical, 10)
                                    .background(Color.white.opacity(0.2))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity)
                    .background(Color.red.opacity(0.9))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    /*
                     🔴 Tapping the BANNER dismisses it, so a tap aimed at a covered CTA recovers
                     instead of doing nothing — whatever still overlaps (a long message, a narrow
                     screen, a pinned group measured a frame late), the user's instinctive second tap
                     clears the obstruction rather than vanishing into it.

                     And ONLY the banner. This gesture used to sit on the outer
                     `VStack { Spacer(); banner }`, whose `contentShape(Rectangle())` is the whole
                     SCREEN: while the banner was up, a tap on the CTA, a plan row, anything, only
                     hid the banner, so a user retrying a failed purchase bought nothing and saw
                     nothing (5 of 5 walks). The card's own shape is the hit area; the empty space
                     around it stays transparent to touches. The retry button inside keeps its own
                     action — a Button wins over its container's tap gesture.
                    */
                    .contentShape(RoundedRectangle(cornerRadius: 16))
                    .onTapGesture { withAnimation { showErrorBanner = false } }
                    .padding(.horizontal, 16)
                    /*
                     🔴 ABOVE THE PINNED ZONE, MEASURED — it used to be a hardcoded `80`.
                     *
                     * The pinned group is the CTA plus whatever is pinned with it: a restore link,
                     * legal text, and ANY section authored `zone: "bottom"` — the plan
                     * tiles included. Its real height is already measured into `pinnedZoneHeight`
                     * (`recordPinnedHeight`), and was used only to decide overflow. The banner
                     * guessed it as 80, so on any paywall whose pinned group is taller the banner
                     * covered the button that buys: the banner's background is opaque and
                     * hit-testable, so a tap aimed at the CTA reached no action — and a SwiftUI
                     * `Button` that receives no touch logs nothing, emits nothing and calls no
                     * delegate, which is indistinguishable from a store that refused.
                     *
                     * Measured on the two-plan walk fixture, whose pinned group is short: the CTA
                     * label sits at y=788 in an 874-point window and the banner's top edge at 794,
                     * so they overlap by ~6 points there. The overlap grows with the pinned group,
                     * which is why the fix is the measurement rather than a bigger constant.
                     *
                     * `max(80, …)` keeps the old spacing as a floor for the case the measurement has
                     * not landed yet (`pinnedZoneHeight` starts at 0), so a banner shown in the
                     * first frames cannot sit lower than it used to.
                     */
                    .padding(.bottom, max(80, pinnedZoneHeight + 16))
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // The Back button, rendered INDEPENDENTLY of the close control.
            //
            // The first pass made "back" a dismiss STYLE, so a paywall could have a chevron or an X
            // but never both, and the two shared one position/colour/size. They are two buttons.
            // `back.allowed` deliberately does not exist: a back affordance that cannot be tapped is
            // not a thing anyone asked for — `enabled` is the whole switch.
            // A title centred in the row of the back / close controls (`dismiss.nav_title`).
            if let nav = navTitle {
                navTitleRow(nav)
            }

            if let back = config.dismiss?.back, back.isEnabled, showBack {
                backAffordance(back)
            }

            // Restore as a small text link in the top corner (`restore_position: top_right`), beside a top-right close.
            if let ctaSec = ctaSection, PaywallPurchaseElements.restorePlacement(ctaSec.data) == "top_right" {
                topRestoreLink(ctaSec.data)
            }

            // Dismiss control — show by default when config.dismiss is nil (not in Firestore).
            // `delay_seconds > 0` REVEALS the dismiss after N seconds and must win
            // even when allowed=false (the winback pattern: force engagement for N seconds, THEN
            // let the user leave). Only a paywall that is BOTH disallowed AND has no delayed
            // reveal is a true hard force-choice. `showDismiss` already flips true after the delay.
            let neverDismissable = !(config.dismiss?.isAllowed ?? true) && (config.dismiss?.delaySeconds ?? 0) <= 0
            if showDismiss && !neverDismissable {
                // trimmed and lower-cased, so " Swipe_Down " is the swipe style (as on Android and the console)
                let dismissStyle = (config.dismiss?.style ?? "x_button").trimmingCharacters(in: .whitespaces).lowercased()
                switch dismissStyle {
                case "text_link":
                    // Drawn as the last row of the pinned bottom group (see there), not floated over the CTA zone.
                    EmptyView()
                case "back_button":
                    // A chevron that LEAVES the paywall, which returns the user to
                    // whatever was presented before it (a previous paywall, an onboarding step, a
                    // screen module). On a single-view paywall that is the same operation as close;
                    // what differs is the GLYPH. Navigating between
                    // views INSIDE one paywall is a separate feature — "FR · Console · Multi-view
                    // paywalls" — deliberately not built here.
                    backButton
                case "swipe_down":
                    if PaywallGrabHandle.shows(style: dismissStyle, show: config.dismiss?.showGrabHandle?.value) {
                    VStack {
                        Capsule()
                            .fill(Color.white.opacity(0.5))
                            .frame(width: 36, height: 5)
                            .padding(.top, 8)
                        Spacer()
                    }
                    // Top CENTRE, as Android (`Alignment.TopCenter`) and the console draw it: this overlay sits in the
                    // renderer's `.topTrailing` ZStack, so a content-sized VStack put the handle in the top-right corner.
                    .frame(maxWidth: .infinity)
                    }
                default: // x_button
                    dismissButton
                }
            }
        }
        .dismissAnimation(config.animation?.dismiss_animation, isDismissing: isDismissing)
        .entryAnimation(config.animation?.entry_animation, durationMs: config.animation?.entry_duration_ms)
        .onAppear {
            // Select default plan — try section.data.plans, then top-level config.plans
            let sectionPlans = config.sections.first(where: { $0.type == "plans" })?.data?.plans ?? []
            // The authored rank, which both platforms decoded and neither read.
            let plans = PaywallPlanOrder.sorted(sectionPlans.isEmpty ? (config.plans ?? []) : sectionPlans)
            if !plans.isEmpty {
                selectedPlanId = plans.first(where: { $0.isDefault == true })?.id ?? plans.first?.id
            }

            // Handle dismiss delay — always show dismiss when config.dismiss is nil (default behavior)
            // The Back button's own delay, independent of the close button's.
            let backDelay = config.dismiss?.back?.delaySeconds ?? 0
            if backDelay > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(backDelay)) {
                    withAnimation { showBack = true }
                }
            } else {
                withAnimation { showBack = true }
            }
            let dismissDelay = config.dismiss?.delaySeconds ?? 0
            if dismissDelay > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(dismissDelay)) {
                    withAnimation { showDismiss = true }
                }
            } else {
                withAnimation { showDismiss = true }
            }

            // Listen for post-purchase notifications (a repeated onAppear replaces them). The blocks capture
            // Bindings, never `self` — see `PaywallPurchaseObservers` (a captured view would keep the holder alive).
            let purchasing = $isPurchasing
            let successText = $successMessage
            let successOverlay = $showSuccessOverlay
            let confetti = $showConfetti
            let errorText = $errorMessage
            let retryText = $errorRetryText
            let allowRetry = $errorAllowRetry
            let errorBanner = $showErrorBanner
            // A plain value, not `self`: these blocks must not capture the view (see
            // `PaywallPurchaseObservers` — a captured view keeps the holder alive).
            let particleTrigger = config.particle_effect?.trigger
            purchaseObservers.register(
                onSuccess: { notif in
                    let info = notif.userInfo ?? [:]
                    successText.wrappedValue = info["message"] as? String ?? "Welcome to Premium!"
                    withAnimation { successOverlay.wrappedValue = true }
                    if info["confetti"] as? Bool == true { confetti.wrappedValue = true }
                },
                // The purchase ended with the paywall still up: re-enable the CTA.
                onEnded: { _ in
                    purchasing.wrappedValue = false
                },
                // The purchase SUCCEEDED, whichever `on_success` branch runs next.
                onCelebrate: { _ in
                    guard let effect = particleTrigger, effect == "on_purchase" else { return }
                    confetti.wrappedValue = true
                },
                onFailure: { notif in
                    let info = notif.userInfo ?? [:]
                    /*
                     * 🔴 STOP CELEBRATING. `handleCTATap` starts the particle effect when
                     * the CTA is TAPPED (it reads `trigger == "on_purchase"` and fires on the one
                     * moment that is definitely not a purchase), and nothing ever set it back. So a
                     * user who cancelled the sheet or had a card declined watched a congratulatory
                     * animation run on top of a payment-failed message, indefinitely.
                     *
                     * Clearing it here removes that, which is the user-visible half. Moving the
                     * trigger to the success path proper is the other half and needs plumbing the
                     * three `post_purchase.on_success` branches that dismiss without posting
                     * `.paywallPurchaseSuccess` — left for its own change rather than rushed here.
                     */
                    confetti.wrappedValue = false
                    errorText.wrappedValue = info["message"] as? String ?? "Payment failed."
                    retryText.wrappedValue = info["retry_text"] as? String ?? "Try Again"
                    let canRetry = (info["action"] as? String) == "retry"
                    allowRetry.wrappedValue = canRetry
                    purchasing.wrappedValue = false
                    withAnimation { errorBanner.wrappedValue = true }
                    // Auto-dismiss after 4s when there is no retry button —
                    // the banner otherwise has no escape path besides closing
                    // the entire paywall (e.g. when host triggers a failure
                    // without a retry action, the user sees a "Payment failed"
                    // banner pinned to the bottom of the screen indefinitely).
                    // When errorAllowRetry is true the banner stays up; user
                    // action is required to choose retry vs dismiss.
                    if !canRetry {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                            withAnimation { errorBanner.wrappedValue = false }
                        }
                    }
                }
            )
        }
        // No `.onDisappear` removal: `purchaseObservers` removes them in its `deinit`.
        .gesture(
            config.dismiss?.style == "swipe_down" ?
            DragGesture()
                .onChanged { value in
                    if value.translation.height > 0 {
                        dragOffset = value.translation.height
                    }
                }
                .onEnded { value in
                    if value.translation.height > 150 {
                        triggerDismiss()
                    } else {
                        withAnimation { dragOffset = 0 }
                    }
                }
            : nil
        )
        .offset(y: dragOffset)
    }

    // MARK: - Background

    /// the page gradient's ends for a CSS angle, the convention the console draws (`linear-gradient(<angle>deg, …)`)
    /// and `StyleEngine` uses: 0° runs bottom → top, 90° left → right, 180° top → bottom. This used the maths convention
    /// (`cos`, `sin`), which turned every page gradient 90°: the default 180° ran right → left.
    static func pageGradientPoints(angle degrees: Double) -> (start: UnitPoint, end: UnitPoint) {
        let rads = degrees * .pi / 180
        let dx = sin(rads), dy = -cos(rads)
        return (UnitPoint(x: 0.5 - dx / 2, y: 0.5 - dy / 2), UnitPoint(x: 0.5 + dx / 2, y: 0.5 + dy / 2))
    }

    /// Background view — rendered via .background() modifier, NOT as ZStack sibling.
    /// .ignoresSafeArea() is applied here so it extends edge-to-edge behind content.
    @ViewBuilder
    private var backgroundView: some View {
        let bg = config.background ?? config.layout?.background
        switch bg?.type {
        case "gradient":
            if let gradient = bg?.gradient, let stops = gradient.stops, stops.count >= 2 {
                let angle = Angle(degrees: gradient.angle ?? 180)
                let swiftStops = stops.map { stop in
                    Gradient.Stop(
                        color: Color(hex: stop.color ?? "#000000"),
                        location: (stop.position ?? 0) / 100.0
                    )
                }
                let points = Self.pageGradientPoints(angle: angle.degrees)
                LinearGradient(stops: swiftStops, startPoint: points.start, endPoint: points.end)
                    .ignoresSafeArea()
            } else if let colors = bg?.colors, colors.count >= 2 {
                LinearGradient(colors: colors.map { Color(hex: $0) }, startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
            } else {
                Color.black.ignoresSafeArea()
            }
        case "image":
            let urlString = bg?.image_url ?? bg?.value
            if let urlString, let url = URL(string: urlString) {
                BundledAsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Color.black
                }
                .ignoresSafeArea()
            } else {
                Color.black.ignoresSafeArea()
            }
        case "video":
            ZStack {
                Color.black.ignoresSafeArea()
                if let videoUrlStr = bg?.video_url ?? bg?.value,
                   let videoUrl = URL(string: videoUrlStr) {
                    VideoBackgroundView(url: videoUrl)
                        .ignoresSafeArea()
                }
            }
        case "color":
            let colorVal = bg?.color ?? bg?.value ?? "#FFFFFF"
            if colorVal == "transparent" || colorVal == "clear" {
                Color.clear.ignoresSafeArea()
            } else {
                Color(hex: colorVal).ignoresSafeArea()
            }
        case "transparent", "clear", "none":
            Color.clear.ignoresSafeArea()
        default:
            Color(.systemBackground).ignoresSafeArea()
        }
    }

    // MARK: - Dismiss helpers

    /// Extra buttons under the CTA, in authored order.
    ///
    /// This is what lifts the "two buttons, one of them restore" cap: a second restore, a
    /// "Maybe later", or a terms link are all just entries here. `filled` draws a button, `text`
    /// draws a tappable label like the restore link.
    @ViewBuilder
    private func extraButtonsView(_ buttons: [PaywallExtraButton]) -> some View {
        ForEach(buttons) { button in
            Button {
                performButtonAction(
                    button.action, url: button.url,
                    shareText: button.share_text.map { loc("cta.extra.\(button.id).share_text", $0) },
                    default: "dismiss"
                )
            } label: {
                let size = CGFloat(button.font_size ?? 16)
                if (button.style ?? "filled") == "text" {
                    Text(loc("cta.extra.\(button.id)", button.text ?? ""))
                        .font(.system(size: size, weight: resolvePaywallFontWeight(button.font_weight, default: .medium)))
                        .foregroundColor(button.text_color.map { Color(hex: $0) } ?? PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                } else {
                    Text(loc("cta.extra.\(button.id)", button.text ?? ""))
                        .font(.system(size: size, weight: resolvePaywallFontWeight(button.font_weight, default: .semibold)))
                        .foregroundColor(button.text_color.map { Color(hex: $0) } ?? .white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(button.bg_color.map { Color(hex: $0) } ?? Color.secondary.opacity(0.25))
                        // An extra button had a Background but always inherited the CTA's
                        // radius, so a pill CTA forced every extra button to be a pill. Unset still
                        // inherits, so existing paywalls are untouched.
                        .clipShape(RoundedRectangle(cornerRadius: CGFloat(button.corner_radius ?? config.cta?.resolvedCornerRadius ?? 12)))
                }
            }
        }
    }

    /// The ONE place an authored button action is dispatched.
    ///
    /// These are the four things a paywall can actually do. `dismiss` leaves the paywall, which
    /// returns the user to the previous screen — so "back" needs no separate action. `nil` falls
    /// back to the caller's default, which keeps an unauthored CTA purchasing and an unauthored
    /// restore link restoring.
    private func performButtonAction(_ action: String?, url: String?, default defaultAction: String) {
        performButtonAction(action, url: url, shareText: nil, default: defaultAction)
    }

    /// `performButtonAction` with the `share` text an extra button carries. Only an extra
    /// button can author one; the CTA and restore link reach `share` with a link alone.
    private func performButtonAction(_ action: String?, url: String?, shareText: String?, default defaultAction: String) {
        let resolved = action ?? defaultAction
        switch resolved {
        case "restore":
            onRestore()
        case "dismiss":
            triggerDismiss()
        case "link":
            onAction?(.linkTapped)
            if let raw = url?.trimmingCharacters(in: .whitespacesAndNewlines), let parsed = URL(string: raw) {
                InAppBrowser.present(url: parsed, source: "paywall")
            }
        case "purchase":
            handleCTATap()
        // Share: the system share sheet over the paywall, which stays. No event and no host
        // callback — Android cannot report whether a share completed. Blank → nothing, logged.
        case ShareAction.actionName:
            ShareAction.perform(text: shareText, url: url)
        // AN AUTHORED ACTION THIS SDK DOES NOT KNOW. The default arm still purchases,
        // because that is what every unauthored CTA has always done and changing it would break
        // paywalls that rely on it — but the host is told, which is the whole point of `.custom`:
        // an action "defined in the paywall config" that only the host can mean anything by.
        //
        // Line comments, not a block: `scripts/__tests__/cta-extra-buttons.test.ts` strips `//`
        // and asserts on the resulting SHAPE of this switch, so a block comment inside the arm
        // hides the code from the gate that guards it.
        default:
            onAction?(.custom)
            handleCTATap()
        }
    }

    private func triggerDismiss(_ reason: DismissReason = .dismissed) {
        if config.animation?.dismiss_animation != nil {
            isDismissing = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                onDismiss(reason)
            }
        } else {
            onDismiss(reason)
        }
    }

    /// What the separate Back button (`dismiss.back`) does when tapped. It leaves the paywall as the
    /// close does, but as `.back`: the manager emits `paywall_back` (not `paywall_close`) and calls
    /// `onPaywallBack`, and an onboarding flow returns the user to the step that opened the paywall
    /// instead of taking its dismiss route. Internal, not private, so a test drives the same action
    /// the button runs.
    func tapBack() {
        triggerDismiss(.back)
    }

    /// The accessibility label of the Back glyph (chevron / arrow): VoiceOver says "Back", never "Close". The text-link
    /// style is announced by its own visible text.
    static let backAccessibilityLabel = "Back"


    /// The border colour of the plan styles that read no authored unselected colour: the accent, else grey at 20%. With an
    /// authored unselected width the authored unselected colour is drawn too.
    private func planEdgeColor(_ style: PlanCardStyle, selected: Bool) -> Color {
        if selected { return Color(hex: style.selectedBorderColor ?? (AppDNA.brandAccentHex ?? "#6366F1")) }
        if PlanBorderWidth.authored(style, selected: false) != nil, let hex = style.unselectedBorderColor { return Color(hex: hex) }
        return Color.gray.opacity(0.2)
    }

    /// `dismiss.glyph: ellipsis` draws three dots instead of the X.
    private var dismissButton: some View {
        dismissGlyph(PaywallPurchaseElements.dismissGlyph(config.dismiss?.glyph) == "ellipsis" ? "ellipsis" : "xmark")
    }

    /// The authored nav-row title (`dismiss.nav_title`), nil when it has no text.
    private var navTitle: PaywallVariantLooks.NavTitle? { PaywallVariantLooks.navTitle(config.dismiss?.navTitle) }

    /// The nav-row title: centred between the back / close controls, on their row (the close's `PaywallCloseGeometry`:
    /// its top inset and its box height), clear of both corners (`side + box + 8` on each side).
    private func navTitleRow(_ nav: PaywallVariantLooks.NavTitle) -> some View {
        let g = PaywallCloseGeometry.of(config.dismiss)
        return VStack {
            Text(loc("dismiss.nav_title", nav.text))
                .font(.system(size: nav.fontSize, weight: nav.weight))
                .foregroundColor(nav.colorHex.map { Color(hex: $0) } ?? PaywallTextDefaults.readable(on: pageBackgroundHex))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(height: g.box)
                .padding(.horizontal, g.side + g.box + 8)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("paywall.nav_title")
            Spacer()
        }
        .padding(.top, g.top)
        .frame(maxWidth: .infinity)
        .allowsHitTesting(false)
    }

    /// The standalone Back control. Its own glyph, side, colour, size and delay.
    @ViewBuilder
    private func backAffordance(_ back: PaywallBackButton) -> some View {
        let glyphSize: CGFloat = back.size ?? 16
        let place = PaywallCloseGeometry.of(back)
        let glyphColor: Color = back.color.map { Color(hex: $0) } ?? PaywallTextDefaults.readable(on: pageBackgroundHex)
        switch back.resolvedStyle {
        case "text_link":
            VStack {
                Button { tapBack() } label: {
                    Text(loc("back.text", back.text ?? "Back"))
                        .font(.system(size: glyphSize))
                        .foregroundColor(glyphColor)
                }
                // No label override: the text link is announced by its visible text ("Back" by default), so a
                // custom "Not now" is read as "Not now".
                .paywallControlPlace(place)
                Spacer()
            }
            .frame(maxWidth: .infinity, alignment: back.position == "top_right" ? .trailing : .leading)
            .transition(.opacity)
        default:
            Button { tapBack() } label: {
                Image(systemName: back.resolvedStyle == "arrow" ? "arrow.left" : "chevron.left")
                    .font(.system(size: glyphSize, weight: .semibold))
                    .foregroundColor(glyphColor)
                    .frame(width: place.box, height: place.box)
                    .background(Color.black.opacity(0.3))
                    .clipShape(Circle())
                    .paywallControlTouch(place)
            }
            .accessibilityLabel(Self.backAccessibilityLabel)
            .paywallControlPlace(place)
            .frame(maxWidth: .infinity, alignment: back.position == "top_right" ? .trailing : .leading)
            .transition(.opacity)
        }
    }

    /// The back chevron. Same button, same dismissal; a different glyph.
    private var backButton: some View { dismissGlyph("chevron.left") }

    /// ONE builder for both, so an authored size, colour or position cannot be
    /// applied to the X and forgotten on the chevron. Unset reproduces the previous hardcoded
    /// 16pt / `.primary` / 32×32 circle exactly.
    private func dismissGlyph(_ systemName: String) -> some View {
        let glyphSize: CGFloat = config.dismiss?.size ?? 16
        let place = PaywallCloseGeometry.of(config.dismiss)
        let glyphColor: Color = config.dismiss?.color.map { Color(hex: $0) } ?? PaywallTextDefaults.readable(on: pageBackgroundHex)
        return Button {
            triggerDismiss()
        } label: {
            Image(systemName: systemName)
                .font(.system(size: glyphSize, weight: .semibold))
                .foregroundColor(glyphColor)
                .frame(width: place.box, height: place.box)
                // the shape behind the glyph: the disc (unset, today's), a ring in the glyph's colour, or none.
                .paywallDismissBacking(PaywallPurchaseElements.dismissGlyphBackground(config.dismiss?.glyphBackground), ink: glyphColor,
                                       cornerRadius: PaywallPurchaseElements.dismissCornerRadius(config.dismiss?.glyphCornerRadius),
                                       fill: PaywallPurchaseElements.dismissFill(config.dismiss?.glyphBgColor))
                .paywallControlTouch(place)
        }
        .accessibilityIdentifier("paywall.dismiss.glyph")
        .paywallControlPlace(place)
        // The authored side. The enclosing ZStack is `.topTrailing`, so a
        // full-width frame with an explicit alignment is what lets the glyph move to the left.
        .frame(maxWidth: .infinity, alignment: (config.dismiss?.position ?? "top_right") == "top_left" ? .leading : .trailing)
        .transition(.opacity)
    }

    // MARK: - Section rendering (AnyView to avoid exponential type-checking on 24-case switch)

    /// Whether the scroll body draws `orderedSections[idx]`: not the CTA or a sticky footer, a legal pinned under the CTA,
    /// a bottom-zone section, or (in a split) the pitch drawn in the leading pane.
    private func drawnInScrollBody(_ idx: Int, splits: Bool) -> Bool {
        let section = orderedSections[idx]
        let isPinnedLegal = section.type == "legal" && pinnedFooterLegalIds.contains(section.id ?? "")
        let isBottomZone = bottomZoneIds.contains(section.id ?? "") && section.zone == "bottom"
        let inLeadPane = splits && paywallSplit.pitch.contains(idx)
        return section.type != "cta" && section.type != "sticky_footer" && !isPinnedLegal && !isBottomZone && !inLeadPane
    }

    /// `previous` is the section drawn just above in the same stack, and `gapAbove` the room that stack adds between
    /// the two (the pinned bottom zone pads each section by `layout.spacing`; the scroll body adds none). A text-bearing section
    /// right under another text-bearing section is lowered just enough that its text never draws on the text above
    /// (`PaywallHeaderInset.stackLift`); a negative margin still pulls content over an image or other media.
    private func sectionView(for section: PaywallSection, after previous: PaywallSection? = nil, gapAbove: CGFloat = 0) -> some View {
        let sectionData = section.data   // read once: `data` is computed and large, a copy per read in Debug
        let staggerDelay = config.animation?.section_stagger_delay_ms ?? 0
        let m = sectionMargins(section)
        let box = boxPadding(section)
        var top = m.top + box.top
        if let previous {
            top += PaywallHeaderInset.stackLift(previousType: previous.type, type: section.type,
                                                previousBottom: sectionMargins(previous).bottom + boxPadding(previous).bottom,
                                                gapBetween: gapAbove, top: m.top,
                                                inset: section.type == "header" ? PaywallHeaderInset.topInset(authored: sectionData?.topInset) : 0)
        }
        // the section's container (background, border, shadow, padding) covers its whole box, as the
        // console draws box padding and container on one element; the margin stays outside. Types whose view applies
        // its container itself (image, testimonial, card, guarantee, media) keep it on their content.
        let wrapsBox = PaywallSectionBox.containerWrapsBox(section.type)
        // An image's bleed reaches past the column (and up through the top padding for a bleed_top hero) AFTER its
        // container, so the authored container bleeds with the picture.
        let isImage = section.type == "image"
        let sideOutdent: CGFloat = isImage ? CGFloat(PaywallImageBleed.resolve(bleed: sectionData?.bleed, fadeBottom: sectionData?.fadeBottom,
                                                                                cornerRadius: sectionData?.cornerRadius.map(Double.init),
                                                                                layoutPadding: Double(pagePadding)).outdent) : 0
        let topOut: CGFloat = isImage ? CGFloat(imageTopOutdent(section)) : 0
        return sectionContent(for: section)
            .padding(EdgeInsets(top: wrapsBox ? box.top : 0, leading: 0, bottom: wrapsBox ? box.bottom : 0, trailing: 0))
            .applyContainerStyle(wrapsBox ? section.style?.container : nil)
            .padding(.horizontal, -sideOutdent)
            .padding(.top, -topOut)
            .padding(EdgeInsets(top: top - (wrapsBox ? box.top : 0), leading: m.left, bottom: m.bottom + (wrapsBox ? 0 : box.bottom), trailing: m.right))
            .sectionStagger(config.animation?.section_stagger, delayMs: staggerDelay)
    }

    /**
     the part of a section's console box (`PaywallSectionBox`) this renderer adds around the section's view.
     The view already draws some of it itself, so that part is left out: a header's `top_inset` (HeaderSection), a
     divider's margins, a chart's 8 / 8 and a spacer's height. An authored `style.container.padding` side is drawn
     inside the container by `applyContainerStyle`, so where the console REPLACES the box side with it, nothing more
     is added on that side; where it ADDS (chips, banner / boxed countdown, guarantee), the box is added outside.
     */
    private func boxPadding(_ section: PaywallSection) -> (top: CGFloat, bottom: CGFloat) {
        let sectionData = section.data   // read once: `data` is computed and large, a copy per read in Debug
        let heroTop = section.type == "image" && sectionData?.bleedTop == true && isFirstBodySection(section)
        guard let p = PaywallSectionBox.parts(section, layoutSpacing: CGFloat(config.layout?.spacing ?? 16), heroTop: heroTop) else { return (0, 0) }
        switch section.type {
        case "divider", "chart", "spacer": return (0, 0)
        default: break
        }
        // A plan-bound features list the selected plan leaves empty draws nothing, so it keeps no box either (the console
        // returns null for it: no wrapper at all).
        if section.type == "features", sectionData?.planFilter != nil {
            let rows = PaywallPurchaseElements.planFeatureRows(features: sectionData?.features ?? [], items: sectionData?.items,
                                                               filter: sectionData?.planFilter, planFeatures: selectedPlan?.features)
            if rows.features.isEmpty && (rows.items ?? []).isEmpty { return (0, 0) }
        }
        let pad = section.style?.container?.padding
        let adds = ["guarantee"].contains(section.type)
            || (section.type == "features" && sectionData?.layoutType == "chips")
            || (section.type == "countdown" && (sectionData?.layout == "banner" || sectionData?.layout == "boxed"))
        // the outer side without the container (adds) or nothing (replaces), plus the layout's inner room.
        var top = (pad?.top != nil && !adds) ? 0 : (adds ? p.outer.top - CGFloat(pad?.top ?? 0) : p.outer.top)
        var bottom = (pad?.bottom != nil && !adds) ? 0 : (adds ? p.outer.bottom - CGFloat(pad?.bottom ?? 0) : p.outer.bottom)
        top += p.inner.top; bottom += p.inner.bottom
        if section.type == "header" { top = 0 }   // HeaderSection draws its top_inset itself
        return (max(0, top), max(0, bottom))
    }

    /// A section's outer margin: its authored `style.margin` only. sections stack edge to edge, so there is
    /// no default gap below a section any more; the space between two sections is their boxes (`boxPadding`).
    private func sectionMargins(_ section: PaywallSection) -> (top: CGFloat, bottom: CGFloat, left: CGFloat, right: CGFloat) {
        let margin = section.style?.margin
        let hasExplicitMargin = margin != nil && (
            (margin?.top != nil && margin?.top != 0) ||
            (margin?.bottom != nil && margin?.bottom != 0) ||
            (margin?.left != nil && margin?.left != 0) ||
            (margin?.right != nil && margin?.right != 0) ||
            (margin?.leading != nil && margin?.leading != 0) ||
            (margin?.trailing != nil && margin?.trailing != 0)
        )
        // Sections with an explicit margin keep it; others take none (no gap between sections).
        let top = CGFloat(margin?.top ?? 0)
        let bottom = hasExplicitMargin ? CGFloat(margin?.bottom ?? 0) : PaywallSectionBox.sectionGap
        let left = CGFloat(margin?.leading ?? margin?.left ?? 0)
        let right = CGFloat(margin?.trailing ?? margin?.right ?? 0)
        return (top, bottom, left, right)
    }

    /**
     The dismiss control's footprint, reserved on BOTH sides of the header.

     The header title is centred across the FULL width and the dismiss control is an overlay with
     nothing holding space for it, so a title whose first line reaches the edge runs underneath. On
     a device, two different generated paywalls both put the ✕ on the word "going". It is a
     generated-content problem meeting a hand-authored default: the prompt asks for an outcome-led
     headline, so a generated title is a full sentence where a hand-authored one is a few words.

     The gate and the arithmetic mirror the control exactly — `neverDismissable` as the dismiss
     overlay computes it, and `.padding(16)` + `.frame(width: glyphSize * 2)` from `dismissButton`
     — so the inset and the button can never disagree about whether there is something up there.
     A delayed reveal reserves from the START, or the title reflows the moment the button appears.
     `text_link` sits at the bottom and `swipe_down` is a capsule at the top CENTRE, so neither
     steals width from a centred title.

     Computed HERE rather than in the `case "header"` arm: a paywall-level config read inside a
     `switch section.type` arm is attributed to that section by `check:authorability`, and the
     header has no `dismiss` field of its own.
     */
    /// The close control's reserve for a header: only the FIRST section drawn in the body sits beside the close control.
    private func headerCloseInset(for section: PaywallSection) -> CGFloat {
        PaywallHeaderInset.resolve(config.dismiss, isFirstSection: isFirstBodySection(section))
    }
    /// Whether this section is the first one the body draws (not the CTA, a sticky footer or a pinned bottom-zone section).
    private func isFirstBodySection(_ section: PaywallSection) -> Bool {
        let first = orderedSections.first { $0.type != "cta" && $0.type != "sticky_footer" && !(bottomZoneIds.contains($0.id ?? "") && $0.zone == "bottom") }
        return first.map { $0.id == section.id && $0.type == section.type } ?? true
    }
    /// the page's side padding (`layout.padding`, default 20), which a bleeding image section cancels.
    private var pagePadding: CGFloat { config.layout?.padding ?? PaywallPage.defaultPadding }

    /**
     The page's own background, so text nobody authored can be read against IT rather than
     against the phone's appearance setting. `value` and `color` are the two spellings Firestore
     has used; a gradient or an image yields nil and the default falls back to light-on-dark, which
     is what this surface has always assumed for those.
     */
    /// The colour the pinned bottom group sits on: the page colour, or a gradient's end stop (the colour at the
    /// bottom of the page). Clear for an image or a video page, where no single colour is the page's.
    private var pinnedZoneBackdrop: Color {
        let bg = config.background ?? config.layout?.background
        if bg?.type == "gradient", let last = bg?.gradient?.stops?.last?.color ?? bg?.colors?.last, !last.isEmpty {
            return Color(hex: last)
        }
        if let hex = pageBackgroundHex { return Color(hex: hex) }
        return .clear
    }

    /// How far above the bottom the scroll body ends. 0: the body scrolls under the pinned group as before. A
    /// version that ended the body above the group on an image or video page cut the body far too early on a
    /// device (plans below the first became unreachable), so it is withdrawn until a reworked version is proven
    /// on a device.
    private var bodyEndsAbovePinnedZone: CGFloat { 0 }

    /// The authored panel behind the pinned group, if any (`pinned_panel_color` / `pinned_panel_radius`).
    private var pinnedPanel: (hex: String, radius: CGFloat)? { PaywallPurchaseElements.pinnedPanel(ctaSection?.data) }
    private var pinnedPanelTopInset: CGFloat { PaywallPurchaseElements.pinnedPanelTopInset(ctaSection?.data) }
    /// the authored fade into the pinned group, if any.
    private var pinnedFadeLook: (hex: String, height: CGFloat)? { PaywallPurchaseElements.pinnedFade(ctaSection?.data) }

    /// Whether the body runs on under the pinned group (`pinned_overlays_body: true` on the cta section).
    private var pinnedOverlaysBody: Bool { PaywallPurchaseElements.pinnedOverlaysBody(ctaSection?.data) }
    /// The body is clipped at the pinned group's top edge: the default, whenever something is pinned.
    private var bodyStopsAtPinnedGroup: Bool { !pinnedOverlaysBody }

    @ViewBuilder
    private var pinnedZoneBackground: some View {
        if pinnedOverlaysBody {
            // the body runs on under the group: the group is drawn on its own backdrop over it (panel, fade colour,
            // else the page's solid colour, else nothing), the same rule as Android and the console.
            if let panel = pinnedPanel {
                TopRoundedRectangle(radius: panel.radius).fill(Color(hex: panel.hex)).ignoresSafeArea(edges: .bottom)
            } else if let hex = PaywallPurchaseElements.pinnedOverlayBackdrop(ctaSection?.data, pageHex: pageBackgroundHex) {
                Color(hex: hex).ignoresSafeArea(edges: .bottom)
            } else {
                Color.clear
            }
        } else if let panel = pinnedPanel {
            TopRoundedRectangle(radius: panel.radius).fill(Color(hex: panel.hex)).ignoresSafeArea(edges: .bottom)
        } else if let fade = pinnedFadeLook {
            Color(hex: fade.hex).ignoresSafeArea(edges: .bottom)
        } else {
            pinnedZoneBackdrop.ignoresSafeArea(edges: .bottom)
        }
    }

    private var testimonialCard: (fill: String, fillAlpha: Double, border: String, borderAlpha: Double) {
        PaywallTextDefaults.testimonialCard(on: pageBackgroundHex)
    }

    private var pageBackgroundHex: String? {
        let bg = config.background ?? config.layout?.background
        switch bg?.type {
        case "color":
            // `{"type":"color"}` with no value paints white, so the ink reads white too.
            return bg?.color.flatMap { $0.isEmpty ? nil : $0 } ?? bg?.value.flatMap { $0.isEmpty ? nil : $0 } ?? "#FFFFFF"
        case "gradient":
            // Every stop light: read as its darkest stop, so unauthored text is dark. Else unknown (light ink).
            return PaywallPageInk.paleGradientHex(bg)
        case "image", "video", "transparent", "clear", "none":
            return nil
        default:
            // No authored background: the page is the system's, so its ink follows the system's.
            return colorScheme == .dark ? "#000000" : "#FFFFFF"
        }
    }

    private func sectionContent(for section: PaywallSection) -> AnyView {
        let sectionData = section.data   // read once: `data` is computed and large, a copy per read in Debug
        switch section.type {
        case "header":
            return sectionContentHeader(section)
        case "features":
            return sectionContentFeatures(section)
        case "plans":
            return sectionContentPlans(section)
        case "cta":
            return sectionContentCta(section)
        case "social_proof":
            return AnyView(socialProofSection(data: sectionData, style: section.style))
        case "guarantee":
            return AnyView(guaranteeSectionView(data: sectionData, style: section.style))
        case "image":
            // `bleed_top` on the first body section: up through the page's top padding and the status bar.
            return AnyView(imageSectionView(data: sectionData, style: section.style?.withoutContainer,
                                            topOutdent: imageTopOutdent(section), appliesOutdent: false))
        case "spacer":
            return AnyView(Spacer().frame(height: PaywallSpacerHeight.resolve(sectionData)))
        case "testimonial":
            return AnyView(testimonialSectionView(data: sectionData, style: section.style?.withoutContainer))
        case "lottie":
            return AnyView(lottieSectionView(data: sectionData, style: section.style))
        case "video", "video_background":
            return AnyView(videoSectionView(data: sectionData, style: section.style))
        case "rive":
            return AnyView(riveSectionView(data: sectionData, style: section.style))
        case "countdown":
            return AnyView(countdownSectionView(data: sectionData, style: section.style))
        case "legal":
            return AnyView(legalSectionView(data: sectionData, style: section.style))
        case "divider":
            return AnyView(dividerSectionView(data: sectionData, style: section.style))
        case "sticky_footer":
            return AnyView(EmptyView()) // Rendered outside ScrollView
        case "card":
            return AnyView(cardSectionView(data: sectionData, style: section.style?.withoutContainer))
        case "carousel":
            return AnyView(carouselSectionView(data: sectionData, style: section.style))
        case "timeline":
            return AnyView(timelineSectionView(data: sectionData, style: section.style))
        case "icon_grid":
            return AnyView(iconGridSectionView(data: sectionData, style: section.style))
        case "comparison_table":
            return AnyView(comparisonTableSectionView(data: sectionData, style: section.style))
        case "promo_input":
            return AnyView(promoInputSectionView(data: sectionData, style: section.style))
        case "toggle":
            return AnyView(toggleSectionView(data: sectionData, style: section.style))
        case "reviews_carousel":
            return AnyView(reviewsCarouselSectionView(data: sectionData, style: section.style))
        case "faq":
            return sectionContentFaq(section)
        case "chart":
            return sectionContentChart(section)
        default:
            return AnyView(EmptyView())
        }
    }

    // Each larger `sectionContent` arm is its own function. A Debug (-Onone) build keeps a stack slot for every
    // temporary of every arm for the whole call, so the one switch cost ~270 KB of main-thread stack per section drawn
    // (see the pinned CTA pieces above `content`).

    private func sectionContentHeader(_ section: PaywallSection) -> AnyView {
        let sd = section.data   // read once: `data` is computed and the struct is large, so each read is a full copy
        return AnyView(HeaderSection(data: sd, loc: loc, sectionStyle: section.style,
                                     closeInset: headerCloseInset(for: section),
                                     topInset: PaywallHeaderInset.topInset(authored: sd?.topInset)))
    }

    private func sectionContentFeatures(_ section: PaywallSection) -> AnyView {
        let sd = section.data   // read once: `data` is computed and the struct is large, so each read is a full copy
        // `plan_filter`: the rows the SELECTED plan includes (or lacks), switching with the selection.
        let planBound = PaywallPurchaseElements.planFeatureRows(
            features: sd?.features ?? [], items: sd?.items,
            filter: sd?.planFilter, planFeatures: selectedPlan?.features)
        // A plan-bound list the selected plan leaves empty draws nothing at all, its heading included.
        if sd?.planFilter != nil, planBound.features.isEmpty, (planBound.items ?? []).isEmpty {
            return AnyView(EmptyView())
        }
        // A features section may carry a `title` above its rows, and `layout_type: chips` draws the rows as pills.
        let featureTitle = PaywallPurchaseElements.featuresTitle(sd).map { loc("features.title", $0) }
        if PaywallPurchaseElements.isChipsLayout(sd) {
            let chipTexts = (planBound.features + (planBound.items ?? []).compactMap(\.displayText)).enumerated().map { i, f in loc("feature.\(i)", f) }
            return AnyView(PaywallFeatureChips(title: featureTitle, chips: chipTexts, data: sd, titleStyle: sd?.title_style,
                                               pageBackgroundHex: pageBackgroundHex))
        }
        // `layout_type: centered`: every row centred in the section, its text centre-aligned.
        let featuresCentered = PaywallPurchaseElements.featuresListLayout(sd) == "centered"
        return AnyView(VStack(alignment: featuresCentered ? .center : .leading, spacing: 12) {
          if let featureTitle {
              PaywallFeaturesTitle(text: featureTitle, style: sd?.title_style, pageBackgroundHex: pageBackgroundHex)
          }
          FeatureList(
            features: planBound.features.enumerated().map { i, f in loc("feature.\(i)", f) },
            // A feature row now reports that the user tapped it.
            onFeatureSelected: { onAction?(.featureSelected) },
            richItems: planBound.items,
            columns: PaywallFeatureLayout.resolve(sd).columns,
            gap: PaywallFeatureLayout.resolve(sd).gap,
            sectionStyle: section.style,
            iconColorOverride: sd?.iconColor,
            itemTextColorOverride: sd?.itemTextColor,
            itemFontSizeOverride: sd?.itemFontSize.map { Double($0) },
            itemFontWeightOverride: sd?.itemFontWeight,
            iconWeight: sd?.iconWeight,
            subtitleColorOverride: sd?.itemSubtitleColor,
            subtitleFontSize: sd?.itemSubtitleFontSize,
            itemImageShape: sd?.itemImageShape,
            itemExcludedColor: sd?.itemExcludedColor,
            iconBgColor: sd?.iconBgColor,
            iconBgOpacity: sd?.iconBgOpacity ?? 0.15,
            iconBgSize: sd?.iconBgSize ?? 32,
            centered: featuresCentered)
        }
            .frame(maxWidth: featuresCentered ? .infinity : nil))
    }

    private func sectionContentPlans(_ section: PaywallSection) -> AnyView {
        let sd = section.data   // read once: `data` is computed and the struct is large, so each read is a full copy
        // Plans can be in sd.plans OR top-level config.plans
        let sectionPlans = sd?.plans ?? []
        /*
         * 🔴 THE SORT BELONGS HERE, because this is the only site that DRAWS.
         *
         * `PaywallPlanOrder.sorted` was added for "the order a paywall's plans draw in" and
         * wired it into `selectedPlan` and `onAppear` — both of which resolve a plan with
         * `first(where: { $0.id == … })`, where order is irrelevant by construction. This site,
         * the one where order IS the entire question, did not call it, so an authored rank
         * reordered nothing on screen and plans drew in whatever order they were serialised in.
         * Android has always sorted at its own render site (`PaywallActivity.kt`, `"plans" ->`),
         * so the same document drew in two different orders on the two platforms.
         *
         * `sorted` is a no-op unless some plan carries `sort_order`, so nothing published
         * without a rank moves. Measured by `PlanOrderRenderTests`, which compares RENDERS
         * rather than calling the sorter — the shared fixture calls it directly and therefore
         * could not see that no renderer did.
         */
        let effectivePlans = PaywallPlanOrder.sorted(sectionPlans.isEmpty ? (config.plans ?? []) : sectionPlans)
        return AnyView(plansSection(plans: effectivePlans, style: section.style))
    }

    private func sectionContentCta(_ section: PaywallSection) -> AnyView {
        let sd = section.data   // read once: `data` is computed and the struct is large, so each read is a full copy
        /*
         * CTA section: top-level cta.text takes priority, then section config text.
         *
         * 🔴 THROUGH `ctaLabel` LIKE THE OTHER THREE. This arm resolved the text itself, so it
         * got neither the selected plan's own `cta_text` nor the multi-plan default.
         * Whether it is reachable today is beside the point: a CTA site that resolves
         * its own label is how the arms drifted before, and a fourth one sitting here would be the next
         * one. The `ctaLabel(` count is pinned by a test so a fifth cannot appear quietly.
         */
        let topLevelText = config.cta?.text
        let sectionText = sd?.ctaText ?? sd?.text
        let ctaText = ctaLabel(topLevelText ?? sectionText)
        let consentLine = PaywallPurchaseElements.consentText(sd)
        return AnyView(VStack(spacing: 8) {
          if let consentLine {
              consentRow(consentLine, data: sd)
                  .padding(.bottom, (PaywallPurchaseElements.consentGap(sd) ?? 8) - 8)
          }
          CTAButton(
            cta: config.cta,
            isPurchasing: isPurchasing,
            // Unchanged without a consent line (this arm never gated on the plan); with one, ticked first.
            canPurchase: consentLine == nil || consentGiven,
            onTap: handleCTATap,
            loc: loc,
            sectionStyle: section.style,
            ctaGradient: sd?.ctaGradient,
            textOverride: ctaText,
            planNameSuffix: planNameSuffix,
            planNameFormat: planNameFormat,
            selectedPrice: selectedPlan?.displayPrice,
            ctaFontSize: sd?.ctaFontSize,
            ctaFontWeight: sd?.ctaFontWeight,
            restoreText: sd?.restoreText,
            showRestore: (sd?.showRestore ?? false)
                && ["above", "below"].contains(PaywallPurchaseElements.restorePlacement(sd)),
            restorePosition: sd?.restorePosition ?? "below",
            restoreTextColor: sd?.restoreTextColor,
            restoreFontSize: sd?.restoreFontSize.map { CGFloat($0) },
            restoreGap: sd?.restoreGap,
            // The other CTA path (a paywall whose restore link is drawn INSIDE the CTA
            // component) has to honour the same pair, or the control would work on one layout
            // and silently do nothing on the other.
            restoreBgColor: sd?.restoreBgColor,
            restoreCornerRadius: sd?.restoreCornerRadius.map { CGFloat($0) },
            subtitle: ctaSubtitleText(sd, locKey: "cta.subtitle"),
            subtitleColor: sd?.ctaSubtitleColor,
            subtitleFontSize: PaywallPurchaseElements.ctaSubtitleFontSize(sd),
            subtitlePosition: PaywallPurchaseElements.ctaSubtitlePosition(sd),
            bottomEdgeWidth: sd?.borderBottomWidth,
            bottomEdgeColor: sd?.borderBottomColor,
            faceHeight: PaywallPurchaseElements.ctaHeight(sd),
            shape: PaywallPurchaseElements.ctaShape(sd),
            pointCornerRadius: PaywallPurchaseElements.ctaPointCornerRadius(sd),
            shadow: PaywallPurchaseElements.ctaShadow(sd)
          )
          .ctaAnimation(config.animation?.cta_animation)
          .applyContainerStyle(section.style?.container)
          if PaywallPurchaseElements.hasFooterRow(sd) {
              footerRow(sd, restore: restoreLink(sd))
          }
        })
    }

    private func sectionContentFaq(_ section: PaywallSection) -> AnyView {
        let sd = section.data   // read once: `data` is computed and the struct is large, so each read is a full copy
        // question rows that expand to their answer (PaywallFaqSection.swift).
        return AnyView(PaywallFaqSection(
            title: sd?.title.map { loc("faq.title", $0) },
            items: PaywallFaqSection.items(sd).enumerated().map { i, item in
                (loc("faq.\(i).question", item.0), loc("faq.\(i).answer", item.1))
            },
            expandFirst: sd?.expandFirst ?? false,
            questionColor: Color(hex: sd?.questionColor ?? PaywallTextDefaults.readableHex(on: pageBackgroundHex)),
            answerColor: sd?.answerColor.map { Color(hex: $0) },
            dividerColor: sd?.dividerColor.map { Color(hex: $0) }
        )
        .applyContainerStyle(section.style?.container))
    }

    private func sectionContentChart(_ section: PaywallSection) -> AnyView {
        let sd = section.data   // read once: `data` is computed and the struct is large, so each read is a full copy
        // a line or bar graph, or the before/after pair; nothing to draw draws nothing.
        if let pair = StackedPairModel.from(section.chartConfig) {
            return AnyView(StackedPairView(model: pair)
                .padding(.horizontal, 24)
                .padding(.vertical, 8))
        }
        if let model = ChartModel.from(section.chartConfig) {
            return AnyView(ChartView(model: model)
                .padding(.horizontal, 24)
                .padding(.vertical, 8))
        }
        return AnyView(EmptyView())
    }

    // MARK: - Guarantee section (extracted from inline switch case)

    @ViewBuilder
    private func guaranteeSectionView(data: PaywallSectionData?, style: SectionStyleConfig?) -> some View {
        let hasContent = data?.guaranteeText != nil || data?.title != nil || data?.text != nil || data?.description != nil
        let look = PaywallPurchaseElements.guaranteeLook(data)
        if hasContent && look.inline, let line = data?.guaranteeText ?? data?.text {
            // `guarantee_layout: inline` — ONE centred row: the icon, then the text, no capsule (console / Android same).
            HStack(spacing: 6) {
                Image(systemName: look.symbol)
                    .font(.system(size: look.iconSize))
                    .foregroundColor(Color(hex: look.iconHex))
                    .accessibilityHidden(true)
                Text(loc("guarantee.badge", line))
                    .font(.system(size: look.fontSize))
                    .foregroundColor(look.textHex.map { Color(hex: $0) } ?? PaywallTextDefaults.readable(on: pageBackgroundHex))
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal)
            .accessibilityIdentifier("paywall.guarantee.inline")
            .applyContainerStyle(style?.container)
        } else if hasContent {
            VStack(spacing: 8) {
                // Icon: an SF Symbol name, else the default shield (`GuaranteeIcon`).
                Image(systemName: GuaranteeIcon.symbol(data?.icon))
                    .font(.system(size: 28))
                    .foregroundColor(Color(hex: data?.accentColor ?? "#22C55E"))

                // Badge text
                if let badge = data?.guaranteeText ?? data?.text {
                    let badgeTs = style?.elements?["badge"]?.textStyle
                    if let ts = badgeTs {
                        // Each styled branch here is MERGED over its unstyled twin.
                        Text(loc("guarantee.badge", badge))
                            .applyTextStyle(ts, defaults: TextStyleDefaults(
                                font: .caption.weight(.semibold), size: 12, weight: 600,
                                color: Color(hex: data?.accentColor ?? "#22C55E")))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                            .background(Color(hex: data?.accentColor ?? "#22C55E").opacity(0.15))
                            .clipShape(Capsule())
                    } else {
                        Text(loc("guarantee.badge", badge))
                            .font(.caption.weight(.semibold))
                            .foregroundColor(Color(hex: data?.accentColor ?? "#22C55E"))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                            .background(Color(hex: data?.accentColor ?? "#22C55E").opacity(0.15))
                            .clipShape(Capsule())
                    }
                }

                // Title
                if let title = data?.title {
                    let titleTs = style?.elements?["title"]?.textStyle
                    if let ts = titleTs {
                        Text(loc("guarantee.title", title))
                            .applyTextStyle(ts, defaults: TextStyleDefaults(
                                font: .subheadline.weight(.semibold), size: 15, weight: 600,
                                color: PaywallTextDefaults.readable(on: pageBackgroundHex)))
                    } else {
                        Text(loc("guarantee.title", title))
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex))
                    }
                }

                // Description
                if let desc = data?.description ?? (data?.title != nil ? (data?.text ?? data?.guaranteeText) : nil) {
                    let textTs = style?.elements?["text"]?.textStyle ?? style?.elements?["description"]?.textStyle
                    if let ts = textTs {
                        Text(loc("guarantee.description", desc))
                            .applyTextStyle(ts, defaults: TextStyleDefaults(
                                font: .caption, size: 12, weight: 400, alignment: "center",
                                color: PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7)))
                            .multilineTextAlignment(.center)
                    } else {
                        Text(loc("guarantee.description", desc))
                            .font(.caption)
                            .foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7))
                            .multilineTextAlignment(.center)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal)
            .applyContainerStyle(style?.container)
        }
    }

    // MARK: - Social proof with sub-types

    private func socialProofSection(data: PaywallSectionData?, style: SectionStyleConfig?) -> AnyView {
        switch data?.subType {
        case "countdown":
            return AnyView(countdownTimer(
                duration: data?.countdownSeconds ?? 86400,
                data: data,
                valueTextStyle: style?.elements?["value"]?.textStyle))
        case "trial_badge":
            // The authored badge colour, else the paywall's accent. Android `trial_badge` is the same chain.
            let badgeHex = trialBadgeHex(data)
            if let ts = style?.elements?["value"]?.textStyle {
                return AnyView(Text(loc("social_proof.trial_badge", data?.text ?? "Free Trial"))
                    .applyTextStyle(ts, defaults: TextStyleDefaults(
                        font: .caption.weight(.semibold), size: 12, weight: 600,
                        color: Color(hex: badgeHex)))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color(hex: badgeHex).opacity(0.15))
                    .clipShape(Capsule()))
            } else {
                return AnyView(Text(loc("social_proof.trial_badge", data?.text ?? "Free Trial"))
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color(hex: badgeHex).opacity(0.15))
                    .foregroundColor(Color(hex: badgeHex))
                    .clipShape(Capsule()))
            }
        case "award", "stats", "logos", "avatars":
            // award laurels / big-number stats / press logos / overlapping avatars, ink off the page (an avatar's ring
            // is the page colour).
            guard let resolved = SocialProofVariants.resolve(subType: data?.subType, proofItems: data?.proofItems?.value) else { return AnyView(EmptyView()) }
            return AnyView(SocialProofVariantView(
                resolved: resolved,
                caption: data?.text.map { loc("social_proof.text", $0) },
                ink: PaywallTextDefaults.readable(on: pageBackgroundHex),
                accentHex: data?.accentColor,
                textHex: data?.textColor,
                laurelSizeValue: data?.laurelSize,
                surfaceHex: pageBackgroundHex))
        default: // app_rating
            return AnyView(SocialProof(data: data, loc: loc, sectionStyle: style))
        }
    }

    // MARK: - Image section


    /// How far a `bleed_top` image reaches up past its slot (`PaywallImageTopBleed`): 0 unless it is the first body section.
    private func imageTopOutdent(_ section: PaywallSection) -> Double {
        PaywallImageTopBleed.resolve(bleedTop: section.data?.bleedTop, isFirstBodySection: isFirstBodySection(section),
                                     layoutPadding: Double(pagePadding), statusInset: Double(paywallSafeTop))
    }

    private func imageSectionView(data: PaywallSectionData?, style: SectionStyleConfig?, topOutdent: Double = 0,
                                  appliesOutdent: Bool = true) -> some View {
        PaywallImageSectionView(data: data, style: style, layoutPadding: pagePadding, pageBackgroundHex: pageBackgroundHex,
                                topOutdent: CGFloat(topOutdent), appliesOutdent: appliesOutdent)
    }

    // MARK: - Testimonial section

    private func testimonialSectionView(data: PaywallSectionData?, style: SectionStyleConfig?) -> some View {
        let quoteTextStyle = PaywallTestimonialStyle.quote(elementStyle: style?.elements?["quote"]?.textStyle, data: data)
        let authorNameTextStyle = PaywallTestimonialStyle.author(elementStyle: style?.elements?["author_name"]?.textStyle, data: data)
        let authorRoleTextStyle = style?.elements?["author_role"]?.textStyle
        // And their containers, from the ElementStylePanel the console shows beside each
        // TextStylePanel. Resolved once: `author_name` is drawn at TWO sites below, the card/quote
        // layouts and the `minimal` one, and wiring only the first is how earlier elements
        // reached a device with an authored border that drew nowhere.
        let quoteElementStyle = style?.elements?["quote"]?.container
        let authorNameElementStyle = style?.elements?["author_name"]?.container
        let authorRoleElementStyle = style?.elements?["author_role"]?.container
        let layout = data?.layout ?? "quote"

        // `layout: avatar_leading`: the avatar LEFT of a left-aligned quote, the author under the quote, on a card.
        if PaywallVariantLooks.testimonialAvatarLeading(data?.layout) {
            return AnyView(PaywallAvatarLeadingTestimonial(data: data, style: style, loc: loc, pageBackgroundHex: pageBackgroundHex))
        }

        let content = VStack(spacing: 12) {
            // Quote mark only for "quote" layout
            if layout == "quote" {
                Text("\u{201C}")
                    .font(.system(size: 40, weight: .bold))
                    .foregroundColor(Color(hex: (AppDNA.brandAccentHex ?? "#6366F1")))
            }

            Group {
                if let ts = quoteTextStyle {
                    // Merged over the unstyled quote below; the italic travels in the font.
                    Text(loc("testimonial.quote", data?.quote ?? data?.testimonial ?? ""))
                        .applyTextStyle(ts, defaults: TextStyleDefaults(
                            font: (layout == "minimal" ? Font.caption : Font.body).italic(),
                            size: layout == "minimal" ? 12 : 17, weight: 400, alignment: "center",
                            color: PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7)))
                } else {
                    Text(loc("testimonial.quote", data?.quote ?? data?.testimonial ?? ""))
                        .italic()
                        .multilineTextAlignment(.center)
                        .foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7))
                        .font(layout == "minimal" ? .caption : .body)
                }
            }
            // an unauthored quote is on the console's line (testimonial.quote, per layout).
            .paywallTextPitch("testimonial.quote@" + layout, fontSize: quoteTextStyle?.font_size ?? (layout == "minimal" ? 12 : 17),
                              family: quoteTextStyle?.font_family, weight: quoteTextStyle?.font_weight ?? 400,
                              authoredLineHeight: quoteTextStyle?.line_height)
            .applyElementStyle(quoteElementStyle)

            if layout != "minimal" {
                HStack(spacing: 12) {
                    if let avatarUrl = data?.avatarUrl, let url = URL(string: avatarUrl) {
                        BundledAsyncPhaseImage(url: url) { phase in
                            if case .success(let image) = phase {
                                image.resizable().aspectRatio(contentMode: .fill)
                            }
                        }
                        .frame(width: 40, height: 40)
                        .clipShape(Circle())
                    } else if let name = data?.authorName {
                        Circle()
                            .fill(Color(hex: (AppDNA.brandAccentHex ?? "#6366F1")).opacity(0.2))
                            .frame(width: 40, height: 40)
                            .overlay(
                                Text(initials(name))
                                    .font(.caption.bold())
                                    .foregroundColor(Color(hex: (AppDNA.brandAccentHex ?? "#6366F1")))
                            )
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Group { if let name = data?.authorName {
                            let interpolatedName = loc("testimonial.author_name", name)
                            if let ts = authorNameTextStyle {
                                Text(interpolatedName).applyTextStyle(ts, defaults: TextStyleDefaults(
                                    font: .subheadline.weight(.semibold), size: 15, weight: 600,
                                    color: PaywallTextDefaults.readable(on: pageBackgroundHex)))
                            } else {
                                Text(interpolatedName).font(.subheadline.weight(.semibold)).foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex))
                            }
                        } }
                        .applyElementStyle(authorNameElementStyle)
                        Group { if let role = data?.authorRole {
                            let interpolatedRole = loc("testimonial.author_role", role)
                            if let ts = authorRoleTextStyle {
                                Text(interpolatedRole).applyTextStyle(ts, defaults: TextStyleDefaults(
                                    font: .caption, size: 12, weight: 400,
                                    color: PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7)))
                            } else {
                                Text(interpolatedRole).font(.caption).foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7))
                            }
                        } }
                        .applyElementStyle(authorRoleElementStyle)
                    }
                }
            } else if let name = data?.authorName, let pill = PaywallPurchaseElements.testimonialAuthorPill(data) {
                // `author_bg_color`: the name on a capsule of that colour, no dash (Android / console same).
                Group {
                    if let ts = authorNameTextStyle {
                        Text(loc("testimonial.author_name", name)).applyTextStyle(ts, defaults: TextStyleDefaults(
                            font: .caption.weight(.medium), size: 12, weight: 500,
                            color: PaywallTextDefaults.readable(on: pill)))
                    } else {
                        Text(loc("testimonial.author_name", name))
                            .font(.caption.weight(.medium)).foregroundColor(PaywallTextDefaults.readable(on: pill).opacity(0.8))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color(hex: pill)))
                .accessibilityIdentifier("paywall.testimonial.author_pill")
            } else if let name = data?.authorName {
                // Minimal: just author name inline. The SECOND site this element is drawn
                // at, and it honours the same text style and container as the card layouts: the
                // console has one control, and a host sees whichever layout it authored.
                Group {
                    if let ts = authorNameTextStyle {
                        Text("— \(loc("testimonial.author_name", name))").applyTextStyle(ts, defaults: TextStyleDefaults(
                            font: .caption.weight(.medium), size: 12, weight: 500,
                            color: PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7)))
                    } else {
                        Text("— \(loc("testimonial.author_name", name))")
                            .font(.caption.weight(.medium)).foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7))
                    }
                }
                .applyElementStyle(authorNameElementStyle)
            }
        }
        .padding(layout == "card" ? 16 : 0)

        return AnyView(Group {
            if layout == "card" {
                content
                    // The card follows the page its text is read off (`PaywallTextDefaults.testimonialCard`).
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: testimonialCard.fill).opacity(testimonialCard.fillAlpha)))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: testimonialCard.border).opacity(testimonialCard.borderAlpha), lineWidth: 1))
                    .padding(.horizontal)
            } else {
                content
            }
        }
        .applyContainerStyle(style?.container))
    }

    private func initials(_ name: String) -> String {
        let parts = name.split(separator: " ")
        let first = parts.first.map { String($0.prefix(1)) } ?? ""
        let last = parts.count > 1 ? (parts.last.map { String($0.prefix(1)) } ?? "") : ""
        return (first + last).uppercased()
    }

    // MARK: - Lottie section

    @ViewBuilder
    private func lottieSectionView(data: PaywallSectionData?, style: SectionStyleConfig?) -> some View {
        if let block = PaywallMediaSection.lottieBlock(data) {
            LottieBlockView(block: block)
                .applyContainerStyle(style?.container)
        }
    }

    // MARK: - Video section

    @ViewBuilder
    private func videoSectionView(data: PaywallSectionData?, style: SectionStyleConfig?) -> some View {
        // The block, its autoplay and loop come from `PaywallMediaSection` (shared fixture paywall_media_section_playback).
        if let block = PaywallMediaSection.videoBlock(data) {
            VideoBlockView(block: block)
                .applyContainerStyle(style?.container)
        }
    }

    // MARK: - Rive section

    @ViewBuilder
    private func riveSectionView(data: PaywallSectionData?, style: SectionStyleConfig?) -> some View {
        if let riveUrl = data?.riveUrl {
            let block = RiveBlock(
                rive_url: riveUrl,
                artboard: nil,
                state_machine: data?.riveStateMachine,
                autoplay: true,
                height: Double(data?.height ?? 180),
                alignment: "center",
                inputs: nil,
                trigger_on_step_complete: nil
            )
            RiveBlockView(block: block)
                .applyContainerStyle(style?.container)
        }
    }

    // MARK: - Countdown section

    @ViewBuilder
    private func countdownSectionView(data: PaywallSectionData?, style: SectionStyleConfig?) -> some View {
        let duration = data?.durationSeconds ?? data?.countdownSeconds ?? 3600
        let valueTextStyle = style?.elements?["value"]?.textStyle
        let layout = data?.layout ?? "inline"
        // Prefer `label_text` (the countdown-specific console field) over the
        // generic `label`, matching Android (PaywallActivity: `label_text ?: label`). iOS had the
        // precedence inverted, so a section with both set rendered a different string per platform.
        let labelText = data?.labelText ?? data?.label

        VStack(spacing: 8) {
            // Label text (e.g. "Offer ends in")
            if let label = labelText {
                // Honor the authored `label_font_size` + `label_color` (both decoded but
                // ignored) with Android's exact defaults (14pt, semibold, #7F1D1D dark-red). iOS was
                // hardcoded to `.caption`(~12pt)/medium/system-grey, so the label size was silently
                // dropped and the default color differed on every countdown (grey vs dark-red) from Android.
                Text(loc("countdown.label", label))
                    // `label_font_weight` is a console control that reached no renderer.
                    .font(.system(size: data?.labelFontSize ?? 14, weight: resolvePaywallFontWeight(data?.labelFontWeight, default: .semibold)))
                    .foregroundColor(Color(hex: data?.labelColor ?? "#7F1D1D"))
            }

            if layout == "boxed" || layout == "banner" {
                countdownTimer(duration: duration, data: data, valueTextStyle: valueTextStyle)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: layout == "banner" ? 0 : 12)
                            .fill(Color(hex: data?.backgroundColor ?? "#FEF2F2"))
                    )
            } else {
                countdownTimer(duration: duration, data: data, valueTextStyle: valueTextStyle)
            }
        }
    }

    /*
     * The countdown's six expiry/format fields, passed through in one place.
     *
     * `auto_advance` is wired to the renderer's own dismiss rather than to anything the view
     * reaches for: the paywall owns its lifecycle, and a view that dismissed itself would bypass
     * the single dismiss guard `PaywallManager` keeps (the one that stops the SDK dismissing
     * twice). `.programmatic` is the honest reason — the user did nothing; the timer ran out.
     */
    private func countdownTimer(
        duration: Int,
        data: PaywallSectionData?,
        valueTextStyle: TextStyleConfig?
    ) -> some View {
        CountdownTimerView(
            seconds: duration,
            valueTextStyle: valueTextStyle,
            showDays: data?.showDays,
            showHours: data?.showHours,
            showMinutes: data?.showMinutes,
            showSeconds: data?.showSeconds,
            onExpireAction: data?.onExpireAction,
            expiredText: data?.expiredText.map { loc("countdown.expired_text", $0) },
            onExpire: { onDismiss(.programmatic) },
            digitFontSize: data?.digitFontSize,
            digitFontWeight: data?.digitFontWeight,
            digitColorHex: data?.textColor,
            // The Variant the console offers and no renderer read.
            variant: data?.variant
        )
    }

    // MARK: - Legal section

    @ViewBuilder
    private func legalSectionView(data: PaywallSectionData?, style: SectionStyleConfig?) -> some View {
        let textColor = Color(hex: data?.color ?? "#9CA3AF")
        let linkColor = Color(hex: data?.accentColor ?? (AppDNA.brandAccentHex ?? "#6366F1"))
        let size = data?.fontSize ?? 11
        let textAlignment: TextAlignment = {
            switch data?.alignment {
            case "left": return .leading
            case "right": return .trailing
            default: return .center
            }
        }()

        // The `text` element, which the console's Style tab offers for this section and
        // neither half of which was read: not the text style, not the container. An author styling
        // the legal paragraph got nothing at all.
        let textElementStyle = style?.elements?["text"]?.textStyle
        let textElementContainer = style?.elements?["text"]?.container

        VStack(spacing: 8) {
            if let text = data?.text {
                // Parse markdown-style links: [text](url)
                Group {
                    if let ts = textElementStyle {
                        Text(parseMarkdownLinks(text, linkColor: linkColor, linkUnderline: LinkUnderline.resolveValue(data?.linkUnderline?.value)))
                            .applyTextStyle(ts, defaults: TextStyleDefaults(
                                font: .system(size: size), size: Double(size), weight: 400,
                                alignment: data?.alignment == "left" ? "left" : (data?.alignment == "right" ? "right" : "center"),
                                color: textColor))
                            .multilineTextAlignment(textAlignment)
                            .tint(linkColor)
                    } else {
                        Text(parseMarkdownLinks(text, linkColor: linkColor, linkUnderline: LinkUnderline.resolveValue(data?.linkUnderline?.value)))
                            .font(.system(size: size))
                            .foregroundColor(textColor)
                            .multilineTextAlignment(textAlignment)
                            .tint(linkColor)
                    }
                }
                // an unauthored legal paragraph is on the console's line (legal.text, leading-tight 1.25).
                .paywallTextPitch("legal.text", fontSize: textElementStyle?.font_size ?? Double(size), family: textElementStyle?.font_family,
                                  weight: textElementStyle?.font_weight ?? 400, authoredLineHeight: textElementStyle?.line_height)
                .applyElementStyle(textElementContainer)
            }

            if let links = data?.links, !links.isEmpty {
                HStack(spacing: 16) {
                    ForEach(links, id: \.label) { link in
                        if link.action == "restore" {
                            Button {
                                onRestore()
                            } label: {
                                Text(link.label ?? "Restore Purchases")
                                    .font(.system(size: size))
                                    .foregroundColor(linkColor)
                            }
                        } else if let urlStr = link.url, let url = URL(string: urlStr) {
                            // Use Button + InAppBrowser instead of SwiftUI Link.
                            // Link(...) hands URLs to UIApplication.open which
                            // launches Safari — we want a sheet-style in-app browser
                            // so users stay in the app.
                            Button {
                                onAction?(.linkTapped)   // reported before the browser opens
                                InAppBrowser.present(url: url, source: "paywall")
                            } label: {
                                Text(link.label ?? "")
                                    .font(.system(size: size))
                                    .foregroundColor(linkColor)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        // Intercept URL opens from any inline markdown links inside the
        // Text(AttributedString) above. Without this, tapping a markdown
        // link in the legal paragraph launches Safari. OpenURLAction
        // returns .handled so SwiftUI doesn't pass the URL to UIApplication.
        .environment(\.openURL, OpenURLAction { url in
            // `[Restore](appdna://restore)` is the restore action, as a legal link `{ "action": "restore" }` is.
            if PaywallRestoreLink.isRestore(url) {
                onRestore()
                return .handled
            }
            onAction?(.linkTapped)   // A markdown link inside the legal paragraph counts
            InAppBrowser.present(url: url, source: "paywall")
            return .handled
        })
    }

    /// The sticky footer's secondary action, resolved.
    ///
    /// `internal static` so the test can drive the REAL code. The Button body above
    /// is now a single call to this; deleting the `URLSafety` hop below turns that test red.
    ///
    /// 🔴 This used to be `URL(string: data.secondaryUrl)` → `UIApplication.shared.open(url)`,
    /// inline in the Button. `URLSafety` was right there, tested, and unused on the one surface where
    /// the config decides where the user's money goes. A paywall config naming `javascript:` opened
    /// `javascript:`.
    internal static func performSecondaryAction(
        action: String?,
        url: String?,
        onRestore: () -> Void
    ) {
        switch action {
        case "restore":
            onRestore()
        case "link":
            if let url { ConfigLink.open(url, source: "paywall") }
        default:
            break
        }
    }

    /// Forwards to the shared parser in `LegalMarkdownLinks.swift`, so the
    /// Screens/Sections legal renderer uses the SAME one instead of a plain-Text copy.
    private func parseMarkdownLinks(_ text: String, linkColor: Color? = nil, linkUnderline: Bool = true) -> AttributedString {
        legalMarkdownLinks(text, linkColor: linkColor, linkUnderline: linkUnderline)
    }

    // MARK: - Divider section

    @ViewBuilder
    private func dividerSectionView(data: PaywallSectionData?, style: SectionStyleConfig?) -> some View {
        let dividerColor = Color(hex: data?.color ?? "#E5E7EB")
        let thickness = data?.thickness ?? 1
        let lineStyle = data?.lineStyle ?? "solid"
        let mTop = data?.marginTop ?? 8
        let mBottom = data?.marginBottom ?? 8
        let mH = data?.marginHorizontal ?? 0

        VStack(spacing: 0) {
            if let labelText = data?.labelText {
                // Divider with centered label
                HStack(spacing: 12) {
                    dividerLine(color: dividerColor, thickness: thickness, style: lineStyle)
                    Text(labelText)
                        .font(.system(size: data?.labelFontSize ?? 12))
                        .foregroundColor(Color(hex: data?.labelColor ?? "#9CA3AF"))
                        .padding(.horizontal, 8)
                        /*
                         * `label_bg_color`, which this hard-coded to `.clear` while Android
                         * has always honoured it (`PaywallActivity.kt`, the divider's label
                         * background with a 4dp corner). Both SDKs DECODE the key; only one drew
                         * it, so a divider authored with a label chip rendered as a chip on
                         * Android and as bare text on iOS — one document, two paywalls, which is
                         * the divergence class ADR-001 exists to prevent.
                         *
                         * Unauthored stays `.clear`, so nothing already published moves.
                         */
                        .background(
                            (data?.labelBgColor.map { Color(hex: $0) } ?? Color.clear)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                        )
                    dividerLine(color: dividerColor, thickness: thickness, style: lineStyle)
                }
            } else {
                dividerLine(color: dividerColor, thickness: thickness, style: lineStyle)
            }
        }
        .padding(.top, mTop)
        .padding(.bottom, mBottom)
        .padding(.horizontal, mH)
    }

    private func dividerLine(color: Color, thickness: CGFloat, style: String) -> AnyView {
        switch style {
        case "dashed":
            return AnyView(Line()
                .stroke(style: StrokeStyle(lineWidth: thickness, dash: [6, 3]))
                .foregroundColor(color)
                .frame(height: thickness))
        case "dotted":
            return AnyView(Line()
                .stroke(style: StrokeStyle(lineWidth: thickness, dash: [2, 2]))
                .foregroundColor(color)
                .frame(height: thickness))
        default: // solid
            return AnyView(Rectangle()
                .fill(color)
                .frame(height: thickness))
        }
    }

    // MARK: - Sticky footer

    @ViewBuilder
    private func stickyFooterView(data: PaywallSectionData?, style: SectionStyleConfig?) -> some View {
        let bgColor = Color(hex: data?.backgroundColor ?? "#FFFFFF")

        VStack(spacing: 8) {
            // CTA button — the one `ctaLabel` resolution, as the other two sites use.
            if let ctaText = ctaLabel(data?.ctaText) {
                Button {
                    handleCTATap()
                } label: {
                    if isPurchasing {
                        ProgressView()
                            .tint(.white)
                    } else {
                        PaywallCTALabel(
                            title: Text(ctaDisplayText(data?.ctaText, locKey: "sticky_footer.cta", fallback: ctaText))
                                .font(.system(size: data?.ctaFontSize ?? 17, weight: resolveCTAFontWeight(data?.ctaFontWeight)))
                                .foregroundColor(Color(hex: data?.ctaTextColor ?? "#FFFFFF")),
                            // a `below` second line is drawn under the button instead (after it).
                            subtitle: PaywallPurchaseElements.ctaSubtitlePosition(data) == "below"
                                ? nil : ctaSubtitleText(data, locKey: "sticky_footer.cta_subtitle"),
                            subtitleColor: data?.ctaSubtitleColor.map { Color(hex: $0) }
                                ?? Color(hex: data?.ctaTextColor ?? "#FFFFFF").opacity(0.85),
                            subtitleSize: PaywallPurchaseElements.ctaSubtitleFontSize(data))
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: data?.ctaHeight ?? 52)
                .background(Color(hex: data?.ctaBgColor ?? (AppDNA.brandAccentHex ?? "#6366F1")))
                .clipShape(RoundedRectangle(cornerRadius: data?.ctaCornerRadius ?? 14))
                // The sticky footer's own CTA, under the same rule as the section one and
                // Android's: a button that cannot resolve a plan refuses the tap and shows it.
                .disabled(isPurchasing || selectedPlanId == nil || consentPending)
                .opacity(selectedPlanId == nil || consentPending ? 0.5 : 1)

                // the second line under the button, outside it, inked off the footer's fill.
                if PaywallPurchaseElements.ctaSubtitlePosition(data) == "below", !isPurchasing,
                   let line = ctaSubtitleText(data, locKey: "sticky_footer.cta_subtitle") {
                    Text(line)
                        .font(.system(size: PaywallPurchaseElements.ctaSubtitleFontSize(data)))
                        .foregroundColor(data?.ctaSubtitleColor.map { Color(hex: $0) }
                            ?? PaywallTextDefaults.readable(on: data?.backgroundColor ?? "#FFFFFF").opacity(0.6))
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("paywall.cta.subtitle.below")
                }
            }

            // Secondary action
            if let secondaryText = data?.secondaryText {
                Button {
                    Self.performSecondaryAction(
                        action: data?.secondaryAction,
                        url: data?.secondaryUrl,
                        onRestore: onRestore
                    )
                } label: {
                    Text(loc("sticky_footer.secondary", secondaryText))
                        .font(.caption)
                        .foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7))
                }
            }

            // Legal text
            if let legalText = data?.legalText {
                // The size and colour are now authored. Unset keeps the previous
                // hardcoded 10pt / `.secondary`, so a published paywall is unchanged. This is what
                // made a footer size problem look like a Legal-section bug: the footer Subtitle was pinned at 10pt
                // while the Legal SECTION honoured its authored size, so a 13pt legal paragraph
                // genuinely rendered larger than this line — which the author had sized to 16.
                Text(loc("sticky_footer.legal", legalText))
                    .font(.system(size: data?.legalFontSize ?? 10))
                    .foregroundColor(data?.legalTextColor.map { Color(hex: $0) } ?? PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7))
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, data?.padding ?? 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .background(
            Group {
                if data?.blurBackground == true {
                    Rectangle().fill(.ultraThinMaterial)
                } else {
                    bgColor
                }
            }
        )
        .applyContainerStyle(style?.container)
    }

    // MARK: - Card section

    @ViewBuilder
    private func cardSectionView(data: PaywallSectionData?, style: SectionStyleConfig?) -> some View {
        let radius = data?.cornerRadius ?? 16

        if let cards = data?.cards, !cards.isEmpty {
            // Multi-card grid
            let cols = data?.cardColumns ?? 2
            let gridCols = Array(repeating: GridItem(.flexible(), spacing: 12), count: cols)
            LazyVGrid(columns: gridCols, spacing: 12) {
                ForEach(Array(cards.enumerated()), id: \.offset) { _, card in
                    singleCardView(card: card, radius: card.corner_radius ?? radius)
                }
            }
            .padding(.horizontal)
            .applyContainerStyle(style?.container)
        } else {
            // Single card (legacy). The console's keys first (`card_bg_color`, `card_text_color`, `card_border_radius`,
            // `card_padding`, `body`): they were written by its controls and read by no renderer, so an authored dark
            // card drew white with white text on a dark page.
            let cardInk = data?.cardTextColor.flatMap { $0.isEmpty ? nil : Color(hex: $0) } ?? PaywallTextDefaults.readable(on: pageBackgroundHex)
            let cardRadius = data?.cardBorderRadius ?? radius
            VStack(alignment: .leading, spacing: 12) {
                if let title = data?.title {
                    Text(loc("card.title", title)).font(.headline).foregroundColor(cardInk).paywallTextPitch("card.title", fontSize: 17, weight: 600)
                }
                if let subtitle = data?.subtitle {
                    Text(loc("card.subtitle", subtitle)).font(.subheadline).foregroundColor(cardInk.opacity(0.7))
                }
                if let text = data?.text ?? data?.body {
                    Text(loc("card.body", text)).font(.body).foregroundColor(cardInk.opacity(0.7)).paywallTextPitch("card.body", fontSize: 17)
                }
            }
            .padding(data?.cardPadding ?? data?.padding ?? 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(hex: data?.cardBgColor ?? data?.backgroundColor ?? "#FFFFFF"))
            .clipShape(RoundedRectangle(cornerRadius: cardRadius))
            .overlay(RoundedRectangle(cornerRadius: cardRadius).stroke(Color(hex: data?.borderColor ?? "#E5E7EB"), lineWidth: 1))
            .shadow(color: .black.opacity(0.2), radius: 8, x: 0, y: 4)
            .applyContainerStyle(style?.container)
        }
    }

    private func singleCardView(card: PaywallCardItem, radius: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let imgUrl = card.image_url, let url = URL(string: imgUrl) {
                BundledAsyncImage(url: url) { img in img.resizable().scaledToFill() } placeholder: { Color.gray.opacity(0.1) }
                    .frame(height: 80).clipped()
            }
            if let icon = card.icon, !icon.isEmpty {
                Image(systemName: icon).font(.title2).foregroundColor(Color(hex: (AppDNA.brandAccentHex ?? "#6366F1")))
            }
            if let title = card.title {
                Text(title).font(.subheadline.weight(.semibold)).foregroundColor(Color(hex: card.text_color ?? "#1F2937"))
            }
            if let subtitle = card.subtitle {
                Text(subtitle).font(.caption).foregroundColor(Color(hex: card.text_color ?? "#1F2937").opacity(0.7))
            }
            if let text = card.text {
                Text(text).font(.caption).foregroundColor(Color(hex: card.text_color ?? "#1F2937").opacity(0.7))
            }
            if let cta = card.cta_text, !cta.isEmpty {
                Text(cta).font(.caption.bold()).foregroundColor(Color(hex: (AppDNA.brandAccentHex ?? "#6366F1")))
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: card.bg_color ?? "#FFFFFF"))
        .clipShape(RoundedRectangle(cornerRadius: radius))
        .overlay(RoundedRectangle(cornerRadius: radius).stroke(Color(hex: card.border_color ?? "#E5E7EB"), lineWidth: 1))
    }

    // MARK: - Carousel section

    @ViewBuilder
    private func carouselSectionView(data: PaywallSectionData?, style: SectionStyleConfig?) -> some View {
        if let pages = data?.pages, !pages.isEmpty {
            CarouselView(
                pages: pages,
                config: config,
                autoScroll: data?.autoScroll ?? false,
                autoScrollIntervalMs: data?.autoScrollIntervalMs ?? 3000,
                showIndicators: data?.showIndicators ?? true,
                // The inactive indicator. `#666666` reads on both pages so it was never a
                // defect, but Android resolves this from the page and two SDKs drawing a
                // different grey for the same unauthored field is a divergence worth
                // closing. Same function, same answer, on both.
                indicatorColor: data?.indicatorColor
                    ?? PaywallTextDefaults.readableHex(on: pageBackgroundHex),
                hasAuthoredIndicatorColor: data?.indicatorColor != nil,
                // The ACTIVE indicator, read off the page. White over a white page is one
                // dot's worth of nothing, and Android's equivalent was fixed the same way.
                indicatorActiveColor: data?.indicatorActiveColor
                    ?? PaywallTextDefaults.readableHex(on: pageBackgroundHex),
                height: data?.height,
                loc: loc
            )
        }
    }

    // MARK: - Timeline section

    @ViewBuilder
    private func timelineSectionView(data: PaywallSectionData?, style: SectionStyleConfig?) -> some View {
        let items = data?.items ?? []
        let isCompact = data?.compact ?? false
        let showLine = data?.showLine ?? true
        let isHorizontal = data?.orientation == "horizontal"

        if PaywallPurchaseElements.isIconDisc(data) {
            PaywallIconDiscTimeline(items: items, data: data, pageBackgroundHex: pageBackgroundHex, text: loc)
        } else if isHorizontal {
            // Horizontal timeline
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                        VStack(spacing: 8) {
                            let statusColor = timelineStatusColor(
                                status: item.status ?? "upcoming",
                                completedColor: data?.completedColor ?? "#22C55E",
                                currentColor: data?.currentColor ?? (AppDNA.brandAccentHex ?? "#6366F1"),
                                upcomingColor: data?.upcomingColor ?? "#666666"
                            )
                            HStack(spacing: 0) {
                                if index > 0 && showLine {
                                    Rectangle().fill(Color(hex: data?.lineColor ?? "#D1D5DB")).frame(height: 2)
                                }
                                ZStack {
                                    Circle().fill(statusColor).frame(width: 24, height: 24)
                                    if item.status == "completed" {
                                        Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex))
                                    }
                                }
                                if index < items.count - 1 && showLine {
                                    Rectangle().fill(Color(hex: data?.lineColor ?? "#D1D5DB")).frame(height: 2)
                                }
                            }
                            if let title = item.title {
                                Text(title).font(.caption.weight(.semibold)).foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex)).multilineTextAlignment(.center)
                            }
                        }
                        .frame(width: 80)
                    }
                }
                .padding(.horizontal, 8)
            }
        } else {
        // Vertical timeline (default)
        // The timeline's rail, read off the page. It was white, so on a light paywall the
        // steps floated with nothing joining them.
        let connectorColor = Color(
            hex: data?.lineColor
                ?? style?.elements?["connector"]?.textStyle?.color
                ?? PaywallTextDefaults.readableHex(on: pageBackgroundHex))
        let titleFontSize = CGFloat(data?.fontSize ?? 14)
        let itemSpacing: CGFloat = isCompact ? 12 : 20

        // one row per item, as tall as its own text (the console's list: each item then `pb-4`, the last one's
        // inside the section box). The dot sits beside the title; the connector runs from the dot to the row's foot.
        // It was two columns of fixed 8 + spacing rows, so a title + subtitle overflowed its row and the last one
        // drew below the section.
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                let itemColor = item.color.map { Color(hex: $0) } ?? timelineStatusColor(
                    status: item.status ?? "upcoming",
                    completedColor: data?.completedColor ?? "#22C55E",
                    currentColor: data?.currentColor ?? (AppDNA.brandAccentHex ?? "#6366F1"),
                    upcomingColor: data?.upcomingColor ?? "#666666"
                )
                let last = index == items.count - 1
                HStack(alignment: .top, spacing: 12) {
                    VStack(spacing: 0) {
                        Circle()
                            .fill(itemColor.opacity(0.6))
                            .frame(width: 8, height: 8)
                            .padding(.top, 5) // align the dot with the title's centre
                        if showLine && !last {
                            Rectangle()
                                .fill(connectorColor.opacity(0.25))
                                .frame(width: 1)
                                .frame(maxHeight: .infinity)
                        }
                    }
                    .frame(width: 8)
                    VStack(alignment: .leading, spacing: 2) {
                        if let title = item.title {
                            Text(title)
                                .font(.system(size: titleFontSize, weight: .medium))
                                .foregroundColor(itemColor)
                        }
                        if let subtitle = item.subtitle {
                            Text(subtitle)
                                .font(.caption)
                                .foregroundColor(itemColor.opacity(0.7))
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, last ? 0 : itemSpacing)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        } // close else (vertical)
    }

    private func timelineStatusColor(status: String, completedColor: String, currentColor: String, upcomingColor: String) -> Color {
        switch status {
        case "completed": return Color(hex: completedColor)
        case "current": return Color(hex: currentColor)
        default: return Color(hex: upcomingColor)
        }
    }

    // MARK: - Icon grid section

    @ViewBuilder
    private func iconGridSectionView(data: PaywallSectionData?, style: SectionStyleConfig?) -> some View {
        let items = data?.items ?? []
        let columnCount = (data?.columns?.value as? Int) ?? 3
        let gridSpacing = data?.spacing ?? 16
        let iconSz = data?.iconSize ?? 32
        let iconClr = data?.iconColor ?? (AppDNA.brandAccentHex ?? "#6366F1")

        let gridColumns = Array(repeating: GridItem(.flexible(), spacing: gridSpacing), count: columnCount)

        LazyVGrid(columns: gridColumns, spacing: gridSpacing) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                VStack(spacing: 8) {
                    if let icon = item.icon, let kind = IconGridIcon.kind(icon) {
                        // An emoji or a shared name draws through `NamedIcon`, as the features list does; anything
                        // else is still tried as an SF Symbol name, so an authored "star.fill" keeps drawing.
                        let name = icon.trimmingCharacters(in: .whitespacesAndNewlines)
                        if kind == "symbol", UIImage(systemName: name) != nil {
                            Image(systemName: name)
                                .font(.system(size: iconSz * 0.6))
                                .foregroundColor(Color(hex: iconClr))
                                .frame(width: iconSz, height: iconSz)
                        } else if let ref = NamedIcon.reference(name, color: iconClr, size: Double(iconSz)) {
                            IconView(ref: ref, size: iconSz)
                                .frame(width: iconSz, height: iconSz)
                        }
                    }

                    // The icon grid's two text elements, each with the container the
                    // console's ElementStylePanel writes beside its text style.
                    Group { if let label = item.label ?? item.title {
                        let ts = style?.elements?["title"]?.textStyle
                        if let ts = ts {
                            Text(label).applyTextStyle(ts, defaults: TextStyleDefaults(
                                font: .caption.weight(.medium), size: 12, weight: 500, alignment: "center",
                                color: PaywallTextDefaults.readable(on: pageBackgroundHex)))
                        } else {
                            Text(label)
                                .font(.caption.weight(.medium))
                                .foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex))
                                .multilineTextAlignment(.center)
                        }
                    } }
                    .applyElementStyle(style?.elements?["title"]?.container)

                    Group { if let desc = item.description ?? item.subtitle {
                        let ds = style?.elements?["description"]?.textStyle
                        if let ds = ds {
                            Text(desc).applyTextStyle(ds, defaults: TextStyleDefaults(
                                font: .caption2, size: 11, weight: 400, alignment: "center",
                                color: PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7)))
                        } else {
                            Text(desc)
                                .font(.caption2)
                                .foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7))
                                .multilineTextAlignment(.center)
                        }
                    } }
                    .applyElementStyle(style?.elements?["description"]?.container)
                }
            }
        }
    }

    // MARK: - Comparison table section

    private func comparisonTableSectionView(data: PaywallSectionData?, style: SectionStyleConfig?) -> AnyView {
        // the drawing lives in `ComparisonTableView`, shared with the onboarding / message `comparison_table` block.
        AnyView(ComparisonTableView(data: data, pageBackgroundHex: pageBackgroundHex))
    }

    // MARK: - Promo input section

    /**
     What a promo code submission resolves to. A REVENUE path.

     🔴 The original: a paywall with NO delegate ran

         updateState(code.isNotBlank() ? "success" : "error")

     so ANY non-blank string the user typed rendered "Code applied!", and the CTA path then folded
     that unvalidated string into the purchase metadata as `promo_code` — presented downstream as if
     the app had validated it. Nobody had. The SDK cannot validate a code; only the host can. So when
     there is no host to ask, the only honest answer is REJECT, which is also what every delegate
     default already answers on timeout.

     Android proves this by driving the real composable (`PromoCodeFallbackTest`). iOS shipped the
     same fix inline in a `Button` action — where no test could reach it — and asserted nothing. This
     function IS the shipped decision (the button calls it and does nothing else), so a test that
     calls it exercises the branch that ships rather than a re-implementation of it.

     `internal`, not `private`, for exactly that reason.
     */
    internal static func resolvePromoSubmission(
        code: String,
        onPromoCodeSubmit: ((String, @escaping (Bool) -> Void) -> Void)?,
        setState: @escaping (PromoState) -> Void
    ) {
        setState(.loading)
        guard let onPromoCodeSubmit else {
            // No delegate configured — we cannot validate the code, so we must NOT report success.
            Log.warning("Promo code submitted but no AppDNAPaywallDelegate is registered — rejecting. Implement onPromoCodeSubmit to validate codes.")
            setState(.error)
            return
        }
        onPromoCodeSubmit(code) { isValid in
            // The host may answer on any thread; `promoState` drives SwiftUI.
            DispatchQueue.main.async {
                setState(isValid ? .success : .error)
            }
        }
    }

    @ViewBuilder
    private func promoInputSectionView(data: PaywallSectionData?, style: SectionStyleConfig?) -> some View {
        // the field's own fill, ink, placeholder, border and radius (the ink read off the FIELD, not the page).
        let field = PromoFieldStyle.resolve(data)
        HStack(spacing: 8) {
            // Unauthored placeholder = the field ink at 50% (Android the same), readable on whatever the fill is.
            TextField(text: $promoCode, prompt: Text(data?.placeholder ?? "Promo code")
                .foregroundColor(field.placeholder.map { Color(hex: $0) } ?? Color(hex: field.ink).opacity(0.5))) {
                Text(data?.placeholder ?? "Promo code")
            }
                .textFieldStyle(.plain)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Color(hex: field.fill))
                .cornerRadius(field.radius)
                .overlay(
                    RoundedRectangle(cornerRadius: field.radius)
                        .stroke(field.border.map { Color(hex: $0) } ?? .clear, lineWidth: field.borderWidth)
                )
                .foregroundColor(Color(hex: field.ink))
                .font(field.inputFontSize.map { .system(size: $0) } ?? .subheadline)

            Button {
                // Submit promo code via delegate callback.
                //
                // The decision itself lives in `resolvePromoSubmission` — see there. It is not inlined
                // here because a decision inlined in a `Button` action inside a `@ViewBuilder` is
                // reachable by nothing: SwiftUI has no equivalent of Android's Compose test rule in
                // this SDK, so the ONLY way this branch can be under test is for it to be a function.
                // It was inline, and it was the one branch on this whole screen that nothing asserted.
                Self.resolvePromoSubmission(
                    code: promoCode,
                    onPromoCodeSubmit: onPromoCodeSubmit
                ) { newState in
                    promoState = newState
                }
            } label: {
                if case .loading = promoState {
                    ProgressView().tint(Color(hex: field.buttonInk))
                } else {
                    Text(loc("promo.button", data?.buttonText ?? "Apply"))
                        .font((field.buttonFontSize.map { Font.system(size: $0) } ?? .subheadline)
                            .weight(resolvePaywallFontWeight(field.buttonFontWeight, default: .semibold)))  // the promo button keeps its semibold (not a CTA)
                        // the label reads on the BUTTON's fill, not the page's.
                        .foregroundColor(Color(hex: field.buttonInk))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(hex: field.buttonFill))
            .cornerRadius(field.radius)
            .disabled(promoState == .loading)
        }

        // Status messages
        switch promoState {
        case .success:
            Text(data?.successText ?? "Code applied!")
                .font(.caption)
                .foregroundColor(Color(hex: "#22C55E"))
        case .error:
            Text(data?.errorText ?? "Invalid code")
                .font(.caption)
                .foregroundColor(.red)
        default:
            EmptyView()
        }
    }

    // MARK: - Toggle section

    @ViewBuilder
    private func toggleSectionView(data: PaywallSectionData?, style: SectionStyleConfig?) -> some View {
        let key = data?.label ?? "toggle"
        let isOn = Binding<Bool>(
            get: { toggleStates[key] ?? data?.defaultValue ?? false },
            set: { toggleStates[key] = $0 }
        )

        HStack(spacing: 12) {
            if let iconName = data?.icon {
                Image(systemName: iconName)
                    .foregroundColor(Color(hex: data?.accentColor ?? (AppDNA.brandAccentHex ?? "#6366F1")))
                    .font(.title3)
            }

            VStack(alignment: .leading, spacing: 2) {
                if let label = data?.label {
                    Text(loc("toggle.label", label))
                        .font(.subheadline.weight(.medium))
                        /*
                         🔴 This default was the literal `"#FFFFFF"`, which over a white
                         page is a label that is not on the screen. It is the one site on this
                         surface the appearance-drift probe could NOT see: a fixed hex does not
                         change with the phone, so it scored zero drift while being invisible.
                         Two different defects, two different measurements — the other is the
                         light-page ink count Android's sweep uses.
                        */
                        .foregroundColor(
                            data?.labelColorVal.map { Color(hex: $0) }
                                ?? PaywallTextDefaults.readable(on: pageBackgroundHex))
                }
                if let desc = data?.description {
                    Text(loc("toggle.description", desc))
                        .font(.caption)
                        // `#9CA3AF` reads on both pages, so only the authored path changes
                        // here: it is a real mid-grey rather than an assumption about the backdrop.
                        .foregroundColor(Color(hex: data?.descriptionColor ?? "#9CA3AF"))
                }
            }

            Spacer()

            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(Color(hex: data?.onColor ?? (AppDNA.brandAccentHex ?? "#6366F1")))
        }
    }

    // MARK: - Reviews carousel section

    @ViewBuilder
    private func reviewsCarouselSectionView(data: PaywallSectionData?, style: SectionStyleConfig?) -> some View {
        if let reviews = data?.reviews, !reviews.isEmpty {
            ReviewsCarouselView(
                reviews: reviews,
                autoScroll: data?.autoScroll ?? true,
                autoScrollIntervalMs: data?.autoScrollIntervalMs ?? 4000,
                showRatingStars: data?.showRatingStars ?? true,
                starColor: data?.starColor ?? "#FBBF24",
                starSize: PaywallPurchaseElements.reviewStarLook(data).size,
                starOutline: PaywallPurchaseElements.reviewStarLook(data).outline,
                textStyle: style?.elements?["text"]?.textStyle,
                authorStyle: style?.elements?["author"]?.textStyle,
                // `elements[…]` is a SectionElementConfig now; the card wants the
                // container half of it, from either spelling.
                cardStyle: style?.elements?["card"]?.container,
                // The other two elements' containers, from the same panel.
                textElementStyle: style?.elements?["text"]?.container,
                authorElementStyle: style?.elements?["author"]?.container,
                loc: loc
            )
        }
    }

    // MARK: - Plans

    // Grid/carousel/stack plan layouts
    private func plansSection(plans: [PaywallPlan], style: SectionStyleConfig? = nil) -> some View {
        // Gap 10: Read plan_display_style from section data first, then layout, then type
        let sectionData = config.sections.first(where: { $0.type == "plans" })?.data
        let displayStyle = sectionData?.planDisplayStyle ?? config.layout?.plan_display_style ?? config.layout?.type ?? "vertical_stack"
        // Gap 11: Build card styling from section data
        let cardStyle = PlanCardStyle(from: sectionData)
        let cardGap = cardStyle.cardGap ?? 12

        let hasCTASection = config.sections.contains(where: { $0.type == "cta" })
        // `more_plans_label`: one plan as a plain summary under a link that reveals every plan (`PaywallMorePlans`).
        let moreLabel = PaywallMorePlans.label(sectionData?.morePlansLabel)
        let summaryId = PaywallMorePlans.summaryId(plans.map { ($0.id, $0.isDefault == true) }, selectedId: selectedPlanId)
        let summaryIndex = plans.firstIndex(where: { $0.id == summaryId }) ?? 0
        return VStack(spacing: cardGap) {
            if let moreLabel, !morePlansRevealed {
                PaywallMorePlansCollapsed(
                    label: moreLabel, plan: plans.indices.contains(summaryIndex) ? plans[summaryIndex] : nil, planIndex: summaryIndex,
                    ink: PaywallTextDefaults.readable(on: pageBackgroundHex), loc: loc,
                    onReveal: { withAnimation(.easeInOut(duration: 0.2)) { morePlansRevealed = true } })
            } else {
                planLayoutView(plans: plans, displayStyle: PaywallMorePlans.shownStyle(displayStyle, label: moreLabel), style: style, cardStyle: cardStyle)
            }

            // Only show inline restore when no CTA section handles it
            if !hasCTASection {
                Button(loc("restore.text", "Restore Purchases")) {
                    onRestore()
                }
                .font(.caption)
                .foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7))
            }
        }
    }

    /// Type-erased plan layout supporting 12 display styles (Gap 10).
    /**
     A `radio_list` plan row, the same on Android and in the console preview: a rounded row (`corner_radius`,
     `card_padding`), the selected one on a `selected_bg_color` tint with a 2pt `selected_border_color` border, the
     others with a 1pt subtle border; the name with its badge, the trial line in `trial_text_color`, the price large
     and bold with its second price (`PlanPriceLines`) or its billing period under it, and the savings line in
     `savings_text_color` (`PlanOfferColours`). iOS drew no trial and no savings on this style, in bare rows.
     */
    private func radioListRow(plan: PaywallPlan, index: Int, cardStyle: PlanCardStyle) -> some View {
        let selected = selectedPlanId == plan.id
        let accentHex = cardStyle.selectedBorderColor ?? PaywallAccent.ctaHex(config.cta) ?? AppDNA.brandAccentHex ?? "#6366F1"
        let tileHex: String? = selected ? (cardStyle.selectedBgColor ?? pageBackgroundHex) : (cardStyle.unselectedBgColor ?? pageBackgroundHex)
        let ink: Color = selected
            ? (cardStyle.selectedTextColor.map { Color(hex: $0) } ?? PaywallTextDefaults.readable(on: tileHex))
            : PaywallTextDefaults.readable(on: tileHex)
        let offer = PlanOfferColours.resolve(trialTextColor: cardStyle.trialTextColor, savingsTextColor: cardStyle.savingsTextColor,
                                             accent: PaywallAccent.ctaHex(config.cta) ?? AppDNA.brandAccentHex ?? "#6366F1",
                                             tile: tileHex, page: pageBackgroundHex)
        let flipped = selected && cardStyle.selectedTextColor != nil
        let lines = PlanPriceLines.split(loc("plan.\(index).price", plan.displayPrice))
        let secondary = lines.secondary ?? plan.displayPeriod.map { "/ \($0)" }
        let radius = cardStyle.cardCornerRadius ?? 12
        let fill: Color = selected
            ? (cardStyle.selectedBgColor.map { Color(hex: $0) } ?? Color(hex: accentHex).opacity(0.1))
            : (cardStyle.unselectedBgColor.map { Color(hex: $0) } ?? .clear)
        let border: Color = selected
            ? Color(hex: accentHex)
            : (cardStyle.unselectedBorderColor.map { Color(hex: $0) } ?? PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.15))
        return Button { selectPlan(plan.id) } label: {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    Circle().stroke(selected ? Color(hex: accentHex) : ink.opacity(0.35), lineWidth: 2).frame(width: 22, height: 22)
                    if selected { Circle().fill(Color(hex: accentHex)).frame(width: 12, height: 12) }
                }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(loc("plan.\(index).name", plan.displayName))
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(ink)
                        if let badge = plan.badge {
                            Text(loc("plan.\(index).badge", badge))
                                .font(.caption2.bold())
                                .foregroundColor(Color(hex: cardStyle.badgeTextColor ?? "#FFFFFF"))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(PaywallBadgeFill.view(cardStyle))
                                .clipShape(Capsule())
                        }
                    }
                    if let trial = plan.trialLabel {
                        Text(loc("plan.\(index).trial", trial))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(flipped ? ink : Color(hex: offer.trial))
                    }
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(lines.primary)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(ink)
                    if let secondary {
                        Text(secondary)
                            .font(.system(size: 13))
                            .foregroundColor(ink.opacity(0.7))
                    }
                    if cardStyle.showSavings, let savings = plan.savings_text, !savings.isEmpty {
                        Text(loc("plan.\(index).savings", savings))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(flipped ? ink : Color(hex: offer.savings))
                    }
                }
            }
            .padding(cardStyle.cardPadding ?? 12)
            .planEdgeBand(cardStyle, selected: selected)
            .background(RoundedRectangle(cornerRadius: radius).fill(fill))
            .planEdge(cardStyle, selected: selected, radius: radius, color: border)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func planLayoutView(plans: [PaywallPlan], displayStyle: String, style: SectionStyleConfig?, cardStyle: PlanCardStyle) -> AnyView {
        // the plans section's data, read once: each lookup copied the section and its large data struct in Debug
        let plansSecData = config.sections.first(where: { $0.type == "plans" })?.data
        switch displayStyle {

        // Grid: side-by-side plans, strictly equal widths, no overflow.
        //
        // We measure the available width with GeometryReader and then apply
        // an EXPLICIT `.frame(width: cardWidth)` to each card. Explicit frames
        // are the ONLY layout primitive SwiftUI treats as a hard constraint —
        // neither `.frame(maxWidth: .infinity)` nor a custom Layout's `place`
        // proposal are sufficient, because both can be overridden by a child's
        // intrinsic content size.
        //
        // Height is measured via PreferenceKey from the tallest child and
        // applied back to the GeometryReader's outer frame (GeometryReader
        // itself has no intrinsic height).
        //
        // We also skip `.planSelection(...)` in grid mode because its
        // `scaleEffect(1.03)` creates a compositing layer that visually
        // extends ~1.5% on each side beyond the cell's layout bounds.
        // Selection emphasis comes from border width + selected_bg_color +
        // selected_text_color — more than enough for a 2-column grid.
        case "grid":
            let gap = cardStyle.cardGap ?? 10
            return AnyView(
                GridPlansView(
                    plans: plans,
                    gap: gap,
                    selectedPlanId: selectedPlanId,
                    selectPlan: { self.selectPlan($0) },
                    loc: loc,
                    sectionStyle: style,
                    cardStyle: cardStyle,
                    planSelectionAnimation: config.animation?.plan_selection_animation
                )
            )

        // Carousel / horizontal_scroll: side-by-side plans.
        //
        // If all plans fit within the available width at their natural
        // `card_width` (or 200pt default), we render them as an equal-width
        // grid filling the full available width — this is what users want
        // for 2-plan layouts (Monthly / Annual). If they don't fit, we fall
        // back to a horizontally-scrollable carousel with the natural widths
        // so users can swipe.
        //
        // Previous behavior hardcoded `.frame(width: 200)` on every card
        // inside a horizontal ScrollView, which made the second card render
        // off-screen on iPhone for any 2-plan layout (2×200 + gap > ~360pt
        // available). That was the bug in customer-reported screenshots.
        case "carousel", "horizontal_scroll":
            let gap = cardStyle.cardGap ?? 12
            return AnyView(
                HorizontalPlansView(
                    plans: plans,
                    gap: gap,
                    selectedPlanId: selectedPlanId,
                    selectPlan: { self.selectPlan($0) },
                    loc: loc,
                    sectionStyle: style,
                    cardStyle: cardStyle,
                    planSelectionAnimation: config.animation?.plan_selection_animation
                )
            )

        // Radio list: compact VStack with radio circles (no full card BG)
        case "radio_list":
            return AnyView(VStack(spacing: cardStyle.cardGap ?? 8) {
                ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                    radioListRow(plan: plan, index: index, cardStyle: cardStyle)
                }
            })

        // grouped list: every plan a row inside ONE card, hairline dividers between rows, the label and
        // subtitle on the left, the price on the right and a check on the selected row (a token-pack sheet).
        case "grouped_list":
            return AnyView(GroupedPlanListView(
                plans: plans, selectedPlanId: selectedPlanId, selectPlan: { self.selectPlan($0) },
                loc: loc, cardStyle: cardStyle, pageBackgroundHex: pageBackgroundHex
            ))

        // Pill selector: horizontal pill-shaped buttons
        case "pill_selector":
            return AnyView(ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: cardStyle.cardGap ?? 8) {
                    ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                        Button { selectPlan(plan.id) } label: {
                            VStack(spacing: 2) {
                                Text(loc("plan.\(index).name", plan.displayName))
                                    // 13pt to match Android's 13.sp on this arm, rather than
                                    // `.subheadline` (15pt). A tab bar is the one place the two
                                    // platforms sit side by side in a screenshot comparison, and an
                                    // 2pt difference reads as a bug in whichever one you look at
                                    // second. The console preview draws it at 12px.
                                    .font(.system(size: 13, weight: .semibold))
                                Text(loc("plan.\(index).price", plan.displayPrice))
                                    .font(.caption)
                                // the plan's badge, inside the pill under its price, as Android
                                // and the console preview draw it (`PaywallPlanBadge` "below_price").
                                if let badge = PaywallPlanBadge.text(plan.badge) {
                                    PlanBadgeView(text: loc("plan.\(index).badge", badge), cardStyle: cardStyle, sectionStyle: style)
                                        .padding(.top, 2)
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.vertical, 10)
                            .foregroundColor(selectedPlanId == plan.id ? .white : PaywallTextDefaults.readable(on: pageBackgroundHex))
                            .background(
                                Capsule().fill(selectedPlanId == plan.id ? Color(hex: cardStyle.selectedBorderColor ?? (AppDNA.brandAccentHex ?? "#6366F1")) : Color.clear)
                            )
                        }
                        .accessibilityAddTraits(selectedPlanId == plan.id ? [.isSelected] : [])
                        .contentShape(Rectangle())
                    .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 4)
            })

        // Segmented toggle: iOS native Picker segmented style
        case "segmented_toggle", "segmented":
            return AnyView(VStack(spacing: 8) {
                /*
                 each plan's badge, centred over its own segment in a row above the control
                 (`PaywallPlanBadge` "above_segment"). `Picker(.segmented)` draws only a title or an
                 image inside a segment, so the badge cannot go in it; the row's slots are equal
                 width, as the control's segments are. A paywall whose plans carry no badge has no row.
                 */
                if plans.contains(where: { PaywallPlanBadge.text($0.badge) != nil }) {
                    HStack(spacing: 0) {
                        ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                            ZStack {
                                if let badge = PaywallPlanBadge.text(plan.badge) {
                                    PlanBadgeView(text: loc("plan.\(index).badge", badge), cardStyle: cardStyle, sectionStyle: style)
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
                // `segment_contents: full`: a card per segment with its price, trial and savings (`PaywallSegmentContents`).
                let segData = plansSecData
                if PaywallSegmentContents.isFull(segData) {
                    PaywallSegmentedFullRow(plans: plans, selectedPlanId: selectedPlanId ?? plans.first?.id,
                                            select: { selectPlan($0) }, data: segData, loc: loc,
                                            pageBackgroundHex: pageBackgroundHex,
                                            accentHex: AppDNA.brandAccentHex ?? "#6366F1")
                } else {
                // The section's selected / unselected colour keys draw a custom capsule control (Android honours the
                // same keys); with none set, the native segmented picker exactly as before.
                let segLook = PaywallSegmentedLook.resolve(plansSecData,
                                                           accent: AppDNA.brandAccentHex ?? "#6366F1")
                // `segmented_width: hug` sizes the control to its names; the VStack centres it. `fill` spans the row.
                let segHug = PaywallPurchaseElements.segmentedWidth(plansSecData) == "hug"
                if segLook.custom {
                    PaywallSegmentedControl(plans: plans, selectedPlanId: selectedPlanId ?? plans.first?.id,
                                            select: { selectPlan($0) },
                                            label: { i, p in loc("plan.\(i).name", p.displayName) },
                                            look: segLook, pageBackgroundHex: pageBackgroundHex,
                                            hug: segHug,
                                            height: PaywallPurchaseElements.segmentedSize(plansSecData).height,
                                            fontSize: PaywallPurchaseElements.segmentedSize(plansSecData).fontSize,
                                            segmentPadding: PaywallPurchaseElements.segmentedPadding(plansSecData),
                                            nameWeight: PaywallPurchaseElements.segmentedFontWeight(plansSecData))
                } else {
                Picker("Plan", selection: Binding(
                    get: { selectedPlanId ?? plans.first?.id ?? "" },
                    set: { selectPlan($0) }
                )) {
                    ForEach(plans) { plan in
                        Text(plan.displayName).tag(plan.id)
                    }
                }
                .pickerStyle(.segmented)
                .fixedSize(horizontal: segHug, vertical: false)
                // The native control takes the PAGE's appearance, not the phone's: on a light page in dark
                // appearance it drew white names on its pale track (1.34:1). Gradient / image pages keep the system's.
                .modifier(PaywallSegmentedPickerScheme(pageBackgroundHex: pageBackgroundHex))
                }
                }

                // Show price for selected plan (`show_selected_price: false` leaves it to the page's own text)
                if !PaywallSegmentContents.isFull(plansSecData),
                   plansSecData?.showSelectedPrice != false, let (idx, selected) = plans.enumerated().first(where: { $0.element.id == selectedPlanId }) {
                    // The section's authored price colour (`style.elements.price.text_style.color`), else the ink readable on
                    // the page (not the phone's appearance), as Android and the console draw it (`PaywallSegmentedPriceInk`).
                    let priceInk = Color(hex: PaywallSegmentedPriceInk.hex(sectionStyle: style, pageBackgroundHex: pageBackgroundHex))
                    HStack(spacing: 4) {
                        Text(loc("plan.\(idx).price", selected.displayPrice)).font(.title3.bold())
                            .foregroundColor(priceInk)
                            .accessibilityIdentifier("paywall.segmented.price")
                        if let period = selected.displayPeriod {
                            Text("/ \(period)").font(.subheadline).foregroundColor(priceInk.opacity(0.7))
                        }
                    }
                }
            })

        // Mini cards: compact 2-column grid with minimal info
        case "mini_cards":
            let columns = [GridItem(.flexible()), GridItem(.flexible())]
            return AnyView(LazyVGrid(columns: columns, spacing: cardStyle.cardGap ?? 8) {
                ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                    Button { selectPlan(plan.id) } label: {
                        VStack(spacing: 4) {
                            Text(loc("plan.\(index).name", plan.displayName))
                                .font(.caption.weight(.semibold))
                                .foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex))
                            Text(loc("plan.\(index).price", plan.displayPrice))
                                .font(.subheadline.bold())
                                .foregroundColor(selectedPlanId == plan.id ? Color(hex: cardStyle.selectedBorderColor ?? (AppDNA.brandAccentHex ?? "#6366F1")) : PaywallTextDefaults.readable(on: pageBackgroundHex))
                            if let period = plan.displayPeriod {
                                Text("/ \(period)")
                                    .font(.caption2)
                                    .foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7))
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: cardStyle.cardCornerRadius ?? 10)
                            .fill(selectedPlanId == plan.id ? (cardStyle.selectedBgColor.flatMap { Color(hex: $0) } ?? Color.clear) : Color.clear))
                        .overlay(RoundedRectangle(cornerRadius: cardStyle.cardCornerRadius ?? 10)
                            .stroke(selectedPlanId == plan.id ? Color(hex: cardStyle.selectedBorderColor ?? (AppDNA.brandAccentHex ?? "#6366F1")) : Color.clear, lineWidth: 2))
                        .overlay(alignment: .topTrailing) { PlanSelectionCircle(isSelected: selectedPlanId == plan.id, cardStyle: cardStyle) }
                    }
                    .accessibilityAddTraits(selectedPlanId == plan.id ? [.isSelected] : [])
                    .contentShape(Rectangle())
                    .buttonStyle(.plain)
                }
            })

        // Explicit vertical stack cases
        /*
         A tab bar, one tab per plan, with the SELECTED plan's full card beneath it.

         The console has offered this style in its picker since it shipped and neither renderer had
         a case for it, so an author picked "Tab groups", saw the console preview draw it,
         published, and every device silently drew the default vertical stack instead.

         The shape is the console preview's (`PaywallPreview.tsx`, "6. Tab Groups") — the only
         specification that existed: equal-width tabs over a full-width rule, the selected tab's
         segment of that rule in the accent colour, and one plan card below.

         🔴 Deliberately NOT a `Picker(.segmented)`, which is what `segmented_toggle` already is.
         The point of this style is a tab bar whose selected tab owns the detail panel underneath,
         and a segmented control cannot express that — it also caps out visually at a handful of
         options, while tabs degrade predictably.
         */
        case "tab_groups":
            let tabAccent = Color(hex: cardStyle.selectedBorderColor ?? (AppDNA.brandAccentHex ?? "#6366F1"))
            // Read off the PAGE, not `.primary`/`.secondary`, which follow the PHONE's
            // appearance and so drew different pixels in light and dark for the same paywall.
            let tabInactiveInk = PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7)
            let tabRule = PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.2)
            // `firstIndex` can miss (no selection yet, or a stale id), so the fallback is the
            // first plan — and it is clamped, because `plans` is author-supplied and may be empty.
            let selectedIndex = plans.firstIndex(where: { $0.id == selectedPlanId }) ?? 0
            let selectedPlan = selectedIndex < plans.count ? plans[selectedIndex] : nil
            return AnyView(VStack(spacing: 12) {
                HStack(spacing: 0) {
                    ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                        let isSelected = plan.id == selectedPlan?.id
                        Button { selectPlan(plan.id) } label: {
                            VStack(spacing: 8) {
                                Text(loc("plan.\(index).name", plan.displayName))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(isSelected ? tabAccent : tabInactiveInk)
                                    .lineLimit(1)
                                Rectangle()
                                    .fill(isSelected ? tabAccent : tabRule)
                                    .frame(height: 2)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .accessibilityAddTraits(selectedPlanId == plan.id ? [.isSelected] : [])
                        .buttonStyle(.plain)
                    }
                }
                if let selected = selectedPlan {
                    PlanCard(plan: selected, isSelected: true,
                             onSelect: { selectPlan(selected.id) }, planIndex: selectedIndex,
                             loc: loc, sectionStyle: style, cardStyle: cardStyle)
                }
            })

        case "vertical_stack", "stack":
            return planLayoutFallbackStack(plans: plans, style: style, cardStyle: cardStyle)

        // Timeline reveal: dot + line + horizontal card
        case "timeline_reveal", "timeline":
            return AnyView(VStack(spacing: 0) {
                ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                    HStack(alignment: .top, spacing: 12) {
                        // Timeline dot + line (always show line as decorative element)
                        VStack(spacing: 0) {
                            Circle()
                                .fill(Color(hex: cardStyle.selectedBorderColor ?? (AppDNA.brandAccentHex ?? "#6366F1")))
                                .frame(width: 12, height: 12)
                            Rectangle()
                                .fill(Color.gray.opacity(0.2))
                                .frame(width: 2)
                                .frame(maxHeight: .infinity)
                        }
                        .frame(width: 12)
                        .padding(.top, 6)

                        // Plan card — horizontal layout
                        Button { selectPlan(plan.id) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                // Trial label
                                if let trial = plan.trialLabel {
                                    Text(trial.uppercased())
                                        .font(.caption2.weight(.bold))
                                        .foregroundColor(Color(hex: cardStyle.selectedBorderColor ?? (AppDNA.brandAccentHex ?? "#6366F1")))
                                        .tracking(0.5)
                                }
                                // Name + Price horizontal
                                HStack {
                                    Text(loc("plan.\(index).name", plan.displayName))
                                        .font(.headline)
                                        .foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex))
                                    Spacer()
                                    Text(loc("plan.\(index).price", plan.displayPrice))
                                        .font(.headline)
                                        .foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex))
                                }
                                // Badge
                                if let badge = plan.badge, !badge.isEmpty {
                                    Text(badge)
                                        .font(.caption2.bold())
                                        .foregroundColor(Color(hex: cardStyle.badgeTextColor ?? "#FFFFFF"))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(PaywallBadgeFill.view(cardStyle))
                                        .clipShape(Capsule())
                                }
                                // Description
                                if let desc = plan.description, !desc.isEmpty {
                                    Text(desc).font(.caption).foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7))
                                }
                            }
                            .padding(16)
                            .planEdgeBand(cardStyle, selected: selectedPlanId == plan.id)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: cardStyle.cardCornerRadius ?? 12)
                                    .fill(selectedPlanId == plan.id ? (cardStyle.selectedBgColor.flatMap { Color(hex: $0) } ?? Color.clear) : Color.clear)
                            )
                            .planEdge(cardStyle, selected: selectedPlanId == plan.id, radius: cardStyle.cardCornerRadius ?? 12,
                                      color: planEdgeColor(cardStyle, selected: selectedPlanId == plan.id))
                        }
                        .accessibilityAddTraits(selectedPlanId == plan.id ? [.isSelected] : [])
                        .contentShape(Rectangle())
                    .buttonStyle(.plain)
                    }
                    .padding(.bottom, index < plans.count - 1 ? 8 : 0)
                }
            })

        // Comparison table: feature rows with check/cross per plan
        case "comparison_table", "comparison_cards", "feature_matrix", "pricing_table":
            let sectionData = plansSecData
            let compFeatures = sectionData?.features ?? []
            return AnyView(VStack(spacing: 0) {
                // Header row: plan names
                HStack(spacing: 0) {
                    Text("").frame(maxWidth: .infinity)
                    ForEach(plans, id: \.id) { plan in
                        Button { selectPlan(plan.id) } label: {
                            Text(plan.displayName)
                                .font(.caption.bold())
                                .foregroundColor(selectedPlanId == plan.id ? Color(hex: cardStyle.selectedBorderColor ?? (AppDNA.brandAccentHex ?? "#6366F1")) : PaywallTextDefaults.readable(on: pageBackgroundHex))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .accessibilityAddTraits(selectedPlanId == plan.id ? [.isSelected] : [])
                        .contentShape(Rectangle())
                    .buttonStyle(.plain)
                    }
                }
                .background(Color.gray.opacity(0.05))
                // Price row
                HStack(spacing: 0) {
                    Text("Price").font(.caption).foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7)).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8)
                    ForEach(plans, id: \.id) { plan in
                        Text(plan.displayPrice).font(.caption.bold()).foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex)).frame(maxWidth: .infinity)
                    }
                }
                .padding(.vertical, 6)
                Divider()
                // Feature rows
                ForEach(compFeatures, id: \.self) { feature in
                    HStack(spacing: 0) {
                        Text(feature).font(.caption).foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7)).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8)
                        ForEach(plans, id: \.id) { _ in
                            Image(systemName: "checkmark").font(.caption.bold()).foregroundColor(Color(hex: "#22C55E")).frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.vertical, 4)
                    Divider()
                }
                // Badge row
                HStack(spacing: 0) {
                    Text("").frame(maxWidth: .infinity)
                    ForEach(plans, id: \.id) { plan in
                        if let badge = plan.badge, !badge.isEmpty {
                            Text(badge).font(.caption2.bold()).foregroundColor(Color(hex: cardStyle.badgeTextColor ?? "#FFF"))
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(PaywallBadgeFill.view(cardStyle)).clipShape(Capsule())
                                .frame(maxWidth: .infinity)
                        } else {
                            Text("").frame(maxWidth: .infinity)
                        }
                    }
                }
                .padding(.vertical, 6)
            }
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.gray.opacity(0.2), lineWidth: 1))
            )

        // Single hero: one featured plan, large card
        case "single_hero":
            // the hero is the default plan (else the first), as on Android and in the console (`PaywallSingleHero`);
            // the rest wait behind "More options", as on Android. iOS used to draw the hero alone: no way to another plan.
            guard !plans.isEmpty else { return planLayoutFallbackStack(plans: plans, style: style, cardStyle: cardStyle) }
            let idx = PaywallSingleHero.heroIndex(plans.map { $0.isDefault == true })
            let plan = plans[idx]
            let labelStyle = style?.elements?["label"]?.textStyle ?? style?.elements?["plan_name"]?.textStyle
            let priceStyle = style?.elements?["price"]?.textStyle
            return AnyView(VStack(spacing: 4) {
                Button { selectPlan(plan.id) } label: {
                    VStack(spacing: 12) {
                        if let trial = plan.trialLabel {
                            Text(trial.uppercased())
                                .font(.caption.bold()).foregroundColor(Color(hex: cardStyle.selectedBorderColor ?? (AppDNA.brandAccentHex ?? "#6366F1")))
                                .tracking(0.5)
                        }
                        Text(plan.displayName)
                            .font(labelStyle?.font_size.map { .system(size: CGFloat($0), weight: .bold) } ?? .title2.bold())
                            .foregroundColor(labelStyle?.color.map { Color(hex: $0) } ?? PaywallTextDefaults.readable(on: pageBackgroundHex))
                        Text(plan.displayPrice)
                            .font(priceStyle?.font_size.map { .system(size: CGFloat($0), weight: .bold) } ?? .title.bold())
                            // the accent only while the hero is the selection, else the page ink (as Android); authored wins
                            .foregroundColor(Color(hex: PaywallSingleHero.heroPriceHex(
                                selected: selectedPlanId == plan.id, styleColor: priceStyle?.color,
                                accentHex: cardStyle.selectedBorderColor ?? (AppDNA.brandAccentHex ?? "#6366F1"),
                                pageBackgroundHex: pageBackgroundHex)))
                        if let badge = plan.badge, !badge.isEmpty {
                            Text(badge).font(.caption.bold()).foregroundColor(Color(hex: cardStyle.badgeTextColor ?? "#FFF"))
                                .padding(.horizontal, 14).padding(.vertical, 6)
                                .background(PaywallBadgeFill.view(cardStyle)).clipShape(Capsule())
                        }
                        if let desc = plan.description, !desc.isEmpty {
                            Text(desc).font(.subheadline).foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7)).multilineTextAlignment(.center)
                        }
                        if let features = plan.features, !features.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(features, id: \.self) { f in
                                    HStack(spacing: 6) {
                                        Image(systemName: "checkmark.circle.fill").font(.caption).foregroundColor(Color(hex: (AppDNA.brandAccentHex ?? "#6366F1")))
                                        Text(f).font(.caption).foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7))
                                    }
                                }
                            }
                        }
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: cardStyle.cardCornerRadius ?? 16)
                        .fill(Color.clear))
                    // The accent border follows the SELECTION, as on every plan card and on Android: once another
                    // plan is chosen under "More options", the hero takes the unselected edge (`PlanCard.unselectedBorder`).
                    .overlay(RoundedRectangle(cornerRadius: cardStyle.cardCornerRadius ?? 16)
                        .stroke(PaywallSingleHero.heroBorderSelected(heroId: plan.id, selectedId: selectedPlanId)
                                ? Color(hex: cardStyle.selectedBorderColor ?? (AppDNA.brandAccentHex ?? "#6366F1"))
                                : (cardStyle.unselectedBorderColor.map { Color(hex: $0) } ?? Color.gray.opacity(0.3)),
                                lineWidth: PaywallSingleHero.heroBorderSelected(heroId: plan.id, selectedId: selectedPlanId)
                                ? 2 : PlanBorderWidth.width(cardStyle, selected: false)))
                    .overlay(alignment: .topTrailing) { PlanSelectionCircle(isSelected: selectedPlanId == plan.id, cardStyle: cardStyle) }
                }
                .accessibilityAddTraits(selectedPlanId == plan.id ? [.isSelected] : [])
                .contentShape(Rectangle())
                    .buttonStyle(.plain)
                .padding(.horizontal)
                singleHeroOthers(plans: plans, heroIndex: idx, style: style, cardStyle: cardStyle)
            })

        // Product as CTA: each plan IS a buy button
        case "product_as_cta":
            // the plan's badge straddles the button's top edge at the authored
            // `badge_position`, as it does on a card; `inline` puts it under the plan name instead.
            let ctaBadgePlacement = PaywallPlanBadge.placement(layout: "product_as_cta", badgePosition: cardStyle.badgePosition)
            return AnyView(VStack(spacing: cardStyle.cardGap ?? 10) {
                ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                    let badge = PaywallPlanBadge.text(plan.badge)
                    Button { selectPlan(plan.id); handleCTATap() } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(plan.displayName).font(.subheadline.weight(.semibold)).foregroundColor(.white)
                                if let trial = plan.trialLabel {
                                    Text(trial).font(.caption).foregroundColor(.white.opacity(0.8))
                                }
                                if ctaBadgePlacement == "inline", let badge {
                                    PlanBadgeView(text: loc("plan.\(index).badge", badge), cardStyle: cardStyle, sectionStyle: style)
                                        .padding(.top, 4)
                                }
                            }
                            Spacer()
                            Text(plan.displayPrice).font(.headline.bold()).foregroundColor(.white)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity)
                        .background(RoundedRectangle(cornerRadius: cardStyle.cardCornerRadius ?? 14)
                            .fill(Color(hex: cardStyle.selectedBorderColor ?? (AppDNA.brandAccentHex ?? "#6366F1"))))
                    }
                    .contentShape(Rectangle())
                    .buttonStyle(.plain)
                    .overlay(alignment: PaywallPlanBadge.alignment(ctaBadgePlacement)) {
                        if ctaBadgePlacement != "inline", let badge {
                            PlanBadgeView(text: loc("plan.\(index).badge", badge), cardStyle: cardStyle, sectionStyle: style)
                                .fixedSize()
                                .padding(.horizontal, 8)
                                .offset(y: -PaywallPlanBadge.overhang(cardStyle))
                                .allowsHitTesting(false)
                        }
                    }
                    .padding(.top, ctaBadgePlacement != "inline" && badge != nil ? PaywallPlanBadge.reservedTop(cardStyle) : 0)
                }
            })

        // Carousel cards: horizontally swipeable rich cards
        case "carousel_cards":
            if PaywallPurchaseElements.carouselCardLayout(raw: cardStyle.carouselCardLayout) == "name_row" {
                let labelText = style?.elements?["label"]?.textStyle
                let nameSize = labelText?.font_size.map { CGFloat($0) }
                let nameLine = PaywallNameRowPlanCard.nameLineMultiple(labelStyled: labelText != nil, labelLineHeight: labelText?.line_height)
                // The same drag-paged pager as the stacked carousel (a `TabView` did not page from a drag on a device).
                return AnyView(
                    PaywallCardPager(count: plans.count,
                                     initialPage: plans.firstIndex { $0.id == selectedPlanId } ?? 0,
                                     height: 140,
                                     dotHex: PaywallTextDefaults.readableHex(on: pageBackgroundHex),
                                     layout: "name_row", showDots: cardStyle.showPageDots,
                                     spacing: PaywallCarouselLook.cardGap(cardStyle.cardGap)) { index in
                        let plan = plans[index]
                        Button { selectPlan(plan.id) } label: {
                            PaywallNameRowPlanCard(plan: plan, index: index, selected: selectedPlanId == plan.id, cardStyle: cardStyle,
                                                   nameSize: nameSize, nameLineMultiple: nameLine, pageBackgroundHex: pageBackgroundHex, loc: loc)
                        }
                        .accessibilityAddTraits(selectedPlanId == plan.id ? [.isSelected] : [])
                        .buttonStyle(.plain)
                    }
                )
            }
            // One card per page with dots, paged by a horizontal drag. Not a `TabView`: its page view controller did
            // not page from a drag across a card inside the paywall's vertical scroll body on a real device.
            return AnyView(
                PaywallCardPager(count: plans.count,
                                 initialPage: plans.firstIndex { $0.id == selectedPlanId } ?? 0,
                                 height: 200,
                                 dotHex: PaywallTextDefaults.readableHex(on: pageBackgroundHex),
                                 layout: "stacked", showDots: cardStyle.showPageDots,
                                 spacing: PaywallCarouselLook.cardGap(cardStyle.cardGap)) { index in
                        let plan = plans[index]
                        Button { selectPlan(plan.id) } label: {
                            VStack(spacing: 8) {
                                if let trial = plan.trialLabel {
                                    Text(trial.uppercased()).font(.caption2.bold())
                                        .foregroundColor(Color(hex: cardStyle.selectedBorderColor ?? (AppDNA.brandAccentHex ?? "#6366F1")))
                                }
                                Text(plan.displayName).font(.headline).foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex))
                                Text(plan.displayPrice).font(.title3.bold()).foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex))
                                if let badge = plan.badge, !badge.isEmpty {
                                    Text(badge).font(.caption2.bold()).foregroundColor(Color(hex: cardStyle.badgeTextColor ?? "#FFF"))
                                        .padding(.horizontal, 10).padding(.vertical, 4)
                                        .background(PaywallBadgeFill.view(cardStyle)).clipShape(Capsule())
                                }
                                if let desc = plan.description, !desc.isEmpty {
                                    Text(desc).font(.caption).foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7))
                                }
                            }
                            .padding(20)
                            .planEdgeBand(cardStyle, selected: selectedPlanId == plan.id)
                            .frame(maxWidth: .infinity)
                            .background(RoundedRectangle(cornerRadius: cardStyle.cardCornerRadius ?? 16)
                                .fill(selectedPlanId == plan.id ? (cardStyle.selectedBgColor.flatMap { Color(hex: $0) } ?? Color.clear) : Color.clear))
                            // the border sits inside the card's own edge, as the console's border-box card and the name_row card draw it; a centred
                            // stroke reached 1pt past the edge and ate into `card_gap`
                            .overlay(RoundedRectangle(cornerRadius: cardStyle.cardCornerRadius ?? 16)
                                .strokeBorder(planEdgeColor(cardStyle, selected: selectedPlanId == plan.id), lineWidth: PlanBorderWidth.width(cardStyle, selected: selectedPlanId == plan.id)))
                            .overlay(alignment: .topTrailing) { PlanSelectionCircle(isSelected: selectedPlanId == plan.id, cardStyle: cardStyle) }
                        }
                        .accessibilityAddTraits(selectedPlanId == plan.id ? [.isSelected] : [])
                        .contentShape(Rectangle())
                    .buttonStyle(.plain)
                }
            )

        // Accordion: expandable/collapsible rows
        case "accordion":
            return AnyView(VStack(spacing: cardStyle.cardGap ?? 8) {
                ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                    let isExpanded = selectedPlanId == plan.id
                    Button { selectPlan(plan.id) } label: {
                        VStack(spacing: 0) {
                            // Header row (always visible)
                            HStack {
                                Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                                    .font(.caption.bold())
                                    .foregroundColor(Color(hex: cardStyle.selectedBorderColor ?? (AppDNA.brandAccentHex ?? "#6366F1")))
                                    .frame(width: 16)
                                Text(plan.displayName).font(.subheadline.weight(.semibold)).foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex))
                                Spacer()
                                Text(plan.displayPrice).font(.subheadline.bold()).foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex))
                                if let badge = plan.badge, !badge.isEmpty {
                                    Text(badge).font(.system(size: 9).bold()).foregroundColor(Color(hex: cardStyle.badgeTextColor ?? "#FFF"))
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(PaywallBadgeFill.view(cardStyle)).clipShape(Capsule())
                                }
                            }
                            .padding(12)

                            // Expanded content
                            if isExpanded {
                                VStack(alignment: .leading, spacing: 6) {
                                    if let trial = plan.trialLabel {
                                        HStack(spacing: 4) {
                                            Image(systemName: "gift").font(.caption).foregroundColor(Color(hex: (AppDNA.brandAccentHex ?? "#6366F1")))
                                            Text(trial).font(.caption).foregroundColor(Color(hex: (AppDNA.brandAccentHex ?? "#6366F1")))
                                        }
                                    }
                                    if let desc = plan.description, !desc.isEmpty {
                                        Text(desc).font(.caption).foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7))
                                    }
                                    if let savings = plan.savings_text, !savings.isEmpty {
                                        // `savings_text_color`, else the default that reads on this clear row
                                        // (the selected one on `selected_bg_color`); it was #22C55E, 2.3:1 on white.
                                        let accent: String = PaywallAccent.ctaHex(config.cta) ?? AppDNA.brandAccentHex ?? "#6366F1"
                                        let selectedTile: String? = selectedPlanId == plan.id ? cardStyle.selectedBgColor : nil
                                        let savingsHex: String = PlanOfferColours.resolve(
                                            trialTextColor: nil, savingsTextColor: cardStyle.savingsTextColor, accent: accent,
                                            tile: selectedTile ?? pageBackgroundHex, page: pageBackgroundHex).savings
                                        Text(savings).font(.caption.bold()).foregroundColor(Color(hex: savingsHex))
                                    }
                                    if let features = plan.features, !features.isEmpty {
                                        ForEach(features, id: \.self) { f in
                                            HStack(spacing: 4) {
                                                Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundColor(Color(hex: (AppDNA.brandAccentHex ?? "#6366F1")))
                                                Text(f).font(.caption).foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.7))
                                            }
                                        }
                                    }
                                }
                                .padding(.horizontal, 12).padding(.bottom, 12)
                                .transition(.opacity.combined(with: .move(edge: .top)))
                            }
                        }
                        .planEdgeBand(cardStyle, selected: isExpanded)
                        .background(RoundedRectangle(cornerRadius: cardStyle.cardCornerRadius ?? 10)
                            .fill(isExpanded ? (cardStyle.selectedBgColor.flatMap { Color(hex: $0) } ?? Color.clear) : Color.clear))
                        .planEdge(cardStyle, selected: isExpanded, radius: cardStyle.cardCornerRadius ?? 10,
                                  color: planEdgeColor(cardStyle, selected: isExpanded))
                    }
                    .accessibilityAddTraits(selectedPlanId == plan.id ? [.isSelected] : [])
                    .contentShape(Rectangle())
                    .buttonStyle(.plain)
                    .animation(.easeInOut(duration: 0.25), value: isExpanded)
                }
            })

        // tier_ladder, interactive_slider — fallback
        case "tier_ladder", "interactive_slider":
            return planLayoutFallbackStack(plans: plans, style: style, cardStyle: cardStyle)

        // Default: unknown styles fall back to vertical_stack
        default:
            return planLayoutFallbackStack(plans: plans, style: style, cardStyle: cardStyle)
        }
    }

    /// Fallback vertical stack used by default and unsupported advanced styles.
    private func planLayoutFallbackStack(plans: [PaywallPlan], style: SectionStyleConfig?, cardStyle: PlanCardStyle) -> AnyView {
        return AnyView(ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
            PlanCard(plan: plan, isSelected: selectedPlanId == plan.id,
                     onSelect: { selectPlan(plan.id) }, planIndex: index,
                     loc: loc, sectionStyle: style, cardStyle: cardStyle)
            .planSelection(config.animation?.plan_selection_animation, isSelected: selectedPlanId == plan.id)
        })
    }

    /// the `single_hero` layout's other plans, behind a "More options" toggle (the same toggle Android draws).
    @ViewBuilder
    private func singleHeroOthers(plans: [PaywallPlan], heroIndex: Int, style: SectionStyleConfig?, cardStyle: PlanCardStyle) -> some View {
        if plans.count > 1 {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { singleHeroExpanded.toggle() }
            } label: {
                Text(loc("plans.more_options", singleHeroExpanded ? "Hide options" : "More options"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(PaywallTextDefaults.readable(on: pageBackgroundHex).opacity(0.85))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(PaywallSingleHero.toggleIdentifier)
            if singleHeroExpanded {
                ForEach(Array(plans.enumerated()).filter { $0.offset != heroIndex }, id: \.element.id) { index, other in
                    PlanCard(plan: other, isSelected: selectedPlanId == other.id,
                             onSelect: { selectPlan(other.id) }, planIndex: index,
                             loc: loc, sectionStyle: style, cardStyle: cardStyle)
                    .planSelection(config.animation?.plan_selection_animation, isSelected: selectedPlanId == other.id)
                }
            }
        }
    }

    /// Helper to select a plan and trigger haptic.
    private func selectPlan(_ planId: String) {
        selectedPlanId = planId
        /*
         * The user CHOSE this plan. Only reached from a tap: `.onAppear` seeds
         * `selectedPlanId` directly rather than through here, so the default selection is not
         * reported as a change the user made.
         */
        onAction?(.planChanged)
        HapticEngine.triggerIfEnabled(config.haptic?.triggers?.on_plan_select, config: config.haptic)
    }

    // MARK: - CTA handler

    private func handleCTATap() {
        /*
         * 🔴 REPORTED BEFORE THE GUARDS, and that ordering is the whole point. The two
         * `guard`s below return SILENTLY: no delegate call, no event, no log. A user sees a button
         * do nothing, the host learns nothing, and from outside the app a swallowed tap is
         * indistinguishable from a purchase the store refused — which is exactly why a dead CTA
         * once could not be diagnosed. The action means "the user tapped the CTA", so it fires whenever they
         * did, whatever happens next.
         */
        onAction?(.ctaTapped)
        // A consent line on the CTA section gates EVERY purchase path (sticky footer, an extra "purchase" button).
        guard !consentPending else {
            Log.warning("Paywall CTA tapped before the consent checkbox was ticked")
            return
        }
        guard let planId = selectedPlanId else {
            // A CTA that buys nothing used to be silent. Say which guard stopped it.
            Log.warning("Paywall CTA tapped with no plan selected — nothing to purchase")
            return
        }
        // Plans can be in section.data.plans OR top-level config.plans
        let sectionPlans = config.sections.first(where: { $0.type == "plans" })?.data?.plans ?? []
        // Sorted for the same reason Android's `effectivePlans()` is: this lookup is by id
        // and so cannot care about order TODAY, but every one of these four resolution sites now
        // reads the same order, which once stopped being true and drew the wrong plan order.
        let allPlans = PaywallPlanOrder.sorted(sectionPlans.isEmpty ? (config.plans ?? []) : sectionPlans)
        /*
         * A plan tap can fail to take, and the CTA then buys the plan selected BEFORE it:
         * measured once in roughly ten runs, with the row's own label in the log and the CTA
         * recorded enabled and hittable. The selection state at the instant of the press is the
         * one fact that separates the two possible halves — a tap that never reached `selectPlan`
         * (the id here is the OLD plan) from a purchase path reading a stale value (the id here is
         * the NEW plan while the bought product is the old one). Neither is visible from outside.
         *
         * It also names which collection resolved the plan, because the rows and this lookup can
         * read DIFFERENT arrays — root `plans` versus a `plans` section — and that mismatch buys a
         * product the row never showed.
         */
        Log.debug("Paywall CTA: selectedPlanId=\(planId) resolvedFrom=\(sectionPlans.isEmpty ? "config.plans" : "section.data.plans") "
            + "candidates=\(allPlans.map { $0.id }.joined(separator: ","))")
        guard let plan = allPlans.first(where: { $0.id == planId }) else {
            // The selected row is not in the array this resolves from — a silent no-op before.
            Log.warning("Paywall CTA: selected plan \(planId) is not among \(allPlans.map { $0.id }.joined(separator: ",")) — nothing purchased")
            return
        }
        // Haptic on CTA tap
        HapticEngine.triggerIfEnabled(config.haptic?.triggers?.on_button_tap, config: config.haptic)
        /*
         * 🔴 THE CELEBRATION DOES NOT START HERE ANY MORE. This read
         * `trigger == "on_purchase"` and fired on the CTA TAP, which is the one moment that is
         * definitely not a purchase — so a user who cancelled the sheet or had a card declined
         * watched a congratulatory animation, and nothing ever stopped it. It now fires from
         * `.paywallPurchaseCelebrate`, posted once by `handlePostPurchaseSuccess` before it
         * branches, so every `on_success` action celebrates and no failure does.
         */
        isPurchasing = true
        // Include toggle states in purchase metadata
        var metadata: [String: Any] = [:]
        if !toggleStates.isEmpty {
            metadata["toggle_states"] = toggleStates
        }
        if !promoCode.isEmpty && promoState == .success {
            metadata["promo_code"] = promoCode
        }
        onPlanSelected(plan, metadata)
    }
}

// MARK: - Shared plan row preference + helpers

/// Preference key used by `GridPlansView` and `HorizontalPlansView` to collect
/// the tallest plan card's height so the GeometryReader container can adopt
/// an intrinsic height (GeometryReader itself has no intrinsic size).
private struct PlanRowHeightPref: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// Side-by-side plan grid that GUARANTEES equal card widths and zero overflow.
///
/// Uses GeometryReader to measure the parent's offered width, then applies an
/// EXPLICIT `.frame(width: cardWidth)` to each card. Explicit frames are the
/// only layout primitive SwiftUI treats as a hard constraint on width.
///
/// The GeometryReader's outer frame height is sized from a PreferenceKey that
/// reports the tallest rendered child.
struct GridPlansView: View {
    let plans: [PaywallPlan]
    let gap: CGFloat
    let selectedPlanId: String?
    let selectPlan: (String) -> Void
    let loc: (String, String) -> String
    let sectionStyle: SectionStyleConfig?
    let cardStyle: PlanCardStyle
    var planSelectionAnimation: String? = nil

    @State private var rowHeight: CGFloat = 0
    @State private var availableWidth: CGFloat = 0

    /// Below this width a card can't fit price + period + badge without
    /// wrapping or truncating, so we fall back to a vertical stack instead
    /// of rendering unreadable mini cards. Matches HorizontalPlansView.
    /// a row of PACKS ("15" over "boosts") is narrow by design, so three fit side by side on a phone.
    private var minCardWidth: CGFloat { plans.allSatisfy({ $0.packQuantity != nil }) ? 100 : 140 }

    var body: some View {
        let count = CGFloat(max(plans.count, 1))
        let totalGap = gap * max(count - 1, 0)
        let cardWidth = max((availableWidth - totalGap) / count, 0)
        let useHorizontal = availableWidth == 0 || cardWidth >= minCardWidth

        Group {
            if useHorizontal {
                HStack(alignment: .top, spacing: gap) {
                    ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                        PlanCard(
                            plan: plan,
                            isSelected: selectedPlanId == plan.id,
                            onSelect: { selectPlan(plan.id) },
                            planIndex: index,
                            loc: loc,
                            sectionStyle: sectionStyle,
                            cardStyle: cardStyle
                        )
                        // Strip "scale" because it visually extends ~1.5% beyond
                        // the cell bounds. glow/border_highlight are cell-safe.
                        .planSelection(
                            safeGridAnimation(planSelectionAnimation),
                            isSelected: selectedPlanId == plan.id
                        )
                        .frame(width: cardWidth, alignment: .topLeading)
                        .background(
                            GeometryReader { innerGeo in
                                Color.clear
                                    .preference(key: PlanRowHeightPref.self, value: innerGeo.size.height)
                            }
                        )
                    }
                }
                .frame(height: rowHeight > 0 ? rowHeight : 180)
                .onPreferenceChange(PlanRowHeightPref.self) { height in
                    if abs(height - rowHeight) > 0.5 {
                        rowHeight = height
                    }
                }
            } else {
                // Screen too narrow for side-by-side — stack vertically so
                // every plan is fully visible instead of squished.
                VStack(spacing: gap) {
                    ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                        PlanCard(
                            plan: plan,
                            isSelected: selectedPlanId == plan.id,
                            onSelect: { selectPlan(plan.id) },
                            planIndex: index,
                            loc: loc,
                            sectionStyle: sectionStyle,
                            cardStyle: cardStyle
                        )
                        .planSelection(planSelectionAnimation, isSelected: selectedPlanId == plan.id)
                    }
                }
            }
        }
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear { availableWidth = geo.size.width }
                    .onChange(of: geo.size.width) { availableWidth = $0 }
            }
        )
    }
}

/// Strips the `scale` animation in tightly-packed grid layouts because its
/// `scaleEffect(1.03)` creates a compositing layer that visually extends
/// ~1.5% beyond the cell's layout bounds. `glow` and `border_highlight`
/// are cell-safe and preserved.
private func safeGridAnimation(_ animation: String?) -> String? {
    animation == "scale" ? nil : animation
}

// MARK: - HorizontalPlansView

/// Side-by-side plan layout used by the `horizontal_scroll` and `carousel`
/// display styles.
///
/// Dynamically picks between two modes based on how much each card would
/// have to shrink to fit the available width:
///
///   1. **Side-by-side** (compressed width ≥ minCardWidth): equal-width
///      cards filling the full available width. Used when the compressed
///      width is still readable (≥ 140pt). Works for 2–3 plan Monthly/
///      Annual layouts on any device, and for any number of plans on iPad.
///
///   2. **Stacked fallback** (compressed width < minCardWidth): plans stack
///      vertically so every option is fully visible. Replaces the previous
///      horizontal-scroll behavior which hid plans behind a swipe gesture
///      on small screens (iPhone mini / SE) — users never discovered them.
struct HorizontalPlansView: View {
    let plans: [PaywallPlan]
    let gap: CGFloat
    let selectedPlanId: String?
    let selectPlan: (String) -> Void
    let loc: (String, String) -> String
    let sectionStyle: SectionStyleConfig?
    let cardStyle: PlanCardStyle
    let planSelectionAnimation: String?

    @State private var rowHeight: CGFloat = 0
    @State private var availableWidth: CGFloat = 0

    /// Minimum readable card width. Below this we fall back to a vertical
    /// stack instead of a horizontal scroll — hidden content is a worse
    /// failure mode than losing the side-by-side affordance.
    /// a row of PACKS ("15" over "boosts") is narrow by design, so three fit side by side on a phone.
    private var minCardWidth: CGFloat { plans.allSatisfy({ $0.packQuantity != nil }) ? 100 : 140 }

    var body: some View {
        let count = CGFloat(max(plans.count, 1))
        let totalGap = gap * max(count - 1, 0)
        let compressedWidth = max((availableWidth - totalGap) / count, 0)
        let useHorizontal = availableWidth == 0 || compressedWidth >= minCardWidth

        Group {
            if useHorizontal {
                HStack(alignment: .top, spacing: gap) {
                    ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                        PlanCard(
                            plan: plan,
                            isSelected: selectedPlanId == plan.id,
                            onSelect: { selectPlan(plan.id) },
                            planIndex: index,
                            loc: loc,
                            sectionStyle: sectionStyle,
                            cardStyle: cardStyle
                        )
                        .planSelection(
                            safeGridAnimation(planSelectionAnimation),
                            isSelected: selectedPlanId == plan.id
                        )
                        .frame(width: compressedWidth, alignment: .topLeading)
                        .background(
                            GeometryReader { innerGeo in
                                Color.clear
                                    .preference(key: PlanRowHeightPref.self, value: innerGeo.size.height)
                            }
                        )
                    }
                }
                .frame(height: rowHeight > 0 ? rowHeight : 180)
                .onPreferenceChange(PlanRowHeightPref.self) { height in
                    if abs(height - rowHeight) > 0.5 {
                        rowHeight = height
                    }
                }
            } else {
                VStack(spacing: gap) {
                    ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                        PlanCard(
                            plan: plan,
                            isSelected: selectedPlanId == plan.id,
                            onSelect: { selectPlan(plan.id) },
                            planIndex: index,
                            loc: loc,
                            sectionStyle: sectionStyle,
                            cardStyle: cardStyle
                        )
                        .planSelection(planSelectionAnimation, isSelected: selectedPlanId == plan.id)
                    }
                }
            }
        }
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear { availableWidth = geo.size.width }
                    .onChange(of: geo.size.width) { availableWidth = $0 }
            }
        )
    }
}

// MARK: - Scroll offset preference key for collapse-on-scroll

private struct PaywallScrollOffsetPrefKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

/// The paywall page's own padding.
enum PaywallPage {
    /// Around the body on every side, and beside the pinned group, when `layout.padding` is unset. Android
    /// `PAYWALL_PAGE_PADDING`, console `PAYWALL_LAYOUT_PADDING`: one figure on the three surfaces.
    static let defaultPadding: CGFloat = 24
}

/**
 The dismiss control's footprint, as a value both platforms can be held to.

 This used to be computed inline on each platform and pinned it with a SOURCE gate: a gate that reads
 the arithmetic cannot tell you the two renderers agree, only that they contain similar text. They
 did not agree — this side reserved space for a `swipe` dismiss and Android did not, so one
 authored paywall wrapped its title differently on each platform and nothing said so.

 One function, driven by the `paywall_header_close_inset` fixture on both platforms.

 `swipe` and `swipe_down` are the same control under two spellings (the legacy `type` used
 `swipe`), and it is a capsule at the top CENTRE; `text_link` sits at the bottom. Neither steals
 width from a centred title, so neither reserves. A delayed reveal reserves from the START, or the
 title reflows the moment the button appears.
 */
enum PaywallHeaderInset {
    /// The space above a header's title: 40 on EVERY header, first or below another section, as published paywalls were
    /// authored against it (a later header's negative top margin cancels it). Android / console same.
    /// a header's authored `top_inset` (clamped 0-120) replaces that figure wherever it sits: 0 closes the band under a
    /// hero, a small inset puts a nav title on the close control's row.
    static func topInset(authored: CGFloat? = nil) -> CGFloat {
        if let a = authored, a.isFinite { return min(max(a, 0), 120) }
        return 40
    }

    /// Header `text_wrap`: `balance` (trimmed, any case) wraps balanced; anything else is the greedy default.
    static func textWrap(_ raw: String?) -> String { TextWrap.resolve(raw) }

    /// The extra room a header needs above it so its title never draws on the header right above it. Everything
    /// between the two boxes is composed: the previous header's bottom margin, any gap the stack adds, this header's top
    /// margin and its top inset. Below 0 (a `-60` bottom margin over a `0` top margin), the shortfall; otherwise 0, so a shape
    /// that composes to 0 or more (the live `-40` top margins that cancel the 40) draws exactly as before. Android / console same.
    static func stackedHeaderLift(previousBottom: CGFloat, gapBetween: CGFloat, top: CGFloat, inset: CGFloat) -> CGFloat {
        max(0, -(previousBottom + gapBetween + top + inset))
    }

    /// The sections a negative margin may pull content over (or pull over others): images and other media, and the
    /// text-free spacer / divider. Every other section carries text. Android / console same.
    static let mediaSections: Set<String> = ["image", "video", "video_background", "lottie", "rive", "spacer", "divider"]

    /// Whether a section of this type carries text, so nothing may be pulled onto it and it may not be pulled onto text.
    static func isTextBearing(_ type: String?) -> Bool { !(mediaSections.contains(type ?? "")) }

    /// [stackedHeaderLift] between two text-bearing sections; 0 when either is media, so a title over a hero image keeps
    /// its overlap. `inset` is the space above a header's title (its top inset), 0 for any other section. Android / console same.
    static func stackLift(previousType: String?, type: String?, previousBottom: CGFloat, gapBetween: CGFloat, top: CGFloat, inset: CGFloat) -> CGFloat {
        guard isTextBearing(previousType), isTextBearing(type) else { return 0 }
        return stackedHeaderLift(previousBottom: previousBottom, gapBetween: gapBetween, top: top, inset: inset)
    }

    /// The horizontal padding a centred header title needs on BOTH sides, in points.
    /// `isFirstSection` false: the header sits below another section (a hero image, a chart), so the close control
    /// floats over THAT section, not beside the title, and the title keeps the whole width.
    static func resolve(_ dismiss: PaywallDismiss?, isFirstSection: Bool = true) -> CGFloat {
        guard isFirstSection else { return 0 }
        let style = dismiss?.style ?? "x_button"
        let neverDismissable = !(dismiss?.isAllowed ?? true) && (dismiss?.delaySeconds ?? 0) <= 0
        let reservesTopCorner = !neverDismissable
            && style != "text_link" && style != "swipe" && style != "swipe_down"
        guard reservesTopCorner else { return 0 }
        // Mirrors the control itself: its side inset + its box.
        let g = PaywallCloseGeometry.of(dismiss)
        return g.side + g.box
    }

    /// How far below the safe area's top the close control ends; 0 when it is not in a top corner.
    static func closeControlBottom(_ dismiss: PaywallDismiss?) -> CGFloat {
        guard resolve(dismiss) > 0 else { return 0 }
        let g = PaywallCloseGeometry.of(dismiss)
        return g.top + g.box
    }

    /// The sections that own the top of the page: the close control floats over them by design.
    static let topOwningSections: Set<String> = ["header", "image", "video_background", "lottie", "rive"]

    /**
     whether the body reserves room at its top for the close control, because its FIRST section does not own
     the top of the page. A `header` reserves its own inset beside the title, and a hero image / video / animation is
     meant to sit under a floating ✕; anything else (a plan card first, on a sheet) would have the ✕ drawn over its
     corner. Pinned by `dto_parsing/paywall_close_first_section` on both platforms. The height is this platform's
     control bottom (`closeControlBottom`).
     */
    static func reservesTopForFirstSection(_ dismiss: PaywallDismiss?, firstSectionType: String?) -> Bool {
        guard resolve(dismiss) > 0, let t = firstSectionType else { return false }
        return !topOwningSections.contains(t)
    }
}

/**
 Where the close (or the separate Back) control's box sits and how big it is, in points: `top` below the status bar's foot,
 `side` in from the screen's edge, `box` square. Unset keys keep the shipped 16 / 16 / twice the glyph; authored ones are
 clamped (`inset_top` 0-120, `inset_side` 0-60, `tile_size` 16-96). `authored` = any of the three is set: the touch area
 is then grown to at least 44 around the box. Android / console same; fixture `dto_parsing/paywall_close_geometry`.
 */
struct PaywallCloseGeometry: Equatable {
    let top: CGFloat
    let side: CGFloat
    let box: CGFloat
    let authored: Bool

    /// How far the touch area reaches past the box on every side (0 when unset, as shipped).
    var touchGrow: CGFloat { authored ? max(0, (44 - box) / 2) : 0 }

    static func of(_ d: PaywallDismiss?) -> PaywallCloseGeometry {
        resolve(size: d?.size, top: d?.insetTop, side: d?.insetSide, tile: d?.tileSize)
    }

    static func of(_ b: PaywallBackButton) -> PaywallCloseGeometry {
        resolve(size: b.size, top: b.insetTop, side: b.insetSide, tile: b.tileSize)
    }

    private static func clamped(_ v: CGFloat?, _ range: ClosedRange<CGFloat>) -> CGFloat? {
        guard let v, v.isFinite else { return nil }
        return min(max(v, range.lowerBound), range.upperBound)
    }

    private static func resolve(size: CGFloat?, top: CGFloat?, side: CGFloat?, tile: CGFloat?) -> PaywallCloseGeometry {
        let t: CGFloat? = clamped(top, 0...120)
        let s: CGFloat? = clamped(side, 0...60)
        let b: CGFloat? = clamped(tile, 16...96)
        let glyphBox: CGFloat = (size ?? 16) * 2
        let isSet: Bool = t != nil || s != nil || b != nil
        return PaywallCloseGeometry(top: t ?? 16, side: s ?? 16, box: b ?? glyphBox, authored: isSet)
    }
}

extension View {
    /// A top-corner control at its place: its touch area, then its distance from the top and the side.
    func paywallControlPlace(_ g: PaywallCloseGeometry) -> some View {
        padding(.top, g.top).padding(.horizontal, g.side).padding(.bottom, 16)
    }

    /// The button label's touch area, grown past a small box without moving anything. Unset: the label's own, as shipped.
    @ViewBuilder
    func paywallControlTouch(_ g: PaywallCloseGeometry) -> some View {
        if g.touchGrow > 0 {
            contentShape(Rectangle().inset(by: -g.touchGrow))
        } else {
            self
        }
    }
}

/// The paywall's own background colour, for any view choosing a default text colour.
private struct PaywallAccentHexKey: EnvironmentKey {
    static let defaultValue: String? = nil
}

extension EnvironmentValues {
    /// The paywall's own accent: its CTA's authored colour, for elements with no colour field of their own.
    var paywallAccentHex: String? {
        get { self[PaywallAccentHexKey.self] }
        set { self[PaywallAccentHexKey.self] = newValue }
    }
}

private struct PaywallBackgroundHexKey: EnvironmentKey {
    static let defaultValue: String? = nil
}

extension EnvironmentValues {
    var paywallBackgroundHex: String? {
        get { self[PaywallBackgroundHexKey.self] }
        set { self[PaywallBackgroundHexKey.self] = newValue }
    }
}

/// A paywall image section. Its own view so the accessibility label can be read back by a test.
struct PaywallImageSectionView: View {
    let data: PaywallSectionData?
    let style: SectionStyleConfig?
    /// The page's side padding, which a bleeding image cancels.
    var layoutPadding: CGFloat = 20
    /// The page colour a bleeding image fades into.
    var pageBackgroundHex: String? = nil
    /// how far the image reaches up past its slot (`PaywallImageTopBleed`): it grows by this and is drawn this
    /// much higher, so its foot stays put. 0 = the image as it shipped.
    var topOutdent: CGFloat = 0
    /// false: the caller applies the bleed's outdent itself, outside the section container it draws around this view, so
    /// the container bleeds with the picture (`sectionView`).
    var appliesOutdent: Bool = true

    private var bleed: PaywallImageBleed.Resolved {
        PaywallImageBleed.resolve(bleed: data?.bleed, fadeBottom: data?.fadeBottom, cornerRadius: data?.cornerRadius.map(Double.init), layoutPadding: Double(layoutPadding))
    }

    /// The picture in its box, by `image_fit` (`PaywallImageFit`), as the console previews it (`objectFit`, `maxHeight`):
    /// `cover` (unset) fills the box and crops, exactly as the section always drew; `contain` draws the whole picture,
    /// centred, in a box that hugs it at the column width, up to the authored height; `fill` stretches it to the column
    /// width and the authored height; `none` draws it at its own size, centred and clipped, in that hugging box.
    @ViewBuilder
    private func fitted(_ image: Image, outdent: Double) -> some View {
        let boxHeight = (data?.height ?? 240) + topOutdent
        switch PaywallImageFit.resolve(data?.imageFit) {
        case "contain":
            PaywallPictureBox(maxHeight: boxHeight, hugs: true) {
                image.resizable().aspectRatio(contentMode: .fit)
            }
        case "fill":
            image.resizable()
                .frame(maxWidth: .infinity)
                .frame(height: boxHeight)
        case "none":
            PaywallPictureBox(maxHeight: boxHeight, hugs: true) {
                image.resizable().aspectRatio(contentMode: .fit).hidden()
                image
            }
            .clipped()
        default:
            image
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(maxWidth: outdent > 0 ? .infinity : nil, maxHeight: boxHeight)
                .clipped()
        }
    }

    @ViewBuilder
    var body: some View {
        if data?.imageFrame != nil, PaywallPhoneFrame.isPhone(data?.imageFrame), let urlString = data?.imageUrl, let url = URL(string: urlString) {
            // the image as a phone's screen in a device frame, cut at the section's foot.
            PaywallPhoneFramedImage(url: url, data: data)
                .authoredImageAccessibility(PaywallImageAccessibility.label(data))
                .applyContainerStyle(style?.container)
        } else if let urlString = data?.imageUrl, let url = URL(string: urlString),
                  let r = PaywallImageRatioBox.ratio(data?.aspectRatio), bleed.outdent == 0, topOutdent == 0 {
            // An authored aspect ratio: the box keeps the ratio and the height is a maximum, centred (`PaywallImageRatioBox`).
            let maxH = CGFloat(data?.height ?? PaywallImageRatioBox.defaultMaxHeight)
            Color.clear
                .aspectRatio(r, contentMode: .fit)
                .frame(maxWidth: maxH * r)
                .overlay {
                    BundledAsyncPhaseImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            switch PaywallImageFit.resolve(data?.imageFit) {
                            case "contain": image.resizable().aspectRatio(contentMode: .fit)
                            case "fill": image.resizable()
                            case "none": image
                            default: image.resizable().aspectRatio(contentMode: .fill)
                            }
                        default:
                            ProgressView()
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: CGFloat(bleed.cornerRadius)))
                .frame(maxWidth: .infinity)
                .authoredImageAccessibility(PaywallImageAccessibility.label(data))
                .applyContainerStyle(style?.container)
        } else if let urlString = data?.imageUrl, let url = URL(string: urlString) {
            let b = bleed
            BundledAsyncPhaseImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    fitted(image, outdent: b.outdent)
                        .overlay(alignment: .bottom) {
                            if b.fade {
                                // into the page colour, so a following header can overlap the photo.
                                LinearGradient(colors: [Color(hex: pageBackgroundHex ?? PaywallTextDefaults.light).opacity(0), Color(hex: pageBackgroundHex ?? PaywallTextDefaults.light)],
                                               startPoint: .top, endPoint: .bottom)
                                    .frame(height: (data?.height ?? 240) * 0.4)
                                    .allowsHitTesting(false)
                                    .accessibilityIdentifier("paywall.image.fade")
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: CGFloat(b.cornerRadius)))
                default:
                    // the section's whole box while the picture loads (or if it fails), as a loaded cover image fills it:
                    // the container the section wrapper draws around it is the authored box, full-bleed under a bleed.
                    ProgressView().frame(maxWidth: .infinity).frame(height: (data?.height ?? 240) + topOutdent)
                }
            }
            .authoredImageAccessibility(PaywallImageAccessibility.label(data))
            .applyContainerStyle(style?.container)
            // edge to edge: cancel the page's side padding (and, with `bleed_top` first, the top padding and status bar).
            .padding(.horizontal, appliesOutdent ? -CGFloat(b.outdent) : 0)
            .padding(.top, appliesOutdent ? -topOutdent : 0)
        }
    }
}

/// A paywall image section with an `aspect_ratio` (`16:9`, `4:3`, `1:1`) draws a box of exactly that ratio and its
/// `height` (240 when unset) is a MAXIMUM: width = min(column, height x ratio), height = width / ratio, centred. A bled
/// image, a `bleed_top` hero and a phone frame keep their own band or frame. Shared contract
/// `render-contract/paywall_image_box.contract.json`.
enum PaywallImageRatioBox {
    static let defaultMaxHeight: Double = 240

    static func ratio(_ raw: String?) -> CGFloat? {
        switch raw {
        case "16:9": return 16.0 / 9.0
        case "4:3": return 4.0 / 3.0
        case "1:1": return 1.0
        default: return nil
        }
    }

    static func resolve(columnWidth: CGFloat, height: Double?, aspectRatio: String?,
                        bleed: Bool = false, heroTop: Bool = false, imageFrame: String? = nil,
                        hasPicture: Bool = true) -> CGRect? {
        // No picture (an empty or unset image_url): the section draws nothing, whatever its height, ratio or bleed.
        guard hasPicture else { return .zero }
        guard let r = ratio(aspectRatio), !bleed, !heroTop, !PaywallPhoneFrame.isPhone(imageFrame) else { return nil }
        let width = min(columnWidth, CGFloat(height ?? defaultMaxHeight) * r)
        return CGRect(x: (columnWidth - width) / 2, y: 0, width: width, height: width / r)
    }
}

/**
 A paywall image section's `image_fit`, as the console previews it (`objectFit: image_fit ?? 'cover'`):
 `cover` fills the box and crops (unset, an unknown value or a non-string; how every image section drew before),
 `contain` draws the whole picture, `fill` stretches it, `none` draws it at its own size. Case and surrounding spaces
 are ignored. A short strip authored `contain` (a row of rating stars 16 high) was cropped to the full width, so the
 middle slice of each star filled the row as a wide trapezoid. Android `PaywallImageFit`; fixture
 `dto_parsing/paywall_image_fit`.
 */
enum PaywallImageFit {
    static func resolve(_ raw: Any?) -> String {
        guard let s = raw as? String else { return "cover" }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return ["contain", "fill", "none"].contains(t) ? t : "cover"
    }

    /// Whether the box hugs the picture's own height at the column width (up to the authored height): `contain`, `none`.
    static func hugsPicture(_ raw: Any?) -> Bool {
        let t = resolve(raw)
        return t == "contain" || t == "none"
    }
}

/**
 The box a contained picture is drawn in: the column's width, and the FIRST subview's height at that width (a resizable,
 aspect-fit copy of the picture, so the picture's own height at the column width), capped at `maxHeight`. Every subview
 is then offered that box and centred in it. A plain `.frame(maxHeight:)` cannot do this inside a scroll view: it offers
 the picture no height, so the picture takes its full height at the column width and overflows the cap.
 */
struct PaywallPictureBox: Layout {
    let maxHeight: CGFloat
    let hugs: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let first = subviews.first else { return .zero }
        let width = proposal.width ?? first.sizeThatFits(.unspecified).width
        guard hugs else { return CGSize(width: width, height: maxHeight) }
        let own = first.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        return CGSize(width: width, height: min(max(0, own), maxHeight))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for v in subviews {
            v.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center,
                    proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
        }
    }
}

/**
 how far an image section reaches up past its slot: the page's top padding plus the status bar's height
 (`layoutPadding + statusInset`) when `bleed_top` is true and the image is the first body section, so a hero runs to
 the top edge with no band above it; else 0 (the image as it shipped). Negative insets count as 0. Console
 `imageTopBleed`, Android `PaywallImageTopBleed`; fixture `dto_parsing/paywall_image_top_bleed`.
 */
enum PaywallImageTopBleed {
    static func resolve(bleedTop: Bool?, isFirstBodySection: Bool, layoutPadding: Double, statusInset: Double) -> Double {
        guard bleedTop == true, isFirstBodySection else { return 0 }
        return max(0, layoutPadding) + max(0, statusInset)
    }
}

/**
 the device an `image_frame: "phone"` image section is drawn in, for a column `columnWidth` wide: nil for no frame
 (absent, or any other value: the image as it shipped). `image_frame_width` is the device's width as % of the column
 (40–100, default 80); the bezel, corner radii and top pill are whole points from that width; `image_frame_color` is the
 bezel (default #111111). Console `resolvePhoneFrame`, Android `PaywallPhoneFrame`; fixture `dto_parsing/paywall_image_phone_frame`.
 */
enum PaywallPhoneFrame {
    struct Resolved: Equatable {
        let width: Double
        let bezel: Double
        let outerRadius: Double
        let screenRadius: Double
        let pillWidth: Double
        let pillHeight: Double
        let color: String
    }

    static let defaultWidth = 80.0
    static let defaultColor = "#111111"

    static func isPhone(_ frame: String?) -> Bool { frame?.trimmingCharacters(in: .whitespaces).lowercased() == "phone" }

    static func resolve(frame: String?, widthPercent: Double?, color: String?, columnWidth: Double) -> Resolved? {
        guard isPhone(frame) else { return nil }
        let pct = min(max(widthPercent ?? defaultWidth, 40), 100)
        let width = (max(0, columnWidth) * pct / 100).rounded()
        let bezel = max(4, (width * 0.035).rounded())
        let outer = (width * 0.15).rounded()
        let ink = color?.trimmingCharacters(in: .whitespaces)
        return Resolved(width: width, bezel: bezel, outerRadius: outer, screenRadius: max(0, outer - bezel),
                        pillWidth: (width * 0.3).rounded(), pillHeight: max(8, (width * 0.03).rounded()),
                        color: (ink?.isEmpty == false) ? ink! : defaultColor)
    }
}

/// the framed image: a bezel-coloured device `frame.width` wide, the photo filling its screen from the top, a
/// pill at the screen's top, the device running past the section's foot and cut there (`height`, default 240).
struct PaywallPhoneFramedImage: View {
    let url: URL
    let data: PaywallSectionData?

    var body: some View {
        let sectionHeight = data?.height ?? 240
        GeometryReader { geo in
            if let f = PaywallPhoneFrame.resolve(frame: data?.imageFrame, widthPercent: data?.imageFrameWidth,
                                                 color: data?.imageFrameColor, columnWidth: Double(geo.size.width)) {
                let w = CGFloat(f.width), bezel = CGFloat(f.bezel)
                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: CGFloat(f.outerRadius), style: .continuous)
                        .fill(Color(hex: f.color))
                    BundledAsyncPhaseImage(url: url) { phase in
                        if case .success(let image) = phase {
                            image.resizable().aspectRatio(contentMode: .fill)
                        } else {
                            Color.white
                        }
                    }
                    .frame(width: w - 2 * bezel, height: sectionHeight + CGFloat(f.outerRadius) - bezel, alignment: .top)
                    .clipShape(RoundedRectangle(cornerRadius: CGFloat(f.screenRadius), style: .continuous))
                    .padding(.top, bezel)
                    Capsule().fill(Color(hex: f.color))
                        .frame(width: CGFloat(f.pillWidth), height: CGFloat(f.pillHeight) * 2)
                        .offset(y: bezel - CGFloat(f.pillHeight))
                        .accessibilityIdentifier("paywall.image.phone_pill")
                }
                .frame(width: w, height: sectionHeight + CGFloat(f.outerRadius), alignment: .top)
                .frame(width: geo.size.width, height: sectionHeight, alignment: .top)
                .clipped()
            }
        }
        .frame(height: sectionHeight)
    }
}

/**
 an image section that BLEEDS: edge to edge, with no side inset and no corner radius, and optionally fading
 into the page at its foot (`fade_bottom`) so the header after it can overlap the photo. Without `bleed` it is the inset,
 rounded image it always was (`corner_radius`, default 12). Pinned by `dto_parsing/paywall_rebuild_looks` (Android
 `PaywallImageBleed`, console `paywall-rebuild-looks.ts`).
 */
enum PaywallImageBleed {
    struct Resolved: Equatable { let outdent: Double; let cornerRadius: Double; let fade: Bool }

    static func resolve(bleed: Bool?, fadeBottom: Bool?, cornerRadius: Double?, layoutPadding: Double) -> Resolved {
        guard bleed == true else { return Resolved(outdent: 0, cornerRadius: cornerRadius ?? 12, fade: false) }
        return Resolved(outdent: max(0, layoutPadding), cornerRadius: 0, fade: fadeBottom == true)
    }
}



/**
 The gap an unmargined paywall section leaves below itself (`layout.spacing`), except around a SPACER, which carries its
 own height as the whole gap, as the console draws it: a spacer takes no spacing below it, and a section right above a
 spacer takes none either, unless it is a header (the console's header pads the spacing below itself whatever follows).
 Owner, 9 Dec: spacers and dividers carry their own spacing. Fixture `paywall_spacer_spacing`.
 */
enum PaywallSectionSpacing {
    /// no gap below any section (a header's spacing is part of its box, `PaywallSectionBox`). Kept as the
    /// seam `paywall_spacer_spacing` drives; Android `PaywallSectionSpacing.below` returns the same.
    static func defaultBottom(type: String, nextType: String?, spacing: CGFloat) -> CGFloat {
        PaywallSectionBox.sectionGap
    }
}
