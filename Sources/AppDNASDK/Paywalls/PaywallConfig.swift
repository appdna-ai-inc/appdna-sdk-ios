import Foundation

/// Codable structs matching Firestore PaywallConfig schema.
struct PaywallConfig: Codable {
    let id: String?
    let name: String?
    var layout: PaywallLayout?
    private var _sections: [PaywallSection]?
    var plans: [PaywallPlan]?
    let cta: PaywallCTA?
    let dismiss: PaywallDismiss?
    let background: PaywallBackground?
    let placement: String?
    let placement_label: String?
    let version: Int?
    // Design tokens
    let animation: AnimationConfig?
    var localizations: [String: [String: String]]?
    let default_locale: String?
    // Rich media
    let haptic: HapticConfig?
    let particle_effect: ParticleEffect?
    // Post-purchase actions
    let post_purchase: PostPurchaseConfig?
    // Audience-based targeting
    let audience_rules: AnyCodable?
    /// The item whose content this paywall is serving while Serve instead has swapped it.
    /// Absent otherwise. Read only to stamp events (`ContentStamp`).
    var served_from: ServedFrom? = nil
    /// This paywall with its `dark` maps merged in, decoded beside it; nil when it has none. Not a
    /// coding key: it is derived from the document, never stored in it. Drawn through `resolved(for:)`.
    var darkVariant: PaywallDarkVariantBox? = nil

    enum CodingKeys: String, CodingKey {
        case id, name, layout, _sections = "sections", plans, cta, dismiss, background
        case placement, placement_label, version, served_from
        case animation = "animation_config"
        case localizations, default_locale
        case haptic, particle_effect, post_purchase
        case audience_rules
    }

    /// Sections resolved from top-level or inside layout (non-optional for renderer compat)
    var sections: [PaywallSection] {
        _sections ?? layout?.sections ?? []
    }

    /**
     A copy with the STORE's price on every plan, wherever that plan lives.

     The root `plans` array, the top-level `sections`, and `layout.sections` are three places a
     paywall's plans can be written, and the renderer reads whichever is present. Applying to one
     of them is the same as applying to none on a document that used another — which is exactly
     what the first version did, and what `StorePriceRenderTests` caught by comparing what the
     view actually drew.

     An empty map returns `self` untouched: a failed or timed-out lookup must change nothing.
     */
    func applyingStorePrices(_ prices: [String: String]) -> PaywallConfig {
        guard !prices.isEmpty else { return self }
        func priced(_ list: [PaywallPlan]?) -> [PaywallPlan]? {
            list?.map { plan in
                var copy = plan
                copy.resolvedStorePrice = plan.productId.flatMap { prices[$0] }
                return copy
            }
        }
        func priced(_ list: [PaywallSection]?) -> [PaywallSection]? {
            list?.map { section in
                guard section.type == "plans", let plans = section.data?.plans else { return section }
                var copy = section
                copy.setPlans(priced(plans))
                return copy
            }
        }
        var out = self
        out.plans = priced(plans)
        out._sections = priced(_sections)
        out.layout?.sections = priced(layout?.sections)
        return out
    }

    /**
     A copy with the STORE's ISO billing period on every plan, wherever that plan lives.

     🔴 Deliberately the same THREE assignments as `applyingStorePrices`, including `_sections` and
     `layout?.sections`. The first version of the price substitution mapped only the root `plans`
     array, while every real paywall carries its plans in `layout.sections[].config.plans` — so the
     feature passed its fixture, passed its live-StoreKit test, and reached nothing on screen.
     Walking fewer places here would repeat that exactly.
     */
    /**
     A copy with the STORE's free-trial period on every eligible plan.

     The same three assignments as `applyingStorePrices` and `applyingStorePeriods`, for the reason
     recorded on those: the first price substitution walked only the root `plans` array and so reached
     no real paywall.
     */
    func applyingStoreTrials(_ trials: [String: String]) -> PaywallConfig {
        guard !trials.isEmpty else { return self }
        func trialed(_ list: [PaywallPlan]?) -> [PaywallPlan]? {
            list?.map { plan in
                var copy = plan
                copy.resolvedStoreTrial = plan.productId.flatMap { trials[$0] }
                return copy
            }
        }
        func trialed(_ list: [PaywallSection]?) -> [PaywallSection]? {
            list?.map { section in
                guard section.type == "plans", let plans = section.data?.plans else { return section }
                var copy = section
                copy.setPlans(trialed(plans))
                return copy
            }
        }
        var out = self
        out.plans = trialed(plans)
        out._sections = trialed(_sections)
        out.layout?.sections = trialed(layout?.sections)
        return out
    }

    func applyingStorePeriods(_ periods: [String: String]) -> PaywallConfig {
        guard !periods.isEmpty else { return self }
        func timed(_ list: [PaywallPlan]?) -> [PaywallPlan]? {
            list?.map { plan in
                var copy = plan
                copy.resolvedStorePeriod = plan.productId.flatMap { periods[$0] }
                return copy
            }
        }
        func timed(_ list: [PaywallSection]?) -> [PaywallSection]? {
            list?.map { section in
                guard section.type == "plans", let plans = section.data?.plans else { return section }
                var copy = section
                copy.setPlans(timed(plans))
                return copy
            }
        }
        var out = self
        out.plans = timed(plans)
        out._sections = timed(_sections)
        out.layout?.sections = timed(layout?.sections)
        return out
    }

    /**
     Everything the store answered, applied the way the presenter applies it: price, period, trial,
     numeric amount, and THEN the savings figure over the prices that result. One function so the
     presenter and the tests that render its output cannot drift apart.

     A trial is present only for a product this user is ELIGIBLE for (see `StoreFacts.trialIso`).
     An empty map still fills `{{savings_percent}}`, from the authored prices that will be drawn.
     */
    func applyingStoreFacts(_ facts: [String: StorePriceLookup.StoreFacts]) -> PaywallConfig {
        var out = applyingStorePrices(facts.compactMapValues(\.price))
            .applyingStorePeriods(facts.compactMapValues(\.periodIso))
            .applyingStoreTrials(facts.compactMapValues(\.trialIso))
            .applyingStoreAmounts(facts.compactMapValues(\.amount))
            .applyingSavings()
        // 🔴 The dark variant is a second config, and every copy above carried it over UNCHANGED, so a
        // dark-mode device drew the authored prices while a light one drew the store's — the store-price shape again, one
        // level down. It gets the same substitution; its own `darkVariant` is nil, so this does not recurse further.
        out.darkVariant = darkVariant.map { PaywallDarkVariantBox($0.config.applyingStoreFacts(facts)) }
        return out
    }

    /// A copy with the store's NUMERIC price on every plan, wherever that plan lives — the same
    /// three places as `applyingStorePrices`, for the reason recorded there.
    func applyingStoreAmounts(_ amounts: [String: Double]) -> PaywallConfig {
        guard !amounts.isEmpty else { return self }
        func valued(_ list: [PaywallPlan]?) -> [PaywallPlan]? {
            list?.map { plan in
                var copy = plan
                copy.resolvedStoreAmount = plan.productId.flatMap { amounts[$0] }
                return copy
            }
        }
        func valued(_ list: [PaywallSection]?) -> [PaywallSection]? {
            list?.map { section in
                guard section.type == "plans", let plans = section.data?.plans else { return section }
                var copy = section
                copy.setPlans(valued(plans))
                return copy
            }
        }
        var out = self
        out.plans = valued(plans)
        out._sections = valued(_sections)
        out.layout?.sections = valued(layout?.sections)
        return out
    }

    /**
     A copy with every `{{savings_percent}}` filled from the prices each plan list DRAWS, and every
     text whose figure cannot be known removed (`PlanSavings`). Run AFTER the store substitutions.

     Each list is computed against its own siblings, in the same three places as the store walk.
     The plan-text localizations (`plan.<i>.badge`, `plan.<i>.savings`) are filled too, against the
     list the renderer draws in the order it draws it: the renderer's `loc` interpolates every
     `{{…}}` through `TemplateEngine`, which knows no `savings_percent` and would draw a translated
     "Save {{savings_percent}}" as "Save ".
     */
    func applyingSavings() -> PaywallConfig {
        func saved(_ list: [PaywallSection]?) -> [PaywallSection]? {
            list?.map { section in
                guard section.type == "plans", let plans = section.data?.plans else { return section }
                var copy = section
                copy.setPlans(PlanSavings.apply(plans))
                return copy
            }
        }
        var out = self
        out.plans = plans.map(PlanSavings.apply)
        out._sections = saved(_sections)
        out.layout?.sections = saved(layout?.sections)

        guard let locs = localizations, locs.values.contains(where: { table in table.values.contains(where: { PlanSavings.hasToken($0) }) }) else { return out }
        let rawDrawn = sections.first(where: { $0.type == "plans" })?.data?.plans ?? []
        let drawn = PlanSavings.percents(PaywallPlanOrder.sorted(rawDrawn.isEmpty ? (plans ?? []) : rawDrawn))
        out.localizations = locs.mapValues { table in
            var t: [String: String] = [:]
            for (key, value) in table {
                guard PlanSavings.hasToken(value) else { t[key] = value; continue }
                let parts = key.split(separator: ".")
                let pct: Int? = (parts.count == 3 && parts[0] == "plan" && (parts[2] == "badge" || parts[2] == "savings"))
                    ? Int(parts[1]).flatMap { $0 >= 0 && $0 < drawn.count ? drawn[$0] : nil }
                    : nil
                // Unfillable: the key is dropped, so the plan's own (already filled, or hidden) text stands.
                if let filled = PlanSavings.fill(value, percent: pct) { t[key] = filled }
            }
            return t
        }
        return out
    }
}

struct PaywallLayout: Codable {
    let type: String? // "stack", "grid", "carousel"
    let spacing: CGFloat?
    let padding: CGFloat?
    let footer_padding: CGFloat?  // Bottom padding for CTA/footer zone (default 8)
    /// `scroll_cue`: false draws no overflow scroll cue above the pinned group. Unset = the cue.
    let scroll_cue: Bool?
    /// Full screen (default), a bottom sheet or a centred card over the app, with its backdrop.
    let presentation: SurfacePresentationConfig?
    // A section with a bad field costs that section, not the whole paywall.
    @LenientArray var sections: [PaywallSection]?
    let background: PaywallBackground?
    let global_style: AnyCodable?
    /// One of 12 plan display styles: vertical_stack, horizontal_scroll, radio_list, pill_selector,
    /// segmented_toggle, comparison_cards, feature_matrix, pricing_table, timeline, tier_ladder,
    /// interactive_slider, mini_cards. Falls back to `type` mapping when nil.
    let plan_display_style: String?
}

struct PaywallSection: Codable {
    let _type: String?
    let id: String?
    private var _data: PaywallSectionData?
    private var _config: PaywallSectionData?
    // Per-section styling
    let style: SectionStyleConfig?
    /// When true, this section fades out and collapses to 0 height as the user scrolls.
    let collapse_on_scroll: Bool?
    /**
     Which zone this section lives in: "body" (scrolls) or "bottom" (pinned with the CTA).

     Until now only the `cta` section, and a `legal` placed after it, could be pinned — so a
     paywall's plan tiles scrolled away while the button that buys them stayed. On a short screen
     that leaves the user choosing between options they cannot see.

     Absent means "body", so every paywall written before this renders exactly as it did.
     */
    let zone: String?

    /// Non-optional accessor defaulting to "unknown" when Firestore omits the field.
    var type: String { _type ?? "unknown" }

    /// Section data — server writes as "config", SDK historically used "data". Accept both.
    var data: PaywallSectionData? { _data ?? _config }

    /// Replace this section's plans, in whichever of the two keys carries them.
    ///
    /// 🔴 A paywall's plans live in `layout.sections[].config.plans`, not at the document root, and
    /// the renderer reads them from there (`config.sections.first(type: "plans")?.data?.plans ??
    /// config.plans`). The first version of the store-price substitution mapped ONLY the root
    /// array, so on every real paywall the lookup ran, resolved, and reached nothing. It took
    /// rendering the view and comparing pixels to see it — the fixture and the live-StoreKit test
    /// both passed throughout, because neither of them draws.
    mutating func setPlans(_ newPlans: [PaywallPlan]?) {
        if _data != nil { _data?.plans = newPlans }
        if _config != nil { _config?.plans = newPlans }
    }

    /**
     the section's config as a plain dictionary, kept only for a `chart` section: its points and settings are
     read by `ChartModel` (the same keys as the chart content block's `field_config`), not by `PaywallSectionData`.
     */
    private(set) var chartConfig: [String: Any]? = nil

    enum CodingKeys: String, CodingKey {
        case _type = "type"
        case id
        case _data = "data"
        case _config = "config"
        case style
        case collapse_on_scroll
        case zone
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        _type = try c.decodeIfPresent(String.self, forKey: ._type)
        id = try c.decodeIfPresent(String.self, forKey: .id)
        _data = try c.decodeIfPresent(PaywallSectionData.self, forKey: ._data)
        _config = try c.decodeIfPresent(PaywallSectionData.self, forKey: ._config)
        style = try c.decodeIfPresent(SectionStyleConfig.self, forKey: .style)
        collapse_on_scroll = try c.decodeIfPresent(Bool.self, forKey: .collapse_on_scroll)
        zone = try c.decodeIfPresent(String.self, forKey: .zone)
        if _type == "chart" {
            let fromData: [String: AnyCodable]? = (try? c.decodeIfPresent([String: AnyCodable].self, forKey: ._data)) ?? nil
            let fromConfig: [String: AnyCodable]? = (try? c.decodeIfPresent([String: AnyCodable].self, forKey: ._config)) ?? nil
            chartConfig = (fromData ?? fromConfig)?.mapValues(\.value)
        }
    }

    init(_type: String?, id: String?, data: PaywallSectionData?, style: SectionStyleConfig?, collapse_on_scroll: Bool?, zone: String?, chartConfig: [String: Any]? = nil) {
        self._type = _type; self.id = id; self._data = data; self._config = nil; self.style = style
        self.collapse_on_scroll = collapse_on_scroll; self.zone = zone; self.chartConfig = chartConfig
    }
}

struct PaywallSectionData: Codable {
    // Header
    let title: String?
    let subtitle: String?
    let imageUrl: String?
    /// Header graphic alignment: "leading" | "center" (default) | "trailing".
    let imageAlignment: String?
    /// Max height for the header graphic (default 200).
    let imageMaxHeight: CGFloat?
    let title_style: TextStyleConfig?
    let subtitle_style: TextStyleConfig?
    /// Header `text_wrap`: `balance` wraps the title and subtitle balanced; unset is greedy.
    let textWrap: String?

    // Features
    let features: [String]?

    // Plans
    var plans: [PaywallPlan]?

    // CTA
    let cta: PaywallCTA?

    // Social proof
    let rating: Double?
    /// Lenient: a generated or hand-edited document can carry display text here (`"12,400+"`), and a
    /// strict `Int` threw away the whole social-proof section. Android drops only this field, and now so does iOS.
    @LenientScalar var reviewCount: Int?
    let testimonial: String?
    let subType: String?       // "app_rating", "countdown", "trial_badge"
    let countdownSeconds: Int?
    /// award / stats / logos items (`SocialProofVariants.resolve`). Any JSON decodes; the resolver keeps what it can draw.
    let proofItems: AnyCodable?
    let text: String?
    let restoreText: String?        // CTA section: restore purchase text
    let showRestore: Bool?          // CTA section: show restore button
    let restorePosition: String?    // CTA section: "above" | "below" (default: "below")
    let restoreTextColor: String?   // CTA section: restore link text color
    /// Restore's own fill + radius, the pair the CTA already has.
    let restoreBgColor: String?
    let restoreCornerRadius: Double?
    /// The gap between the CTA button and the Restore link. Was a
    /// hardcoded `VStack(spacing: 8)` here, `Spacer(8.dp)` on Android and `mt-2` in the preview,
    /// with no way to author it. Unset keeps 8 on every surface.
    let restoreGap: CGFloat?
    /// What the CTA and the restore link DO. Unset keeps today's
    /// behaviour exactly: the CTA purchases, the restore link restores.
    let ctaAction: String?
    let restoreAction: String?
    /// The link the CTA / the restore link opens when its action is `link`. The console offered
    /// "Open a link" for both with nowhere to type the link, so the action did nothing.
    let ctaUrl: String?
    let restoreUrl: String?
    /// Additional buttons, rendered under the CTA in order.
    let extraButtons: [PaywallExtraButton]?
    let restoreFontSize: Double?    // CTA section: restore link font size

    // Guarantee
    let guaranteeText: String?

    // Image section
    let height: CGFloat?
    let cornerRadius: CGFloat?
    /// the image runs edge to edge (no side inset, no corner radius): `PaywallImageBleed`.
    let bleed: Bool?
    /// with `bleed`, the photo fades into the page at its foot so a following header can overlap it.
    let fadeBottom: Bool?
    /// as the first body section, the image runs up under the status bar (`PaywallImageTopBleed`).
    var bleedTop: Bool? = nil
    /// `image_frame: "phone"`: the image as a phone's screen in a device frame (`PaywallPhoneFrame`).
    var imageFrame: String? = nil
    /// the framed device's width, % of the column (40–100, default 80).
    var imageFrameWidth: Double? = nil
    /// the bezel's colour (default #111111).
    var imageFrameColor: String? = nil
    /// How the picture fills its box (`PaywallImageFit`): `cover` (unset), `contain`, `fill`, `none`.
    /// Lenient: a value that is not a string reads as unset, so it never drops the section.
    @LenientScalar var imageFit: String? = nil
    /// `aspect_ratio` (`16:9`, `4:3`, `1:1`): the box keeps the ratio and the height is a maximum (`PaywallImageRatioBox`).
    @LenientScalar var aspectRatio: String? = nil

    // Spacer section
    let spacerHeight: CGFloat?

    // Testimonial section
    /// The console content tab's quote / author look (`config.quote_style` / `author_style`): read when the section's
    /// `style.elements.quote` / `author_name` carries no text style (`PaywallTestimonialStyle`).
    let quote_style: TextStyleConfig?
    let author_style: TextStyleConfig?
    let quote: String?
    let authorName: String?
    let authorRole: String?
    let avatarUrl: String?
    /// `minimal` testimonial: the author as a pill of this colour (no dash). Unset = "— name".
    let authorBgColor: String?

    // Rich media in paywall sections
    let lottieUrl: String?
    let lottieLoop: Bool?
    let lottieSpeed: Double?
    let lottieHeight: CGFloat?
    let videoUrl: String?
    let videoThumbnailUrl: String?
    let videoHeight: CGFloat?
    /// A video section plays muted on its own when true (Android has read it since the section shipped).
    let videoAutoplay: Bool?
    /// And loops.
    let videoLoop: Bool?
    let riveUrl: String?
    let riveStateMachine: String?

    // Countdown section
    let variant: String?           // digital | circular | flip | bar
    let durationSeconds: Int?
    let targetDatetime: String?
    let showDays: Bool?
    let showHours: Bool?
    let showMinutes: Bool?
    let showSeconds: Bool?
    let labels: [String: String]?
    let onExpireAction: String?    // hide | show_expired_text | auto_advance
    let expiredText: String?
    let accentColor: String?
    /// social_proof `trial_badge`: the badge's colour (console "Badge Color"). Unset: the paywall's accent.
    var badgeColor: String? = nil
    let backgroundColor: String?
    let fontSize: CGFloat?
    let alignment: String?

    // Legal section
    let color: String?
    let links: [PaywallLink]?
    /// `false` (or "false") draws the legal text's links with no underline; unset keeps them underlined.
    var linkUnderline: AnyCodable? = nil

    // Divider section
    let thickness: CGFloat?
    /// A DIVIDER's line style, and it maps from the bare key `style` — which the console also
    /// uses for a per-element style MAP on header / features / plans / legal sections. Four
    /// sections of one ACTIVE paywall threw here and iOS dropped the whole paywall; Android read
    /// null and rendered. Lenient now: an object yields nil and the divider takes its default.
    @LenientScalar var lineStyle: String?         // solid | dashed | dotted
    /// An image section's alt text (the console's "Alt Text"): the image's accessibility label.
    /// Read through `PaywallImageAccessibility.label(_:)`. Lenient: a non-string is ignored.
    @LenientScalar var alt: String?
    let marginTop: CGFloat?
    let marginBottom: CGFloat?
    let marginHorizontal: CGFloat?
    let labelText: String?
    let labelColor: String?
    let labelBgColor: String?
    let labelFontSize: CGFloat?
    /*
     * The countdown's four remaining console controls. The editor has offered Label Font
     * Weight, Digit Size, Digit Font Weight and Text Color since the section existed; no renderer
     * on any platform read them, so eight of its ten controls wrote keys nothing looked at.
     *
     * `textColor` is the DIGITS' colour — the label has `labelColor` — which is why the console
     * control is relabelled "Digit Color". Unset, all four keep the values `CountdownTimerView`
     * had hard-coded: 22pt bold in the page-readable ink, and a semibold label.
     */
    let labelFontWeight: String?
    let digitFontSize: CGFloat?
    let digitFontWeight: String?
    let textColor: String?

    // Sticky footer section
    let ctaText: String?
    let ctaBgColor: String?
    let ctaTextColor: String?
    let ctaCornerRadius: CGFloat?
    let ctaHeight: CGFloat?
    let ctaFontSize: CGFloat?
    /// CTA text font weight (console "Font Weight" = cta_font_weight): normal | medium | semibold | bold.
    /// Applied only when no Style-tab button text_style weight is set. Parity with Android + the preview.
    let ctaFontWeight: String?
    let secondaryText: String?
    let secondaryAction: String?   // restore | link
    let secondaryUrl: String?
    let legalText: String?
    /// The sticky footer's Subtitle was drawn at a HARDCODED 10pt on both
    /// natives and in the preview, honouring no authored size or colour. The console's
    /// "Subtitle Style" controls had been removed with a note to re-add them "once natives+preview
    /// support per-legal typography" — this is that support. Unset keeps 10pt / `.secondary`, so
    /// no published paywall changes.
    let legalFontSize: CGFloat?
    let legalTextColor: String?
    let blurBackground: Bool?
    let padding: CGFloat?

    // Carousel section
    let pages: [PaywallCarouselPage]?
    let autoScroll: Bool?
    let autoScrollIntervalMs: Int?
    let showIndicators: Bool?
    let indicatorColor: String?
    let indicatorActiveColor: String?

    // Timeline / Icon grid items (shared JSON key "items")
    let items: [PaywallGenericItem]?
    let lineColor: String?
    let completedColor: String?
    let currentColor: String?
    let upcomingColor: String?
    let showLine: Bool?
    let compact: Bool?

    // Icon grid / comparison table columns
    // Int for icon_grid (column count), [String] for comparison_table (column labels)
    let columns: AnyCodable?
    let iconSize: CGFloat?
    let iconColor: String?
    /// Direct text color for feature list items — takes priority over
    /// `style.elements.item_text.text_style.color`. Exposed in the console
    /// Content tab so users don't have to drop into the Style tab.
    let itemTextColor: String?
    /// The feature subtitle's own type, and the shape an item image is clipped to. Section-
    /// level for the same reason `itemTextColor` is: one setting keeps every subtitle in a paywall
    /// looking alike, which is the concern that got subtitles removed from these items in April.
    let itemSubtitleColor: String?
    let itemSubtitleFontSize: CGFloat?
    let itemImageShape: String?
    /// The cross drawn on an EXCLUDED feature item. Authorable — a fixed red is unreadable on a red paywall.
    let itemExcludedColor: String?
    let iconBgColor: String?       // Circle bg behind feature icons (screenshot 10)
    let iconBgOpacity: CGFloat?    // Circle opacity (default 0.15)
    let iconBgSize: CGFloat?       // Circle diameter (default 32)
    let spacing: CGFloat?

    // FAQ / accordion section: question rows that expand to their answer. Lenient: one bad item costs that item.
    @LenientArray var faqItems: [PaywallFaqItem]?
    let expandFirst: Bool?
    let questionColor: String?
    let answerColor: String?
    // (the hairline colour is the section's existing `dividerColor` / `divider_color`, shared with the divider section)

    // Comparison table section
    let tableColumns: [PaywallTableColumn]?
    let tableRows: [PaywallTableRow]?
    let checkColor: String?
    let crossColor: String?
    let highlightColor: String?
    let borderColor: String?
    /// the table's own styling, which the console authored and no renderer read. Resolved by
    /// `PaywallComparisonTableStyle`, the only reader.
    let featureHeader: String?
    let headerBgColor: String?
    let headerTextColor: String?
    let headerFontSize: CGFloat?
    let headerFontWeight: String?
    let cellTextColor: String?
    let cellFontSize: CGFloat?
    let cellFontWeight: String?
    let rowAltBgColor: String?
    let partialColor: String?
    /// The console's corner key for this section; `corner_radius` wins when both are present.
    let borderRadius: CGFloat?

    // Promo input section
    let placeholder: String?
    let buttonText: String?
    let successText: String?
    let errorText: String?

    // Toggle section
    let label: String?
    let description: String?
    let defaultValue: Bool?
    let onColor: String?
    let offColor: String?
    let labelColorVal: String?
    let descriptionColor: String?
    let icon: String?
    /*
     `affects_price` was REMOVED here. It was declared on this model and on Android's,
     read by NEITHER renderer, and written by no console control: a dead key in a PUBLIC model.
     *
     The owner's call (2026-10-22) was to remove rather than build, and the reason is worth keeping
     where someone would be tempted to re-add it: unlike the styling keys that were built out, a toggle
     that recomposes a DISPLAYED PRICE is money. A wrong composition rule misquotes what a user is
     charged, and the store-price ladder would have to compose too. It is only a decode, so it
     comes back cheaply the day add-on pricing is actually designed.
     */

    // Reviews carousel section
    let reviews: [PaywallReview]?
    let showRatingStars: Bool?
    let starColor: String?

    // Section layout/orientation
    let layout: String?              // testimonial: card/quote/minimal; countdown: boxed/inline/banner
    let orientation: String?         // timeline: vertical/horizontal

    // Plan display style (per-section override)
    let planDisplayStyle: String?

    // Show flags for plan enrichment
    let showPlanIcons: Bool?
    let showPlanImages: Bool?
    let showPlanSubtitles: Bool?
    let showPlanFeatures: Bool?
    let showSavings: Bool?

    // Multi-card section
    let cards: [PaywallCardItem]?
    let cardColumns: Int?

    // Feature columns/gap (items come from existing 'items' field, parsed as PaywallFeatureItem)
    let featureColumns: Int?
    let featureGap: CGFloat?

    // CTA gradient
    let ctaGradient: PaywallGradient?

    /// A consent checkbox above the CTA (`cta` section). A non-blank `consent_text` draws the box unticked, and the CTA
    /// stays disabled until it is ticked (`PaywallPurchaseElements`). The text may carry an inline markdown link.
    let consentText: String?
    let consentCheckboxColor: String?
    let consentTextColor: String?
    let consentLinkColor: String?
    let consentFontSize: CGFloat?
    /// the consent box's shape (`square` / `circle`), size (16-40) and whether the gated CTA is faded.
    let consentCheckboxShape: String?
    let consentCheckboxSize: CGFloat?
    let consentDimsCta: Bool?
    /// the unticked ring's colour (blank = the text ink at 50%) and the ring's width on both states (1-4, default 1.5).
    let consentCheckboxBorderColor: String?
    let consentCheckboxBorderWidth: CGFloat?
    /// The space between the consent row and the CTA under it (0-40); unset keeps today's. `PaywallPurchaseElements.consentGap`.
    let consentGap: CGFloat?
    /// the gated CTA's face and label colours while the unticked consent gates it (either alone).
    let ctaDisabledBgColor: String?
    let ctaDisabledTextColor: String?
    /// The row under the CTA: a note chip on the left ("Pay with qualifying FSA/HSA"), Restore on the right with
    /// `restore_position: footer_row`.
    /// A features section bound to the SELECTED plan's `features`: `included` shows the rows it names, `excluded` the
    /// rows it lacks (drawn as excluded). Absent shows every row as authored.
    let planFilter: String?
    /// A features section's rows as pills (`chips`) instead of the check list; anything else draws the list.
    let layoutType: String?
    /// `segmented_toggle`: `false` hides the selected plan's price line under the toggle (the page states the price).
    let showSelectedPrice: Bool?
    /// `segmented_toggle`: `hug` sizes the control to its plan names and centres it; `fill` (the default) spans the row.
    let segmentedWidth: String?
    /// `segmented_toggle`: `full` draws a card per segment (name, struck original price, price, trial, savings, subtitle);
    /// anything else or unset keeps the plan names with the selected price under the control (`PaywallSegmentContents`).
    @LenientScalar var segmentContents: String?
    /// the segmented capsule control's height (24-64) and plan-name size (10-24); unset = today's size.
    let segmentedHeight: CGFloat?
    let segmentedFontSize: CGFloat?
    /// the space on each side of a plan name in a `hug` capsule control (4-32); unset = 18.
    let segmentedPadding: CGFloat?
    /// one weight for every plan name on the capsule control (regular / medium / semibold / bold); nil = today's.
    let segmentedFontWeight: String?
    /// the plan name's colour and size (8-48) for the selected plan and for every other plan
    /// (`PaywallPurchaseElements.planNameState`); nil = today's name.
    var selectedNameColor: String? = nil
    var unselectedNameColor: String? = nil
    var selectedNameFontSize: CGFloat? = nil
    var unselectedNameFontSize: CGFloat? = nil
    /// the review stars' size (8-40) and style (`outline`) on a social_proof / reviews_carousel section
    /// (`PaywallPurchaseElements.reviewStarLook`); nil = today's stars.
    var starSize: CGFloat? = nil
    var starStyle: String? = nil
    /// `guarantee_layout` on a guarantee section: `stacked` (unset) or `inline` (`PaywallPurchaseElements.guaranteeLook`).
    let guaranteeLayout: String?
    /// The `card` section's console keys: fill, text colour, radius and body (`text` stays the older spelling).
    let cardBgColor: String?
    let cardTextColor: String?
    let cardBorderRadius: CGFloat?
    let body: String?
    let itemFontSize: CGFloat?
    /// a features row's weight: normal, medium, semibold, bold (`PaywallFeatureRow`).
    var itemFontWeight: String? = nil
    /// #2795: a features list's check stroke, `thin` / `regular` / `bold` (`PaywallCheckWeight`); unset = today's glyph.
    var iconWeight: String? = nil
    /// #2795: an award's laurel height, clamped 24-96, default 44 (`SocialProofVariants.laurelSize`).
    var laurelSize: Double? = nil
    let footerNoteText: String?
    let footerNoteIcon: String?
    /// `outline` draws the chip icon as its outline symbol; unset = filled. `PaywallPurchaseElements.footerNoteIconStyle`.
    let footerNoteIconStyle: String?
    /// A help glyph after the chip: its icon name, colour (unset = the chip's text) and the link a tap opens.
    /// `PaywallPurchaseElements.footerNoteHelp`.
    let footerNoteHelpIcon: String?
    let footerNoteHelpColor: String?
    let footerNoteHelpUrl: String?
    let footerNoteBgColor: String?
    let footerNoteTextColor: String?
    /// An opaque panel behind the whole pinned group (`cta` section), with rounded top corners.
    let pinnedPanelColor: String?
    let pinnedPanelRadius: CGFloat?
    /// the space between the panel's top edge and the first pinned row (0-40, unset 20).
    let pinnedPanelTopInset: CGFloat?
    /// a fade into the pinned group (`PaywallPurchaseElements.pinnedFade`).
    let pinnedFadeColor: String?
    let pinnedFadeHeight: CGFloat?
    /// The scrolling body continues under the pinned group (`PaywallPurchaseElements.pinnedOverlaysBody`).
    let pinnedOverlaysBody: Bool?
    /// A second, smaller line inside the CTA button under its label (`cta` and `sticky_footer` sections).
    let ctaSubtitle: String?
    let ctaSubtitleColor: String?
    let ctaSubtitleFontSize: CGFloat?
    /// `inside` (unset) or `below` the button (`PaywallPurchaseElements.ctaSubtitlePosition`).
    let ctaSubtitlePosition: String?
    /// the CTA's chunky bottom edge, the onboarding button's keys (`PaywallPurchaseElements.ctaChunkyEdge`).
    let borderBottomWidth: Double?
    let borderBottomColor: String?
    /// `rounded` (unset) or `pointed` (`PaywallPurchaseElements.ctaShape`).
    let ctaShape: String?
    /// rounds a pointed button's corners, in points (`PaywallPurchaseElements.ctaPointCornerRadius`); unset = sharp.
    @LenientScalar var ctaPointCornerRadius: CGFloat? = nil
    /// a soft shadow / glow under the CTA, the onboarding button's keys (`PaywallPurchaseElements.ctaShadow`).
    let buttonShadowColor: String?
    let buttonShadowBlur: Double?
    let buttonShadowX: Double?
    let buttonShadowY: Double?
    /// a header's space above its title (0-120); unset = 40 (`PaywallHeaderInset.topInset`).
    let topInset: CGFloat?
    /// Timeline: `icon_disc` draws each item as an icon in a filled disc joined by a solid (or gradient) connector,
    /// with the title and subtitle beside it. Absent / anything else draws today's small dots.
    let markerStyle: String?
    let discSize: CGFloat?
    /// The console's connector colour key; `line_color` wins when both are set.
    let connectorColor: String?
    let connectorGradient: PaywallGradient?
    let connectorWidth: CGFloat?
    /// the icon-disc rail continues this far (0-120) below the last disc, fading out; unset = none.
    let connectorTail: CGFloat?
    /// an icon-disc item's title and subtitle as one paragraph beside the disc; unset = the title on its own line.
    let titleInline: Bool?
    /// the icon-disc glyphs' style: `outline` draws each item's outline symbol (the SF name without `.fill`);
    /// unset / anything else keeps today's filled symbols. Read through `PaywallPurchaseElements.timelineIconStyle`.
    let iconStyle: String?
    /// The space under each icon-disc step (0-48); unset = 18, or 10 with `compact`. `PaywallPurchaseElements.timelineStepGap`.
    let stepGap: CGFloat?
    /// The width of an item's disc ring (`icon_border_color`), clamped 0.5-4; unset = 1. `PaywallPurchaseElements.discRing`.
    let discBorderWidth: CGFloat?
    /// The console's timeline title keys, honoured by the `icon_disc` look.
    let titleTextColor: String?
    let titleFontSize: CGFloat?
    let titleFontWeight: String?
    let subtitleTextColor: String?

    // Plan card/badge styling (Gap 11)
    let cardCornerRadius: CGFloat?
    let cardPadding: CGFloat?
    let cardGap: CGFloat?
    let cardHeight: CGFloat?     // Minimum plan-card height in pt (console card_height; applied as minHeight)
    let cardShadow: AnyCodable?  // Bool or String ("none", "sm", "md", "lg")
    let badgePosition: String?       // top_left, top_right, inline, inside (default)
    let badgeStyle: String?          // capsule, rectangle, rounded
    let badgeBgColor: String?
    /// A two-or-more-stop fill for every plan badge; wins over `badgeBgColor` (`PaywallBadgeFill`).
    let badgeGradient: PaywallGradient?
    let badgeTextColor: String?
    let badgeBorderColor: String?    // Border color for badge
    let badgeBorderWidth: CGFloat?   // Border width for badge
    /// the plan cards' border widths (`PlanBorderWidth`); unset = each plan style's own (2 selected, 1 not).
    @LenientScalar var selectedBorderWidth: CGFloat? = nil
    @LenientScalar var unselectedBorderWidth: CGFloat? = nil
    let badgeIcon: String?           // SF Symbol or emoji before badge text
    let badgeFontSize: CGFloat?      // Badge text size in pt (default 11 = .caption2)
    /// a header's tier badge words (`PaywallHeaderBadge`); with `badge_italic` / `badge_gap`.
    var badgeText: String? = nil
    var badgeItalic: Bool? = nil
    var badgeGap: Double? = nil
    let subtitlePosition: String?    // "below_name", "below_price" (default), "above_price"
    let showDivider: Bool?           // Divider between price and features
    let dividerColor: String?        // Divider color
    let selectedBorderColor: String?
    let selectedBgColor: String?
    let selectedTextColor: String?      // Text color applied to all plan text elements when selected
    /// The trial line's and the savings line's colours on every plan style that draws them (`PlanOfferColours`).
    let trialTextColor: String?
    let savingsTextColor: String?
    let unselectedBorderColor: String?  // Border color for non-selected cards (defaults to a subtle gray)
    let unselectedBgColor: String?      // Background color for non-selected cards (supports "transparent")
    /// `vertical_stack` / `grouped_list`: `leading` draws the selection circle before the plan's text, `none` not at all.
    let radioPosition: String?
    /// The selected circle's fill and the unselected ring. Unset = today's colours.
    let radioColor: String?
    let radioUnselectedColor: String?
    /// the indicator's look: `radio_style` `check` | `dot`, `radio_unselected_style` `ring` | `filled`, and
    /// `radio_size` (12-48). Unset = today's circle (`PaywallPlanIndicator.resolve`).
    let radioStyle: String?
    let radioUnselectedStyle: String?
    let radioSize: CGFloat?
    /// `carousel_cards`: `name_row` leads each card with the plan's image (else icon) beside a large name.
    let carouselCardLayout: String?
    /// `carousel_cards`: page dots under the cards, only when authored exactly `true` (`PaywallCarouselLook.showsDots`).
    var showPageDots: PaywallLenientFlag? = nil
    let selectedScale: CGFloat?
    /// Color of the struck-through original price (plans[].original_price_display).
    let strikethroughColor: String?
    /// Size of the struck original price, and the gap between it and the
    /// current price. Previously hardcoded, so authors had no control over either.
    let strikethroughFontSize: CGFloat?
    let strikethroughGap: CGFloat?
    /// `inline` (default, unchanged) or `headline_stacked`: a large
    /// current price with the struck was-price and the real charged total beneath it.
    let priceLayout: String?
    /// the promo-code section's own look (`promo_input`): the keys the console's Input / Button Styling writes
    /// (plus the design system's input border and placeholder); dark through the section's `config.dark` like every
    /// other section colour. `border_radius` (above) is the field's and the button's. Resolved by `PromoFieldStyle`.
    let inputBgColor: String?
    let inputBorderColor: String?
    let inputTextColor: String?
    let inputPlaceholderColor: String?
    let inputBorderWidth: CGFloat?
    let inputFontSize: CGFloat?
    let buttonBg: String?
    let buttonTextColor: String?
    let buttonFontSize: CGFloat?
    let buttonFontWeight: String?
    /// `before_subtitle`: a stacked card's struck original price leads its subtitle line; unset = with the price.
    let strikethroughPosition: String?
    /// `grouped_list` rows: `price_first` leads with the price; `selection_indicator: check` marks only the selected
    /// row (`PaywallVariantLooks.planRow`).
    let rowStyle: String?
    let selectionIndicator: String?
    /// collapse the section to one plan under a link with this label (`PaywallMorePlans`). Blank = every plan.
    let morePlansLabel: String?
    /// `app_rating`: the caption `below` the stars instead of above (`PaywallVariantLooks.rating`, with `star_color`).
    let captionPosition: String?

    enum CodingKeys: String, CodingKey {
        case title, subtitle, features, plans, cta, rating, testimonial, text, quote, height
        case inputBgColor = "input_bg_color"
        case inputBorderColor = "input_border_color"
        case inputTextColor = "input_text_color"
        case inputPlaceholderColor = "input_placeholder_color"
        case inputBorderWidth = "input_border_width"
        case inputFontSize = "input_font_size"
        case buttonBg = "button_bg"
        case buttonTextColor = "button_text_color"
        case buttonFontSize = "button_font_size"
        case buttonFontWeight = "button_font_weight"
        case rowStyle = "row_style"
        case selectionIndicator = "selection_indicator"
        case morePlansLabel = "more_plans_label"
        case captionPosition = "caption_position"
        case restoreText = "restore_text"
        case showRestore = "show_restore"
        case restorePosition = "restore_position"
        case restoreTextColor = "restore_text_color"
        case restoreBgColor = "restore_bg_color"
        case restoreCornerRadius = "restore_corner_radius"
        case restoreGap = "restore_gap"
        case ctaAction = "cta_action"
        case restoreAction = "restore_action"
        case ctaUrl = "cta_url"
        case restoreUrl = "restore_url"
        case extraButtons = "extra_buttons"
        case restoreFontSize = "restore_font_size"
        case title_style, subtitle_style
        case quote_style, author_style
        case textWrap = "text_wrap"
        case imageUrl = "image_url"
        case imageAlignment = "image_alignment"
        case imageMaxHeight = "image_max_height"
        case reviewCount = "review_count"
        case guaranteeText = "guarantee_text"
        case subType = "sub_type"
        case countdownSeconds = "countdown_seconds"
        case proofItems = "proof_items"
        case cornerRadius = "corner_radius"
        case bleed
        case fadeBottom = "fade_bottom"
        case bleedTop = "bleed_top"
        case imageFrame = "image_frame"
        case imageFrameWidth = "image_frame_width"
        case imageFrameColor = "image_frame_color"
        case imageFit = "image_fit"
        case aspectRatio = "aspect_ratio"
        case spacerHeight = "spacer_height"
        case authorName = "author_name"
        case authorRole = "author_role"
        case avatarUrl = "avatar_url"
        case authorBgColor = "author_bg_color"
        case lottieUrl = "lottie_url"
        case lottieLoop = "lottie_loop"
        case lottieSpeed = "lottie_speed"
        case lottieHeight = "lottie_height"
        case videoUrl = "video_url"
        case videoThumbnailUrl = "video_thumbnail_url"
        case videoHeight = "video_height"
        case videoAutoplay = "video_autoplay"
        case videoLoop = "video_loop"
        case riveUrl = "rive_url"
        case riveStateMachine = "rive_state_machine"
        case variant
        case durationSeconds = "duration_seconds"
        case targetDatetime = "target_datetime"
        case showDays = "show_days"
        case showHours = "show_hours"
        case showMinutes = "show_minutes"
        case showSeconds = "show_seconds"
        case labels
        case onExpireAction = "on_expire_action"
        case expiredText = "expired_text"
        case accentColor = "accent_color"
        case badgeColor = "badge_color"
        case backgroundColor = "background_color"
        case fontSize = "font_size"
        case alignment, color, links, thickness
        case linkUnderline = "link_underline"
        case lineStyle = "style"
        case alt
        case marginTop = "margin_top"
        case marginBottom = "margin_bottom"
        case marginHorizontal = "margin_horizontal"
        case labelText = "label_text"
        case labelColor = "label_color"
        case labelBgColor = "label_bg_color"
        case labelFontSize = "label_font_size"
        case labelFontWeight = "label_font_weight"
        case digitFontSize = "digit_font_size"
        case digitFontWeight = "digit_font_weight"
        case textColor = "text_color"
        case ctaText = "cta_text"
        case ctaBgColor = "cta_bg_color"
        case ctaTextColor = "cta_text_color"
        case ctaCornerRadius = "cta_corner_radius"
        case ctaHeight = "cta_height"
        case ctaFontSize = "cta_font_size"
        case ctaFontWeight = "cta_font_weight"
        case secondaryText = "secondary_text"
        case secondaryAction = "secondary_action"
        case secondaryUrl = "secondary_url"
        case legalText = "legal_text"
        case legalFontSize = "legal_font_size"
        case legalTextColor = "legal_text_color"
        case blurBackground = "blur_background"
        case padding, pages
        case autoScroll = "auto_scroll"
        case autoScrollIntervalMs = "auto_scroll_interval_ms"
        case showIndicators = "show_indicators"
        case indicatorColor = "indicator_color"
        case indicatorActiveColor = "indicator_active_color"
        case items
        case lineColor = "line_color"
        case completedColor = "completed_color"
        case currentColor = "current_color"
        case upcomingColor = "upcoming_color"
        case showLine = "show_line"
        case compact, columns
        case iconSize = "icon_size"
        case iconColor = "icon_color"
        case itemTextColor = "item_text_color"
        case itemSubtitleColor = "item_subtitle_color"
        case itemSubtitleFontSize = "item_subtitle_font_size"
        case itemImageShape = "item_image_shape"
        case itemExcludedColor = "item_excluded_color"
        case iconBgColor = "icon_bg_color"
        case iconBgOpacity = "icon_bg_opacity"
        case iconBgSize = "icon_bg_size"
        case spacing
        case faqItems = "faq_items"
        case expandFirst = "expand_first"
        case questionColor = "question_color"
        case answerColor = "answer_color"
        case tableColumns = "table_columns"
        case tableRows = "rows"
        case checkColor = "check_color"
        case crossColor = "cross_color"
        case highlightColor = "highlight_color"
        case borderColor = "border_color"
        case featureHeader = "feature_header"
        case headerBgColor = "header_bg_color"
        case headerTextColor = "header_text_color"
        case headerFontSize = "header_font_size"
        case headerFontWeight = "header_font_weight"
        case cellTextColor = "cell_text_color"
        case cellFontSize = "cell_font_size"
        case cellFontWeight = "cell_font_weight"
        case rowAltBgColor = "row_alt_bg_color"
        case partialColor = "partial_color"
        case borderRadius = "border_radius"
        case placeholder
        case buttonText = "button_text"
        case successText = "success_text"
        case errorText = "error_text"
        case label, description
        case defaultValue = "default_value"
        case onColor = "on_color"
        case offColor = "off_color"
        case labelColorVal = "toggle_label_color"
        case descriptionColor = "description_color"
        case icon
        case reviews
        case showRatingStars = "show_rating_stars"
        case starColor = "star_color"
        case cardCornerRadius = "card_corner_radius"
        case cardPadding = "card_padding"
        case cardGap = "card_gap"
        case cardHeight = "card_height"
        case cardShadow = "card_shadow"
        case badgePosition = "badge_position"
        case badgeStyle = "badge_style"
        case badgeBgColor = "badge_bg_color"
        case badgeGradient = "badge_gradient"
        case badgeTextColor = "badge_text_color"
        case badgeBorderColor = "badge_border_color"
        case badgeBorderWidth = "badge_border_width"
        case selectedBorderWidth = "selected_border_width"
        case unselectedBorderWidth = "unselected_border_width"
        case badgeIcon = "badge_icon"
        case badgeFontSize = "badge_font_size"
        case badgeText = "badge_text"
        case badgeItalic = "badge_italic"
        case badgeGap = "badge_gap"
        case subtitlePosition = "subtitle_position"
        case showDivider = "show_divider"
        case dividerColor = "divider_color"
        case selectedBorderColor = "selected_border_color"
        case selectedBgColor = "selected_bg_color"
        case selectedTextColor = "selected_text_color"
        case trialTextColor = "trial_text_color"
        case savingsTextColor = "savings_text_color"
        case unselectedBorderColor = "unselected_border_color"
        case unselectedBgColor = "unselected_bg_color"
        case radioPosition = "radio_position"
        case radioColor = "radio_color"
        case radioUnselectedColor = "radio_unselected_color"
        case radioStyle = "radio_style"
        case radioUnselectedStyle = "radio_unselected_style"
        case radioSize = "radio_size"
        case carouselCardLayout = "carousel_card_layout"
        case showPageDots = "show_page_dots"
        case selectedScale = "selected_scale"
        case strikethroughColor = "strikethrough_color"
        case strikethroughFontSize = "strikethrough_font_size"
        case strikethroughGap = "strikethrough_gap"
        case priceLayout = "price_layout"
        case strikethroughPosition = "strikethrough_position"
        case layout, orientation
        case planDisplayStyle = "plan_display_style"
        case showPlanIcons = "show_plan_icons"
        case showPlanImages = "show_plan_images"
        case showPlanSubtitles = "show_plan_subtitles"
        case showPlanFeatures = "show_plan_features"
        case showSavings = "show_savings"
        case cards
        case cardColumns = "card_columns"
        case featureColumns = "feature_columns"
        case featureGap = "feature_gap"
        case ctaGradient = "cta_gradient"
        case consentText = "consent_text"
        case consentCheckboxColor = "consent_checkbox_color"
        case consentTextColor = "consent_text_color"
        case consentLinkColor = "consent_link_color"
        case consentFontSize = "consent_font_size"
        case consentCheckboxShape = "consent_checkbox_shape"
        case consentCheckboxSize = "consent_checkbox_size"
        case consentDimsCta = "consent_dims_cta"
        case consentCheckboxBorderColor = "consent_checkbox_border_color"
        case consentCheckboxBorderWidth = "consent_checkbox_border_width"
        case consentGap = "consent_gap"
        case ctaDisabledBgColor = "cta_disabled_bg_color"
        case ctaDisabledTextColor = "cta_disabled_text_color"
        case planFilter = "plan_filter"
        case layoutType = "layout_type"
        case showSelectedPrice = "show_selected_price"
        case segmentedWidth = "segmented_width"
        case segmentContents = "segment_contents"
        case segmentedHeight = "segmented_height"
        case segmentedFontSize = "segmented_font_size"
        case segmentedPadding = "segmented_padding"
        case segmentedFontWeight = "segmented_font_weight"
        case selectedNameColor = "selected_name_color"
        case unselectedNameColor = "unselected_name_color"
        case selectedNameFontSize = "selected_name_font_size"
        case unselectedNameFontSize = "unselected_name_font_size"
        case starSize = "star_size"
        case starStyle = "star_style"
        case guaranteeLayout = "guarantee_layout"
        case cardBgColor = "card_bg_color"
        case cardTextColor = "card_text_color"
        case cardBorderRadius = "card_border_radius"
        case body
        case itemFontSize = "item_font_size"
        case itemFontWeight = "item_font_weight"
        case iconWeight = "icon_weight"
        case laurelSize = "laurel_size"
        case footerNoteText = "footer_note_text"
        case footerNoteIcon = "footer_note_icon"
        case footerNoteIconStyle = "footer_note_icon_style"
        case footerNoteHelpIcon = "footer_note_help_icon"
        case footerNoteHelpColor = "footer_note_help_color"
        case footerNoteHelpUrl = "footer_note_help_url"
        case footerNoteBgColor = "footer_note_bg_color"
        case footerNoteTextColor = "footer_note_text_color"
        case pinnedPanelColor = "pinned_panel_color"
        case pinnedPanelRadius = "pinned_panel_radius"
        case pinnedPanelTopInset = "pinned_panel_top_inset"
        case pinnedFadeColor = "pinned_fade_color"
        case pinnedFadeHeight = "pinned_fade_height"
        case pinnedOverlaysBody = "pinned_overlays_body"
        case ctaSubtitle = "cta_subtitle"
        case ctaSubtitleColor = "cta_subtitle_color"
        case ctaSubtitleFontSize = "cta_subtitle_font_size"
        case ctaSubtitlePosition = "cta_subtitle_position"
        case borderBottomWidth = "border_bottom_width"
        case borderBottomColor = "border_bottom_color"
        case ctaShape = "cta_shape"
        case ctaPointCornerRadius = "cta_point_corner_radius"
        case buttonShadowColor = "button_shadow_color"
        case buttonShadowBlur = "button_shadow_blur"
        case buttonShadowX = "button_shadow_x"
        case buttonShadowY = "button_shadow_y"
        case topInset = "top_inset"
        case markerStyle = "marker_style"
        case discSize = "disc_size"
        case connectorColor = "connector_color"
        case connectorGradient = "connector_gradient"
        case connectorWidth = "connector_width"
        case connectorTail = "connector_tail"
        case titleInline = "title_inline"
        case iconStyle = "icon_style"
        case stepGap = "step_gap"
        case discBorderWidth = "disc_border_width"
        case titleTextColor = "title_text_color"
        case titleFontSize = "title_font_size"
        case titleFontWeight = "title_font_weight"
        case subtitleTextColor = "subtitle_text_color"
    }
}

// MARK: - Multi-card item

struct PaywallCardItem: Codable {
    let title: String?
    let subtitle: String?
    let text: String?
    let image_url: String?
    let cta_text: String?
    let icon: String?
    let bg_color: String?
    let text_color: String?
    let border_color: String?
    let corner_radius: CGFloat?
}

struct PaywallPlanTrial: Codable {
    let duration_days: Int?
    let label: String?
}

/// The plan subtitle rendered as a coloured pill rather than plain text.
/// Authored on the product (Monetization → Products) and copied onto the plan when the
/// product is selected, so one promotion is set once and every paywall inherits it.
struct PaywallDescriptionBadge: Codable {
    let enabled: Bool?
    let bg_color: String?
    let text_color: String?
    let corner_radius: CGFloat?
}

struct PaywallPlan: Codable, Identifiable {
    private let _id: String?
    let productId: String?

    /// Stable identity — prefer explicit id, fall back to product_id
    var id: String { _id ?? productId ?? UUID().uuidString }
    let name: String?
    let label: String?
    let price: String?
    let price_display: String?
    let period: String?
    /**
     Whether this plan's price comes from the STORE or from `price_display`.

     🔴 The DEFAULT IS THE STORE, so this is an opt-OUT and `nil` means "ask". It exists for a plan
     that deliberately shows a marketing price — a struck-through "was $19.99", a price the app
     subsidises, a plan with no store product behind it — and `false` wins even over a store that
     answered.
     */
    let use_store_price: Bool?
    /**
     The store's localized price for this plan's product, filled in by the PRESENTER just
     before the screen is built, or nil when the lookup failed, timed out or did not know the
     product.

     A `var` that is never decoded, rather than a rebuilt struct: `PaywallPlan` has thirty fields
     and a field-by-field rebuild is how `StepConfigOverrideMerger` silently deleted `chat_config`.
     Read only through `displayPrice`, so every render site on every layout follows at once.
     */
    var resolvedStorePrice: String?
    /**
     The STORE's ISO billing period for this plan's product (`P1M`, `P1Y`), filled in by the
     presenter beside `resolvedStorePrice`. Never authored and never published: it is what StoreKit
     told this device, normalised to the spelling Play reports directly.
     */
    var resolvedStorePeriod: String?

    /**
     The store's own free-trial period, as an ISO duration, filled by the presenter
     ONLY when the store says THIS user is eligible for it.

     🔴 PROMISE ONLY ON A POSITIVE SIGNAL. A trial sentence is a promise, and showing "7 days free"
     to a user who has already used the trial on that account is worse than showing nothing. iOS
     answers eligibility explicitly (`isEligibleForIntroOffer`); Google answers it structurally, by
     returning only the offers a user may buy (`getSubscriptionOfferDetails`). Both can be stale in
     the same direction — Play's own docs say it tells the user at purchase time if an offer is no
     longer eligible — so a POSITIVE is acted on and a NEGATIVE is never used to suppress an
     authored label.
     */
    var resolvedStoreTrial: String?
    /// The store's NUMERIC price for this plan's product, beside the localized `resolvedStorePrice`.
    /// A savings figure is arithmetic, and a localized string ("79,99 €") is not a number to do it on.
    /// Filled by the presenter, never decoded. nil when the lookup failed or did not know the product.
    var resolvedStoreAmount: Double?
    /// The saving `PlanSavings` computed for this plan from the prices drawn, or nil when unknown.
    var resolvedSavingsPercent: Int?
    /// `var` so `PlanSavings.apply` can fill `{{savings_percent}}` once, for every render site.
    var badge: String?
    private let trialDuration: String?   // Legacy: "trial_duration" string
    let trial: PaywallPlanTrial?         // New: {duration_days, label} object
    let isDefault: Bool?
    let sort_order: Int?
    let description: String?
    let features: [String]?
    var savings_text: String?
    let cta_text: String?
    let icon: String?
    let image_url: String?
    /**
     The period drawn beside the price, phrased in the device's language.

     🔴 AN AUTHORED `period` WINS. Additive on purpose: an author who typed "mo" keeps "mo", so no
     published paywall changes appearance, while a plan that authored nothing — 0 of 81 in
     production — gains a correct period instead of none. The store's value is structural (`P1M`),
     so it is phrased through `BillingPeriodPhrase` rather than printed.
     */
    var displayPeriod: String? {
        if let authored = period?.trimmingCharacters(in: .whitespaces), !authored.isEmpty {
            return authored
        }
        return BillingPeriodPhrase.suffix(resolvedStorePeriod, locale: Locale.current.identifier)
    }

    /// Struck-through "old" price shown beside `displayPrice`. Section-level
    /// `strikethrough_color` controls its color.
    let original_price_display: String?
    /// The real charged total, shown under a per-period headline price
    /// when the section's `price_layout` is `headline_stacked`. Authored on the product.
    let price_total_display: String?
    /// Render `description` as a coloured pill instead of plain text.
    let description_badge: PaywallDescriptionBadge?
    /// This plan's price colour. Beats the section's `elements.price` style and the
    /// selected/unselected text colour, because the whole point is to make ONE tier's price stand
    /// out from the others; anything that could override it would defeat it.
    let price_color: String?
    /// this plan's NAME type on its card (`PaywallPurchaseElements.planLabelLook`): colour, size 8-48, weight.
    let label_color: String?
    let label_font_size: Double?
    let label_font_weight: String?
    /// this plan's PRICE weight on its card (`PaywallPurchaseElements.planPriceWeight`).
    let price_font_weight: String?
    /// This plan's subtitle type. Section-level `elements.description` styles every plan
    /// identically, which is the opposite of what an author wants when one tier should read
    /// differently.
    let subtitle_color: String?
    let subtitle_font_size: Double?
    let subtitle_align: String?
    /// `card` (default) or `text_only`: name and price on one centred line, with no border,
    /// background, badge, subtitle or selection control. Still selectable — it is a plan.
    let display_mode: String?
    let text_only_font_size: Double?
    let text_only_color: String?
    /// a PACK (consumable / add-on): the count, drawn large, with `unit_label` under it (`PlanPack`).
    let quantity: Double?
    let unit_label: String?
    /// The authored per-unit figure, used only when the drawn price is authored too (`PlanPack.perUnitPrice`).
    let per_unit_price_display: String?
    /// Where the per-unit price goes: `{price}`, default "{price} each".
    let per_unit_format: String?

    /// The pack's count when this plan is a pack (a whole number >= 1), else nil: the card draws as before.
    var packQuantity: Int? { PlanPack.quantity(quantity) }
    /// The per-unit price, in the DRAWN price's own currency, or nil to draw nothing.
    var perUnitPrice: String? {
        PlanPack.perUnitPrice(priceShown: displayPrice, priceSource: priceSource, storeAmount: resolvedStoreAmount,
                              quantity: packQuantity, authored: per_unit_price_display)
    }

    /// Display name — try label first (Firestore), then name (legacy)
    var displayName: String { label ?? name ?? "" }
    /// Display price — try price_display first (Firestore), then price (legacy)
    /// Display price — the STORE's, falling back to what the author typed.
    ///
    /// Every layout reads this one property, which is why the substitution lives here rather than
    /// at the eight render sites that would each have had to remember it.
    var displayPrice: String {
        StorePriceSubstitution.resolve(
            authoredPrice: price_display ?? price,
            productId: productId,
            useStorePrice: use_store_price,
            storePrice: resolvedStorePrice
        ).priceDisplay
    }

    /// Where `displayPrice` came from — `store`, or one of the three authored reasons.
    /// Reported with `paywall_view` so a customer asking why their paywall shows the old price has
    /// an answer in the data rather than a guess.
    var priceSource: String {
        StorePriceSubstitution.resolve(
            authoredPrice: price_display ?? price,
            productId: productId,
            useStorePrice: use_store_price,
            storePrice: resolvedStorePrice
        ).source
    }
    /// Trial display — an authored `trial.label` wins verbatim; a bare
    /// `trialDuration` ("7-day") is enriched to "7-day free trial" (
    /// the " free trial" suffix used to live at the PlanCard render site only,
    /// so grid cards read "7-day free trial" while every other layout showed
    /// "7-day", and an authored label got a double "Free week free trial").
    /// Now centralised so all layouts + Android render the identical string.
    /**
     An ISO duration in `trial_duration` is PHRASED rather than printed raw.

     `trial_duration` is author-supplied text, and the two stores express a trial period as an ISO
     duration (`P7D`, `P1W`). A config that carries the store's own spelling — an import, a
     hand-edited document or a generator — rendered
     literally as **"P7D free trial"**. `BillingPeriodPhrase` turns that into "7 days free trial";
     anything it cannot parse is printed exactly as authored, so "7-day" is untouched.
    */
    var trialLabel: String? {
        if let label = trial?.label { return label }
        if let d = trialDuration {
            let phrased = BillingPeriodPhrase.duration(d, locale: Locale.current.identifier) ?? d
            return "\(phrased) free trial"
        }
        /*
         `trial.duration_days`, which was DECODED AND READ BY NOTHING on either platform.

         The schema requires `{ duration_days, label }` together, so most plans carry both and the
         label wins — but 2 of 19 plans on dev have the object with no label, and those drew no
         trial text at all while carrying an authored trial length. Phrased through the same
         `BillingPeriodPhrase` as every other rung, so "7 days free trial" reads identically
         whichever field it came from.

         Below `trial_duration` and above the store: an author's own words still win, and a plan
         that already said something keeps saying it.
        */
        if let days = trial?.duration_days, days > 0,
           let phrased = BillingPeriodPhrase.duration("P\(days)D", locale: Locale.current.identifier) {
            return "\(phrased) free trial"
        }
        /*
         Nothing authored, so the STORE's trial, phrased.

         Last rung on purpose: an authored label and an authored duration both win, so no published
         paywall changes wording. Only a plan that said nothing gains a sentence — and only when
         `resolvedStoreTrial` is set, which the presenter does solely for a user the store says is
         eligible. An ISO duration we cannot parse yields nil rather than "P1W free trial".
        */
        guard let iso = resolvedStoreTrial,
              let phrased = BillingPeriodPhrase.duration(iso, locale: Locale.current.identifier)
        else { return nil }
        return "\(phrased) free trial"
    }

    enum CodingKeys: String, CodingKey {
        case _id = "id"
        case name, label, price, period, badge, price_display, sort_order
        case use_store_price
        case trial, description, features, savings_text, cta_text, icon, image_url
        case original_price_display
        case price_total_display
        case description_badge
        case price_color, subtitle_color, subtitle_font_size, subtitle_align
        case label_color, label_font_size, label_font_weight
        case price_font_weight
        case display_mode, text_only_font_size, text_only_color
        case quantity, unit_label, per_unit_price_display, per_unit_format
        case productId = "product_id"
        case trialDuration = "trial_duration"
        case isDefault = "is_default"
    }

    /// Hand-written so a NUMERIC `price` cannot destroy the whole paywall.
    ///
    /// `price` / `price_display` are display strings here, but a paywall document is not always
    /// written by the console: experiment variant payloads, older documents and any non-console
    /// publisher can carry `"price": 49.99` as a JSON number. `PaywallConfig` is decoded
    /// all-or-nothing (`RemoteConfigManager.decodeTypedConfig` → `JSONDecoder.decode`), so ONE
    /// type-mismatched scalar in ONE plan threw, the whole document decoded to `nil`, and the paywall
    /// silently never rendered. Android's map-based parser has always shrugged this off. Coerce the
    /// scalar instead of discarding the paywall; every other field keeps its strict type.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self._id = c.lenient(String.self, ._id)
        self.productId = c.lenient(String.self, .productId)
        self.name = c.lenient(String.self, .name)
        self.label = c.lenient(String.self, .label)
        self.price = PaywallPlan.looseString(c, .price)
        self.price_display = PaywallPlan.looseString(c, .price_display)
        // Absent means "ask the store", so only an explicit `false` opts out.
        self.use_store_price = try? c.decodeIfPresent(Bool.self, forKey: .use_store_price)
        self.resolvedStorePrice = nil
        // Filled by the presenter after the store answers, never decoded: it is not in
        // `CodingKeys` because it is not in the published document.
        self.resolvedStorePeriod = nil
        self.resolvedStoreTrial = nil
        self.resolvedStoreAmount = nil
        self.resolvedSavingsPercent = nil
        self.period = c.lenient(String.self, .period)
        self.badge = c.lenient(String.self, .badge)
        self.trialDuration = PaywallPlan.looseString(c, .trialDuration)
        self.trial = try c.decodeIfPresent(PaywallPlanTrial.self, forKey: .trial)
        self.isDefault = c.lenient(Bool.self, .isDefault)
        self.sort_order = c.lenient(Int.self, .sort_order)
        self.description = c.lenient(String.self, .description)
        self.features = try c.decodeIfPresent([String].self, forKey: .features)
        self.savings_text = c.lenient(String.self, .savings_text)
        self.cta_text = c.lenient(String.self, .cta_text)
        self.icon = c.lenient(String.self, .icon)
        self.image_url = c.lenient(String.self, .image_url)
        // Loose-decode so a numeric anchor price (e.g. 19.99) can't nil the whole paywall.
        self.original_price_display = PaywallPlan.looseString(c, .original_price_display)
        self.price_total_display = PaywallPlan.looseString(c, .price_total_display)
        // Same defensive stance as every other optional here: a malformed badge object
        // must cost the author their pill, never the whole paywall.
        self.description_badge = try? c.decodeIfPresent(PaywallDescriptionBadge.self, forKey: .description_badge)
        // Per-plan presentation. `try?` throughout for the same reason as the
        // badge above: a malformed override must cost the author that override, never the paywall.
        self.price_color = try? c.decodeIfPresent(String.self, forKey: .price_color)
        self.label_color = try? c.decodeIfPresent(String.self, forKey: .label_color)
        self.label_font_size = PaywallPlan.looseDouble(c, .label_font_size)
        self.label_font_weight = try? c.decodeIfPresent(String.self, forKey: .label_font_weight)
        self.price_font_weight = try? c.decodeIfPresent(String.self, forKey: .price_font_weight)
        self.subtitle_color = try? c.decodeIfPresent(String.self, forKey: .subtitle_color)
        self.subtitle_font_size = PaywallPlan.looseDouble(c, .subtitle_font_size)
        self.subtitle_align = try? c.decodeIfPresent(String.self, forKey: .subtitle_align)
        self.display_mode = try? c.decodeIfPresent(String.self, forKey: .display_mode)
        self.text_only_font_size = PaywallPlan.looseDouble(c, .text_only_font_size)
        self.text_only_color = try? c.decodeIfPresent(String.self, forKey: .text_only_color)
        // lenient, as everything here: a malformed pack field costs the pack look, never the paywall.
        self.quantity = PaywallPlan.looseDouble(c, .quantity)
        self.unit_label = try? c.decodeIfPresent(String.self, forKey: .unit_label)
        self.per_unit_price_display = PaywallPlan.looseString(c, .per_unit_price_display)
        self.per_unit_format = try? c.decodeIfPresent(String.self, forKey: .per_unit_format)
    }

    /// A JSON number, or a numeric string rendered as one — the console writes sizes through a
    /// slider, but an imported or AI-generated paywall can carry `"13"`. Same defensive stance as
    /// `looseString`: never throws, so one stringly-typed size cannot nil the whole paywall.
    private static func looseDouble(
        _ c: KeyedDecodingContainer<CodingKeys>,
        _ key: CodingKeys
    ) -> Double? {
        if let d = try? c.decodeIfPresent(Double.self, forKey: key) { return d }
        if let s = try? c.decodeIfPresent(String.self, forKey: key) { return Double(s) }
        return nil
    }

    /// A JSON string, or a number rendered as one. Nil when absent (never throws — the caller has
    /// already decided that a stringly-typed field is not worth a paywall for).
    private static func looseString(
        _ c: KeyedDecodingContainer<CodingKeys>,
        _ key: CodingKeys
    ) -> String? {
        if let s = try? c.decodeIfPresent(String.self, forKey: key) { return s }
        if let d = try? c.decodeIfPresent(Double.self, forKey: key) {
            if d == d.rounded(), abs(d) < 1e15 { return String(Int64(d)) }
            return String(d)
        }
        if let b = try? c.decodeIfPresent(Bool.self, forKey: key) { return b ? "true" : "false" }
        return nil
    }
}

struct PaywallCTAStyle: Codable {
    let bg_color: String?
    let text_color: String?
    let corner_radius: Double?
    let height: Double?
    let font_size: Double?
    let padding_vertical: Double?
}

struct PaywallCTA: Codable {
    let text: String?
    let styleObj: PaywallCTAStyle?
    let bg_color: String?
    let text_color: String?
    let corner_radius: Double?
    let height: Double?
    let font_size: Double?
    let padding_vertical: Double?
    /// `false` stops a multi-plan CTA naming the selected plan (default: it does).
    let name_plan: Bool?
    /// Where the CTA text and the plan's name go: `{cta}` and `{plan}`, default `{cta} — {plan}`.
    let plan_format: String?

    /// Resolved bg_color — from style object, direct field, or default
    var resolvedBgColor: String { styleObj?.bg_color ?? bg_color ?? (AppDNA.brandAccentHex ?? "#6366F1") }
    /// The authored background only: the paywall's own accent, for the elements with no colour field of their own.
    var authoredBgColor: String? { styleObj?.bg_color.flatMap { $0.isEmpty ? nil : $0 } ?? bg_color }
    /// Resolved text_color — from style object, direct field, or default
    var resolvedTextColor: String { styleObj?.text_color ?? text_color ?? "#FFFFFF" }
    /// Resolved corner_radius — from style object, direct field, or default
    var resolvedCornerRadius: Double { styleObj?.corner_radius ?? corner_radius ?? 12.0 }
    /// Resolved height — from style object, direct field, or default (56, the console's and Android's unauthored button)
    var resolvedHeight: Double { styleObj?.height ?? height ?? Double(PaywallPurchaseElements.ctaDefaultHeight) }
    /// Resolved font_size — from style object, direct field, or nil (uses system .headline)
    var resolvedFontSize: Double? { styleObj?.font_size ?? font_size }
    /// Resolved vertical padding — from style object, direct field, or default (16)
    var resolvedPaddingVertical: Double { styleObj?.padding_vertical ?? padding_vertical ?? 16.0 }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        text = container.lenient(String.self, .text)
        bg_color = container.lenient(String.self, .bg_color)
        text_color = container.lenient(String.self, .text_color)
        corner_radius = container.lenient(Double.self, .corner_radius)
        height = container.lenient(Double.self, .height)
        font_size = container.lenient(Double.self, .font_size)
        padding_vertical = container.lenient(Double.self, .padding_vertical)
        name_plan = container.lenient(Bool.self, .name_plan)
        plan_format = container.lenient(String.self, .plan_format)
        // Try decoding style as object first, then as string (ignore string variant)
        styleObj = try? container.decodeIfPresent(PaywallCTAStyle.self, forKey: .styleObj)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(text, forKey: .text)
        try container.encodeIfPresent(bg_color, forKey: .bg_color)
        try container.encodeIfPresent(text_color, forKey: .text_color)
        try container.encodeIfPresent(corner_radius, forKey: .corner_radius)
        try container.encodeIfPresent(height, forKey: .height)
        try container.encodeIfPresent(font_size, forKey: .font_size)
        try container.encodeIfPresent(padding_vertical, forKey: .padding_vertical)
        try container.encodeIfPresent(name_plan, forKey: .name_plan)
        try container.encodeIfPresent(plan_format, forKey: .plan_format)
        try container.encodeIfPresent(styleObj, forKey: .styleObj)
    }

    enum CodingKeys: String, CodingKey {
        case text, bg_color, text_color, corner_radius
        case height, font_size, padding_vertical
        case name_plan, plan_format
        case styleObj = "style"
    }
}

/// An extra button in the CTA section, beyond the CTA and the restore link.
struct PaywallExtraButton: Codable, Identifiable {
    let text: String?
    /// purchase | restore | dismiss | link | share. `dismiss` leaves the paywall, which returns the
    /// user to the previous screen — there is deliberately no separate `back`.
    let action: String?
    /// The link for `link`; for `share`, the optional link shared with `share_text`.
    let url: String?
    /// The text a `share` button shares. Nil for every other action.
    let share_text: String?
    let bg_color: String?
    let text_color: String?
    let font_size: Double?
    /// `filled` (default) draws a button; `text` draws a tappable label like the restore link.
    let style: String?
    /// Its own radius; unset inherits the CTA's.
    let corner_radius: Double?
    /// its label weight; unset = medium (`text`) / semibold (`filled`), as before.
    let font_weight: String?

    /// Identifiable for ForEach without requiring the console to mint ids.
    var id: String { "\(text ?? "")|\(action ?? "")|\(url ?? "")" }
}

struct PaywallDismiss: Codable {
    let allowed: Bool?
    private let _style: String?  // Firestore sends "style"
    private let _type: String?   // Legacy "type" fallback
    let delaySeconds: Int?
    let text: String?
    /// Placement, colour and size for the X / back chevron. Unset keeps the
    /// previous hardcoded top-right, `.primary` and 16pt.
    private let _position: String?
    let color: String?
    let size: CGFloat?
    /// a `text_link`'s weight; unset = regular, as before.
    let fontWeight: String?
    /// the shape behind the X / chevron (`disc` unset, `ring`, `none`) and the close glyph (`x` unset,
    /// `ellipsis`); resolved by `PaywallPurchaseElements.dismissGlyphBackground` / `dismissGlyph`.
    let glyphBackground: String?
    let glyph: String?
    /// a `rounded_square` backing's corner radius (0-24, unset 10) and the disc / square fill (unset = the
    /// translucent default); `PaywallPurchaseElements.dismissCornerRadius` / `dismissFill`.
    let glyphCornerRadius: CGFloat?
    let glyphBgColor: String?
    /// `show_grab_handle`: a `swipe_down` paywall draws its grab handle unless this is authored `false`
    /// (`PaywallGrabHandle.shows`); any other value, or none, keeps it on.
    var showGrabHandle: PaywallLenientFlag? = nil
    /// where the control sits and how big its box is (`PaywallCloseGeometry`); unset = 16 / 16 / twice the glyph.
    @LenientScalar var insetTop: CGFloat? = nil
    @LenientScalar var insetSide: CGFloat? = nil
    @LenientScalar var tileSize: CGFloat? = nil

    /// A title centred in the row of the back / close controls (`PaywallVariantLooks.navTitle`).
    let navTitle: PaywallNavTitle?

    /// "top_left" | "top_right" (default).
    var position: String { _position ?? "top_right" }

    /// Dismiss style — server writes "style", legacy used "type". Accept both.
    var style: String { _style ?? _type ?? "x_button" }
    /// Whether dismiss is allowed — defaults to true for backward compat.
    var isAllowed: Bool { allowed ?? true }

    /// The Back button is its OWN control, not a style of the close button. A
    /// paywall can want both at once, each with its own placement, colour, size and delay.
    let back: PaywallBackButton?

    enum CodingKeys: String, CodingKey {
        case allowed, text, color, size, back, glyph
        case fontWeight = "font_weight"
        case glyphBackground = "glyph_background"
        case glyphCornerRadius = "glyph_corner_radius"
        case glyphBgColor = "glyph_bg_color"
        case navTitle = "nav_title"
        case _style = "style"
        case _position = "position"
        case _type = "type"
        case delaySeconds = "delay_seconds"
        case showGrabHandle = "show_grab_handle"
        case insetTop = "inset_top"
        case insetSide = "inset_side"
        case tileSize = "tile_size"
    }
}

/// Whether a paywall draws the grab handle at its top centre: only for the `swipe_down` dismiss style (trimmed,
/// case-insensitive), and unless `show_grab_handle` is authored `false` (owner decision: a setting, default on).
/// Android `PaywallGrabHandle`; fixture `dto_parsing/paywall_grab_handle`.
enum PaywallGrabHandle {
    static func shows(style: String?, show: Bool?) -> Bool {
        style?.trimmingCharacters(in: .whitespaces).lowercased() == "swipe_down" && show != false
    }
}

/// The second dismissal affordance, configured independently of the close button.
struct PaywallBackButton: Codable {
    let enabled: Bool?
    /// `chevron` (default) | `arrow` | `text_link`.
    let style: String?
    private let _position: String?
    let color: String?
    let size: CGFloat?
    let delaySeconds: Int?
    /// Label for `text_link`; ignored by the glyph styles.
    let text: String?
    /// as the close's own (`PaywallCloseGeometry`).
    @LenientScalar var insetTop: CGFloat? = nil
    @LenientScalar var insetSide: CGFloat? = nil
    @LenientScalar var tileSize: CGFloat? = nil

    var isEnabled: Bool { enabled ?? false }
    /// Back defaults to the LEFT — the side a back affordance is expected on, and the side the
    /// close button is not, so both can be shown without overlapping.
    var position: String { _position ?? "top_left" }
    var resolvedStyle: String { style ?? "chevron" }

    enum CodingKeys: String, CodingKey {
        case enabled, style, color, size, text
        case _position = "position"
        case delaySeconds = "delay_seconds"
        case insetTop = "inset_top"
        case insetSide = "inset_side"
        case tileSize = "tile_size"
    }
}

struct PaywallGradientStop: Codable {
    let color: String?
    let position: Double?
}

struct PaywallGradient: Codable {
    let type: String?       // "linear", "radial"
    let angle: Double?
    let stops: [PaywallGradientStop]?
}

struct PaywallBackground: Codable {
    let type: String? // "color", "gradient", "image", "video"
    let value: String? // hex color, gradient def, image URL, or video URL (legacy)
    let color: String? // hex color (Firestore format)
    let colors: [String]?
    let gradient: PaywallGradient?
    let image_url: String?
    let image_fit: String?  // "cover", "contain", "fill"
    let overlay: String?    // hex color overlay
    // Video background
    let video_url: String?
    let video_poster_url: String?
    let video_muted: Bool?
    let video_loop: Bool?
}

// MARK: - Codable sub-types for new paywall sections

struct PaywallLink: Codable {
    let label: String?
    let url: String?
    let action: String?  // "restore", "url", etc.
}

struct PaywallCarouselPage: Codable, Identifiable {
    let id: String?
    let children: [PaywallSection]?

    enum CodingKeys: String, CodingKey {
        case id, children
    }
}

/// Generic item used by timeline and icon_grid sections.
/// Timeline uses: id, title, subtitle, icon, status
/// Icon grid uses: icon, label, description
struct PaywallGenericItem: Codable {
    let id: String?
    let title: String?
    let subtitle: String?
    let icon: String?
    let status: String?       // completed | current | upcoming (timeline)
    let label: String?         // icon_grid
    let description: String?   // icon_grid
    let text: String?          // features
    let image_url: String?     // features
    var included: Bool?        // features (false = excluded); `var` so a plan-bound list can mark an item excluded
    let emoji: String?         // features
    let color: String?         // timeline item color
    let icon_color: String?    // timeline `icon_disc`: the glyph's colour (default white)
    let icon_bg_color: String? // timeline `icon_disc`: the disc's fill (default `color`, then the status colour)
    let icon_border_color: String? // timeline `icon_disc`: a ring inside the disc's edge (unset = none)

    /// Display text — try text, title, label
    var displayText: String? { text ?? title ?? label }
}

struct PaywallTableColumn: Codable {
    let label: String?
    let highlighted: Bool?
    /// this column's header text and check marks (a "Premium" column in the brand colour).
    let color: String?

    private enum CodingKeys: String, CodingKey { case label, highlighted, color }

    init(label: String?, highlighted: Bool?, color: String?) {
        self.label = label; self.highlighted = highlighted; self.color = color
    }

    /// a bare string is a column with that label (as Android reads it); an object reads its keys.
    init(from decoder: Decoder) throws {
        if let single = try? decoder.singleValueContainer(), let text = try? single.decode(String.self) {
            self.init(label: text, highlighted: nil, color: nil)
            return
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(label: try? c.decodeIfPresent(String.self, forKey: .label),
                  highlighted: try? c.decodeIfPresent(Bool.self, forKey: .highlighted),
                  color: try? c.decodeIfPresent(String.self, forKey: .color))
    }
}

/// one FAQ row: a question that expands to its answer.
struct PaywallFaqItem: Codable {
    let question: String?
    let answer: String?
}

struct PaywallTableRow: Codable {
    let feature: String?
    let values: [String]?
}

struct PaywallReview: Codable, Identifiable {
    let text: String?
    let author: String?
    let rating: Double?
    let avatarUrl: String?
    let avatarEmoji: String?
    let date: String?

    var id: String { (author ?? "unknown") + ((text ?? "").prefix(20).description) }

    enum CodingKeys: String, CodingKey {
        case text, author, rating, date
        case avatarUrl = "avatar_url"
        case avatarEmoji = "avatar_emoji"
    }
}

// MARK: - Public types

/// Context passed when presenting a paywall.
public struct PaywallContext {
    public let placement: String
    public let experiment: String?
    public let variant: String?
    /// Arbitrary per-presentation attributes. Merged into the
    /// `paywall_view` event's properties, so they are queryable in the warehouse alongside
    /// `paywall_id` and `placement`. Keys colliding with a reserved property are dropped and warned
    /// about, never silently overwritten.
    ///
    /// This does NOT feed the `{{custom.*}}` template namespace: `TemplateContext` is a fixed struct
    /// sourced from global singletons and has no arbitrary-key bag. That path is deferred.
    public let customData: [String: Any]?

    /// Reserved `paywall_view` property names. `customData` may not shadow them.
    /// The two content keys (`ContentStamp`) are the SDK's: a host may not relabel which
    /// content a view counts for.
    internal static let reservedEventKeys: Set<String> = [
        "paywall_id", "placement", ContentStamp.versionKey, ContentStamp.sourceIdKey,
    ]

    public init(
        placement: String,
        experiment: String? = nil,
        variant: String? = nil,
        customData: [String: Any]? = nil
    ) {
        self.placement = placement
        self.experiment = experiment
        self.variant = variant
        self.customData = customData
    }
}

/// The `PaywallContext` the PLACEMENT path hands to `PaywallManager`.
///
/// 🔴 Extracted from `AppDNA.presentPaywall(placement:…)`, where it was built inline from THREE of
/// `PaywallContext`'s four fields — and the fourth, `customData`, is the only one `PaywallManager`
/// merges into the `paywall_view` event's properties. So per-presentation attributes reached the
/// warehouse from an Android host (which passes the context straight through) and silently never from
/// an iOS one: same JS, same call, half the data, no error and no log.
///
/// The rebuild itself is necessary — `placement` is an argument of the placement API, and a caller may
/// pass a context whose own placement disagrees with it. What was not necessary was forgetting a field.
/// It lives here, named, so a test can assert that every field survives; an inline initializer inside a
/// `DispatchQueue.main.async` closure is unreachable from one, which is why nothing caught this.
internal enum PlacementPaywallContext {
    static func make(placement: String, from context: PaywallContext?) -> PaywallContext {
        PaywallContext(
            placement: placement,
            experiment: context?.experiment,
            variant: context?.variant,
            customData: context?.customData
        )
    }
}

/// Reason a paywall was dismissed.
public enum DismissReason: String {
    case purchased
    case dismissed
    case tappedOutside
    case programmatic
    /// The paywall's separate Back button (`dismiss.back`), which is not its close. It emits
    /// `paywall_back` instead of `paywall_close` and calls `onPaywallBack` before `onPaywallDismissed`.
    /// Inside an onboarding flow it returns the user to the step that opened the paywall.
    case back
}

/// Action taken by the user on a paywall.
public enum PaywallAction: String {
    case ctaTapped = "cta_tapped"
    case featureSelected = "feature_selected"
    case planChanged = "plan_changed"
    case linkTapped = "link_tapped"
    case custom = "custom"
}

/// Delegate for paywall lifecycle events.
public protocol AppDNAPaywallDelegate: AnyObject {
    func onPaywallPresented(paywallId: String)
    func onPaywallAction(paywallId: String, action: PaywallAction)
    func onPaywallPurchaseStarted(paywallId: String, productId: String)
    func onPaywallPurchaseCompleted(paywallId: String, productId: String, transaction: TransactionInfo)
    func onPaywallPurchaseFailed(paywallId: String, error: Error)
    /// Typed variant of `onPaywallPurchaseFailed`. `errorType` is a stable, non-localized
    /// discriminator ("userCancelled", "networkError", "verificationFailed", …) — `error` alone is
    /// untyped, so a host (and every cross-platform wrapper) could not tell a user cancel from a card
    /// decline. Its default implementation forwards to the two-argument one, so hosts that only
    /// implement the old method keep working unchanged.
    func onPaywallPurchaseFailed(paywallId: String, error: Error, errorType: String)
    /// Full variant — THIS is the method the SDK calls. `productId` is the product the user was
    /// trying to buy; without it a paywall selling two products reported "a purchase failed" with no
    /// way to tell WHICH, so a host could not retry the right one or attribute the failure. It is
    /// `nil` only when the failure happened before a product was resolved (e.g. the paywall config
    /// itself was missing). Defaults forward down the chain — `productId` → `errorType` → the
    /// original two-argument method — so every existing conformer keeps compiling and keeps working.
    func onPaywallPurchaseFailed(paywallId: String, error: Error, errorType: String, productId: String?)
    func onPaywallDismissed(paywallId: String)
    /// The user tapped the paywall's Back button (`dismiss.back`), not its close. Fires BEFORE
    /// `onPaywallDismissed`, which still follows because the paywall still leaves the screen. Inside
    /// an onboarding flow the user returns to the step that opened the paywall (the flow's
    /// `on_dismiss_target` is not taken); shown on its own, the paywall closes.
    func onPaywallBack(paywallId: String)
    /// Validate a promo code entered by the user. Call the completion handler with `true` if valid, `false` otherwise.
    func onPromoCodeSubmit(paywallId: String, code: String, completion: @escaping (Bool) -> Void)
    /// Post-purchase: SDK wants the host app to open a deep link URL.
    func onPostPurchaseDeepLink(paywallId: String, url: String)
    /// Post-purchase: SDK wants the host app to continue to the next onboarding step.
    func onPostPurchaseNextStep(paywallId: String)
    /// Restore-purchase lifecycle: fired when the user taps the Restore button on the paywall
    /// and the SDK begins restoring entitlements via StoreKit 2.
    func onPaywallRestoreStarted(paywallId: String)
    /// Restore-purchase lifecycle: fired after the SDK successfully restores. `productIds`
    /// is the list of previously-purchased product identifiers returned by StoreKit. Hosts
    /// that need full transaction details can call `AppDNA.billing.restorePurchases()` to
    /// receive `[ServerEntitlement]` directly.
    func onPaywallRestoreCompleted(paywallId: String, productIds: [String])
    /// Restore-purchase lifecycle: fired when the restore call throws (network failure, no
    /// previous purchases, StoreKit error, etc.). The paywall stays visible.
    func onPaywallRestoreFailed(paywallId: String, error: Error)
}

/// Default empty implementations so delegates can opt into specific callbacks.
public extension AppDNAPaywallDelegate {
    func onPaywallPresented(paywallId: String) {}
    func onPaywallAction(paywallId: String, action: PaywallAction) {}
    func onPaywallPurchaseStarted(paywallId: String, productId: String) {}
    func onPaywallPurchaseCompleted(paywallId: String, productId: String, transaction: TransactionInfo) {}
    func onPaywallPurchaseFailed(paywallId: String, error: Error) {}
    func onPaywallPurchaseFailed(paywallId: String, error: Error, errorType: String) {
        onPaywallPurchaseFailed(paywallId: paywallId, error: error)
    }
    func onPaywallPurchaseFailed(paywallId: String, error: Error, errorType: String, productId: String?) {
        onPaywallPurchaseFailed(paywallId: paywallId, error: error, errorType: errorType)
    }
    func onPaywallDismissed(paywallId: String) {}
    func onPaywallBack(paywallId: String) {}
    func onPromoCodeSubmit(paywallId: String, code: String, completion: @escaping (Bool) -> Void) { completion(false) }
    func onPostPurchaseDeepLink(paywallId: String, url: String) {}
    func onPostPurchaseNextStep(paywallId: String) {}
    func onPaywallRestoreStarted(paywallId: String) {}
    func onPaywallRestoreCompleted(paywallId: String, productIds: [String]) {}
    func onPaywallRestoreFailed(paywallId: String, error: Error) {}
}

// MARK: - Post-Purchase Config

public struct PostPurchaseConfig: Codable {
    public let on_success: PostPurchaseSuccessConfig?
    public let on_failure: PostPurchaseFailureConfig?
}

public struct PostPurchaseSuccessConfig: Codable {
    public let action: String  // "dismiss", "show_message", "deep_link", "next_step"
    public let message: String?
    public let delay_ms: Int?
    public let deep_link_url: String?
    public let confetti: Bool?
    public let lottie_url: String?
}

public struct PostPurchaseFailureConfig: Codable {
    public let action: String  // "show_error", "retry", "dismiss"
    public let message: String?
    public let retry_text: String?
    public let allow_dismiss: Bool?

    /// What a failed purchase does: the authored action, else the error banner, so a failure is never silent.
    /// A pending purchase (Ask to Buy, a slow payment) has not failed and completes later through
    /// `onPurchaseCompleted`, so it NEVER runs `on_failure`, authored or not: the paywall stays open with its CTA back.
    /// A cancel is not a failure either, and stays as authored. Nor is a provider hand-off
    /// (`providerNotAvailable`: the host's provider owns purchases and buys from `onPaywallPurchaseFailed`), so it
    /// shows nothing unless `on_failure` is authored. Android `PostPurchaseFailureConfig.effective`; shared fixtures
    /// `billing/paywall_failure_default_by_error_type`, `billing/paywall_failure_pending_is_silent`.
    static func effective(authored: PostPurchaseFailureConfig?, errorType: String) -> PostPurchaseFailureConfig? {
        if errorType == "pending" { return nil }
        let base: PostPurchaseFailureConfig
        if let authored { base = authored } else {
            if errorType == "userCancelled" || errorType == "pending" || errorType == "providerNotAvailable" { return nil }
            base = PostPurchaseFailureConfig(action: "show_error", message: nil, retry_text: nil, allow_dismiss: nil)
        }
        // the store has no such product, so nothing was ever charged and a retry can never work: say the plan is
        // unavailable, with no retry button, whatever the authored message says. A "dismiss" stays a dismiss.
        if errorType == "productNotFound", base.action == "show_error" || base.action == "retry" {
            return PostPurchaseFailureConfig(action: "show_error", message: unavailableMessage, retry_text: nil, allow_dismiss: base.allow_dismiss)
        }
        return base
    }

    /// what a paywall says when the plan's product is not in the store. Mirrors Android.
    static let unavailableMessage = "This plan isn't available right now."
}

/// The colour of the paywall elements that have no colour field of their own (a plan's trial line and feature
/// checks), and of the trial badge: the paywall's own accent, which is its CTA's authored colour. Nil means
/// nothing is authored, and the brand accent applies. ONE rule; Android `PaywallAccent` is the same, and
/// `packages/sdk-shared-fixtures/dto_parsing/paywall_trial_badge_color.fixture.json` pins both.
enum PaywallAccent {
    /// The CTA's authored colour, as its button resolves it: `cta.style.bg_color`, then `cta.bg_color`.
    static func ctaHex(_ cta: PaywallCTA?) -> String? {
        cta?.authoredBgColor.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// The social-proof trial badge: its own `badge_color` (console "Badge Color"), else the paywall's accent.
    static func trialBadgeHex(_ data: PaywallSectionData?, cta: PaywallCTA?) -> String? {
        data?.badgeColor.flatMap { $0.isEmpty ? nil : $0 } ?? ctaHex(cta)
    }
}

/// What a screen reader says for a paywall image section: the authored alt text, trimmed, or nil when it is
/// blank — the image is then decorative and skipped (`AuthoredImageAccessibility`). ONE rule; Android's
/// `PaywallImageAccessibility` is the same, and `packages/sdk-shared-fixtures/dto_parsing/paywall_image_alt.fixture.json`
/// pins both.
enum PaywallImageAccessibility {
    static func label(_ data: PaywallSectionData?) -> String? {
        AuthoredImageAccessibility.label(data?.alt)
    }
}

/// What a paywall's animation (`lottie`) and video (`video`, `video_background`) sections play, from the
/// section's data. One reading for the renderer and the shared fixture `paywall_media_section_playback`. A blank URL is
/// no section: it draws nothing (the publisher also leaves such a section out).
enum PaywallMediaSection {
    static func lottieBlock(_ data: PaywallSectionData?) -> LottieBlock? {
        guard let url = data?.lottieUrl?.trimmingCharacters(in: .whitespacesAndNewlines), !url.isEmpty else { return nil }
        return LottieBlock(
            lottie_url: url,
            autoplay: true,
            loop: data?.lottieLoop ?? true,
            speed: data?.lottieSpeed ?? 1.0,
            width: nil,
            height: Double(data?.lottieHeight ?? data?.height ?? 180),
            alignment: "center",
            play_on_scroll: nil,
            play_on_tap: nil
        )
    }

    static func videoBlock(_ data: PaywallSectionData?) -> VideoBlock? {
        guard let url = data?.videoUrl?.trimmingCharacters(in: .whitespacesAndNewlines), !url.isEmpty else { return nil }
        let autoplay = data?.videoAutoplay ?? false
        return VideoBlock(
            video_url: url,
            video_thumbnail_url: data?.videoThumbnailUrl ?? data?.imageUrl,
            video_height: Double(data?.videoHeight ?? data?.height ?? 200),
            video_corner_radius: Double(data?.cornerRadius ?? 12),
            // The authored `video_autoplay` / `video_loop`, as Android draws them. Unset is tap-to-play, as before.
            autoplay: autoplay,
            loop: data?.videoLoop ?? false,
            muted: true,
            // An autoplaying section is a moving picture, not a player: no controls.
            controls: !autoplay,
            inline_playback: true
        )
    }
}

/// A paywall spacer's height: `spacer_height`, else `height` (what the console editor writes), else 24 pt.
/// Mirrors Android `PaywallSpacerHeight`; shared fixture `paywall_section_key_fallbacks`.
enum PaywallSpacerHeight {
    static func resolve(_ data: PaywallSectionData?) -> CGFloat {
        data?.spacerHeight ?? data?.height ?? 24
    }
}

/// A testimonial's quote / author text style: the section's `style.elements.<key>` (the Style tab) first, else the
/// content tab's `config.quote_style` / `author_style`. Mirrors Android `PaywallTestimonialStyle`.
enum PaywallTestimonialStyle {
    static func quote(elementStyle: TextStyleConfig?, data: PaywallSectionData?) -> TextStyleConfig? {
        elementStyle ?? data?.quote_style
    }
    static func author(elementStyle: TextStyleConfig?, data: PaywallSectionData?) -> TextStyleConfig? {
        elementStyle ?? data?.author_style
    }
}

/// A boolean that decodes from anything: `true` / `false` as themselves, every other value (a string, a number) as no
/// value, so one odd key never fails the whole section's decode.
struct PaywallLenientFlag: Codable, Equatable {
    let value: Bool?
    init(_ value: Bool?) { self.value = value }
    init(from decoder: Decoder) throws { value = try? decoder.singleValueContainer().decode(Bool.self) }
    func encode(to encoder: Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(value) }
}
