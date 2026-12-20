// SharedFixtureDrivers+Style.swift
//
// iOS driver for the styling fixture kinds. Dispatched from `SharedFixtureTests.drive`'s default
// branch. Every value asserted is produced by a REAL SDK symbol:
//
//   unfold_blockquotes  REAL: `ContentBlockRendererView.normaliseMarkdown`, the rich_text
//                       renderer's blockquote pass.
//   parse_colour   REAL: `Color(hex:)` in Paywalls/PaywallHelperViews.swift — the SDK's only colour
//                  parser on this platform, read back through UIColor so the fixture can compare
//                  0-255 channels against Android's.
//
// The pairing this fixture exists for: Android's `StyleEngine.parseColor` and this
// initialiser must answer the same thing for the same string. They did not. Android's paywall and
// survey renderers each carried a private copy that read 8-char hex as ARGB rather than RGBA and
// fell back to black / white rather than transparent, and this side rendered a six-letter CSS
// colour name as opaque black where Android returned transparent.
//
// © 2026 AppDNA AI, Inc.

import Foundation
import SwiftUI
import UIKit
import XCTest
@testable import AppDNASDK

extension SharedFixtureTests {

    /// Returns `true` when this file owns `fixture.action.kind` (and drove it).
    @MainActor
    func driveStyle(_ f: Fixture, _ h: Harness) async -> Bool {
        switch f.action.kind {
        case "parse_colour": runParseColour(f, h)
        case "unfold_blockquotes": runUnfoldBlockquotes(f, h)
        case "normalise_markdown": runUnfoldBlockquotes(f, h)
        case "resolve_shadow": runResolveShadow(f, h)
        case "resolve_header_inset": runHeaderCloseInset(f, h)
        case "resolve_paywall_section_key_fallbacks": runPaywallSectionKeyFallbacks(f, h)
        case "resolve_paywall_cta_button_element": runPaywallCtaButtonElement(f, h)
        case "resolve_paywall_container_radius": runPaywallContainerRadius(f, h)
        case "resolve_close_first_section": runCloseFirstSection(f, h)
        case "resolve_close_geometry": runCloseGeometry(f, h)
        case "resolve_text_decoration": runTextDecoration(f, h)
        case "resolve_plan_border_width": runPlanBorderWidth(f, h)
        case "resolve_paywall_rebuild_looks": runPaywallRebuildLooks(f, h)
        case "resolve_page_gradient": runPageGradient(f, h)
        case "resolve_surface_column": runSurfaceColumn(f, h)
        case "resolve_surface_layout": runSurfaceLayout(f, h)
        case "resolve_default_text_colour": runDefaultTextColour(f, h)
        case "resolve_paywall_page_ink": runPaywallPageInk(f, h)
        case "bottom_zone_overflows": runBottomZoneOverflows(f, h)
        case "bottom_zone_degrade": runBottomZoneDegrade(f, h)
        case "scroll_cue_visible": runPaywallScrollCue(f, h)
        case "split_plan_price": runSplitPlanPrice(f, h)
        case "resolve_plan_offer_colours": runPlanOfferColours(f, h)
        case "resolve_plan_card_tile": runPlanCardTile(f, h)
        case "resolve_unstyled_secondary_ink": runUnstyledSecondaryInk(f, h)
        case "resolve_icon_grid_icon": runIconGridIcon(f, h)
        case "resolve_paywall_restore_link": runPaywallRestoreLink(f, h)
        case "resolve_testimonial_card": runTestimonialCard(f, h)
        case "resolve_list_marker_ink": runListMarkerInk(f, h)
        case "resolve_element_container": runElementContainer(f, h)
        case "resolve_plan_period": runPlanPeriod(f, h)
        case "resolve_location_search": runLocationSearch(f, h)
        case "resolve_step_auto_advance": runStepAutoAdvance(f, h)
        case "resolve_select_advance_on_pick": runSelectAdvanceOnPick(f, h)
        case "resolve_select_answer_feedback": runSelectAnswerFeedback(f, h)
        case "resolve_select_advance_confirm": runSelectAdvanceConfirm(f, h)
        case "resolve_cta_dependencies": runCtaDependencies(f, h)
        case "resolve_block_bleed": runBlockBleed(f, h)
        case "resolve_block_look": runBlockLook(f, h)
        case "resolve_auto_advance_indicator": runAutoAdvanceIndicator(f, h)
        case "resolve_animated_image": runAnimatedImage(f, h)
        case "resolve_social_proof_variants": runSocialProofVariants(f, h)
        case "resolve_animated_loading_percent": runAnimatedLoadingPercent(f, h)
        case "resolve_slider_headline": runSliderHeadline(f, h)
        case "resolve_slider_headline_geometry": runSliderHeadlineGeometry(f, h)
        case "resolve_slider_headline_thumb": runSliderHeadlineThumb(f, h)
        case "resolve_slider_headline_value_line": runSliderHeadlineValueLine(f, h)
        case "resolve_input_trailing_button": runInputTrailingButton(f, h)
        case "resolve_text_gradient": runTextGradient(f, h)
        case "resolve_overlay_gradient": runOverlayGradient(f, h)
        case "resolve_loading_progress_rows": runLoadingProgressRows(f, h)
        case "resolve_measurement_ruler_labels": runMeasurementRulerLabels(f, h)
        case "resolve_measurement_ruler_ticks": runMeasurementRulerTicks(f, h)
        case "resolve_measurement_ruler_needle": runMeasurementRulerNeedle(f, h)
        case "resolve_measurement_compound": runMeasurementCompound(f, h)
        case "resolve_toggle_side_labels": runToggleSideLabels(f, h)
        case "resolve_measurement_ruler_major_tick_color": runMeasurementRulerMajorTickColor(f, h)
        case "resolve_chart": runChart(f, h)
        case "resolve_chart_extras": runChartExtras(f, h)
        case "resolve_chart_line_curve": runChartLineCurve(f, h)
        case "resolve_chart_grid_top": runChartGridTop(f, h)
        case "resolve_chart_stacked_pair": runChartStackedPair(f, h)
        case "resolve_features_layout": runFeaturesLayout(f, h)
        case "resolve_features_list_layout": runFeaturesListLayout(f, h)
        case "resolve_image_phone_frame": runImagePhoneFrame(f, h)
        case "resolve_header_badge": runHeaderBadge(f, h)
        case "resolve_image_top_bleed": runImageTopBleed(f, h)
        case "resolve_feature_row_style": runFeatureRowStyle(f, h)
        case "resolve_store_price": runStorePrice(f, h)
        case "resolve_plan_savings": runPlanSavings(f, h)
        case "resolve_plan_pack": runPlanPack(f, h)
        case "parse_blocks_leniently": runLenientBlocks(f, h)
        case "resolve_survey_choice_options": runSurveyChoiceOptions(f, h)
        case "resolve_survey_emoji_labels": runSurveyEmojiLabels(f, h)
        case "resolve_survey_question_subtitle": runSurveyQuestionSubtitle(f, h)
        case "resolve_survey_choice_display_style": runSurveyChoiceDisplayStyle(f, h)
        case "resolve_survey_content_items": runSurveyContentItems(f, h)
        case "resolve_survey_question_alignment": runSurveyQuestionAlignment(f, h)
        case "resolve_survey_question_image_position": runSurveyQuestionImagePosition(f, h)
        case "resolve_survey_question_image_style": runSurveyQuestionImageStyle(f, h)
        case "resolve_paywall_variant_looks": runPaywallVariantLooks(f, h)
        case "resolve_paywall_more_plans": runPaywallMorePlans(f, h)
        case "resolve_ruler_slider": runRulerSlider(f, h)
        case "resolve_unit_binding": runUnitBinding(f, h)
        case "resolve_paywall_faq_section": runPaywallFaqSection(f, h)
        case "decode_paywall_wrong_types": runPaywallWrongTypes(f, h)
        case "resolve_paywall_plan_text": runPaywallPlanText(f, h)
        case "resolve_paywall_purchase_elements": runPaywallPurchaseElements(f, h)
        case "resolve_comparison_table_block": runComparisonTableBlock(f, h)
        case "resolve_message_close_button_position": runMessageCloseButtonPosition(f, h)
        case "resolve_text_wrap": runTextWrap(f, h)
        case "resolve_survey_pages": runSurveyPages(f, h)
        case "resolve_inline_rich_text": runInlineRichText(f, h)
        case "resolve_surface_presentation": runSurfacePresentation(f, h)
        case "resolve_message_content_blocks": runMessageContentBlocks(f, h)
        case "resolve_button_label_colour": runButtonLabelColour(f, h)
        case "resolve_onboarding_celebration": runOnboardingCelebration(f, h)
        case "resolve_block_collapse": runBlockCollapse(f, h)
        case "resolve_banner_icon": runBannerIcon(f, h)
        case "resolve_celebration_palette": runCelebrationPalette(f, h)
        case "resolve_google_mark_chip": runGoogleMarkChip(f, h)
        case "resolve_deferred_link_pasteboard": runDeferredLinkPasteboard(f, h)
        case "resolve_facebook_mark_variant": runFacebookMarkVariant(f, h)
        case "resolve_heading_color_runs": runHeadingColorRuns(f, h)
        case "resolve_agreement_consents": runAgreementConsents(f, h)
        case "resolve_survey_sentiment": runSurveySentiment(f, h)
        case "resolve_survey_thank_you": runSurveyThankYou(f, h)
        case "resolve_paywall_segmented_price_ink": runPaywallSegmentedPriceInk(f, h)
        case "resolve_paywall_single_hero_border": runPaywallSingleHeroBorder(f, h)
        case "resolve_paywall_single_hero_price_ink": runPaywallSingleHeroPriceInk(f, h)
        case "resolve_likert_bounds": runLikertBounds(f, h)
        case "resolve_compact_picker_height": runCompactPickerHeight(f, h)
        case "resolve_nav_back_glyph": runNavBackGlyph(f, h)
        case "resolve_link_underline": runLinkUnderline(f, h)
        case "resolve_flow_background": runFlowBackground(f, h)
        case "resolve_nav_chrome": runNavChrome(f, h)
        case "resolve_calendar_month": runCalendarMonth(f, h)
        case "resolve_toggle_label_style": runToggleLabelStyle(f, h)
        case "resolve_step_presentation": runStepPresentation(f, h)
        case "resolve_page_dot_widths": runPageDotWidths(f, h)
        case "resolve_guarantee_icon": runGuaranteeIcon(f, h)
        case "resolve_icon_name": runIconName(f, h)
        case "resolve_warning_banner_chrome": runWarningBannerChrome(f, h)
        case "resolve_toggle_settings": runToggleSettings(f, h)
        case "resolve_in_step_visibility": runVisibilityInStepScope(f, h)
        case "resolve_field_input_style": runFieldInputStyle(f, h)
        case "resolve_plan_order": runPlanOrder(f, h)
        case "resolve_progress_skip_target": runProgressSkipTarget(f, h)
        case "resolve_countdown_progress": runCountdownProgress(f, h)
        case "resolve_countdown_variant": runCountdownVariant(f, h)
        case "resolve_named_icon_library": runNamedIconLibrary(f, h)
        case "resolve_segmented_presentation": runSegmentedPresentation(f, h)
        case "resolve_segmented_default": runSegmentedDefault(f, h)
        case "resolve_select_default": runSelectDefault(f, h)
        case "survey_lifecycle": runSurveyLifecycle(f, h)
        case "resolve_survey_answer_events": runSurveyAnswerEvents(f, h)
        case "resolve_rive_input_kind": runRiveInputKind(f, h)
        case "track_events_with_observer": runEventObserver(f, h)
        default:
            return false
        }
        return true
    }


    // MARK: resolve_field_input_style

    /**
     The three `field_style` keys both natives DECODED, neither drew, and no console
     control wrote, through the resolvers the renderers actually call.

     🔴 The font size is a ladder of THREE spellings of one pixel. The console's two sliders write
     `field_config.input_text_size` and `field_config.font_size`, both renderers read that pair, and
     `field_style.font_size` — which both DTOs declare — was the one nothing read. A document
     carrying it rendered at 14 with no sign an authored value had been dropped.

     Each case answers `[size, weight-or-null, border when clean, border when in error]`, so the
     error swap is measured against its own non-error control in the same row — "the error colour
     appeared" proves nothing unless the clean border is known not to be it.
     */
    private func runFieldInputStyle(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_field_input_style needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let dict = c.objectValue?["value"]?.foundation as? [String: Any],
                  JSONSerialization.isValidJSONObject(dict),
                  let data = try? JSONSerialization.data(withJSONObject: dict),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else {
                XCTFail("[\(f.id)] a block did not decode")
                return NSNull()
            }
            return [
                Double(fieldInputFontSize(block)),
                SharedFixtureTests.orNull(Self.weightName(fieldInputFontWeight(block))),
                Self.hex(fieldBorderColor(block, hasError: false), block),
                Self.hex(fieldBorderColor(block, hasError: true), block),
            ] as [Any]
        }
    }

    /**
     The authored name for a resolved weight, so the fixture reads in the author's vocabulary rather
     than in `UIFont.Weight`'s raw values — and so Android can assert the SAME strings.
     */
    private static func weightName(_ weight: UIFont.Weight?) -> String? {
        guard let weight else { return nil }
        switch weight {
        case .thin: return "thin"
        case .light: return "light"
        case .regular: return "regular"
        case .medium: return "medium"
        case .semibold: return "semibold"
        case .bold: return "bold"
        case .heavy: return "heavy"
        case .black: return "black"
        default: return nil
        }
    }

    /**
     Which authored string the resolver's colour actually IS.

     🔴 MATCHED against the resolver's return value, not re-derived from the block. The first
     version of this helper reproduced `fieldBorderColor`'s own ladder from the authored keys — and
     a test that re-implements the thing under test can only ever agree with it. It would have
     reported the right hex for a resolver that always returned the default.

     A SwiftUI `Color` has no portable hex accessor, so the resolved colour is compared against each
     candidate instead; `Color` is `Equatable`, and both sides are built by the same `Color(hex:)`,
     so the comparison asks exactly "which of these did it pick".
     */
    private static func hex(_ resolved: Color, _ block: ContentBlock) -> Any {
        let fallback = "#D1D5DB"
        var candidates: [String] = [fallback]
        if let b = block.field_style?.border_color { candidates.append(b) }
        if let e = block.field_style?.error_border_color { candidates.append(e) }
        for candidate in candidates where resolved == Color(hex: candidate) { return candidate }
        // Not one of the colours it was allowed to choose — report it rather than guessing, so the
        // fixture names the row instead of passing on a near-miss.
        return NSNull()
    }


    // MARK: resolve_plan_order

    /**
     The order a paywall's plans draw in, through the REAL `PaywallPlanOrder`.

     🔴 `sort_order` was DECODED by both platforms and read by NEITHER, so order came from the
     array's own order and a document carrying an explicit rank drew its plans in whatever order
     they happened to be serialised in.

     🔴 WHAT THIS DRIVER DOES NOT PROVE, stated because it previously claimed otherwise. It called
     the sorter "the renderer calls on both of its plan-resolution sites" — and a driver that calls
     `PaywallPlanOrder.sorted` directly can see that the SORTER sorts and nothing about whether any
     renderer calls it. That blind spot let a real defect through: the sort was wired into the two sites that look a
     plan up BY ID, never into the one that draws, and this fixture stayed green throughout. The
     render-order claim is `PlanOrderRenderTests` (iOS) and `PlanOrderRenderTest` (Android), which
     compare what was DRAWN; this one pins the ordering rule itself, which is still worth pinning.

     Each case is a plain array of plans — the shape a published document carries — decoded through
     `PaywallPlan` so the rank arrives as the DTO coerces it, not as a literal the driver chose.
     */
    private func runPlanOrder(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_plan_order needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let array = c.objectValue?["value"]?.foundation as? [[String: Any]],
                  let data = try? JSONSerialization.data(withJSONObject: array),
                  let plans = try? JSONDecoder().decode([PaywallPlan].self, from: data) else {
                XCTFail("[\(f.id)] a plan array did not decode")
                return NSNull()
            }
            return PaywallPlanOrder.sorted(plans).map { SharedFixtureTests.orNull($0.id) }
        }
    }


    // MARK: resolve_progress_skip_target

    /**
     Where the progress bar's "Skip" link goes, through the REAL `ProgressSkipTarget` both
     renderers call.

     The three `nil` reasons are the point: no target, an empty/whitespace target, and a target
     naming a step that is not in the flow. Each must behave the same on both platforms, and a
     stale id must degrade to advancing rather than leaving Skip doing nothing.
     */
    private func runProgressSkipTarget(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_progress_skip_target needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let value = c.objectValue?["value"]?.objectValue
            let target = value?["skip_to_step"]?.foundation as? String
            let ids = (value?["step_ids"]?.foundation as? [Any])?.compactMap { $0 as? String } ?? []
            return SharedFixtureTests.orNull(ProgressSkipTarget.resolve(target, stepIds: ids))
        }
    }


    // MARK: resolve_countdown_progress

    /**
     How far a countdown has run, through the REAL `CountdownProgress` both indicators read.

     The ring was frozen at 0.75 on BOTH platforms — the preview's mock in two renderers — so the
     cases that matter are the ones a frozen value gets wrong: full, half, expired, and the clamps.
     */
    private func runCountdownProgress(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_countdown_progress needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let v = c.objectValue?["value"]?.objectValue
            let remaining = (v?["remaining"]?.foundation as? NSNumber)?.intValue ?? 0
            let initial = (v?["initial"]?.foundation as? NSNumber)?.intValue ?? 0
            return CountdownProgress.remainingFraction(remainingSeconds: remaining, initialSeconds: initial)
        }
    }


    // MARK: resolve_countdown_variant

    /**
     Which variant a paywall countdown draws, through the REAL `PaywallCountdownVariant` the
     renderer dispatches on. The fallback is the part that would diverge between platforms, so the
     off-list and empty-string cases carry as much weight as the four real values.
     */
    private func runCountdownVariant(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_countdown_variant needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let v = c.objectValue?["value"]?.objectValue
            return PaywallCountdownVariant.resolve(
                v?["variant"]?.foundation as? String,
                timerVariant: v?["timer_variant"]?.foundation as? String
            )
        }
    }


    // MARK: resolve_named_icon_library

    /**
     Which library a BARE icon string belongs to, through the REAL `NamedIcon` both feature
     renderers call.

     The unknown-name case is the one that matters: it must answer `lucide` and never `emoji`,
     because the emoji arm prints the name as prose — which is the defect this fixes.
     */
    private func runNamedIconLibrary(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_named_icon_library needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let raw = c.objectValue?["value"]?.objectValue?["icon"]?.foundation as? String
            return SharedFixtureTests.orNull(NamedIcon.reference(raw)?.library)
        }
    }

    // MARK: resolve_element_container

    /**
     The per-element container style, through the REAL DTO: the entry decodes as
     `SectionElementConfig` and resolves through `container`, which is what the renderer reads.
     */
    private func runElementContainer(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_element_container needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let dict = c.objectValue?["value"]?.foundation as? [String: Any],
                  JSONSerialization.isValidJSONObject(dict),
                  let data = try? JSONSerialization.data(withJSONObject: dict),
                  let entry = try? JSONDecoder().decode(SectionElementConfig.self, from: data) else {
                XCTFail("[\(f.id)] an element entry did not decode")
                return NSNull()
            }
            guard let container = entry.container else { return NSNull() }
            return [
                SharedFixtureTests.orNull(container.border?.color),
                SharedFixtureTests.orNull(container.border?.width),
                SharedFixtureTests.orNull(container.border?.radius),
                SharedFixtureTests.orNull(container.corner_radius),
                SharedFixtureTests.orNull(container.opacity),
                SharedFixtureTests.orNull(container.padding?.top),
            ] as [Any]
        }
    }

    // MARK: resolve_plan_period

    /**
     A plan's billing period, through the REAL `PaywallPlan` decode.

     The field was on both DTOs and readable by neither surface that matters: this platform
     declared `periodTextStyle` and never drew it, so a period authored anywhere showed on Android
     and nowhere here. An empty string resolves to nil, because both renderers treat it as absent
     rather than drawing a blank label against the price.
     */
    private func runPlanPeriod(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_plan_period needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let dict = c.objectValue?["value"]?.foundation as? [String: Any],
                  JSONSerialization.isValidJSONObject(dict),
                  let data = try? JSONSerialization.data(withJSONObject: dict),
                  var plan = try? JSONDecoder().decode(PaywallPlan.self, from: data) else {
                XCTFail("[\(f.id)] a plan did not decode")
                return NSNull()
            }
            /*
             A case may carry a `store_period` BESIDE its `value`, because the store's ISO
             period is filled in by the presenter and is never part of a published document, so it
             cannot live inside the plan the decoder reads.

             `displayPeriod` rather than `period`: for every case without a `store_period` the two
             are identical, which is why the assertions written before store periods existed still stand unchanged.
            */
            plan.resolvedStorePeriod = c.objectValue?["store_period"]?.stringValue
            guard let period = plan.displayPeriod, !period.isEmpty else { return NSNull() }
            return period
        }
    }

    // MARK: resolve_location_search

    /**
     The Console's four location settings, resolved for the surface that offers them.

     🔴 FOUR SURFACES, NOT TWO. A form-step Location field takes its config as a typed
     `FormFieldConfig`; an `input_location` content block takes a free-form `field_config` map. The
     field read all four settings and the block read NONE, because the block had grown its own copy
     of the search call that took only the query — so Type = "city" returned street addresses and an
     authored Min characters did nothing, silently, on both platforms.

     Both shapes go through the REAL `LocationSearchSettings`, and the typed one through the REAL
     `FormFieldConfig` decode, because a driver that builds the config by hand can only ever agree
     with itself.

     The two `defaultMinChars` are deliberate: 2 for a form-step field, 3 for a content block (what
     the Console seeds), preserved per surface so no published flow changes.
     */
    private func runLocationSearch(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_location_search needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let obj = c.objectValue,
                  let surface = obj["surface"]?.stringValue,
                  let raw = obj["value"]?.foundation as? [String: Any] else {
                XCTFail("[\(f.id)] a case needs {surface, value}")
                return NSNull()
            }
            let resolved: LocationSearchSettings
            switch surface {
            case "content_block":
                resolved = LocationSearchSettings.from(
                    blockConfig: raw.mapValues { AnyCodable($0) }, defaultMinChars: 3)
            case "form_field":
                guard JSONSerialization.isValidJSONObject(raw),
                      let data = try? JSONSerialization.data(withJSONObject: raw),
                      let typed = try? JSONDecoder().decode(FormFieldConfig.self, from: data) else {
                    XCTFail("[\(f.id)] a form field config did not decode")
                    return NSNull()
                }
                resolved = LocationSearchSettings.from(fieldConfig: typed, defaultMinChars: 2)
            default:
                XCTFail("[\(f.id)] unknown surface \(surface)")
                return NSNull()
            }
            let parts = [resolved.type ?? "-", resolved.biasCountry ?? "-", resolved.language ?? "-",
                         String(resolved.minChars)]
            return parts.joined(separator: "|")
        }
    }

    // MARK: parse_blocks_leniently

    /**
     A wrongly-typed field must not delete its block, and an undecodable element must not
     truncate the ones after it. Through the REAL `[ContentBlock]` decode, the lenient one.

     Before this the array decode THREW on the first bad element, which failed the step, then the
     flow, and the SDK dropped the whole document — so the honest assertion is the surviving ids,
     because "it did not throw" is only half of what changed.
     */
    private func runLenientBlocks(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] parse_blocks_leniently needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let raw = c.objectValue?["value"]?.foundation as? [Any] else {
                XCTFail("[\(f.id)] a case had no value array")
                return [] as [Any]
            }
            // Wrapped in a container keyed exactly as a step is, so the path under test is the one
            // production takes — not a bare array decode that happens to behave the same.
            let wrapper: [String: Any] = ["content_blocks": raw]
            guard JSONSerialization.isValidJSONObject(wrapper),
                  let data = try? JSONSerialization.data(withJSONObject: wrapper) else {
                XCTFail("[\(f.id)] a case did not serialise")
                return [] as [Any]
            }
            struct Holder: Decodable {
                let content_blocks: [ContentBlock]?
                enum CodingKeys: String, CodingKey { case content_blocks }
                init(from decoder: Decoder) throws {
                    let c = try decoder.container(keyedBy: CodingKeys.self)
                    content_blocks = try c.decodeLenientArray(ContentBlock.self, forKey: .content_blocks, in: "fixture")
                }
            }
            guard let holder = try? JSONDecoder().decode(Holder.self, from: data) else {
                XCTFail("[\(f.id)] the lenient decode THREW — which is the defect itself")
                return [] as [Any]
            }
            return (holder.content_blocks ?? []).map { $0.id ?? "" } as [Any]
        }
    }


    // MARK: resolve_survey_choice_options

    /**
     A survey choice option's icon, through the REAL `ChoiceConfig` decode and `resolvedIcon`.

     🔴 The assertion is the SURVIVING OPTIONS as well as their icons, because the defect deleted
     options. `icon` was declared `String?` inside a lenient array, so the object form `IconRefSchema`
     accepts made that element fail to decode and the respondent saw one fewer choice — silently.
     An option with no icon resolves to `id|`, so a dropped option can never be read as an
     icon-less one.
     */
    private func runSurveyChoiceOptions(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_survey_choice_options needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let raw = c.objectValue?["value"]?.foundation as? [Any] else {
                XCTFail("[\(f.id)] a case had no value array")
                return [] as [Any]
            }
            // Through `choice_config`, keyed exactly as Firestore sends it, so the path under test
            // is production's — including the lenient array that did the dropping.
            let wrapper: [String: Any] = ["options": raw]
            guard JSONSerialization.isValidJSONObject(wrapper),
                  let data = try? JSONSerialization.data(withJSONObject: wrapper),
                  let cfg = try? JSONDecoder().decode(ChoiceConfig.self, from: data) else {
                XCTFail("[\(f.id)] choice_config did not decode at all")
                return [] as [Any]
            }
            return (cfg.options ?? []).map { opt -> Any in
                let icon = opt.resolvedIcon
                let parts = [opt.id ?? "", icon?.library ?? "", icon?.name ?? ""]
                // "id|" for no icon; "id|library|name" otherwise.
                return icon == nil ? "\(parts[0])|" : parts.joined(separator: "|")
            } as [Any]
        }
    }


    // MARK: resolve_survey_emoji_labels

    /**
     An emoji scale's end captions, through the REAL `EmojiConfig` decode and the resolved labels the
     view draws. `-` stands for "no caption", so a dropped label is asserted rather than skipped.
     */
    private func runSurveyEmojiLabels(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_survey_emoji_labels needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let raw = (c.objectValue?["value"]?.foundation as? [String: Any]) ?? [:]
            guard JSONSerialization.isValidJSONObject(raw),
                  let data = try? JSONSerialization.data(withJSONObject: raw),
                  let cfg = try? JSONDecoder().decode(EmojiConfig.self, from: data) else {
                XCTFail("[\(f.id)] emoji_config did not decode")
                return "decode-failed"
            }
            return "\(cfg.resolvedLowLabel ?? "-")|\(cfg.resolvedHighLabel ?? "-")"
        }
    }

    // MARK: resolve_message_content_blocks

    /// A message's content blocks through the REAL `MessageContent` decode, and a block action through the REAL
    /// `MessageBlockAction.resolve` the message's block view routes with.
    private func runMessageContentBlocks(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_message_content_blocks needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let obj = c.objectValue
            if let action = obj?["action"]?.foundation as? String { return MessageBlockAction.resolve(action).rawValue }
            guard let raw = obj?["content"]?.foundation as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: raw),
                  let content = try? JSONDecoder().decode(MessageContent.self, from: data) else {
                XCTFail("[\(f.id)] a content case did not decode")
                return ""
            }
            return (content.content_blocks ?? []).map { $0.id ?? "" }.joined(separator: ",")
        }
    }

    // MARK: resolve_surface_presentation

    /// A paywall / modal message presentation, through the REAL `SurfacePresentationConfig` decode and
    /// `ResolvedSurfacePresentation.resolve` both presenters call.
    private func runSurfacePresentation(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_surface_presentation needs action.cases")
            return
        }
        func num(_ d: Double) -> String { d == d.rounded() ? String(Int(d)) : String(d) }
        h.state["results"] = cases.map { c -> Any in
            let obj = c.objectValue
            let dismissible = (obj?["dismissible"]?.foundation as? Bool) ?? true
            var config: SurfacePresentationConfig?
            if let raw = obj?["value"]?.foundation as? [String: Any],
               let data = try? JSONSerialization.data(withJSONObject: raw) {
                config = try? JSONDecoder().decode(SurfacePresentationConfig.self, from: data)
            }
            let r = ResolvedSurfacePresentation.resolve(config, dismissible: dismissible)
            return [r.style.rawValue, r.height.rawValue, "\(r.blur)", r.backdropColor, num(r.backdropOpacity),
                    num(r.cornerRadius), "\(r.grabHandle)", "\(r.dragToDismiss)", "\(r.tapBackdropToDismiss)"].joined(separator: "|")
        }
    }

    // MARK: resolve_inline_rich_text

    /// Whether a paywall / message / survey string is parsed as inline rich text, and what a reader sees,
    /// through the REAL `InlineRichText.has` / `plain` every one of those text views calls. `has|plain`.
    private func runInlineRichText(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_inline_rich_text needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let s = (c.objectValue?["value"]?.foundation as? String) ?? ""
            return "\(InlineRichText.has(s))|\(InlineRichText.plain(s))"
        }
    }

    // MARK: resolve_survey_question_subtitle

    /**
     A survey question's subtitle and its survey-wide style, through the REAL `SurveyQuestion` and
     `SurveyTheme` decodes and the `displaySubtitle` / `resolvedSubtitleFontSize` the renderer draws from.
     Each case resolves to `subtitle|size|colour`.
     */
    private func runSurveyQuestionSubtitle(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_survey_question_subtitle needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let obj = c.objectValue,
                  let q = obj["question"]?.foundation, let t = obj["theme"]?.foundation,
                  let qData = try? JSONSerialization.data(withJSONObject: q),
                  let tData = try? JSONSerialization.data(withJSONObject: t),
                  let question = try? JSONDecoder().decode(SurveyQuestion.self, from: qData),
                  let theme = try? JSONDecoder().decode(SurveyTheme.self, from: tData) else {
                XCTFail("[\(f.id)] a case did not decode")
                return ""
            }
            let size = theme.resolvedSubtitleFontSize
            let sizeText = size == size.rounded() ? String(Int(size)) : String(size)
            return "\(question.displaySubtitle ?? "")|\(sizeText)|\(theme.subtitle_color ?? "")"
        }
    }


    // MARK: resolve_message_close_button_position

    /** A message's close-control corner through the REAL MessageConfig decode and `closeButtonAlignment`. */
    private func runMessageCloseButtonPosition(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else { XCTFail("[\(f.id)] needs action.cases"); return }
        h.state["results"] = cases.map { c -> Any in
            guard let content = c.objectValue?["content"]?.foundation,
                  let data = try? JSONSerialization.data(withJSONObject: ["name": "m", "message_type": "modal", "content": content, "trigger_rules": ["event": "e"]]),
                  let config = try? JSONDecoder().decode(MessageConfig.self, from: data), let mc = config.content else {
                XCTFail("[\(f.id)] did not decode"); return ""
            }
            return mc.closeButtonAlignment == .topLeading ? "leading" : "trailing"
        }
    }

    // MARK: resolve_text_wrap

    /** `text_wrap` on each surface, through the REAL decoders and the shared `TextWrap` rule. */
    private func runTextWrap(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else { XCTFail("[\(f.id)] needs action.cases"); return }
        h.state["results"] = cases.map { c -> Any in
            let o = c.objectValue ?? [:]
            guard let config = o["config"]?.foundation, let surface = o["surface"]?.stringValue else {
                XCTFail("[\(f.id)] a case needs surface + config"); return ""
            }
            let raw: String?
            switch surface {
            case "onboarding_heading":
                guard let data = try? JSONSerialization.data(withJSONObject: config),
                      let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else { XCTFail("[\(f.id)] block"); return "" }
                raw = block.textWrap
            case "survey_theme":
                guard let data = try? JSONSerialization.data(withJSONObject: config),
                      let theme = try? JSONDecoder().decode(SurveyTheme.self, from: data) else { XCTFail("[\(f.id)] theme"); return "" }
                raw = theme.merged(onto: SurveyTheme()).text_wrap
            case "message_content":
                guard let data = try? JSONSerialization.data(withJSONObject: ["name": "m", "message_type": "modal", "content": config, "trigger_rules": ["event": "e"]]),
                      let mc = (try? JSONDecoder().decode(MessageConfig.self, from: data))?.content else { XCTFail("[\(f.id)] message"); return "" }
                raw = mc.text_wrap
            default:
                XCTFail("[\(f.id)] unknown surface \(surface)"); return ""
            }
            return TextWrap.resolve(raw)
        }
    }

    // MARK: resolve_comparison_table_block

    /** a `comparison_table` content block through the REAL ContentBlock decode, `ComparisonTableBlock.data` and the shared `PaywallComparisonTableStyle`. */
    private func runComparisonTableBlock(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else { XCTFail("[\(f.id)] needs action.cases"); return }
        h.state["results"] = cases.map { c -> Any in
            guard let fc = c.objectValue?["field_config"]?.foundation,
                  let data = try? JSONSerialization.data(withJSONObject: [["id": "c", "type": "comparison_table", "field_config": fc]]),
                  let block = (try? JSONDecoder().decode([ContentBlock].self, from: data))?.first else { XCTFail("[\(f.id)] did not decode"); return "" }
            let t = PaywallComparisonTableStyle.resolve(ComparisonTableBlock.data(block), pageBackground: "#FFFFFF")
            let hl = t.columns.enumerated().filter { $0.element.highlighted }.map { String($0.offset) }
            let rows = ComparisonTableBlock.data(block)?.tableRows?.count ?? 0
            return "\(t.columns.map(\.label).joined(separator: ","))|\(hl.joined(separator: ","))|\(rows)|\(t.columns.first?.checkHex ?? "")"
        }
    }

    // MARK: resolve_paywall_plan_text

    /**
     `{{plan.*}}` text filled from one plan, through the real plan decode (inside a `plans` section in
     `layout.sections`), the presenter's real store substitutions and `PaywallPlanTokens.fill`, the call the renderer's
     `loc` makes. `store_*` keys are what the store answered and are stripped from the published plan.
     */
    private func runPaywallPlanText(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_paywall_plan_text needs action.cases"); return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let v = c.objectValue?["value"]?.foundation as? [String: Any], let text = v["text"] as? String else {
                XCTFail("[\(f.id)] a case had no value.text"); return NSNull()
            }
            guard let p = v["plan"] as? [String: Any] else { return PaywallPlanTokens.fill(text, plan: nil) }
            let id = p["product_id"] as? String ?? ""
            var prices: [String: String] = [:], periods: [String: String] = [:], trials: [String: String] = [:], amounts: [String: Double] = [:]
            if let x = p["store_price"] as? String { prices[id] = x }
            if let x = p["store_period"] as? String { periods[id] = x }
            if let x = p["store_trial"] as? String { trials[id] = x }
            if let x = p["store_amount"] as? NSNumber { amounts[id] = x.doubleValue }
            let published = p.filter { !$0.key.hasPrefix("store_") }
            let doc: [String: Any] = ["id": "fixture_paywall", "layout": ["type": "stack", "sections": [["type": "plans", "config": ["plans": [published]]]]]]
            guard let data = try? JSONSerialization.data(withJSONObject: doc),
                  let config = try? JSONDecoder().decode(PaywallConfig.self, from: data) else {
                XCTFail("[\(f.id)] the paywall did not decode"); return NSNull()
            }
            let drawn = config.applyingStorePrices(prices).applyingStorePeriods(periods)
                .applyingStoreTrials(trials).applyingStoreAmounts(amounts)
            let plan = drawn.sections.first(where: { $0.type == "plans" })?.data?.plans?.first
            return PaywallPlanTokens.fill(text, plan: plan)
        }
    }

    // MARK: resolve_paywall_purchase_elements

    /**
     the consent gate, the CTA subline and the timeline's icon discs, through the REAL PaywallConfig decode and
     `PaywallPurchaseElements`, the rule the renderer's arms draw from.
     */
    private func runPaywallPurchaseElements(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_paywall_purchase_elements needs action.cases"); return
        }
        func n(_ v: CGFloat) -> String { v == v.rounded() ? String(Int(v)) : String(Double(v)) }
        h.state["results"] = cases.map { c -> Any in
            guard let o = c.objectValue, let type = o["type"]?.foundation as? String, let cfg = o["config"]?.foundation,
                  // a case's `dismiss` object rides on the document, decoded as the paywall's own.
                  let data = try? JSONSerialization.data(withJSONObject: (["id": "p", "name": "p", "layout": ["type": "stack", "sections": [["id": "s", "type": type, "config": cfg]]]] as [String: Any])
                      .merging(o["dismiss"].map { ["dismiss": $0.foundation as Any] } ?? [:]) { a, _ in a }),
                  let config = try? JSONDecoder().decode(PaywallConfig.self, from: data),
                  let section = config.sections.first else {
                XCTFail("[\(f.id)] a case did not decode"); return ""
            }
            let d = section.data
            let E = PaywallPurchaseElements.self
            if type == "segmented_look" {
                let r = PaywallSegmentedLook.resolve(d, accent: "#6366F1")
                let a = r.pillAlpha == r.pillAlpha.rounded() ? String(Int(r.pillAlpha)) : String(r.pillAlpha)
                return "\(r.custom)|\(r.trackHex ?? "")|\(r.pillHex)@\(a)|\(r.selectedTextHex ?? "")|\(r.borderHex)"
            }
            if type == "features_look" { return "\(E.featuresTitle(d) ?? "")|\(E.isChipsLayout(d))" }
            if type == "segmented" { return "\(d?.showSelectedPrice != false)" }
            if type == "segmented_width" { return E.segmentedWidth(d) }
            if type == "segment_contents" {
                // the price line under the control, then each plan's segment parts (PaywallSegmentContents).
                let line = !PaywallSegmentContents.isFull(d) && d?.showSelectedPrice != false
                let segs = (d?.plans ?? []).enumerated().map { i, p in
                    PaywallSegmentContents.parts(d, plan: p, index: i).map { "\($0.kind)=\($0.text)" }.joined(separator: ",")
                }
                return "\(line)|" + segs.joined(separator: ";")
            }
            if type == "segmented_size" { let z = E.segmentedSize(d); return "\(z.height.map(n) ?? "")|\(z.fontSize.map(n) ?? "")" }
            if type == "timeline_inline" { return "\(E.timelineTitleInline(d))" }
            if type == "strike_position" { return E.strikethroughPosition(d) }
            if type == "timeline_tail" { return "\(n(E.connectorTail(d)))|\(E.connectorTailHex(d) ?? "")" }
            if type == "segmented_padding" { return E.segmentedPadding(d).map(n) ?? "" }
            if type == "segmented_weight" { return E.segmentedFontWeight(d).map(String.init) ?? "" }
            if type == "timeline_subtitle_size" { return n(E.timelineSubtitleSize(d)) }
            if type == "guarantee_look" {
                let g = E.guaranteeLook(d)
                return "\(g.inline ? "inline" : "stacked")|\(g.symbol)|\(n(g.iconSize))|\(g.iconHex)|\(n(g.fontSize))|\(g.textHex ?? "")"
            }
            if type == "timeline_icon_style" { return E.timelineIconStyle(d) }
            if type == "timeline_icon_glyph" { return E.timelineIconGlyph(d?.items?.first?.icon, d) }
            if type == "footer_note_icon_style" { return E.footerNoteIconStyle(d) }
            if type == "footer_note_help" {
                guard let h = E.footerNoteHelp(d) else { return "none" }
                return "\(h.icon)|\(h.colorHex ?? "")|\(h.url ?? "")"
            }
            if type == "consent_gap" { return E.consentGap(d).map(n) ?? "" }
            if type == "timeline_step_gap" { return n(E.timelineStepGap(d)) }
            if type == "timeline_disc_ring" {
                guard let item = d?.items?.first, let r = E.discRing(item, d) else { return "none" }
                return "\(r.hex)|\(n(r.width))"
            }
            if type == "feature_chip_box" { let b = E.featureChipBox(d?.itemFontSize.map { Double($0) }); return "\(n(CGFloat(b.line)))|\(n(CGFloat(b.height)))|\(n(b.padV))|\(n(b.padH))|\(n(b.gap))" }
            if type == "plan_price_weight" { return E.planPriceWeight(d?.plans?.first).map(String.init) ?? "" }
            if type == "plan_name_state" {
                func enc(_ lk: (color: String?, size: CGFloat?, weight: Int?)?) -> String {
                    guard let lk = lk else { return "none" }
                    return "\(lk.color ?? "")|\(lk.size.map(n) ?? "")|\(lk.weight.map(String.init) ?? "")"
                }
                let p0 = d?.plans?.first
                return "\(enc(E.planLabelLook(p0, state: E.planNameState(d, selected: true))));\(enc(E.planLabelLook(p0, state: E.planNameState(d, selected: false))))"
            }
            if type == "review_stars" { let r = E.reviewStarLook(d); return "\(r.size.map(n) ?? "")|\(r.outline)" }
            if type == "plan_label" {
                guard let lk = E.planLabelLook(d?.plans?.first) else { return "none" }
                return "\(lk.color ?? "")|\(lk.size.map(n) ?? "")|\(lk.weight.map(String.init) ?? "")"
            }
            if type == "plans_indicator" {
                guard let look = PaywallPlanIndicator.resolve(d) else { return "none" }
                func enc(_ p: (disc: String?, ring: String?, dot: String?, check: String?)) -> String {
                    [("disc", p.disc), ("ring", p.ring), ("dot", p.dot), ("check", p.check)].compactMap { k, v in v.map { "\(k)=\($0)" } }.joined(separator: ",")
                }
                return "\(look.style)|\(look.unselected)|\(n(look.size))|\(n(look.ring))|\(n(look.dot))|\(enc(look.parts(selected: true, sel: "S", unsel: "U", checkInk: "K")))|\(enc(look.parts(selected: false, sel: "S", unsel: "U", checkInk: "K")))"
            }
            if type == "plans_radio" {
                let t = E.radioColors(d)
                return "\(E.radioPosition(d))|\(t.selected ?? "")|\(t.unselected ?? "")"
            }
            if type == "testimonial" { return E.testimonialAuthorPill(d) ?? "" }
            if type == "plans_carousel" { return E.carouselCardLayout(raw: d?.carouselCardLayout) }
            if type == "scroll_cue_enabled" { return "\(PaywallScrollCue.enabled(o["scroll_cue"]?.foundation as? Bool))" }
            if type == "header_wrap" { return PaywallHeaderInset.textWrap(d?.textWrap) }
            if type == "header_top" { return n(PaywallHeaderInset.topInset(authored: d?.topInset)) }
            if type == "stack_lift" {
                func num(_ k: String) -> CGFloat { CGFloat((o[k]?.foundation as? NSNumber)?.doubleValue ?? 0) }
                let st = o["section_type"]?.foundation as? String
                return n(PaywallHeaderInset.stackLift(previousType: o["previous_type"]?.foundation as? String, type: st, previousBottom: num("previous_bottom"),
                                                      gapBetween: num("gap_between"), top: num("top"),
                                                      inset: st == "header" ? PaywallHeaderInset.topInset(authored: d?.topInset) : 0))
            }
            if type == "header_stack_lift" {
                func num(_ k: String) -> CGFloat { CGFloat((o[k]?.foundation as? NSNumber)?.doubleValue ?? 0) }
                return n(PaywallHeaderInset.stackedHeaderLift(previousBottom: num("previous_bottom"), gapBetween: num("gap_between"), top: num("top"),
                                                              inset: PaywallHeaderInset.topInset(authored: d?.topInset)))
            }
            if type == "dismiss_square" {
                return "\(n(E.dismissCornerRadius(config.dismiss?.glyphCornerRadius)))|\(E.dismissFill(config.dismiss?.glyphBgColor) ?? "")"
            }
            if type == "cta_shadow" {
                guard let sh = E.ctaShadow(d) else { return "" }
                return "\(sh.color)|\(n(CGFloat(sh.blur)))|\(n(CGFloat(sh.x)))|\(n(CGFloat(sh.y)))"
            }
            if type == "text_link_text" { return E.textLinkDismissText(o["dismiss_text"]?.foundation as? String) }
            if type == "cta_subtitle_position" { return E.ctaSubtitlePosition(d) }
            if type == "pinned_fade" { return E.pinnedFade(d).map { "\($0.hex)|\(n($0.height))" } ?? "" }
            if type == "pinned_overlays_body" { return "\(E.pinnedOverlaysBody(d))|\(E.pinnedOverlayBackdrop(d, pageHex: o["page"]?.foundation as? String) ?? "")" }
            if type == "consent_ring" { return "\(E.consentRingColor(d) ?? "")|\(n(E.consentRingWidth(d)))" }
            if type == "consent_look" { return "\(E.consentCheckboxShape(d))|\(n(E.consentCheckboxSize(d)))|\(E.consentDimsCta(d))" }
            if type == "cta_disabled_look" { return E.ctaDisabledLook(d).map { "\($0.bg ?? "")|\($0.text ?? "")" } ?? "none" }
            if type == "dismiss_look" {
                return "\(E.dismissGlyphBackground(config.dismiss?.glyphBackground))|\(E.dismissGlyph(config.dismiss?.glyph))"
            }
            if type == "cta_height" { return E.ctaHeight(d).map(n) ?? "" }
            if type == "cta_shape" {
                let w = CGFloat((o["width"]?.foundation as? NSNumber)?.doubleValue ?? 0)
                let hgt = CGFloat((o["height"]?.foundation as? NSNumber)?.doubleValue ?? 0)
                let round: CGFloat = E.roundableCorner(E.ctaPointCornerRadius(d), width: w, height: hgt)
                let corner: String = round > 0 ? "|\(n((round * 100).rounded() / 100))" : ""
                return "\(E.ctaShape(d))|\(n(E.ctaPointDepth(width: w, height: hgt)))\(corner)"
            }
            if type == "text_weight" {
                let fallback = (o["fallback"]?.foundation as? NSNumber)?.intValue ?? 400
                return String(paywallFontWeightValue(o["font_weight"]?.foundation as? String, default: fallback))
            }
            if type == "cta_chunky_edge" {
                guard let e = E.ctaChunkyEdge(d, fillHex: (o["fill"]?.foundation as? String) ?? "", disabled: (o["disabled"]?.foundation as? Bool) ?? false) else { return "" }
                return "\(n(CGFloat(e.width)))|\(e.color ?? "")"
            }
            if type == "text_link_ink" {
                let k = E.textLinkDismissInk(dismissColor: o["dismiss_color"]?.foundation as? String, cta: d)
                return "\(k.kind)|\(k.hex ?? "")"
            }
            if type == "grouped_check" {
                let fill = d?.unselectedBgColor ?? "#FFFFFF"
                return GroupedPlanListView.checkHex(border: d?.selectedBorderColor, selectedText: d?.selectedTextColor, fillHex: fill,
                                                    inkHex: PaywallTextDefaults.readableHex(on: fill), accentHex: "#6366F1")
            }
            if type == "pinned_panel" {
                guard let p = E.pinnedPanel(d) else { return "" }
                return "\(p.hex)|\(Int(p.radius))"
            }
            if type == "pinned_panel_inset" { return "\(Int(E.pinnedPanelTopInset(d)))" }
            if type == "cta_restore" {
                return "\(E.restorePlacement(d))|\(E.hasFooterRow(d))|\(E.footerNoteText(d) ?? "")"
            }
            if type == "plans" {
                return "\(PaywallPlanBadge.cardPosition(d?.badgePosition))|\(E.isTrailingStackedPrice(d?.priceLayout))"
            }
            if type == "features" {
                let named = o["plan_features"]?.foundation as? [String]
                let rows = E.planFeatureRows(features: d?.features ?? [], items: d?.items, filter: d?.planFilter, planFeatures: named)
                return (rows.items ?? []).map { "\($0.displayText ?? ""):\($0.included == false ? "out" : "in")" }.joined(separator: ",")
            }
            if type == "cta" {
                let consent = E.consentText(d)
                let enabled = E.ctaEnabled(isPurchasing: false, hasPlan: true, consentRequired: consent != nil,
                                           consentGiven: (o["consent_checked"]?.foundation as? Bool) ?? false)
                return "\(consent ?? "")|\(enabled)|\(E.ctaSubtitle(d) ?? "")|\(n(E.ctaSubtitleFontSize(d)))"
            }
            let stops = E.connectorStops(d)?.map { "\($0.0)@\(n(CGFloat($0.1)))" }.joined(separator: ",") ?? ""
            let items = (d?.items ?? []).map { "\(E.discFillHex($0, d)):\(E.discIconHex($0))" }.joined(separator: ",")
            return "\(E.isIconDisc(d))|\(n(E.discSize(d)))|\(n(E.connectorWidth(d)))|\(stops)|\(E.connectorHex(d) ?? "")|\(items)"
        }
    }

    // MARK: decode_paywall_wrong_types

    /** a paywall document through the REAL `PaywallConfig.decodeWithDarkVariant` the config manager presents with. */
    private func runPaywallWrongTypes(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] decode_paywall_wrong_types needs action.cases"); return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let doc = c.objectValue?["paywall"]?.foundation as? [String: Any] else {
                XCTFail("[\(f.id)] a case has no paywall"); return ""
            }
            guard let config = try? PaywallConfig.decodeWithDarkVariant(doc, sanitize: { try JSONSerialization.data(withJSONObject: $0) }, decoder: JSONDecoder()) else {
                return "no"
            }
            let cue = config.layout?.scroll_cue.map { String($0) } ?? "-"
            let consent = config.sections.first?.data?.consentFontSize.map { v -> String in
                v.rounded() == v ? String(Int(v)) : String(Double(v))
            } ?? "-"
            return "yes|sections=\(config.sections.count)|scroll_cue=\(cue)|glyph=\(config.dismiss?.glyph ?? "-")|consent=\(consent)"
        }
    }

    // MARK: resolve_paywall_faq_section

    /** the paywall `faq` section through the REAL PaywallConfig decode and `PaywallFaqSection.items`, the rows the renderer draws. */
    private func runPaywallFaqSection(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_paywall_faq_section needs action.cases"); return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let cfg = c.objectValue?["config"]?.foundation,
                  let data = try? JSONSerialization.data(withJSONObject: ["id": "p", "name": "p", "layout": ["type": "stack", "sections": [["id": "f", "type": "faq", "config": cfg]]]]),
                  let config = try? JSONDecoder().decode(PaywallConfig.self, from: data),
                  let section = config.sections.first else {
                XCTFail("[\(f.id)] a case did not decode"); return ""
            }
            let rows = PaywallFaqSection.items(section.data)
            let ef = section.data?.expandFirst.map { String($0) } ?? ""
            return "\(rows.map(\.0).joined(separator: " / "))|\(rows.map(\.1).joined(separator: " / "))|\(ef)|\(section.data?.questionColor ?? "")|\(section.data?.answerColor ?? "")"
        }
    }

    // MARK: resolve_ruler_slider

    /**
     the ruler-style `input_slider`: `slider_style` read through the REAL ContentBlock decode, then the drag →
     value mapping and the visible major ticks from `RulerSlider`, the functions the ruler view draws and drags with.
     */
    private func runRulerSlider(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_ruler_slider needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let o = c.objectValue?.mapValues({ $0.foundation }) else { return "" }
            let num = { (k: String) -> Double in (o[k] as? NSNumber)?.doubleValue ?? 0 }
            var fc: [String: Any] = [:]
            if let st = o["slider_style"] as? String { fc["slider_style"] = st }
            let blockJSON: [String: Any] = ["id": "r", "type": "input_slider", "field_config": fc]
            guard let data = try? JSONSerialization.data(withJSONObject: blockJSON),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else {
                XCTFail("[\(f.id)] block did not decode"); return ""
            }
            let step = num("step"), s = step > 0 ? step : 1
            let v = RulerSlider.value(start: num("start"), dragX: num("dx"), min: num("min"), max: num("max"), step: step)
            let ticks = RulerSlider.majorTicks(value: v, min: num("min"), max: num("max"), step: step, halfWidth: num("half_width"))
            return "\(RulerSlider.isRuler(block))|\(RulerSlider.label(v, step: s))|\(ticks.map { RulerSlider.label($0, step: s) }.joined(separator: ","))"
        }
    }

    /// A unit choice driving a number input: the production `UnitBinding` over a decoded block, replayed step by step.
    private func runUnitBinding(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else { XCTFail("[\(f.id)] resolve_unit_binding needs action.cases"); return }
        h.state["results"] = cases.map { c -> Any in
            guard let o = c.objectValue?.mapValues({ $0.foundation }),
                  let data = try? JSONSerialization.data(withJSONObject: ["id": "n", "type": o["type"] ?? "", "field_config": ["unit_binding": o["unit_binding"] ?? [:]]] as [String: Any]),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else { XCTFail("[\(f.id)] block did not decode"); return "" }
            guard let b = UnitBinding.of(block) else { return "unbound" }
            var base = b.initialBase(saved: o["saved"], savedUnit: o["saved_unit"], defaultValue: (o["default"] as? NSNumber)?.doubleValue)
            var answer: Any? = o["saved_unit"]
            func line() -> String { let u = b.selected(answer); return u.id + ":" + String(format: "%.\(u.decimals)f", b.shown(base, u)) }
            var out = [line()]
            for s in (o["steps"] as? [Any]) ?? [] {
                if let n = s as? NSNumber { base = measurementToBase(n.doubleValue, b.selected(answer)) } else { answer = s }
                out.append(line())
            }
            return out.joined(separator: " ")
        }
    }

    // MARK: resolve_survey_choice_display_style

    /**
     a choice question's `choice_config.display_style` through the REAL `SurveyQuestion` decode and the
     `choiceDisplayStyle` the choice views branch on. Each case resolves to `style|option count`.
     */
    private func runSurveyChoiceDisplayStyle(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_survey_choice_display_style needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let obj = c.objectValue, let q = obj["question"]?.foundation,
                  let qData = try? JSONSerialization.data(withJSONObject: q),
                  let question = try? JSONDecoder().decode(SurveyQuestion.self, from: qData) else {
                XCTFail("[\(f.id)] a case did not decode")
                return ""
            }
            return "\(question.choiceDisplayStyle.rawValue)|\(question.options?.count ?? 0)"
        }
    }

    // MARK: resolve_survey_content_items

    /// info items, the selection limit (through the real `SurveySelectionLimit.toggle`) and the header bar,
    /// through the REAL `SurveyQuestion` / `SurveyAppearance` decode.
    private func runSurveyContentItems(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_survey_content_items needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let obj = c.objectValue else { XCTFail("[\(f.id)] bad case"); return "" }
            if let ap = obj["appearance"]?.foundation {
                guard let d = try? JSONSerialization.data(withJSONObject: ap),
                      let a = try? JSONDecoder().decode(SurveyAppearance.self, from: d) else { XCTFail("[\(f.id)] appearance did not decode"); return "" }
                return "header:\(a.headerTitle ?? "-")|\(a.header_back ?? true)"
            }
            guard let q = obj["question"]?.foundation, let d = try? JSONSerialization.data(withJSONObject: q),
                  let question = try? JSONDecoder().decode(SurveyQuestion.self, from: d) else { XCTFail("[\(f.id)] question did not decode"); return "" }
            var picks: [String] = []
            for t in (obj["taps"]?.foundation as? [String]) ?? [] { picks = SurveySelectionLimit.toggle(picks, t, limit: question.maxSelections) }
            let cap = question.choice_config?.selection_caption?.trimmingCharacters(in: .whitespacesAndNewlines)
            return "\(question.isInfo)|\(question.maxSelections.map(String.init) ?? "-")|\(picks.isEmpty ? "-" : picks.joined(separator: ","))|\((cap?.isEmpty ?? true) ? "-" : cap!)"
        }
    }

    // MARK: resolve_survey_question_alignment

    /// where a fitting question sits, through the REAL `SurveyAppearance` decode and the `SurveyQuestionAlignment`
    /// the renderer lays the question out with.
    private func runSurveyQuestionAlignment(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_survey_question_alignment needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let ap = c.objectValue?["appearance"]?.foundation, let d = try? JSONSerialization.data(withJSONObject: ap),
                  let a = try? JSONDecoder().decode(SurveyAppearance.self, from: d) else { XCTFail("[\(f.id)] appearance did not decode"); return "" }
            return SurveyQuestionAlignment.resolve(headerTitle: a.headerTitle, showProgress: a.show_progress).rawValue
        }
    }

    // MARK: resolve_survey_question_image_position

    /// where a question's image is drawn, through the REAL `SurveyQuestion` decode (`imagePosition`).
    private func runSurveyQuestionImagePosition(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_survey_question_image_position needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let q = c.objectValue?["question"]?.foundation, let d = try? JSONSerialization.data(withJSONObject: q),
                  let question = try? JSONDecoder().decode(SurveyQuestion.self, from: d) else { XCTFail("[\(f.id)] question did not decode"); return "" }
            return "\(question.imagePosition.rawValue)|\(question.image_url ?? "-")"
        }
    }

    // MARK: resolve_survey_question_image_style

    /** The image above a survey question as an avatar, through the REAL `SurveyQuestion` decode: `style|position|url`. */
    private func runSurveyQuestionImageStyle(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_survey_question_image_style needs action.cases"); return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let q = c.objectValue?["question"]?.foundation, let d = try? JSONSerialization.data(withJSONObject: q),
                  let question = try? JSONDecoder().decode(SurveyQuestion.self, from: d) else { XCTFail("[\(f.id)] question did not decode"); return "" }
            return "\(question.imageStyle.rawValue)|\(question.imagePosition.rawValue)|\(question.image_url ?? "-")"
        }
    }

    // MARK: resolve_paywall_more_plans

    /** a plans section's `more_plans_label` through the REAL paywall decode and `PaywallMorePlans`. */
    private func runPaywallMorePlans(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_paywall_more_plans needs action.cases"); return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let o = c.objectValue else { XCTFail("[\(f.id)] a case is not an object"); return "" }
            let doc: [String: Any] = ["id": "p", "name": "p", "layout": ["type": "stack", "sections": (o["section"]?.foundation).map { [$0] } ?? []]]
            guard let data = try? JSONSerialization.data(withJSONObject: doc),
                  let config = try? JSONDecoder().decode(PaywallConfig.self, from: data) else { XCTFail("[\(f.id)] a case did not decode"); return "" }
            let d = config.sections.first?.data
            let plans = (d?.plans ?? []).map { ($0.id, $0.isDefault == true) }
            let label = PaywallMorePlans.label(d?.morePlansLabel)
            let revealed = (o["revealed"]?.foundation as? Bool) ?? false
            let ids = PaywallMorePlans.visibleIds(plans, label: label, revealed: revealed, selectedId: o["selected"]?.foundation as? String)
            return "\(label ?? "")|\(ids.joined(separator: ","))|\(PaywallMorePlans.shownStyle(d?.planDisplayStyle ?? "vertical_stack", label: label))|\(plans.isEmpty ? "" : plans[PaywallSingleHero.heroIndex(plans.map { $0.1 })].0)"
        }
    }

    // MARK: resolve_paywall_variant_looks

    /**
     The paywall variant looks through the REAL paywall decode (a one-section paywall from `section` and `dismiss`)
     and `PaywallVariantLooks`: the nav-row title, the grouped plan row, the rating look, the testimonial layout.
     */
    private func runPaywallVariantLooks(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_paywall_variant_looks needs action.cases"); return
        }
        func n(_ v: CGFloat) -> String { v == v.rounded() ? String(Int(v)) : String(Double(v)) }
        h.state["results"] = cases.map { c -> Any in
            guard let o = c.objectValue, let kind = o["kind"]?.foundation as? String else { XCTFail("[\(f.id)] a case has no kind"); return "" }
            var doc: [String: Any] = ["id": "p", "name": "p", "layout": ["type": "stack", "sections": (o["section"]?.foundation).map { [$0] } ?? []]]
            if let dm = o["dismiss"]?.foundation { doc["dismiss"] = dm }
            guard let data = try? JSONSerialization.data(withJSONObject: doc),
                  let config = try? JSONDecoder().decode(PaywallConfig.self, from: data) else { XCTFail("[\(f.id)] a case did not decode"); return "" }
            let d = config.sections.first?.data
            let L = PaywallVariantLooks.self
            switch kind {
            case "nav_title":
                guard let t = L.navTitle(config.dismiss?.navTitle) else { return "" }
                return "\(t.text)|\(t.colorHex ?? "")|\(n(t.fontSize))|\(t.fontWeight)"
            case "plan_row":
                let r = L.planRow(rowStyle: PlanCardStyle(from: d).rowStyle, indicator: PlanCardStyle(from: d).selectionIndicator)
                return "\(r.priceFirst ? "price_first" : "standard")|\(r.check ? "check" : "radio")"
            case "rating":
                let r = L.rating(starColor: d?.starColor, captionPosition: d?.captionPosition)
                return "\(r.starHex)|\(r.captionBelow ? "below" : "above")"
            case "testimonial":
                return L.testimonialAvatarLeading(d?.layout) ? "avatar_leading" : "standard"
            default:
                XCTFail("[\(f.id)] unknown kind \(kind)"); return ""
            }
        }
    }

    // MARK: resolve_survey_pages

    /**
     Several questions on one screen, through the REAL `SurveyQuestion` decode and the `SurveyPages` the renderer
     lays its screens out with. Each case resolves to its screens (`first-last` or `index`, joined by `|`), then `;`
     and each question's decoded page.
     */
    private func runSurveyPages(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_survey_pages needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let raw = c.objectValue?["questions"]?.foundation,
                  let data = try? JSONSerialization.data(withJSONObject: raw),
                  let questions = try? JSONDecoder().decode([SurveyQuestion].self, from: data) else {
                XCTFail("[\(f.id)] a case did not decode")
                return ""
            }
            let screens = SurveyPages.starts(questions).map { s -> String in
                let e = SurveyPages.end(questions, from: s) - 1
                return e == s ? "\(s)" : "\(s)-\(e)"
            }
            let pages = questions.map { $0.pageNumber.map(String.init) ?? "" }
            return screens.joined(separator: "|") + ";" + pages.joined(separator: ",")
        }
    }

    // MARK: resolve_button_label_colour

    /**
     WHICH authored colour a button's label draws in, through the REAL `ButtonLabelColour.resolve`
     both the renderer and the Kotlin now call.

     🔴 It is driven through the production function rather than re-stated here, because the two
     platforms had OPPOSITE rules and a test that re-implements the rule can only agree with
     whichever side wrote it (Rule 25). `""` for "neither authored", so the nil case is asserted
     rather than skipped.
     */
    private func runButtonLabelColour(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_button_label_colour needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let v = c.objectValue?["value"]?.objectValue
            return ButtonLabelColour.resolve(
                textColor: v?["text_color"]?.stringValue,
                styleColor: v?["style_color"]?.stringValue,
            ) ?? ""
        }
    }


    // MARK: resolve_block_collapse

    /**
     HOW FAR a block authored `collapse_on_scroll` has collapsed, through the REAL
     `BlockCollapseOnScroll` both renderers call.

     The negative cases carry the weight: a non-positive threshold must fall back rather than
     divide by zero, and a negative scroll offset (a rubber-band bounce at the top) must not read
     as "collapsed".
     */
    private func runBlockCollapse(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_block_collapse needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let v = c.objectValue?["value"]?.objectValue
            return BlockCollapseOnScroll.progress(
                enabled: v?["enabled"]?.boolValue ?? false,
                scrollOffset: v?["scroll"]?.doubleValue ?? 0,
                threshold: v?["threshold"]?.doubleValue,
            )
        }
    }


    // MARK: resolve_google_mark_chip

    /**
     WHETHER Google's mark needs a white chip, through the REAL `GoogleMarkChip` both renderers
     call.

     The unreadable-background cases are the ones that earn their place: an absent, empty or
     malformed hex means the brand DEFAULT is what gets drawn, and that is `#4285F4` — so the
     answer has to be "chip", not "leave the mark illegible on a colour nobody can measure".
     */
    private func runGoogleMarkChip(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_google_mark_chip needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let v = c.objectValue?["value"]?.objectValue
            return GoogleMarkChip.isNeeded(
                buttonStyle: v?["style"]?.stringValue,
                backgroundHex: v?["bg"]?.stringValue,
                iconStyle: v?["icon_style"]?.stringValue,
            )
        }
    }


    // MARK: resolve_agreement_consents

    /// WHICH consents an Agreement holds and WHETHER the CTA may advance, through the REAL `AgreementConsents`
    /// both the Agreement block and the required-field gate call.
    private func runAgreementConsents(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_agreement_consents needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let v = c.objectValue?["value"]?.objectValue
            let fieldId = v?["field_id"]?.stringValue ?? "agree"
            let consents = AgreementConsents.parse(v?["consents"]?.foundation)
            let values = (v?["values"]?.foundation as? [String: Any]) ?? [:]
            let verdict = AgreementConsents.firstMissing(fieldId: fieldId, consents: consents, values: values).map { "blocked:\($0)" } ?? "advance"
            return consents.map(\.id).joined(separator: ",") + "|" + verdict
        }
    }


    // MARK: resolve_heading_color_runs

    /// WHETHER a heading carries a colour run and is drawn through the markdown parser, through the REAL
    /// `HeadingColorRuns` the heading renderer calls.
    private func runHeadingColorRuns(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_heading_color_runs needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            HeadingColorRuns.has(c.objectValue?["value"]?.objectValue?["text"]?.stringValue ?? "")
        }
    }


    // MARK: resolve_facebook_mark_variant

    /// WHICH of Meta's two official marks the facebook provider draws, through the REAL `FacebookMark`.
    private func runFacebookMarkVariant(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_facebook_mark_variant needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let v = c.objectValue?["value"]?.objectValue
            return FacebookMark.variant(
                buttonStyle: v?["style"]?.stringValue,
                backgroundHex: v?["bg"]?.stringValue,
                iconStyle: v?["icon_style"]?.stringValue,
            ).rawValue
        }
    }


    // MARK: resolve_deferred_link_pasteboard

    /**
     WHETHER the first-launch deferred-link check may read the pasteboard, and what it takes from it,
     through the REAL `DeferredLinkPasteboard` the manager calls. "unread" when the gate refuses —
     the read is what makes iOS show its paste alert — otherwise the visitor id or "none".
     */
    private func runDeferredLinkPasteboard(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_deferred_link_pasteboard needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let v = c.objectValue?["value"]?.objectValue
            guard DeferredLinkPasteboard.shouldRead(
                hasStrings: v?["has_strings"]?.boolValue ?? false,
                probableWebURL: v?["probable_url"]?.boolValue ?? false,
            ) else { return "unread" }
            return DeferredLinkPasteboard.visitorId(from: v?["text"]?.stringValue) ?? "none"
        }
    }


    // MARK: resolve_celebration_palette

    /**
     WHICH colours a celebration draws and whether it draws a glyph, through the REAL
     `CelebrationPalette` both overlays call.

     One string per case — the colours joined, then `|`, then the glyph — so the two platforms are
     compared on the WHOLE answer. A run that got the palette right and the shape wrong would
     otherwise pass half a fixture, and the shape is exactly where the unknown-type case diverged.
     */
    private func runCelebrationPalette(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_celebration_palette needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let v = c.objectValue?["value"]?.objectValue
            let type = v?["type"]?.stringValue
            let authored = v?["colors"]?.arrayValue?.compactMap { $0.stringValue }
            let colors = CelebrationPalette.colors(type: type, authored: authored)
            return colors.joined(separator: ",") + "|" + CelebrationPalette.glyph(type: type)
        }
    }


    // MARK: resolve_banner_icon

    /**
     WHICH mark a banner draws and at what size, through the REAL `BannerIconResolution` both
     renderers call.

     Flattened to one string per case so the two platforms are compared on the WHOLE answer at
     once: a run that got the mark right and the size wrong would otherwise pass half a fixture.
     The whitespace-only URL is the case that matters — an author who clears an upload can leave a
     space behind, and " " is not an address, so the glyph has to come back.
     */
    private func runBannerIcon(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_banner_icon needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let v = c.objectValue?["value"]?.objectValue
            let mark = BannerIconResolution.mark(
                hidden: v?["hidden"]?.boolValue ?? false,
                iconURL: v?["icon_url"]?.stringValue,
                glyph: v?["glyph"]?.stringValue,
                variantDefault: v?["variant_default"]?.stringValue ?? "",
            )
            let size = BannerIconResolution.size(v?["size"]?.doubleValue)
            let described: String
            switch mark {
            case .none: described = "none:"
            case .image(let url): described = "image:\(url)"
            case .glyph(let text): described = "glyph:\(text)"
            }
            return "\(described)@\(Int(size))"
        }
    }


    // MARK: resolve_onboarding_celebration

    /**
     WHEN a flow's authored celebration fires, through the REAL `OnboardingCelebration` both
     renderers call.

     `""` for "no celebration at this index", so the nil case is asserted rather than skipped — the
     defect being guarded is an effect that fires at the WRONG moment, which a test that only
     checks the positive cases cannot see.
     */
    private func runOnboardingCelebration(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_onboarding_celebration needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let v = c.objectValue?["value"]?.objectValue
            return OnboardingCelebration.celebratedMoment(
                trigger: v?["trigger"]?.stringValue,
                stepIndex: Int(v?["step_index"]?.doubleValue ?? 0),
            ) ?? ""
        }
    }


    // MARK: resolve_survey_thank_you

    /// what a submitted survey says, and how long, through the REAL `SurveyThankYou` the survey view calls.
    private func runSurveyThankYou(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_survey_thank_you needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let v = c.objectValue ?? [:]
            let sentiment: SurveySentiment
            switch v["sentiment"]?.stringValue {
            case "positive": sentiment = .positive
            case "negative": sentiment = .negative
            default: sentiment = .neutral
            }
            let actions = v["follow_up_actions"].flatMap { raw -> SurveyFollowUpActions? in
                guard let data = try? JSONSerialization.data(withJSONObject: raw.foundation as Any) else { return nil }
                return try? JSONDecoder().decode(SurveyFollowUpActions.self, from: data)
            }
            return SurveyThankYou.text(sentiment: sentiment, actions: actions, themeText: v["thank_you_text"]?.stringValue)
        }
        if let holds = f.action.raw["hold_cases"]?.arrayValue {
            h.state["holds_ms"] = holds.map { c -> Any in
                Int((SurveyThankYou.hold(hasAnimation: c.objectValue?["has_animation"]?.boolValue ?? false) * 1000).rounded())
            }
        }
    }

    // MARK: resolve_survey_sentiment

    /**
     WHICH follow-up branch a completed survey takes, through the REAL `SurveySentimentRule` the
     renderer calls.

     🔴 Driven through the production function, not re-stated: the defect was a hard-coded emoji
     scale, and a test that hard-codes its own would agree with it (Rule 25). The authored scale is
     passed exactly as `determineSentiment` passes it — off the ANSWERED question.
     */
    private func runSurveySentiment(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_survey_sentiment needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let v = c.objectValue?["value"]?.objectValue
            let scale = v?["emoji_scale"]?.arrayValue?.compactMap { $0.stringValue }
            return SurveySentimentRule.resolve(
                surveyType: v?["survey_type"]?.stringValue,
                answer: v?["answer"]?.foundation,
                emojiScale: scale,
            ).analyticsName
        }
    }

    // MARK: resolve_icon_name

    /// Each `{library, name}` through the REAL `IconMapping.symbolName` that `IconView` draws with, then whether the
    /// system has that SF Symbol (`UIImage(systemName:)`, what `Image(systemName:)` renders): `library:name|drawn`, else
    /// `library:name|?`.
    private func runIconName(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_icon_name needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let o = c.objectValue ?? [:]
            let library = o["library"]?.stringValue ?? ""
            let name = o["name"]?.stringValue ?? ""
            let drawn = IconMapping.symbolName(library: library, name: name).map { UIImage(systemName: $0) != nil } ?? false
            return "\(library):\(name)|\(drawn ? "drawn" : "?")"
        }
    }

    // MARK: resolve_guarantee_icon

    /// The paywall guarantee badge's symbol through the REAL `GuaranteeIcon`, and whether the system
    /// draws it (`UIImage(systemName:)`), which is what `Image(systemName:)` renders.
    private func runGuaranteeIcon(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_guarantee_icon needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let symbol = GuaranteeIcon.symbol(c.objectValue?["value"]?.objectValue?["icon"]?.stringValue)
            return "\(symbol)|\(UIImage(systemName: symbol) != nil ? "drawn" : "?")"
        }
    }

    // MARK: resolve_warning_banner_chrome

    /// A warning banner's single background, through the REAL `WarningBannerChrome` over a decoded `BlockStyle`.
    private func runWarningBannerChrome(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_warning_banner_chrome needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let v = c.objectValue?["value"]?.objectValue ?? [:]
            let fc = v["field_config"]?.objectValue
            var style: BlockStyle?
            if let raw = v["block_style"]?.foundation as? [String: Any], let data = try? JSONSerialization.data(withJSONObject: raw) {
                style = try? JSONDecoder().decode(BlockStyle.self, from: data)
            }
            let r = WarningBannerChrome.resolve(
                blockStyle: style,
                bgColor: v["bg_color"]?.stringValue,
                cornerRadius: fc?["banner_corner_radius"]?.doubleValue,
                borderWidth: fc?["banner_border_width"]?.doubleValue
            )
            return "\(Int(r.radius))|\(r.cardFill.rawValue)|\(r.cardBorder ? 1 : 0)|\(r.wrapperFill ? 1 : 0)|\(r.wrapperBorder ? 1 : 0)"
        }
    }

    // MARK: resolve_toggle_settings

    /// A toggle's authored settings, through the REAL `ToggleSettings`.
    private func runToggleSettings(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_toggle_settings needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            var fieldConfig: [String: AnyCodable]?
            if let raw = c.objectValue?["value"]?.objectValue?["field_config"]?.foundation as? [String: Any], let data = try? JSONSerialization.data(withJSONObject: raw) {
                fieldConfig = try? JSONDecoder().decode([String: AnyCodable].self, from: data)
            }
            let s = ToggleSettings(fc: fieldConfig)
            return [s.onColor, s.labelColor, s.descriptionColor, s.action].map { $0 ?? "" }.joined(separator: "|")
        }
    }

    // MARK: resolve_flow_background

    /**
     Which background each step draws, through the REAL `OnboardingFlowConfig` decoder, which
     is where the flow background is inherited. Decoding a whole flow (not calling the helper) is the
     point: a driver that called `inheritingFlowBackground` directly would pass even if the decoder
     forgot to.
     */
    private func runFlowBackground(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_flow_background needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let dict = c.objectValue?["flow"]?.foundation as? [String: Any],
                  JSONSerialization.isValidJSONObject(dict),
                  let data = try? JSONSerialization.data(withJSONObject: dict) else {
                XCTFail("[\(f.id)] a flow is not JSON")
                return NSNull()
            }
            do {
                let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: data)
                return flow.steps.map { step -> String in
                    guard let bg = step.config.background else { return "none" }
                    let colour = bg.type == "gradient" ? bg.gradient?.stops?.first?.color : bg.color
                    return "\(bg.type ?? "?"):\(colour ?? "?")"
                } as [Any]
            } catch {
                XCTFail("[\(f.id)] a flow did not decode: \(error)")
                return NSNull()
            }
        }
    }

    // MARK: resolve_page_dot_widths

    /// Each page_indicator block through the REAL `ContentBlock` decoder, then the REAL `PageDotWidth` per dot.
    private func runPageDotWidths(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_page_dot_widths needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let dict = c.objectValue?["block"]?.foundation as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: dict),
                  let b = try? JSONDecoder().decode(ContentBlock.self, from: data) else {
                XCTFail("[\(f.id)] a block did not decode")
                return NSNull()
            }
            return (0..<(b.dot_count ?? 0)).map { d -> String in
                let w = PageDotWidth.width(isActive: d == b.active_index, dotSize: CGFloat(b.dot_size ?? 8),
                                           activeWidth: b.active_dot_width.map { CGFloat($0) },
                                           inactiveWidth: b.inactive_dot_width.map { CGFloat($0) })
                return Double(w).rounded() == Double(w) ? String(Int(w)) : String(Double(w))
            }.joined(separator: ",")
        }
    }

    // MARK: resolve_step_presentation

    /// every step through the REAL `OnboardingFlowConfig` decoder and the REAL `StepPresentation`,
    /// plus the REAL swipe decision for each finished drag.
    private func runStepPresentation(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue, let swipes = f.action.raw["swipe_cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_step_presentation needs action.cases and action.swipe_cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let dict = c.objectValue?["flow"]?.foundation as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: dict),
                  let flow = try? JSONDecoder().decode(OnboardingFlowConfig.self, from: data) else {
                XCTFail("[\(f.id)] a flow did not decode")
                return NSNull()
            }
            return flow.steps.map { StepPresentation.resolve(settings: flow.settings, step: $0).summary } as [Any]
        }
        h.state["swipe_results"] = swipes.map { c -> Any in
            let o = c.objectValue ?? [:]
            return StepPresentation.swipeDecision(
                dx: CGFloat(o["dx"]?.doubleValue ?? 0), dy: CGFloat(o["dy"]?.doubleValue ?? 0),
                swipeAdvances: o["swipe"]?.boolValue ?? false, canGoBack: o["can_go_back"]?.boolValue ?? false
            ) ?? "none"
        }
    }

    // MARK: resolve_toggle_label_style

    /// flows10 — each block through the REAL `ContentBlock` decoder, then the REAL `ToggleLabelStyle`.
    private func runToggleLabelStyle(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_toggle_label_style needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let dict = c.objectValue?["block"]?.foundation as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: dict),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else {
                XCTFail("[\(f.id)] a block did not decode")
                return NSNull()
            }
            return ToggleLabelStyle(block.field_style).summary
        }
    }

    // MARK: resolve_calendar_month

    /// flows10 — the REAL `CalendarMonthModel` the calendar block draws, at each arrow position.
    private func runCalendarMonth(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_calendar_month needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            var fieldConfig: [String: AnyCodable]? = nil
            if let dict = c.objectValue?["field_config"]?.foundation as? [String: Any],
               let data = try? JSONSerialization.data(withJSONObject: dict) {
                fieldConfig = try? JSONDecoder().decode([String: AnyCodable].self, from: data)
            }
            let navs = (c.objectValue?["nav"]?.arrayValue ?? []).compactMap { $0.doubleValue.map { Int($0) } }
            return navs.map { CalendarMonthModel(fieldConfig: fieldConfig, nav: $0).summary } as [Any]
        }
    }

    // MARK: resolve_nav_chrome

    /**
     flows10 — the onboarding host's top chrome on every step, through the REAL `OnboardingFlowConfig` decoder and
     the REAL `NavChrome.resolve` the host draws from (never re-stated here, Rule 25).
     */
    private func runNavChrome(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_nav_chrome needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let dict = c.objectValue?["flow"]?.foundation as? [String: Any],
                  JSONSerialization.isValidJSONObject(dict),
                  let data = try? JSONSerialization.data(withJSONObject: dict) else {
                XCTFail("[\(f.id)] a flow is not JSON")
                return NSNull()
            }
            do {
                let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: data)
                return flow.steps.enumerated().map { idx, step -> String in
                    NavChrome.resolve(settings: flow.settings, step: step, stepIndex: idx, totalSteps: flow.steps.count).summary
                } as [Any]
            } catch {
                XCTFail("[\(f.id)] a flow did not decode: \(error)")
                return NSNull()
            }
        }
    }

    // MARK: resolve_compact_picker_height

    /**
     How tall a compact date pill is, through the REAL `CompactPickerHeight` the renderer
     calls.

     🔴 Driven through the production rule, never re-stated: the whole point is that this platform
     and Android now agree, and a driver computing its own answer could only ever agree with
     itself (Rule 25).
     */
    /// How the back control draws an authored glyph, through the REAL `NavBackGlyph` the nav row calls.
    /// each case drawn through the REAL markdown function its renderer calls, with the flag the REAL resolver
    /// returns, then the drawn links, the links drawn underlined, and whether any non-link text is underlined counted.
    private func runLinkUnderline(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_link_underline needs action.cases")
            return
        }
        guard #available(iOS 15.0, *) else { return }
        h.state["results"] = cases.map { c -> Any in
            guard let v = c.foundation as? [String: Any] else { XCTFail("[\(f.id)] a case is not an object"); return NSNull() }
            let drawn: AttributedString
            if (v["surface"] as? String) == "paywall_legal" {
                guard let cfg = v["config"] as? [String: Any],
                      let data = try? JSONSerialization.data(withJSONObject: cfg),
                      let section = try? JSONDecoder().decode(PaywallSectionData.self, from: data) else {
                    XCTFail("[\(f.id)] a legal case did not decode"); return NSNull()
                }
                drawn = legalMarkdownLinks(section.text ?? "", linkColor: .blue,
                                           linkUnderline: LinkUnderline.resolveValue(section.linkUnderline?.value))
            } else {
                let type = (v["block_type"] as? String) ?? "rich_text"
                guard let data = try? JSONSerialization.data(withJSONObject: [
                          "id": "lu", "type": type, "field_config": (v["field_config"] as? [String: Any]) ?? [:],
                      ] as [String: Any]),
                      let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else {
                    XCTFail("[\(f.id)] a block case did not decode"); return NSNull()
                }
                drawn = MarkdownText.attributed((v["markdown"] as? String) ?? "", linkColor: .blue, textColor: nil,
                                                underlineMarkers: type == "rich_text",
                                                linkUnderline: LinkUnderline.resolve(block: block))
            }
            var links = 0, underlinedLinks = 0, underlinedPlain = false
            var lastLink: URL? = nil
            for run in drawn.runs {
                let underlined = run.swiftUI.underlineStyle != nil || run.uiKit.underlineStyle != nil
                if let link = run.link {
                    if link != lastLink { links += 1; if underlined { underlinedLinks += 1 } }
                    lastLink = link
                } else {
                    lastLink = nil
                    if underlined && !String(drawn[run.range].characters).trimmingCharacters(in: .whitespaces).isEmpty { underlinedPlain = true }
                }
            }
            return ["links": links, "underlined_links": underlinedLinks, "underlined_plain": underlinedPlain] as [String: Any]
        }
    }

    private func runNavBackGlyph(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_nav_back_glyph needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let stroke: CGFloat? = (c.objectValue?["stroke"]?.doubleValue).map { CGFloat($0) }
            let width: CGFloat? = (c.objectValue?["width"]?.doubleValue).map { CGFloat($0) }
            return NavBackGlyph.resolve(c.objectValue?["icon"]?.stringValue, stroke: stroke, width: width)
        }
    }

    private func runCompactPickerHeight(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_compact_picker_height needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let v = c.objectValue?["value"]?.objectValue
            return Double(CompactPickerHeight.resolve(
                numeric: v?["numeric"]?.doubleValue,
                token: v?["token"]?.stringValue,
            ))
        }
    }

    // MARK: visibility_in_step_scope

    /**
     Whether a block is drawn, through the REAL `evaluateVisibilityCondition` the renderer
     calls, with the step's live inputs in scope.

     🔴 Driven through the production evaluator, never re-stated: the whole point is that this
     platform and Android now agree on when an in-step condition flips, and a driver computing its
     own answer could only ever agree with itself (Rule 25).
     */
    private func runVisibilityInStepScope(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] visibility_in_step_scope needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let obj = c.objectValue
            // The condition is decoded through the production DTO, so a shape the SDK cannot read
            // fails here rather than being quietly re-typed by the driver.
            var condition: VisibilityCondition?
            if let raw = obj?["condition"]?.foundation as? [String: Any],
               JSONSerialization.isValidJSONObject(raw),
               let data = try? JSONSerialization.data(withJSONObject: raw) {
                condition = try? JSONDecoder().decode(VisibilityCondition.self, from: data)
                if condition == nil { XCTFail("[\(f.id)] a condition did not decode") }
            }
            let responses = (obj?["responses"]?.foundation as? [String: Any]) ?? [:]
            let stepInputs = obj?["step_inputs"]?.foundation as? [String: Any]
            return evaluateVisibilityCondition(
                condition,
                responses: responses,
                hookData: nil,
                stepId: obj?["step_id"]?.stringValue,
                stepInputs: stepInputs
            )
        }
    }

    // MARK: segmented_presentation

    /**
     Whether a Segmented input draws a segmented control, through the REAL
     `SegmentedPresentation` the renderer calls.
     */
    private func runSegmentedDefault(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue,
              let options = try? JSONDecoder().decode([InputOption].self, from: Data(#"[{"id":"first","value":"first","label":"first"},{"id":"second","value":"second","label":"second"}]"#.utf8)) else {
            return XCTFail("[\(f.id)] segmented_default needs action.cases")
        }
        h.state["results"] = cases.map { c -> Any in
            let o = c.objectValue
            let current: Any? = o?["current"]?.stringValue
            return SegmentedDefault.pick(current: current, options: options, required: o?["required"]?.boolValue == true) ?? ""
        }
    }

    /// The production gate the survey renderer calls on every answer change and on Next / Submit.
    private func runSurveyLifecycle(_ f: Fixture, _ h: Harness) {
        guard let script = f.action.raw["script"]?.arrayValue else { return XCTFail("[\(f.id)] survey_lifecycle needs action.script") }
        var out: [String] = []
        let lifecycle = SurveyLifecycle(onResult: { result in
            switch result {
            case .completed(let answers): out.append("completed:\(answers.count)")
            case .dismissed(let count): out.append("dismissed:\(count)")
            }
        }, onClosed: { out.append("closed") })
        for step in script {
            switch step.stringValue {
            case "submit": lifecycle.submit([SurveyAnswer(question_id: "q1", answer: 8)])
            case "dismiss": lifecycle.dismiss(answeredCount: 1)
            case "close": lifecycle.close()
            default: return XCTFail("[\(f.id)] unknown op")
            }
        }
        h.state["results"] = out
    }

    private func runSurveyAnswerEvents(_ f: Fixture, _ h: Harness) {
        guard let script = f.action.raw["script"]?.arrayValue else { return XCTFail("[\(f.id)] survey_answer_events needs action.script") }
        let gate = SurveyAnswerEvents()
        var out: [String] = []
        for step in script {
            let o = step.objectValue
            let id = o?["question_id"]?.stringValue ?? ""
            let e: SurveyAnswerEvents.Emit?
            switch o?["op"]?.stringValue {
            case "changed": e = gate.changed(questionId: id, type: o?["type"]?.stringValue ?? "", answer: o?["answer"]?.foundation ?? NSNull())
            case "leaving": e = gate.leaving(questionId: id)
            default: return XCTFail("[\(f.id)] unknown op")
            }
            if let e { out.append("\(e.questionId)=\(e.answer)") }
        }
        h.state["results"] = out
    }

    /// The production rule (`SelectDefault.initial`), called as the Select and Segmented renderers call it.
    private func runSelectDefault(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue,
              let options = f.action.raw["options"]?.arrayValue?.compactMap({ $0.stringValue }) else {
            return XCTFail("[\(f.id)] select_default needs action.cases and action.options")
        }
        func plain(_ v: AnyJSON?) -> Any? {
            guard let v else { return nil }
            let f = v.foundation
            return f is NSNull ? nil : f
        }
        h.state["results"] = cases.map { c -> Any in
            let o = c.objectValue
            let multi = o?["multi"]?.boolValue == true
            let presentation = o?["presentation"]?.stringValue ?? "dropdown"
            return SelectDefault.initial(
                current: plain(o?["current"]),
                optionValues: options,
                defaultValue: plain(o?["default"]),
                multi: multi,
                maxSelections: o?["max_selections"]?.doubleValue.map { Int($0) },
                required: o?["required"]?.boolValue == true,
                firstOptionRule: presentation == "segmented" || (presentation == "bubble_scroll" && !multi)
            ) ?? ""
        }
    }

    private func runSegmentedPresentation(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] segmented_presentation needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let v = c.objectValue?["value"]?.objectValue
            return SegmentedPresentation.drawsSegmentedControl(displayStyle: v?["display_style"]?.stringValue)
        }
    }

    // MARK: track_events_with_observer

    /**
     `onEventTracked` fires for every event, through the REAL `EventTracker.track` and the
     REAL `AppDNA.lifecycleDelegate`.

     🔴 Driven through the production chokepoint, never re-stated: the claim is that a host sees
     what the SDK queues, and a driver that called the delegate itself would prove only that the
     driver can call a delegate.
     */
    private func runEventObserver(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] track_events_with_observer needs action.cases")
            return
        }
        final class Observer: AppDNALifecycleDelegate {
            var names: [String] = []
            var props: [[String: Any]] = []
            var throwOn: Set<String> = []
            func onEventTracked(name: String, properties: [String: Any]) {
                names.append(name)
                props.append(properties)
                /*
                 🔴 A Swift protocol method that is not `throws` CANNOT throw, which is this
                 platform's half of the observer guarantee. The fixture's `observer_throws` is
                 modelled here as the nearest thing a host can actually do wrong — a handler that
                 does work and returns — so the case still asserts that the NEXT event arrives.
                 */
                _ = throwOn.contains(name)
            }
        }
        let observer = Observer()
        observer.throwOn = Set(cases.compactMap { c -> String? in
            guard c.objectValue?["observer_throws"]?.boolValue == true else { return nil }
            return c.objectValue?["event"]?.stringValue
        })

        let previous = AppDNA.lifecycleDelegate
        AppDNA.lifecycleDelegate = observer
        defer { AppDNA.lifecycleDelegate = previous }

        let tracker = EventTracker(identityManager: IdentityManager(keychainStore: KeychainStore(service: "fx.\(UUID())")))
        var queued = 0
        tracker.eventSink = { _ in queued += 1 }
        for c in cases {
            guard let event = c.objectValue?["event"]?.stringValue else { continue }
            let props = (c.objectValue?["properties"]?.foundation as? [String: Any]) ?? [:]
            tracker.track(event: event, properties: props)
        }

        h.state["observed"] = observer.names
        h.state["observed_properties"] = observer.props.map { dict in
            dict.mapValues { "\($0)" }
        }
        h.state["queued"] = queued
    }

    // MARK: resolve_rive_input_kind

    /**
     Which kind of Rive input an authored value means, through the REAL `RiveInputKind`
     the renderer calls.

     🔴 The cases come out of the fixture's JSON through `AnyCodable`, which is the SAME path a
     published document takes — so a bool that this platform's JSON decoder hands back as an
     `NSNumber` is tested as it really arrives, not as a Swift literal the driver chose.
     */
    private func runRiveInputKind(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_rive_input_kind needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let raw = c.objectValue?["value"]
            // An absent key and an explicit null are the same instruction: none.
            guard let raw, !(raw.foundation is NSNull) else { return NSNull() }
            return RiveInputKind.of(raw.foundation).map { $0.rawValue } ?? NSNull()
        }
    }

    // MARK: resolve_likert_bounds

    /**
     A likert scale's bounds and anchor visibility, through the REAL `LikertScaleRule` the
     renderer calls.

     🔴 Driven through the production rule, never re-stated: the clamp exists because a reversed
     range TRAPS on this platform and draws nothing on the other, and a driver that computed its
     own bounds could only ever agree with itself (Rule 25).
     */
    private func runLikertBounds(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_likert_bounds needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let v = c.objectValue?["value"]?.objectValue
            let mn = v?["min"]?.doubleValue.map { Int($0) }
            let mx = v?["max"]?.doubleValue.map { Int($0) }
            let b = LikertScaleRule.bounds(min: mn, max: mx)
            let n = LikertScaleRule.count(min: mn, max: mx)
            let anchors = LikertScaleRule.showsAnchors(
                low: v?["low_label"]?.stringValue,
                high: v?["high_label"]?.stringValue,
            )
            return "\(b.lo)-\(b.hi) n=\(n) anchors=\(anchors)"
        }
    }

    // MARK: resolve_store_price

    /**
     Whether a plan shows the STORE's price or the one an author typed, through the REAL
     policy both renderers call.

     The authored string is the FALLBACK on every failure path, so most cases here are failures:
     an absent `store_price` stands for a lookup that threw, timed out, or returned no such
     product, and the renderer cannot tell those apart — nor should it, since the answer is the
     same.
     */
    private func runStorePrice(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_store_price needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let v = c.objectValue?["value"]?.foundation as? [String: Any] else {
                XCTFail("[\(f.id)] a case had no value object")
                return NSNull()
            }
            let out = StorePriceSubstitution.resolve(
                authoredPrice: v["authored_price"] as? String,
                productId: v["product_id"] as? String,
                useStorePrice: v["use_store_price"] as? Bool,
                storePrice: v["store_price"] as? String
            )
            return [out.priceDisplay, out.source] as [Any]
        }
    }

    // MARK: resolve_plan_savings

    /**
     A plan's savings claim against the prices the paywall DRAWS, through the real decode, the
     presenter's real store substitutions and `applyingSavings` — the path a device runs.

     Each case's plans are published inside a `plans` section in `layout.sections` (where every real
     paywall keeps them; the first store substitution walked only the root array and reached none).
     `store_*` keys are what the store answered and are stripped from the published plan.
     */
    private func runPlanSavings(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_plan_savings needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let v = c.objectValue?["value"]?.foundation as? [String: Any],
                  let raw = v["plans"] as? [[String: Any]] else {
                XCTFail("[\(f.id)] a case had no value.plans")
                return NSNull()
            }
            var prices: [String: String] = [:], periods: [String: String] = [:], amounts: [String: Double] = [:]
            let published: [[String: Any]] = raw.map { p in
                let id = p["product_id"] as? String ?? ""
                if let x = p["store_price"] as? String { prices[id] = x }
                if let x = p["store_period"] as? String { periods[id] = x }
                if let x = p["store_amount"] as? NSNumber { amounts[id] = x.doubleValue }
                return p.filter { !$0.key.hasPrefix("store_") }
            }
            let doc: [String: Any] = ["id": "fixture_paywall", "layout": ["type": "stack", "sections": [["type": "plans", "config": ["plans": published]]]]]
            guard let data = try? JSONSerialization.data(withJSONObject: doc),
                  let config = try? JSONDecoder().decode(PaywallConfig.self, from: data) else {
                XCTFail("[\(f.id)] the paywall did not decode")
                return NSNull()
            }
            let drawn = config.applyingStorePrices(prices)
                .applyingStorePeriods(periods)
                .applyingStoreAmounts(amounts)
                .applyingSavings()
            let plans = drawn.sections.first(where: { $0.type == "plans" })?.data?.plans ?? []
            return plans.map { p -> [Any] in [p.badge.map { $0 as Any } ?? NSNull(), p.savings_text.map { $0 as Any } ?? NSNull()] }
        }
    }

    // MARK: resolve_plan_pack

    /**
     a pack plan's per-unit line and a `{price}` CTA, through the real plan decode (inside a `plans` section in
     `layout.sections`), the presenter's real store substitutions, and the `perUnitPrice` / `PlanPack` the card and the
     CTA draw from. `store_*` keys are what the store answered and are stripped from the published plan.
     */
    private func runPlanPack(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_plan_pack needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let v = c.objectValue?["value"]?.foundation as? [String: Any],
                  let p = v["plan"] as? [String: Any] else {
                XCTFail("[\(f.id)] a case had no value.plan")
                return NSNull()
            }
            let id = p["product_id"] as? String ?? ""
            var prices: [String: String] = [:], amounts: [String: Double] = [:]
            if let x = p["store_price"] as? String { prices[id] = x }
            if let x = p["store_amount"] as? NSNumber { amounts[id] = x.doubleValue }
            let published = p.filter { !$0.key.hasPrefix("store_") }
            let doc: [String: Any] = ["id": "fixture_paywall", "layout": ["type": "stack", "sections": [["type": "plans", "config": ["plans": [published]]]]]]
            guard let data = try? JSONSerialization.data(withJSONObject: doc),
                  let config = try? JSONDecoder().decode(PaywallConfig.self, from: data) else {
                XCTFail("[\(f.id)] the paywall did not decode")
                return NSNull()
            }
            let drawn = config.applyingStorePrices(prices).applyingStoreAmounts(amounts)
            guard let plan = drawn.sections.first(where: { $0.type == "plans" })?.data?.plans?.first else {
                XCTFail("[\(f.id)] no plan drawn")
                return NSNull()
            }
            let line = PlanPack.perUnitLine(plan.perUnitPrice, format: plan.per_unit_format)
            let cta = (v["cta_text"] as? String).map { PlanPack.fillCtaPrice($0, price: plan.displayPrice) }
            return [line.map { $0 as Any } ?? NSNull(), cta.map { $0 as Any } ?? NSNull()]
        }
    }

    // MARK: resolve_step_auto_advance

    /**
     Whether a step advances by itself, through the REAL `OnboardingStep` DECODE and the
     real policy, not the policy alone.

     Decoding the step is the load-bearing half: the console writes these two fields inside the
     step's `layout`, so a reader that takes the policy a hand-built struct and skips the decode
     would pass while every authored splash screen sat there forever. The cases feed the step JSON
     exactly as published.
     */
    private func runStepAutoAdvance(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_step_auto_advance needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard var dict = c.objectValue?["value"]?.foundation as? [String: Any] else {
                XCTFail("[\(f.id)] a case had no value object")
                return NSNull()
            }
            dict["id"] = dict["id"] ?? "fixture_step"
            dict["type"] = dict["type"] ?? "splash"
            guard JSONSerialization.isValidJSONObject(dict),
                  let data = try? JSONSerialization.data(withJSONObject: dict),
                  let step = try? JSONDecoder().decode(OnboardingStep.self, from: data) else {
                XCTFail("[\(f.id)] a step did not decode")
                return NSNull()
            }
            guard let delay = StepAutoAdvance.delaySeconds(for: step) else { return NSNull() }
            return delay
        }
    }

    // MARK: resolve_cta_dependencies

    /// Whether a button's dependencies hold, through the REAL `ContentBlock` decode and the real policy.
    private func runCtaDependencies(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_cta_dependencies needs action.cases")
            return
        }
        func decode(_ raw: Any?) -> ContentBlock? {
            guard let raw = raw as? [String: Any], let data = try? JSONSerialization.data(withJSONObject: raw) else { return nil }
            return try? JSONDecoder().decode(ContentBlock.self, from: data)
        }
        h.state["results"] = cases.map { c -> Any in
            guard let v = c.objectValue?["value"]?.foundation as? [String: Any],
                  let button = decode(v["button"]),
                  let rawBlocks = v["blocks"] as? [Any] else {
                XCTFail("[\(f.id)] a case did not decode")
                return NSNull()
            }
            let blocks = rawBlocks.compactMap { decode($0) }
            XCTAssertEqual(blocks.count, rawBlocks.count, "[\(f.id)] every block decodes")
            return CtaDependencies.met(button: button, blocks: blocks, inputValues: v["input_values"] as? [String: Any] ?? [:])
        }
    }

    // MARK: resolve_select_advance_confirm

    /// The question asked before a Select's advance, through the REAL `ContentBlock` decode and the real policy.
    private func runSelectAdvanceConfirm(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_select_advance_confirm needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let v = c.objectValue?["value"]?.foundation as? [String: Any],
                  let raw = v["block"] as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: raw),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else {
                XCTFail("[\(f.id)] a case did not decode")
                return NSNull()
            }
            guard let ask = SelectAdvanceOnPick.confirmation(block: block) else { return NSNull() }
            return ["text": ask.text, "yes": ask.yes, "no": ask.no] as [String: Any]
        }
    }

    // MARK: resolve_select_answer_feedback

    /// The right/wrong message for a selection, through the REAL `ContentBlock` decode and the real policy.
    private func runSelectAnswerFeedback(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_select_answer_feedback needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let v = c.objectValue?["value"]?.foundation as? [String: Any],
                  let raw = v["block"] as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: raw),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else {
                XCTFail("[\(f.id)] a case did not decode")
                return NSNull()
            }
            guard let m = SelectAnswerFeedback.message(block: block, selection: v["selection"] as? [String] ?? []) else {
                return NSNull()
            }
            return ["verdict": m.isCorrect ? "correct" : "wrong", "text": m.text, "color": m.colorHex] as [String: Any]
        }
    }

    // MARK: resolve_select_advance_on_pick

    /// Whether a pick advances the step, through the REAL `ContentBlock` decode and the real policy.
    private func runSelectAdvanceOnPick(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_select_advance_on_pick needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let v = c.objectValue?["value"]?.foundation as? [String: Any],
                  let raw = v["block"] as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: raw),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else {
                XCTFail("[\(f.id)] a case did not decode")
                return NSNull()
            }
            return SelectAdvanceOnPick.shouldAdvance(
                block: block,
                before: v["before"] as? [String] ?? [],
                after: v["after"] as? [String] ?? [],
                opensSheet: v["opens_sheet"] as? Bool ?? false
            )
        }
    }

    // MARK: resolve_auto_advance_indicator

    /// The countdown a self-advancing step draws, through the REAL `OnboardingStep` decode (the
    /// editor writes it inside `layout`) and the real policy and resolver.
    private func runAutoAdvanceIndicator(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_auto_advance_indicator needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let v = c.foundation as? [String: Any], var step = v["step"] as? [String: Any] else {
                XCTFail("[\(f.id)] a case had no step")
                return NSNull()
            }
            step["id"] = step["id"] ?? "fixture_step"
            step["type"] = step["type"] ?? "splash"
            guard let data = try? JSONSerialization.data(withJSONObject: step),
                  let decoded = try? JSONDecoder().decode(OnboardingStep.self, from: data) else {
                XCTFail("[\(f.id)] a step did not decode")
                return NSNull()
            }
            guard let r = AutoAdvanceIndicator.resolve(step: decoded, elapsed: (v["elapsed_seconds"] as? NSNumber)?.doubleValue ?? 0) else { return NSNull() }
            return [
                "style": r.style, "label": r.label.map { $0 as Any } ?? NSNull(), "fraction": r.fraction, "position": r.position,
                "text_color": r.textColor, "font_size": r.fontSize, "bar_color": r.barColor, "track_color": r.trackColor,
                "bar_height": r.barHeight,
            ] as [String: Any]
        }
    }

    // MARK: resolve_block_bleed

    /// How far a block's background reaches on each side, through the REAL `ContentBlock` decode
    /// (the field_config values arrive as whatever JSON type the author wrote) and the real resolver.
    private func runBlockBleed(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_block_bleed needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let v = c.foundation as? [String: Any],
                  let fc = v["field_config"] as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: ["id": "bleed", "type": "multi_buttons", "field_config": fc]),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else {
                XCTFail("[\(f.id)] a case did not decode")
                return NSNull()
            }
            let num = { (k: String) -> Double in (v[k] as? NSNumber)?.doubleValue ?? 0 }
            let r = BlockFullBleed.resolve(
                fieldConfig: block.field_config?.mapValues { $0.value },
                stepInset: num("step_inset"), edgeTop: num("edge_top"), edgeBottom: num("edge_bottom")
            )
            return [r.top, r.right, r.bottom, r.left]
        }
    }

    // MARK: resolve_block_look

    /// flows10 block looks (`BlockLooks.swift`), each through the REAL `ContentBlock` decode of a block of the case's
    /// `block_type` carrying the case's `field_config`, and the real resolver for the case's `look`.
    private func runBlockLook(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_block_look needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let v = c.foundation as? [String: Any],
                  let look = v["look"] as? String,
                  let fc = v["field_config"] as? [String: Any],
                  // a case's `row` carries the row's own keys (children, row_child_fill, …), merged in.
                  let data = try? JSONSerialization.data(withJSONObject: ([
                      "id": "look", "type": (v["block_type"] as? String) ?? "button", "field_config": fc,
                      "text": (v["text"] as? String) ?? "",
                      "field_options": (v["field_options"] as? [[String: Any]]) ?? [],
                      "providers": (v["providers"] as? [[String: Any]]) ?? [],
                  ] as [String: Any]).merging((v["row"] as? [String: Any]) ?? [:]) { _, new in new }),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else {
                XCTFail("[\(f.id)] a case did not decode")
                return NSNull()
            }
            let cfg = block.field_config?.mapValues { $0.value }
            switch look {
            case "button_icon":
                guard let r = ButtonIconLook.resolve(cfg) else { return ["present": false] }
                return [
                    "present": true, "library": r.library, "name": r.name, "color": r.color ?? "label",
                    "size": r.size, "position": r.trailing ? "trailing" : "leading",
                ] as [String: Any]
            case "chunky_edge_button", "chunky_edge_option":
                let r = look == "chunky_edge_button"
                    ? ChunkyEdge.button(cfg, fillHex: (v["fill"] as? String) ?? "", disabled: (v["disabled"] as? Bool) == true)
                    : ChunkyEdge.option(cfg, selected: (v["selected"] as? Bool) == true)
                guard let r else { return ["present": false] }
                return ["present": true, "width": r.width, "color": r.color ?? "border"] as [String: Any]
            case "speech_bubble":
                let r = SpeechBubbleLook.resolve(cfg)
                return [
                    "tail": r.tail, "tail_width": r.tailWidth, "tail_length": r.tailLength,
                    "border_width": r.borderWidth, "border_color": r.borderColor,
                    "font_size": r.fontSize, "font_weight": r.fontWeight, "corner_radius": r.cornerRadius,
                    "line_height": r.lineHeight.map { $0 as Any } ?? NSNull(),
                    "padding_vertical": r.paddingVertical, "padding_horizontal": r.paddingHorizontal,
                    "color_runs": HeadingColorRuns.has(block.text ?? ""),
                    "rich": BubbleRuns.has(block.text ?? ""),
                ] as [String: Any]
            case "border_dash":
                return ["dash": BlockBorderDash.dash(block.block_style), "gap": BlockBorderDash.gap(block.block_style)] as [String: Any]
            case "option_indicator":
                let r = OptionIndicatorLook.resolve(cfg)
                return ["indicator": r.indicator, "box": r.box, "box_radius": r.boxRadius, "box_border": r.boxBorder,
                        "unselected_fill": r.unselectedFill ?? "none"] as [String: Any]
            case "option_extras":
                let option = block.field_options?.first
                let cornerTab = OptionBadgeLook.isCornerTab(option?.badge?.position)
                guard let r = OptionIconLook.resolve(option?.icon_ref, cfg) else { return ["icon": false, "corner_tab": cornerTab] as [String: Any] }
                return ["icon": true, "library": r.library, "name": r.name, "color": r.color ?? "title", "size": r.size,
                        "disc": r.disc ?? "none", "outline": r.outline, "corner_tab": cornerTab] as [String: Any]
            case "button_answer":
                guard let r = ButtonAnswer.resolve(cfg) else { return ["present": false] }
                return ["present": true, "field": r.field, "value": r.value] as [String: Any]
            case "row_child_fill":
                return ["child_fill": RowChildFill.resolve(block)]
            case "row_children":
                return ["children": (block.children ?? []).map(\.id)]
            case "row_child_sizing":
                let mode = RowChildSizing.mode(v["element_width"] as? String, childFill: (v["child_fill"] as? Bool) ?? true)
                return ["mode": mode, "yields": RowChildSizing.yieldsWidth((v["child_type"] as? String) ?? "", mode: mode)] as [String: Any]
            case "social_layout":
                let r = SocialLayoutLook.resolve(cfg)
                return ["icon_row": r.iconRow, "size": r.size] as [String: Any]
            case "cta_unmet_display":
                return ["display": CtaUnmetDisplay.resolve(cfg)]
            case "cta_disabled_text":
                return ["ink": CtaDisabledInk.resolve(cfg) ?? ""]
            case "button_underline":
                return ["underline": ButtonUnderline.resolve(cfg)]
            case "button_shadow":
                guard let r = ButtonShadowLook.resolve(cfg) else { return ["present": false] }
                return ["present": true, "color": r.color, "blur": r.blur, "x": r.x, "y": r.y] as [String: Any]
            case "password_reveal_toggle":
                return ["toggle": PasswordRevealToggle.resolve(cfg)]
            case "password_reveal_icon":
                let r = PasswordRevealIconLook.resolve(cfg)
                return ["color": r.color ?? "", "size": r.size ?? 0] as [String: Any]
            case "grid_cell_vertical_alignment":
                return ["alignment": GridCellVerticalAlignment.resolve(cfg)]
            case "calendar_month_type":
                return ["summary": CalendarMonthLook(fieldConfig: cfg).summary]
            case "select_wheel":
                let look = SelectWheelLook(block: block, options: block.field_options ?? [])
                return ["summary": look.summary(start: look.startRow(stored: nil, defaultValue: block.field_config?["default_value"]))]
            case "carousel":
                let r = CarouselLook.resolve(cfg)
                return ["peek": r.peek, "spacing": r.spacing, "indicators": r.indicators] as [String: Any]
            case "stack_place":
                return ["place": StackPlace.resolve(cfg) ?? "inherit"]
            case "transform":
                let r = BlockTransform.resolve(cfg)
                return ["rotation": r.rotation, "offset_x": r.offsetX, "offset_y": r.offsetY] as [String: Any]
            case "timeline_marker":
                return ["markers": (block.timeline_items ?? []).map {
                    TimelineItemMarker.resolve(status: $0.status, imageURL: $0.image_url, icon: $0.icon).summary
                }]
            case "timeline":
                let r = TimelineLook.resolve(cfg)
                return ["cards": r.cards, "card_color": r.cardColor ?? "", "card_radius": r.cardRadius,
                        "current_border": r.currentBorderColor ?? "", "line_width": r.lineWidth] as [String: Any]
            case "row_padding":
                let r = RowPaddingLook.resolve(cfg)
                return ["padding": r.padding, "clip": r.clip] as [String: Any]
            case "option_indicator_gap":
                guard let g = OptionIndicatorGapLook.resolve(cfg) else { return ["present": false] }
                return ["present": true, "gap": g] as [String: Any]
            case "wheel_curve":
                let h = WheelCurveLook.rowHeight(cfg)
                let angle = WheelCurveLook.angle(cfg)
                let t = WheelCurveLook.transform(d: (v["d"] as? NSNumber)?.doubleValue ?? 0, rowHeight: (v["row"] as? NSNumber)?.doubleValue ?? 38, angle: angle)
                var out: [String: Any] = ["row_height_present": h != nil, "angle": angle, "offset": (t.offset * 100).rounded() / 100,
                                          "scale": (t.scale * 1000).rounded() / 1000, "visible": t.visible]
                if let h { out["row_height"] = h }
                return out
            case "wheel_rows":
                let look = WheelRowLook.resolve(cfg)
                var out: [String: Any] = ["selected_size_present": look.selectedFontSize != nil, "vertical_only": look.verticalOnly,
                                          "scale_x": WheelRowLook.scaleX(look, scale: (v["scale"] as? NSNumber)?.doubleValue ?? 1)]
                if let f = look.selectedFontSize { out["selected_size"] = f }
                return out
            case "wheel_band_color":
                guard let c = WheelBandColorLook.resolve(cfg) else { return ["present": false] }
                return ["present": true, "color": c] as [String: Any]
            case "wheel_layout":
                let look = WheelLayoutLook.resolve(cfg)
                let sizer = WheelLayoutLook.sizer((v["column"] as? String) ?? "")
                var out: [String: Any] = ["band": look.capsule ? "capsule" : "rounded",
                                          "band_radius": WheelLayoutLook.bandRadius(look, rowHeight: (v["row"] as? NSNumber)?.doubleValue ?? 38),
                                          "packed": look.packed, "gap": look.gap, "sizer_present": sizer != nil]
                if let sizer { out["sizer"] = sizer }
                return out
            case "radio_disc":
                guard let s = RadioDiscLook.size(cfg) else { return ["present": false] }
                return ["present": true, "size": s] as [String: Any]
            case "block_align":
                // the REAL placement of a block in its row (`BlockPositionModifier`)
                let a = BlockPositionModifier.mapAlignment(horizontal: block.horizontal_align, vertical: nil)
                let side: String
                if a == .leading { side = "leading" } else if a == .trailing { side = "trailing" } else if a == .center { side = "center" } else { side = "other" }
                return ["align": side]
            case "rating_align":
                return ["align": RatingAlignLook.resolve(block.horizontal_align)]
            case "date_wheel_weight":
                guard let w = DateWheelWeightLook.resolve(cfg) else { return ["present": false] }
                return ["present": true, "weight": w] as [String: Any]
            case "agreement":
                let r = AgreementLook.resolve(cfg)
                guard let f = r.fontSize else { return ["radius": r.checkboxRadius, "font_present": false, "size": r.checkboxSize] as [String: Any] }
                return ["radius": r.checkboxRadius, "font_present": true, "font_size": f, "size": r.checkboxSize] as [String: Any]
            case "radio_ring":
                guard let r = RadioRingLook.resolve(cfg) else { return ["present": false] }
                return ["present": true, "size": r.size, "stroke": r.stroke, "color": r.color] as [String: Any]
            case "date_wheel_columns":
                let r = DateWheelColumnsLook.resolve(cfg)
                return ["columns": (r.order ?? []).map(\.rawValue), "full_month_names": r.fullMonthNames] as [String: Any]
            case "segmented_bar":
                let filled = block.filled_segments ?? 0
                let total = block.total_segments ?? 0
                let look = SegmentedBarLook.resolve(cfg, progressValue: block.progress_value, filled: filled, total: total)
                let r4 = { (v: Double) -> Double in (v * 10000).rounded() / 10000 }
                return ["proportional": look.proportional, "capsule": look.capsule, "fraction": r4(look.fraction),
                        "fills": (0..<max(total, 0)).map { r4(SegmentedBarLook.fill(look, index: $0, total: total, filled: filled)) }] as [String: Any]
            case "segment_weights":
                let w = SegmentedBarLook.weights(cfg)
                let filled = block.filled_segments ?? 0
                let total = w?.count ?? (block.total_segments ?? 0)
                let look = SegmentedBarLook.resolve(cfg, progressValue: block.progress_value, filled: filled, total: total)
                let r4 = { (v: Double) -> Double in (v * 10000).rounded() / 10000 }
                return ["weights": w.map { $0.map { String(format: "%g", $0) }.joined(separator: ",") } ?? "none",
                        "fills": (0..<max(total, 0)).map { r4(SegmentedBarLook.fill(look, index: $0, total: total, filled: filled, weights: w)) }] as [String: Any]
            case "social_icon_size":
                let sizes = (block.providers ?? []).map { p -> String in
                    SocialIconSizeLook.resolve(p.icon_size?.value).map { String(format: "%g", $0) } ?? "none"
                }
                return ["sizes": sizes] as [String: Any]
            case "social_icon_column":
                let column = SocialIconColumn.resolve(block.providers ?? []) { p in
                    p.type == "google" && GoogleMarkChip.isNeeded(buttonStyle: "filled", backgroundHex: p.bg_color, iconStyle: p.icon_style)
                }
                let text: String = column.map { c in
                    let gap: String = c.gap.map { String(format: "%g", $0) } ?? "-"
                    return "\(String(format: "%g", c.width))|\(gap)"
                } ?? "none"
                return ["column": text] as [String: Any]
            case "social_icon_spacing":
                let spacings = (block.providers ?? []).map { p -> String in
                    SocialIconSpacingLook.resolve(p.icon_spacing?.value).map { String(format: "%g", $0) } ?? "none"
                }
                return ["spacings": spacings] as [String: Any]
            case "social_label_weight":
                let weights = (block.providers ?? []).map { SocialLabelWeightLook.resolve($0.font_weight?.value) }
                return ["weights": weights] as [String: Any]
            case "social_provider_icon":
                let glyphs = (block.providers ?? []).map { SocialProviderGlyph.resolve(type: $0.type ?? "", showIcon: $0.show_icon) }
                return ["glyphs": glyphs] as [String: Any]
            case "orbit_icon":
                return ["kind": OrbitIcon.kind(block.loading_items?.first?.icon)]
            case "orbit_spacing":
                let r = OrbitSpacing.resolve(cfg)
                return ["line_gap": r.lineGap, "ring_opacity": r.ringOpacity] as [String: Any]
            case "orbit":
                let r = OrbitLook.resolve(cfg)
                return ["still": r.still, "progress_line": r.progressLine] as [String: Any]
            case "input_text_align":
                return ["align": InputTextAlign.resolve(cfg) ?? "default"]
            case "input_text_transform":
                return ["value": InputTextTransform.apply((v["text"] as? String) ?? "", cfg?["text_transform"])]
            case "image_bleed":
                let r = BlockFullBleed.resolve(
                    fieldConfig: ImageBleed.blockBleedConfig(type: block.type.rawValue, cfg),
                    stepInset: (v["step_inset"] as? NSNumber)?.doubleValue ?? 0, edgeTop: 0, edgeBottom: 0
                )
                return ["sides": ImageBleed.sides(cfg), "left": r.left, "right": r.right] as [String: Any]
            case "option_row":
                let r = OptionRowLook.resolve(cfg)
                return ["trailing_flush_image": r.trailingFlushImage, "flush_image_width": r.flushImageWidth, "chevron": r.chevron] as [String: Any]
            default:
                XCTFail("[\(f.id)] unknown look \(look)")
                return NSNull()
            }
        }
    }

    // MARK: resolve_social_proof_variants

    /// award / stats / logos items, through the REAL `ContentBlock` decode (block) or the REAL `PaywallConfig`
    /// decode (paywall section), and the real `SocialProofVariants.resolve`.
    private func runSocialProofVariants(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_social_proof_variants needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let v = c.foundation as? [String: Any], let config = v["config"] as? [String: Any] else {
                XCTFail("[\(f.id)] a case has no config")
                return NSNull()
            }
            let resolved: SocialProofVariants.Resolved?
            if (v["surface"] as? String) == "paywall" {
                let paywall: [String: Any] = ["id": "pw_sp", "layout": ["type": "stack", "sections": [["id": "s1", "type": "social_proof", "config": config]]]]
                guard let data = try? JSONSerialization.data(withJSONObject: paywall),
                      let decoded = try? JSONDecoder().decode(PaywallConfig.self, from: data),
                      let section = decoded.sections.first(where: { $0.type == "social_proof" }) else {
                    XCTFail("[\(f.id)] the paywall did not decode")
                    return NSNull()
                }
                resolved = SocialProofVariants.resolve(subType: section.data?.subType, proofItems: section.data?.proofItems?.value)
            } else {
                guard let data = try? JSONSerialization.data(withJSONObject: ["id": "sp", "type": "social_proof", "field_config": config]),
                      let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else {
                    XCTFail("[\(f.id)] the block did not decode")
                    return NSNull()
                }
                XCTAssertEqual(block.type, .social_proof, "[\(f.id)] the block type must decode as social_proof")
                let fc = block.field_config?.mapValues { $0.value }
                resolved = SocialProofVariants.resolve(subType: fc?["sub_type"], proofItems: fc?["proof_items"])
            }
            let items: [Any] = (resolved?.items ?? []).map { i in
                [i.title as Any? ?? NSNull(), i.subtitle as Any? ?? NSNull(), i.imageUrl as Any? ?? NSNull()] as [Any]
            }
            return [resolved?.variant as Any? ?? NSNull(), items] as [Any]
        }
    }

    // MARK: resolve_measurement_ruler_labels

    /// flows10 — `ruler_labels`, `unit_toggle_style` and `ruler_fill_color` through the REAL `ContentBlock` decode
    /// and `parseMeasurementConfig`.
    private func runMeasurementRulerLabels(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_measurement_ruler_labels needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let o = c.foundation as? [String: Any], let extra = o["extra"] as? [String: Any] else {
                XCTFail("[\(f.id)] a case has no extra"); return ""
            }
            var fc: [String: Any] = ["measurement_type": "weight", "measurement_style": "ruler", "units": [
                ["id": "kg", "label": "kg", "min": 30, "max": 200, "step": 0.1, "decimals": 1, "factor": 1, "offset": 0],
                ["id": "lb", "label": "lb", "min": 66, "max": 441, "step": 0.2, "decimals": 1, "factor": 2.20462, "offset": 0],
            ]]
            for (k, v) in extra { fc[k] = v }
            let json: [String: Any] = ["id": "wp", "type": "wheel_picker", "field_id": "w", "field_config": fc]
            guard let data = try? JSONSerialization.data(withJSONObject: json),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data),
                  let mc = parseMeasurementConfig(block) else {
                XCTFail("[\(f.id)] measurement mode did not resolve"); return ""
            }
            return "\(mc.rulerLabels)|\(mc.unitTogglePill)|\(mc.rulerFill ?? "none")"
        }
    }

    // MARK: resolve_measurement_ruler_ticks

    /// the ruler's tick geometry and unit weight through the REAL `ContentBlock` decode and `parseMeasurementConfig`.
    private func runMeasurementRulerTicks(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_measurement_ruler_ticks needs action.cases")
            return
        }
        func n(_ d: Double) -> String { String(format: "%g", d) }
        h.state["results"] = cases.map { c -> Any in
            guard let o = c.foundation as? [String: Any], let extra = o["extra"] as? [String: Any] else {
                XCTFail("[\(f.id)] a case has no extra"); return ""
            }
            var fc: [String: Any] = ["measurement_type": "weight", "measurement_style": "ruler", "units": [
                ["id": "kg", "label": "kg", "min": 30, "max": 200, "step": 0.1, "decimals": 1, "factor": 1, "offset": 0],
            ]]
            for (k, v) in extra { fc[k] = v }
            let json: [String: Any] = ["id": "wp", "type": "wheel_picker", "field_id": "w", "field_config": fc]
            guard let data = try? JSONSerialization.data(withJSONObject: json),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data),
                  let mc = parseMeasurementConfig(block) else {
                XCTFail("[\(f.id)] measurement mode did not resolve"); return ""
            }
            let t = mc.rulerTicks
            return "\(n(t.width))|\(n(t.height))|\(n(t.majorHeight))|\(t.interval)|\(t.spacing.map(n) ?? "none")|\(t.unitWeight)"
        }
    }

    // MARK: resolve_measurement_ruler_major_tick_color

    /// The ruler's major tick colour through the REAL `ContentBlock` decode and `parseMeasurementConfig`.
    private func runMeasurementRulerMajorTickColor(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_measurement_ruler_major_tick_color needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let o = c.foundation as? [String: Any], let extra = o["extra"] as? [String: Any] else {
                XCTFail("[\(f.id)] a case has no extra"); return ""
            }
            var fc: [String: Any] = ["measurement_type": "weight", "measurement_style": "ruler", "units": [
                ["id": "kg", "label": "kg", "min": 30, "max": 200, "step": 0.1, "decimals": 1, "factor": 1, "offset": 0],
            ]]
            for (k, v) in extra { fc[k] = v }
            let json: [String: Any] = ["id": "wp", "type": "wheel_picker", "field_id": "w", "field_config": fc]
            guard let data = try? JSONSerialization.data(withJSONObject: json),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data),
                  let mc = parseMeasurementConfig(block) else {
                XCTFail("[\(f.id)] measurement mode did not resolve"); return ""
            }
            return mc.rulerMajorTickColor ?? "none"
        }
    }

    // MARK: resolve_measurement_compound

    /// A compound unit and a unit that follows another answer, through the REAL `ContentBlock` decode and
    /// `parseMeasurementConfig`, replayed with the production arithmetic the wheel calls (`measurementSourcedUnitIndex`,
    /// `measurementCompoundSplit` / `Compose`, `measurementToBase` / `FromBase` / `Snap`).
    private func runMeasurementCompound(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_measurement_compound needs action.cases")
            return
        }
        func fmt(_ v: Double, _ decimals: Int) -> String { String(format: "%.\(decimals)f", v) }
        h.state["results"] = cases.map { c -> Any in
            guard let o = c.foundation as? [String: Any], let fc = o["field_config"] as? [String: Any],
                  let steps = o["steps"] as? [[String: Any]] else {
                XCTFail("[\(f.id)] a case has no field_config / steps"); return ""
            }
            let json: [String: Any] = ["id": "wp", "type": "wheel_picker", "field_id": "w", "field_config": fc]
            guard let data = try? JSONSerialization.data(withJSONObject: json),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else {
                XCTFail("[\(f.id)] the block did not decode"); return ""
            }
            guard let cfg = parseMeasurementConfig(block) else { return "unusable" }
            let units = cfg.units
            var idx = cfg.initialUnitIndex
            var base = cfg.defaultBase
            func follow(_ answer: Any?) {
                guard let s = cfg.unitSource, let i = measurementSourcedUnitIndex(s, answer: answer, units: units) else { return }
                idx = i
            }
            func display() -> Double { let u = units[idx]; return measurementSnap(measurementFromBase(base, u), u) }
            func line() -> String {
                let u = units[idx]
                let d = display()
                let parts = u.compound.map { measurementCompoundSplit(d, $0) }
                let stored = measurementSnap(base, units[0])
                return "\(u.id):\(fmt(d, u.decimals))\(parts.map { "=\($0.major)+\($0.minor)" } ?? "")|\(fmt(stored, units[0].decimals))"
            }
            follow(o["answer"])
            var out = [line()]
            for st in steps {
                let u = units[idx]
                let d = display()
                if st.keys.contains("answer") {
                    follow(st["answer"])
                } else if let p = st["pick"] as? NSNumber {
                    base = measurementToBase(p.doubleValue, u)
                } else if let c = u.compound, let m = st["major"] as? NSNumber {
                    base = measurementToBase(measurementCompoundCompose(major: m.intValue, minor: measurementCompoundSplit(d, c).minor, c, u), u)
                } else if let c = u.compound, let n = st["minor"] as? NSNumber {
                    base = measurementToBase(measurementCompoundCompose(major: measurementCompoundSplit(d, c).major, minor: n.intValue, c, u), u)
                }
                out.append(line())
            }
            return (cfg.showValue ? "" : "hidden ") + out.joined(separator: " ")
        }
    }

    // MARK: resolve_toggle_side_labels

    /// The input_toggle's two-sided labels through the REAL `ContentBlock` decode and `ToggleSideLabels`.
    private func runToggleSideLabels(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_toggle_side_labels needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let o = c.foundation as? [String: Any], let extra = o["extra"] as? [String: Any] else {
                XCTFail("[\(f.id)] a case has no extra"); return ""
            }
            let json: [String: Any] = ["id": "t", "type": "input_toggle", "field_id": "metric", "field_label": "Metric", "field_config": extra]
            guard let data = try? JSONSerialization.data(withJSONObject: json),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else {
                XCTFail("[\(f.id)] the block did not decode"); return ""
            }
            guard let s = ToggleSideLabels(block.field_config?.mapValues { $0.value }) else { return "none" }
            return "\(s.offLabel)|\(s.inactiveColor)"
        }
    }

    // MARK: resolve_measurement_ruler_needle

    /// the ruler's centre needle through the REAL `ContentBlock` decode and `parseMeasurementConfig`.
    private func runMeasurementRulerNeedle(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_measurement_ruler_needle needs action.cases")
            return
        }
        func n(_ d: Double) -> String { String(format: "%g", d) }
        h.state["results"] = cases.map { c -> Any in
            guard let o = c.foundation as? [String: Any], let extra = o["extra"] as? [String: Any] else {
                XCTFail("[\(f.id)] a case has no extra"); return ""
            }
            var fc: [String: Any] = ["measurement_type": "weight", "measurement_style": "ruler", "units": [
                ["id": "kg", "label": "kg", "min": 30, "max": 200, "step": 0.1, "decimals": 1, "factor": 1, "offset": 0],
            ]]
            for (k, v) in extra { fc[k] = v }
            let json: [String: Any] = ["id": "wp", "type": "wheel_picker", "field_id": "w", "field_config": fc]
            guard let data = try? JSONSerialization.data(withJSONObject: json),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data),
                  let mc = parseMeasurementConfig(block) else {
                XCTFail("[\(f.id)] measurement mode did not resolve"); return ""
            }
            let nd = mc.rulerNeedle
            return "\(nd.width.map(n) ?? "none")|\(nd.height.map(n) ?? "none")"
        }
    }

    // MARK: resolve_loading_progress_rows

    /// progress_rows through the REAL `ContentBlock` decode and `LoadingRows`.
    private func runLoadingProgressRows(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_loading_progress_rows needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let o = c.foundation as? [String: Any], let items = o["items"] as? [Any] else {
                XCTFail("[\(f.id)] a case has no items"); return ""
            }
            let json: [String: Any] = ["id": "ld", "type": "animated_loading", "loading_variant": "progress_rows", "loading_items": items]
            guard let data = try? JSONSerialization.data(withJSONObject: json),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else {
                XCTFail("[\(f.id)] the block did not decode"); return ""
            }
            let fr = LoadingRows.fractions(progress: (o["progress"] as? NSNumber)?.doubleValue ?? 0, durations: LoadingRows.durations(block.loading_items ?? []))
            return "\(AnimatedLoadingVariant.resolve(block))|" + fr.map { LoadingRows.percent($0) }.joined(separator: ",")
        }
    }

    // MARK: resolve_overlay_gradient

    /// `overlay_gradient` on an image block (REAL `ContentBlock` decode) and on a step's image background
    /// (REAL `BackgroundStyleConfig` decode), resolved by `TextGradient.resolve(_, defaultAngle: 180)`.
    private func runOverlayGradient(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_overlay_gradient needs action.cases")
            return
        }
        func fmt(_ v: Double) -> String {
            let r = (v * 1000).rounded() / 1000
            return String(format: "%g", r == 0 ? 0 : r)
        }
        h.state["results"] = cases.map { c -> Any in
            guard let o = c.foundation as? [String: Any] else { XCTFail("[\(f.id)] a case is not an object"); return "" }
            let og = o["overlay_gradient"] as? [String: Any]
            var raw: Any? = nil
            let surface = o["surface"] as? String
            if surface == "loading_bar" {
                var fc: [String: Any] = [:]
                if let og { fc["loading_bar_gradient"] = og }
                let json: [String: Any] = ["id": "ld", "type": "animated_loading", "loading_variant": "linear", "field_config": fc]
                guard let data = try? JSONSerialization.data(withJSONObject: json),
                      let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else {
                    XCTFail("[\(f.id)] the loading block did not decode"); return ""
                }
                raw = block.field_config?["loading_bar_gradient"]?.value
            } else if surface == "background" {
                var bg: [String: Any] = ["type": "image", "image_url": "https://cdn.example.com/bg.jpg"]
                if let og { bg["overlay_gradient"] = og }
                guard let data = try? JSONSerialization.data(withJSONObject: bg),
                      let decoded = try? JSONDecoder().decode(BackgroundStyleConfig.self, from: data) else {
                    XCTFail("[\(f.id)] the background did not decode"); return ""
                }
                raw = decoded.overlay_gradient?.value
            } else {
                var fc: [String: Any] = [:]
                if let og { fc["overlay_gradient"] = og }
                let json: [String: Any] = ["id": "im", "type": "image", "image_url": "https://cdn.example.com/a.jpg", "field_config": fc]
                guard let data = try? JSONSerialization.data(withJSONObject: json),
                      let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else {
                    XCTFail("[\(f.id)] the block did not decode"); return ""
                }
                raw = block.field_config?["overlay_gradient"]?.value
            }
            guard let g = TextGradient.resolve(raw, defaultAngle: surface == "loading_bar" ? 90 : 180) else { return "-" }
            return "\(fmt(g.angle))|" + g.stops.map { "\($0.color)@\(fmt($0.position))@\(fmt($0.opacity))" }.joined(separator: ",")
        }
    }

    // MARK: resolve_text_gradient

    /// flows10 — a heading's `style.text_gradient` through the REAL `ContentBlock` decode and `TextGradient`.
    private func runTextGradient(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_text_gradient needs action.cases")
            return
        }
        func fmt(_ v: Double) -> String {
            let r = (v * 1000).rounded() / 1000
            return String(format: "%g", r == 0 ? 0 : r)
        }
        h.state["results"] = cases.map { c -> Any in
            guard let o = c.foundation as? [String: Any] else { XCTFail("[\(f.id)] a case is not an object"); return "" }
            var style: [String: Any] = ["font_size": 40]
            if let g = o["text_gradient"] as? [String: Any] { style["text_gradient"] = g }
            let json: [String: Any] = ["id": "hd", "type": "heading", "text": "Sample", "style": style]
            guard let data = try? JSONSerialization.data(withJSONObject: json),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else {
                XCTFail("[\(f.id)] the block did not decode"); return ""
            }
            guard let g = TextGradient.resolve(block.style?.text_gradient?.value) else { return "-" }
            let p = TextGradient.points(g.angle)
            let stops = g.stops.map { "\($0.color)@\(fmt($0.position))" }.joined(separator: ",")
            return "\(fmt(g.angle))|\(stops)|\([p.start.x, p.start.y, p.end.x, p.end.y].map { fmt(Double($0)) }.joined(separator: ","))"
        }
    }

    // MARK: resolve_input_trailing_button

    /// flows10 — a button inside an input_text field, through the REAL `ContentBlock` decode and `InputTrailingButton`.
    private func runInputTrailingButton(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_input_trailing_button needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let o = c.foundation as? [String: Any], let fcIn = o["field_config"] as? [String: Any] else {
                XCTFail("[\(f.id)] a case has no field_config"); return ""
            }
            let json: [String: Any] = ["id": "tx", "type": "input_text", "field_config": fcIn]
            guard let data = try? JSONSerialization.data(withJSONObject: json),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else {
                XCTFail("[\(f.id)] the block did not decode"); return ""
            }
            let enabled = InputTrailingButton.enabled(o["value"] as? String ?? "")
            guard let r = InputTrailingButton.resolve(block.field_config?.mapValues { $0.value }) else { return "-|\(enabled)" }
            return "\(r.text)|\(r.action)|\(r.bgHex)|\(r.textHex)|\(enabled)"
        }
    }

    // MARK: resolve_slider_headline

    /// flows10 — the input_slider headline style through the REAL `ContentBlock` decode and `SliderHeadline`.
    private func runSliderHeadline(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_slider_headline needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let o = c.foundation as? [String: Any], let fcIn = o["field_config"] as? [String: Any] else {
                XCTFail("[\(f.id)] a case has no field_config"); return ""
            }
            let json: [String: Any] = ["id": "sl", "type": "input_slider", "unit": o["unit"] as? String ?? "", "field_config": fcIn]
            guard let data = try? JSONSerialization.data(withJSONObject: json),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else {
                XCTFail("[\(f.id)] the block did not decode"); return ""
            }
            let num = { (k: String) -> Double in (o[k] as? NSNumber)?.doubleValue ?? 0 }
            let fc = block.field_config?.mapValues { $0.value }
            let size = SliderHeadline.valueFontSize(fc)
            let sizeText = size == size.rounded(.down) ? "\(Int(size))" : "\(size)"
            let stops = SliderHeadline.stopIcons(fc)
            let active = SliderHeadline.activeStop(value: num("value"), min: num("min"), max: num("max"), count: stops.count)
            let op = SliderHeadline.inactiveStopOpacity(fc)
            let opText = op == op.rounded(.down) ? "\(Int(op))" : "\(op)"
            let names = stops.map { ($0.library == "image" ? "img:" : "") + ($0.name ?? "") }.joined(separator: ",")
            return "\(SliderHeadline.isHeadline(fc))|\(sizeText)|\(stops.count)|\(names)|\(active)|\(SliderHeadline.valueText(num("value"), step: num("step"), unit: block.unit))|\(opText)"
        }
    }

    // MARK: resolve_slider_headline_thumb

    /// The headline slider's thumb size and drop shadow through the REAL `ContentBlock` decode.
    private func runSliderHeadlineThumb(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_slider_headline_thumb needs action.cases")
            return
        }
        func n(_ d: Double) -> String { String(format: "%g", d) }
        h.state["results"] = cases.map { c -> Any in
            guard let o = c.foundation as? [String: Any], let fcIn = o["field_config"] as? [String: Any] else {
                XCTFail("[\(f.id)] a case has no field_config"); return ""
            }
            let json: [String: Any] = ["id": "sl", "type": "input_slider", "field_config": fcIn]
            guard let data = try? JSONSerialization.data(withJSONObject: json),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else {
                XCTFail("[\(f.id)] the block did not decode"); return ""
            }
            let fc = block.field_config?.mapValues { $0.value }
            let size = SliderHeadline.thumbSize(fc).map { n(Double($0)) } ?? "none"
            let sh = SliderHeadline.thumbShadow(fc).map { "\($0.color),\(n($0.blur)),\(n($0.x)),\(n($0.y))" } ?? "none"
            return "\(size)|\(sh)"
        }
    }

    // MARK: resolve_slider_headline_geometry

    /// the headline slider's stop glyph box and track inset through the REAL `ContentBlock` decode.
    private func runSliderHeadlineGeometry(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_slider_headline_geometry needs action.cases")
            return
        }
        func n(_ d: CGFloat) -> String { String(format: "%g", Double(d)) }
        h.state["results"] = cases.map { c -> Any in
            guard let o = c.foundation as? [String: Any], let fcIn = o["field_config"] as? [String: Any] else {
                XCTFail("[\(f.id)] a case has no field_config"); return ""
            }
            let json: [String: Any] = ["id": "sl", "type": "input_slider", "field_config": fcIn]
            guard let data = try? JSONSerialization.data(withJSONObject: json),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else {
                XCTFail("[\(f.id)] the block did not decode"); return ""
            }
            let fc = block.field_config?.mapValues { $0.value }
            return "\(n(SliderHeadline.stopSize(fc)))|\(n(SliderHeadline.trackInset(fc)))"
        }
    }

    // MARK: resolve_slider_headline_value_line

    /// the headline slider value's line height (the font size, `leading-none`) through the REAL `ContentBlock` decode.
    private func runSliderHeadlineValueLine(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_slider_headline_value_line needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let o = c.foundation as? [String: Any], let fcIn = o["field_config"] as? [String: Any] else {
                XCTFail("[\(f.id)] a case has no field_config"); return NSNull()
            }
            let json: [String: Any] = ["id": "sl", "type": "input_slider", "field_config": fcIn]
            guard let data = try? JSONSerialization.data(withJSONObject: json),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else {
                XCTFail("[\(f.id)] the block did not decode"); return NSNull()
            }
            return SliderHeadline.valueLineHeight(block.field_config?.mapValues { $0.value })
        }
    }

    // MARK: resolve_animated_loading_percent

    /// flows10 — the animated_loading big percentage headline's order / size / colour, the message weight and the
    /// headline text, through the REAL `ContentBlock` decode and `LoadingPercent`.
    private func runAnimatedLoadingPercent(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_animated_loading_percent needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let o = c.foundation as? [String: Any], let fcIn = o["field_config"] as? [String: Any] else {
                XCTFail("[\(f.id)] a case has no field_config"); return ""
            }
            var json: [String: Any] = ["id": "ld", "type": "animated_loading", "loading_variant": "linear", "field_config": fcIn]
            if let t = o["text_color"] as? String { json["text_color"] = t }
            if let p = o["loading_text_position"] as? String { json["loading_text_position"] = p }
            guard let data = try? JSONSerialization.data(withJSONObject: json),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else {
                XCTFail("[\(f.id)] the block did not decode"); return ""
            }
            let fc = block.field_config?.mapValues { $0.value }
            let size = LoadingPercent.fontSize(fc)
            let sizeText = size == size.rounded(.down) ? "\(Int(size))" : "\(size)"
            let progress = (o["progress"] as? NSNumber)?.doubleValue ?? 0
            return "\(LoadingPercent.order(fc, messagePosition: block.loading_text_position).joined(separator: ","))|\(sizeText)|\(LoadingPercent.colorHex(fc, textColor: block.text_color) ?? "-")|\(LoadingPercent.messageWeight(fc))|\(LoadingPercent.text(progress))"
        }
    }

    // MARK: resolve_chart

    /// a chart block's type, readable points, highlight and vertical scale, through the REAL `ContentBlock`
    /// decode and `ChartModel`.
    private func runChart(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_chart needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let v = c.foundation as? [String: Any],
                  let fc = v["field_config"] as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: ["id": "chart", "type": "chart", "field_config": fc]),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else {
                XCTFail("[\(f.id)] a case did not decode")
                return NSNull()
            }
            XCTAssertEqual(block.type, .chart, "[\(f.id)] the block type decodes as chart")
            guard let m = ChartModel.from(block.field_config?.mapValues { $0.value }, blockHeight: block.height) else {
                return ["none", 0, -1, [Double]()] as [Any]
            }
            var row: [Any] = [m.type, m.points.count, m.highlightIndex, m.fractions]
            if let cf = m.compareFractions { row.append(cf) }
            return row
        }
    }

    // MARK: resolve_chart_line_curve

    private func runChartLineCurve(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_chart_line_curve needs action.cases")
            return
        }
        func fmt(_ v: CGFloat) -> String {
            let r = (Double(v) * 10).rounded() / 10
            return r == r.rounded() ? String(Int(r)) : String(r)
        }
        h.state["results"] = cases.map { c -> Any in
            let raw = c.objectValue?["points"]?.foundation as? [[NSNumber]] ?? []
            let pts = raw.map { CGPoint(x: $0[0].doubleValue, y: $0[1].doubleValue) }
            return ChartCurve.segments(pts).map { s in [s.c1.x, s.c1.y, s.c2.x, s.c2.y].map(fmt).joined(separator: ",") }
        }
    }

    // MARK: resolve_chart_extras

    /// the chart's optional styling keys (bar width, label position, rings, icon, captions, per-point extras), through
    /// the REAL `ContentBlock` decode and `ChartModel`.
    private func runChartExtras(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_chart_extras needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let v = c.foundation as? [String: Any],
                  let fc = v["field_config"] as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: ["id": "chart", "type": "chart", "field_config": fc]),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data),
                  let m = ChartModel.from(block.field_config?.mapValues { $0.value }, blockHeight: block.height) else {
                XCTFail("[\(f.id)] a case did not decode to a chart")
                return NSNull()
            }
            func opt(_ s: String?) -> Any { s ?? NSNull() }
            return [m.barWidth, m.labelPosition, m.showPoints, m.showEndpoints, m.showGrid, m.highlightIcon, m.barTrackColor,
                    m.compareColor, m.seriesLabel, m.compareLabel,
                    m.points.map { opt($0.color) }, m.points.map { opt($0.valueLabel) }, m.points.map { opt($0.valueLabelColor) },
                    m.compareFill, m.compareFillOpacity, m.compareLabelOffsetX, m.compareLabelOffsetY, m.seriesBadgeText, m.seriesBadgeImageUrl,
                    m.seriesBadgeTextColor] as [Any]
        }
    }

    // MARK: resolve_chart_grid_top

    /// A chart's `grid_top_value` through the REAL `ContentBlock` decode and `ChartModel`.
    private func runChartGridTop(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_chart_grid_top needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let v = c.foundation as? [String: Any],
                  let fc = v["field_config"] as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: ["id": "chart", "type": "chart", "field_config": fc]),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data),
                  let m = ChartModel.from(block.field_config?.mapValues { $0.value }, blockHeight: block.height) else {
                XCTFail("[\(f.id)] a case did not decode to a chart")
                return NSNull()
            }
            return String(format: "%g", m.gridTop)
        }
    }

    // MARK: resolve_chart_stacked_pair

    /// the before/after pair, through the REAL `PaywallSection` decode (a `chart` section) and `StackedPairModel`; the
    /// same config as an onboarding chart block must resolve to the same pair.
    private func runChartStackedPair(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_chart_stacked_pair needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let v = c.foundation as? [String: Any],
                  let fc = v["field_config"] as? [String: Any],
                  let sectionData = try? JSONSerialization.data(withJSONObject: ["type": "chart", "id": "s", "config": fc]),
                  let section = try? JSONDecoder().decode(PaywallSection.self, from: sectionData),
                  let blockData = try? JSONSerialization.data(withJSONObject: ["id": "chart", "type": "chart", "field_config": fc]),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: blockData) else {
                XCTFail("[\(f.id)] a case did not decode")
                return NSNull()
            }
            let m = StackedPairModel.from(section.chartConfig)
            let fromBlock = StackedPairModel.from(block.field_config?.mapValues { $0.value }, blockHeight: block.height)
            XCTAssertEqual(m, fromBlock, "[\(f.id)] a chart block resolves to the same pair as the section")
            guard let m = m else { return [0] as [Any] }
            let titles: [Any] = m.panels.map { $0.title }
            let labels: [Any] = m.panels.map { $0.label }
            let values: [Any] = m.panels.map { $0.valueText }
            let dayLabels: [Any] = m.panels.map { p in p.days.map { $0.label } }
            let fractions: [Any] = m.panels.map { p in p.days.map { d in d.segments.map { $0.fraction } } }
            let colors: [Any] = m.panels.map { p in p.days.map { d in d.segments.map { $0.color } } }
            let averages: [Any] = m.panels.map { $0.averageFraction }
            var row: [Any] = [2, titles, labels, values, dayLabels, fractions, colors, averages]
            row.append(contentsOf: [m.titleColor, m.valueColor, m.labelColor, m.panelColor, m.averageColor] as [Any])
            row.append(contentsOf: [m.barWidth, m.showGrid, m.showLabels, m.animate, m.height, m.accessibilityLabel] as [Any])
            row.append(contentsOf: [m.panelsJoined, m.dividerColor, m.titleWeights, m.valueWeight, m.averageStyle] as [Any])
            return row
        }
    }

    // MARK: resolve_features_layout

    /// a features section's columns and gap, through the REAL `PaywallSection` decode and the renderer's
    /// `PaywallFeatureLayout.resolve`.
    private func runFeaturesLayout(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_features_layout needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let v = c.foundation as? [String: Any],
                  let cfg = v["config"] as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: ["type": "features", "id": "f", "config": cfg]),
                  let section = try? JSONDecoder().decode(PaywallSection.self, from: data) else {
                XCTFail("[\(f.id)] a case did not decode")
                return NSNull()
            }
            let layout = PaywallFeatureLayout.resolve(section.data)
            return [layout.columns, Double(layout.gap)] as [Any]
        }
    }

    // MARK: resolve_features_list_layout

    /// a features section's row layout, through the REAL `PaywallSection` decode and the renderer's
    /// `PaywallPurchaseElements.featuresListLayout`.
    private func runFeaturesListLayout(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_features_list_layout needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let v = c.foundation as? [String: Any],
                  let cfg = v["config"] as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: ["type": "features", "id": "f", "config": cfg]),
                  let section = try? JSONDecoder().decode(PaywallSection.self, from: data) else {
                XCTFail("[\(f.id)] a case did not decode")
                return NSNull()
            }
            return PaywallPurchaseElements.featuresListLayout(section.data)
        }
    }

    // MARK: resolve_image_top_bleed

    /// how far a hero reaches up under the status bar, through the REAL `PaywallSection` decode and the
    /// renderer's `PaywallImageTopBleed.resolve`.
    private func runImageTopBleed(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_image_top_bleed needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let v = c.foundation as? [String: Any],
                  let cfg = v["config"] as? [String: Any],
                  let first = v["first"] as? Bool,
                  let padding = (v["layout_padding"] as? NSNumber)?.doubleValue,
                  let inset = (v["status_inset"] as? NSNumber)?.doubleValue,
                  let data = try? JSONSerialization.data(withJSONObject: ["type": "image", "id": "i", "config": cfg]),
                  let section = try? JSONDecoder().decode(PaywallSection.self, from: data) else {
                XCTFail("[\(f.id)] a case did not decode")
                return NSNull()
            }
            return PaywallImageTopBleed.resolve(bleedTop: section.data?.bleedTop, isFirstBodySection: first,
                                                layoutPadding: padding, statusInset: inset)
        }
    }

    // MARK: resolve_feature_row_style

    /// a features row's text style, through the REAL `PaywallSection` decode and the resolver.
    private func runFeatureRowStyle(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_feature_row_style needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let v = c.foundation as? [String: Any], let cfg = v["config"] as? [String: Any], let style = v["style"] as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: ["type": "features", "id": "f", "config": cfg, "style": style]),
                  let section = try? JSONDecoder().decode(PaywallSection.self, from: data) else {
                XCTFail("[\(f.id)] a case did not decode")
                return NSNull()
            }
            let base = section.style?.elements?["item_text"]?.textStyle ?? section.style?.elements?["item"]?.textStyle
            guard let s = PaywallFeatureRow.merge(base, size: section.data?.itemFontSize.map { Double($0) }, color: section.data?.itemTextColor,
                                                  weight: section.data?.itemFontWeight) else { return NSNull() }
            return [s.font_size as Any? ?? NSNull(), s.color as Any? ?? NSNull(), s.font_weight as Any? ?? NSNull()] as [Any]
        }
    }

    // MARK: resolve_header_badge

    /// a header's tier badge, through the REAL `PaywallSection` decode and the renderer's `PaywallHeaderBadge.resolve`.
    private func runHeaderBadge(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_header_badge needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let v = c.foundation as? [String: Any],
                  let cfg = v["config"] as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: ["type": "header", "id": "h", "config": cfg]),
                  let section = try? JSONDecoder().decode(PaywallSection.self, from: data) else {
                XCTFail("[\(f.id)] a case did not decode")
                return NSNull()
            }
            guard let b = PaywallHeaderBadge.resolve(section.data) else { return "none" }
            return [b.text, b.position, b.fontSize, b.italic, b.textColor, b.fill.kind, b.fill.colors, b.gap, b.padV, b.padH] as [Any]
        }
    }

    // MARK: resolve_image_phone_frame

    /// an image section's phone frame, through the REAL `PaywallSection` decode and the renderer's
    /// `PaywallPhoneFrame.resolve`.
    private func runImagePhoneFrame(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_image_phone_frame needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let v = c.foundation as? [String: Any],
                  let cfg = v["config"] as? [String: Any],
                  let column = (v["column_width"] as? NSNumber)?.doubleValue,
                  let data = try? JSONSerialization.data(withJSONObject: ["type": "image", "id": "i", "config": cfg]),
                  let section = try? JSONDecoder().decode(PaywallSection.self, from: data) else {
                XCTFail("[\(f.id)] a case did not decode")
                return NSNull()
            }
            let d = section.data
            guard let r = PaywallPhoneFrame.resolve(frame: d?.imageFrame, widthPercent: d?.imageFrameWidth, color: d?.imageFrameColor, columnWidth: column) else {
                return "none"
            }
            return [r.width, r.bezel, r.outerRadius, r.screenRadius, r.pillWidth, r.pillHeight, r.color] as [Any]
        }
    }

    // MARK: resolve_animated_image

    /// An animated_image strip's direction, speed, tile length and loop offset, through the REAL
    /// `ContentBlock` decode and the real marquee functions.
    private func runAnimatedImage(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_animated_image needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let v = c.foundation as? [String: Any],
                  let fc = v["field_config"] as? [String: Any],
                  let natural = v["natural_size"] as? [NSNumber], let blockSize = v["block_size"] as? [NSNumber],
                  let data = try? JSONSerialization.data(withJSONObject: ["id": "anim", "type": "animated_image", "field_config": fc]),
                  let block = try? JSONDecoder().decode(ContentBlock.self, from: data) else {
                XCTFail("[\(f.id)] a case did not decode")
                return NSNull()
            }
            let cfg = block.field_config?.mapValues { $0.value }
            let d = AnimatedImageMarquee.direction(cfg?["scroll_direction"])
            let s = AnimatedImageMarquee.speed(cfg?["scroll_speed"])
            let tile = AnimatedImageMarquee.tileLength(
                direction: d,
                naturalSize: CGSize(width: natural[0].doubleValue, height: natural[1].doubleValue),
                blockSize: CGSize(width: blockSize[0].doubleValue, height: blockSize[1].doubleValue)
            )
            let off = AnimatedImageMarquee.offset(direction: d, speed: s, tileLength: tile, elapsed: (v["elapsed_seconds"] as? NSNumber)?.doubleValue ?? 0)
            return [d, s, (tile * 1000).rounded() / 1000, off] as [Any]
        }
    }

    // MARK: bottom_zone_overflows

    /**
     Whether a pinned bottom zone is too tall to stay pinned, through the REAL
     `PaywallBottomZone.overflows`. Values are `[pinnedPx, viewportPx]`.
     */
    private func runBottomZoneOverflows(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] bottom_zone_overflows needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let pair = c.objectValue?["value"]?.arrayValue, pair.count == 2,
                  let pinned = pair[0].doubleValue, let viewport = pair[1].doubleValue else {
                XCTFail("[\(f.id)] a case is not [pinnedPx, viewportPx]")
                return NSNull()
            }
            return PaywallBottomZone.overflows(pinned: pinned, viewport: viewport)
        }
    }

    // MARK: resolve_list_marker_ink

    /// A list marker's colour and strength, through the REAL `ListMarkerInk.resolve`.
    private func runListMarkerInk(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_list_marker_ink needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let o = c.objectValue
            let m = ListMarkerInk.resolve(style: o?["style"]?.stringValue, textColor: o?["text_color"]?.stringValue,
                                          checkColor: o?["check_color"]?.stringValue)
            return ["color": m.color.map { $0 as Any } ?? NSNull(), "alpha": m.alpha] as [String: Any]
        }
    }

    // MARK: resolve_testimonial_card

    /// An unstyled testimonial card's fill and stroke, through the REAL `PaywallTextDefaults.testimonialCard`.
    private func runTestimonialCard(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_testimonial_card needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let t = PaywallTextDefaults.testimonialCard(on: c.objectValue?["value"]?.stringValue)
            return ["fill": t.fill, "fill_alpha": t.fillAlpha, "border": t.border, "border_alpha": t.borderAlpha] as [String: Any]
        }
    }

    // MARK: split_plan_price / resolve_plan_offer_colours

    /// How a plan row splits its price, through the REAL `PlanPriceLines.split`.
    private func runSplitPlanPrice(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] split_plan_price needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let l = PlanPriceLines.split(c.objectValue?["value"]?.stringValue)
            return ["primary": l.primary, "secondary": l.secondary.map { $0 as Any } ?? NSNull()] as [String: Any]
        }
    }

    /// The trial / savings line colours, through the REAL `PlanOfferColours.resolve`.
    private func runPlanOfferColours(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_plan_offer_colours needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let o = c.objectValue
            let r = PlanOfferColours.resolve(trialTextColor: o?["trial_text_color"]?.stringValue,
                                             savingsTextColor: o?["savings_text_color"]?.stringValue,
                                             accent: o?["accent"]?.stringValue ?? "",
                                             tile: o?["tile"]?.stringValue, page: o?["page"]?.stringValue)
            return ["trial": r.trial, "savings": r.savings] as [String: Any]
        }
    }

    // MARK: resolve_plan_card_tile

    /// A plan card's selected / unselected fills, through the REAL `PlanCardTile.fills` (`PlanCard.selectedTint`).
    private func runPlanCardTile(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_plan_card_tile needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let o = c.objectValue
            let r = PlanCardTile.fills(selectedBg: o?["selected_bg_color"]?.stringValue, unselectedBg: o?["unselected_bg_color"]?.stringValue,
                                       accent: o?["accent"]?.stringValue, page: o?["page"]?.stringValue)
            return ["selected": r.selected, "unselected": r.unselected] as [String: Any]
        }
    }

    // MARK: resolve_unstyled_secondary_ink

    /// The unstyled secondary ink by tone, through the REAL `UnstyledSecondaryInk.resolve`.
    private func runUnstyledSecondaryInk(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_unstyled_secondary_ink needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let r = UnstyledSecondaryInk.resolve(onDark: c.objectValue?["on_dark"]?.boolValue ?? false)
            return ["color": r.hex, "alpha": r.alpha] as [String: Any]
        }
    }

    // MARK: resolve_icon_grid_icon

    /// What an icon-grid item's icon is, through the REAL `IconGridIcon.kind`.
    private func runIconGridIcon(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_icon_grid_icon needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            IconGridIcon.kind(c.objectValue?["value"]?.stringValue).map { $0 as Any } ?? NSNull()
        }
    }

    // MARK: resolve_paywall_restore_link

    /// Whether a legal markdown link is the restore action, through the REAL `PaywallRestoreLink.isRestore`.
    private func runPaywallRestoreLink(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_paywall_restore_link needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in PaywallRestoreLink.isRestore(c.objectValue?["value"]?.stringValue) }
    }

    // MARK: paywall_scroll_cue

    /// Whether the overflow scroll cue is drawn, through the REAL `PaywallScrollCue.visible`.
    private func runPaywallScrollCue(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] scroll_cue_visible needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            PaywallScrollCue.visible(remainingBelow: c.objectValue?["value"]?.doubleValue ?? 0)
        }
    }

    // MARK: bottom_zone_degrade

    /**
     Which sections the pinned zone keeps at each degrade level, and how a level rises, through the
     REAL `PaywallBottomZone.pinnedIndices` and `nextLevel`.
     */
    private func runBottomZoneDegrade(_ f: Fixture, _ h: Harness) {
        guard let pinned = f.action.raw["pinned"]?.arrayValue, let levels = f.action.raw["levels"]?.arrayValue else {
            XCTFail("[\(f.id)] bottom_zone_degrade needs action.pinned and action.levels")
            return
        }
        h.state["pinned"] = pinned.map { c -> Any in
            let o = c.objectValue ?? [:]
            let types = (o["types"]?.arrayValue ?? []).map { $0.stringValue ?? "" }
            let zones = (o["zones"]?.arrayValue ?? []).map { $0.stringValue }
            let level = (o["level"]?.foundation as? NSNumber)?.intValue ?? 0
            return PaywallBottomZone.pinnedIndices(types: types, zones: zones, level: level)
        }
        h.state["levels"] = levels.map { c -> Any in
            let o = c.objectValue ?? [:]
            let level = (o["level"]?.foundation as? NSNumber)?.intValue ?? 0
            let pair = o["value"]?.arrayValue ?? []
            return PaywallBottomZone.nextLevel(level, pinned: pair.first?.doubleValue ?? 0, viewport: pair.last?.doubleValue ?? 0)
        }
    }

    // MARK: paywall_default_text_colour

    /**
     The colour a paywall gives text nobody authored, through the REAL
     `PaywallTextDefaults.readableHex`.
     */
    private func runDefaultTextColour(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_default_text_colour needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let bg = c.objectValue?["value"]?.stringValue
            return PaywallTextDefaults.readableHex(on: bg)
        }
    }

    // MARK: paywall_page_ink_on_gradient

    /**
     The flat colour a painted paywall page is read as and the default ink on it, through the REAL `PaywallConfig`
     decode of `layout.background`, `PaywallPageInk.paleGradientHex` (what `PaywallRenderer.pageBackgroundHex` returns
     for a gradient; an image or video page is nil there too) and `PaywallTextDefaults.readableHex`.
     */
    private func runPaywallPageInk(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_paywall_page_ink needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let bg = c.objectValue?["background"]?.foundation as? [String: Any] ?? [:]
            let doc: [String: Any] = ["id": "fx", "layout": ["type": "stack", "background": bg, "sections": [] as [Any]]]
            guard let data = try? JSONSerialization.data(withJSONObject: doc),
                  let config = try? JSONDecoder().decode(PaywallConfig.self, from: data) else {
                XCTFail("[\(f.id)] the paywall did not decode")
                return "decode-failed"
            }
            let page = PaywallPageInk.paleGradientHex(config.background ?? config.layout?.background)
            return "\(page ?? "-")|\(PaywallTextDefaults.readableHex(on: page))"
        }
    }

    // MARK: surface_column

    /**
     The content column and the step inset at each available width, through the REAL
     `SurfaceColumn` and `BlockFullBleed.stepHorizontalInset` — the inset is taken of the COLUMN,
     which is what the onboarding layout hands it. Rounded to 4 places so a binary fraction
     (393 × 0.08) compares with its decimal spelling.
     */
    private func runSurfaceColumn(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_surface_column needs action.cases")
            return
        }
        func r(_ x: Double) -> Double { (x * 10_000).rounded() / 10_000 }
        h.state["results"] = cases.map { c -> Any in
            let available = CGFloat((c.objectValue?["value"]?.foundation as? NSNumber)?.doubleValue ?? 0)
            let column = SurfaceColumn.width(available: available)
            return [
                "column": r(Double(column)),
                "gutter": r(Double(SurfaceColumn.gutter(available: available))),
                "step_inset": r(BlockFullBleed.stepHorizontalInset(screenWidth: Double(column))),
            ] as [String: Any]
        }
    }

    // MARK: surface_layout

    /**
     Column or split, and the three partitions, through the REAL `SurfaceLayout`. Onboarding cases are
     zoned exactly as `ThreeZoneStepLayout.partitionBlocks` zones them (by decoding real blocks);
     paywall cases mark as pinned what the renderer pins (`cta`, `sticky_footer`, `zone: bottom`).
     */
    private func runSurfaceLayout(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_surface_layout needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let v = c.objectValue?["value"]?.foundation as? [String: Any], let kind = v["kind"] as? String else {
                XCTFail("[\(f.id)] a case has no kind"); return NSNull()
            }
            switch kind {
            case "mode":
                let w = CGFloat((v["width"] as? NSNumber)?.doubleValue ?? 0)
                let hgt = CGFloat((v["height"] as? NSNumber)?.doubleValue ?? 0)
                let mode = SurfaceLayout.mode(width: w, height: hgt, regular: (v["regular"] as? Bool) ?? false)
                let split = SurfaceLayout.containerWidth(available: w, splits: mode == .split)
                return [
                    "mode": mode.rawValue,
                    "column_container": Double(SurfaceLayout.containerWidth(available: w, splits: false)),
                    "split_container": Double(split),
                    "pane": Double(mode == .split ? split / 2 : split),
                ] as [String: Any]
            case "onboarding":
                let raw = (v["blocks"] as? [[String: Any]]) ?? []
                let blocks: [ContentBlock] = raw.enumerated().compactMap { i, b in
                    var b = b; b["id"] = "b\(i)"
                    guard let data = try? JSONSerialization.data(withJSONObject: b) else { return nil }
                    return try? JSONDecoder().decode(ContentBlock.self, from: data)
                }
                XCTAssertEqual(blocks.count, raw.count, "[\(f.id)] every block decodes")
                let (top, center, _) = ThreeZoneStepLayout.partitionBlocks(blocks)
                let r = SurfaceLayout.onboardingSplit(topTypes: top.map(\.type.rawValue), centerTypes: center.map(\.type.rawValue))
                return ["hero": r.hero, "splits": r.splits] as [String: Any]
            case "paywall":
                let sections = (v["sections"] as? [[String: Any]]) ?? []
                let types = sections.map { ($0["type"] as? String) ?? "" }
                let pinned = sections.map { s -> Bool in
                    let t = (s["type"] as? String) ?? ""
                    return t == "cta" || t == "sticky_footer" || (s["zone"] as? String) == "bottom"
                }
                let r = SurfaceLayout.paywallSplit(types: types, pinned: pinned)
                return ["pitch": r.pitch, "splits": r.splits] as [String: Any]
            case "message":
                return ["splits": SurfaceLayout.messageSplits(
                    type: (v["message_type"] as? String) ?? "",
                    hasHero: (v["hero"] as? Bool) ?? false,
                    hasCopy: (v["copy"] as? Bool) ?? false
                )] as [String: Any]
            default:
                XCTFail("[\(f.id)] unknown case kind \(kind)"); return NSNull()
            }
        }
    }

    // MARK: paywall_header_close_inset

    /**
     The header's reserved footprint, through the REAL `PaywallHeaderInset.resolve`.

     A `null` case means no `dismiss` object at all, which is the common authored shape and the one
     that must still reserve: absent means dismissable.
     */
    /// the page gradient's ends, through the REAL `PaywallRenderer.pageGradientPoints`.
    private func runPageGradient(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_page_gradient needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let angle = (c.objectValue?["angle"]?.foundation as? NSNumber)?.doubleValue ?? 180
            let p = PaywallRenderer.pageGradientPoints(angle: angle)
            return [p.start.x, p.start.y, p.end.x, p.end.y].map { (Double($0) * 1000).rounded() / 1000 + 0 }
        }
    }

    /// the plan card badge placement and the image bleed, through the REAL section decode and resolvers.
    private func runPaywallRebuildLooks(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_paywall_rebuild_looks needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let v = c.objectValue?["value"]?.foundation as? [String: Any] ?? [:]
            if let img = v["image"] as? [String: Any] {
                let doc: [String: Any] = ["id": "fx", "layout": ["type": "stack", "sections": [["type": "image", "config": img]]]]
                guard let data = try? JSONSerialization.data(withJSONObject: doc),
                      let config = try? JSONDecoder().decode(PaywallConfig.self, from: data),
                      let d = config.sections.first?.data else {
                    XCTFail("[\(f.id)] the image section did not decode")
                    return NSNull()
                }
                let pad = (v["layout_padding"] as? NSNumber)?.doubleValue ?? 20
                let r = PaywallImageBleed.resolve(bleed: d.bleed, fadeBottom: d.fadeBottom, cornerRadius: d.cornerRadius.map(Double.init), layoutPadding: pad)
                func n(_ x: Double) -> String { x == x.rounded() ? String(Int(x)) : String(x) }
                return "image:\(n(r.outdent))|\(n(r.cornerRadius))|\(r.fade)"
            }
            return "badge:\(PaywallPlanBadge.cardPosition(v["badge_position"] as? String))"
        }
    }

    /// whether the body reserves room for the close control, through the REAL dismiss decode and rule.
    /// `text_decoration` through the REAL text style decoder and the REAL resolver.
    private func runTextDecoration(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_text_decoration needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let raw: Any = c.objectValue?["value"]?.foundation ?? NSNull()
            do {
                let data = try JSONSerialization.data(withJSONObject: ["font_size": 20, "text_decoration": raw])
                let style = try JSONDecoder().decode(TextStyleConfig.self, from: data)
                guard let look = AuthoredTextDecoration.resolve(style.text_decoration) else { return "-" }
                return [look.underline ? "underline" : "", look.strike ? "strike" : ""].filter { !$0.isEmpty }.joined(separator: "+")
            } catch {
                XCTFail("[\(f.id)] a case did not decode: \(error)")
                return NSNull()
            }
        }
    }

    /// The plan cards' border widths, through the REAL section decoder and the REAL resolver.
    private func runPlanBorderWidth(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_plan_border_width needs action.cases")
            return
        }
        func fmt(_ v: CGFloat) -> String { Double(v) == Double(v).rounded() ? String(Int(v)) : String(Double(v)) }
        h.state["results"] = cases.map { c -> Any in
            let value = c.objectValue?["value"]?.foundation as? [String: Any] ?? [:]
            do {
                let data = try JSONSerialization.data(withJSONObject: ["id": "p", "type": "plans", "config": value])
                let section = try JSONDecoder().decode(PaywallSection.self, from: data)
                let style = PlanCardStyle(from: section.data)
                return "\(fmt(PlanBorderWidth.width(style, selected: true)))/\(fmt(PlanBorderWidth.width(style, selected: false)))"
            } catch {
                XCTFail("[\(f.id)] a case did not decode: \(error)")
                return NSNull()
            }
        }
    }

    /// The close control's place and box through the REAL decoder and resolver, as `dismiss` and as `dismiss.back`.
    private func runCloseGeometry(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_close_geometry needs action.cases")
            return
        }
        func fmt(_ v: CGFloat) -> String { Double(v) == Double(v).rounded() ? String(Int(v)) : String(Double(v)) }
        func text(_ g: PaywallCloseGeometry) -> String { "\(fmt(g.top))/\(fmt(g.side))/\(fmt(g.box))\(g.authored ? "|set" : "")" }
        h.state["results"] = cases.map { c -> Any in
            guard let value = c.objectValue?["value"]?.foundation as? [String: Any] else { return text(PaywallCloseGeometry.of(nil)) }
            do {
                let data = try JSONSerialization.data(withJSONObject: ["dismiss": value.merging(["back": value]) { a, _ in a }, "id": "p", "name": "p"])
                let config = try JSONDecoder().decode(PaywallConfig.self, from: data)
                let own = text(PaywallCloseGeometry.of(config.dismiss))
                let back = try XCTUnwrap(config.dismiss?.back)
                XCTAssertEqual(text(PaywallCloseGeometry.of(back)), own, "[\(f.id)] Back reads the same keys")
                return own
            } catch {
                XCTFail("[\(f.id)] a case did not decode: \(error)")
                return NSNull()
            }
        }
    }

    private func runCloseFirstSection(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_close_first_section needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let v = c.objectValue?["value"]?.foundation as? [String: Any] ?? [:]
            var dismiss: PaywallDismiss? = nil
            if let d = v["dismiss"] as? [String: Any] {
                guard let data = try? JSONSerialization.data(withJSONObject: d),
                      let decoded = try? JSONDecoder().decode(PaywallDismiss.self, from: data) else {
                    XCTFail("[\(f.id)] a dismiss case did not decode")
                    return NSNull()
                }
                dismiss = decoded
            }
            return PaywallHeaderInset.reservesTopForFirstSection(dismiss, firstSectionType: v["first"] as? String)
        }
    }

    /// A spacer's `spacer_height ?? height ?? 24` and a testimonial's element text style ?? content-tab
    /// style, through the REAL section decode and the REAL resolvers (`PaywallSpacerHeight`, `PaywallTestimonialStyle`).
    private func runPaywallSectionKeyFallbacks(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_paywall_section_key_fallbacks needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let o = c.objectValue
            let read = o?["read"]?.foundation as? String ?? ""
            let dataDict = (o?["data"]?.foundation as? [String: Any]) ?? [:]
            guard let dataJson = try? JSONSerialization.data(withJSONObject: dataDict),
                  let data = try? JSONDecoder().decode(PaywallSectionData.self, from: dataJson) else {
                XCTFail("[\(f.id)] a section data case did not decode")
                return NSNull()
            }
            var element: TextStyleConfig? = nil
            if let es = o?["element_text_style"]?.foundation as? [String: Any],
               let esJson = try? JSONSerialization.data(withJSONObject: es) {
                element = try? JSONDecoder().decode(TextStyleConfig.self, from: esJson)
            }
            switch read {
            case "spacer_height": return Double(PaywallSpacerHeight.resolve(data))
            case "quote_font_size":
                return PaywallTestimonialStyle.quote(elementStyle: element, data: data)?.font_size.map { Double($0) } ?? NSNull()
            case "author_font_size":
                return PaywallTestimonialStyle.author(elementStyle: element, data: data)?.font_size.map { Double($0) } ?? NSNull()
            default:
                XCTFail("[\(f.id)] unknown read \(read)")
                return NSNull()
            }
        }
    }

    /// The CTA button's element style (`elements.button`, else `elements.button_text`), through the REAL
    /// `SectionStyleConfig` decode and the REAL accessor `CTAButton` reads (`SectionStyleConfig.ctaButton`).
    private func runPaywallCtaButtonElement(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_paywall_cta_button_element needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let elements = (c.objectValue?["elements"]?.foundation as? [String: Any]) ?? [:]
            guard let json = try? JSONSerialization.data(withJSONObject: ["elements": elements]),
                  let style = try? JSONDecoder().decode(SectionStyleConfig.self, from: json) else {
                XCTFail("[\(f.id)] a section style case did not decode")
                return NSNull()
            }
            guard let el = style.ctaButton else { return NSNull() }
            return [
                SharedFixtureTests.orNull(el.textStyle?.color),
                SharedFixtureTests.orNull(el.textStyle?.font_size),
                SharedFixtureTests.orNull(el.container?.border?.width),
            ] as [Any]
        }
    }

    private func runHeaderCloseInset(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_header_inset needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let raw = c.objectValue?["value"]
            let first = (c.objectValue?["first_section"]?.foundation as? Bool) ?? true
            if raw == nil || raw?.foundation is NSNull {
                return Double(PaywallHeaderInset.resolve(nil, isFirstSection: first))
            }
            guard let dict = raw?.foundation as? [String: Any],
                  JSONSerialization.isValidJSONObject(dict),
                  let data = try? JSONSerialization.data(withJSONObject: dict),
                  let dismiss = try? JSONDecoder().decode(PaywallDismiss.self, from: data) else {
                XCTFail("[\(f.id)] a dismiss case did not decode")
                return NSNull()
            }
            return Double(PaywallHeaderInset.resolve(dismiss, isFirstSection: first))
        }
    }

    // MARK: resolve_shadow

    /**
     The four values a shadow draws with, through the REAL `StyleEngine.resolveShadow`.

     `[colorArgbHex, radius, dx, dy]`, or null when the shadow does not draw at all.
     */
    private func runResolveShadow(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_shadow needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            // `.foundation`, NOT `.host`: the latter converts to the SDK's HostJSON, and handing
            // that to JSONSerialization raises an Obj-C exception that `try?` cannot catch — the
            // whole test binary died rather than failing one fixture. Decoding is used instead of a
            // memberwise init because `ShadowStyleConfig`'s is internal to the SDK module.
            guard let raw = c.objectValue?["value"]?.foundation as? [String: Any],
                  JSONSerialization.isValidJSONObject(raw),
                  let data = try? JSONSerialization.data(withJSONObject: raw),
                  let cfg = try? JSONDecoder().decode(ShadowStyleConfig.self, from: data) else {
                XCTFail("[\(f.id)] resolve_shadow case did not decode")
                return NSNull()
            }
            guard let r = StyleEngine.resolveShadow(cfg) else { return NSNull() }
            return [r.colorArgb, r.radius, r.dx, r.dy] as [Any]
        }
    }

    // MARK: unfold_blockquotes

    /**
     A blockquote becomes the italic syntax both parsers already render.

     Drives the REAL `normaliseMarkdown` the rich_text renderer calls, so the two platforms are
     held to one answer for a chevron that used to reach the screen verbatim.
     */
    private func runUnfoldBlockquotes(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] unfold_blockquotes needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let value = c.objectValue?["value"]?.stringValue else {
                XCTFail("[\(f.id)] unfold_blockquotes case without a string value")
                return NSNull()
            }
            return ContentBlockRendererView.normaliseMarkdown(value)
        }
    }

    // MARK: parse_colour

    private func runParseColour(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] parse_colour needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            guard let value = c.objectValue?["value"]?.stringValue else {
                XCTFail("[\(f.id)] parse_colour case without a string value")
                return NSNull()
            }
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            // `getRed` returns false only for a colour outside a compatible colour space; every
            // value `Color(hex:)` can produce is sRGB or `.clear`, so a false here is a real defect
            // rather than a quirk to tolerate.
            guard UIColor(Color(hex: value)).getRed(&r, green: &g, blue: &b, alpha: &a) else {
                XCTFail("[\(f.id)] parse_colour: '\(value)' produced a colour with no sRGB components")
                return NSNull()
            }
            return [Int((r * 255).rounded()), Int((g * 255).rounded()),
                    Int((b * 255).rounded()), Int((a * 255).rounded())]
        }
    }
}

extension SharedFixtureTests {
    /// A paywall section container's uniform clip radius under the document's `render_revision`, through the REAL
    /// `PaywallConfig.decodeWithDarkVariant` (what RemoteConfigManager decodes with, `PaywallRenderRevision` applied
    /// inside it), `resolved(for:)`, the section's `style`, and `ElementStyleConfig.uniformCornerRadius` (what
    /// `applyContainerStyle` clips to).
    func runPaywallContainerRadius(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_paywall_container_radius needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let obj = c.objectValue ?? [:]
            let name = obj["name"]?.stringValue ?? "?"
            guard let doc = obj["doc"]?.foundation as? [String: Any],
                  let config = try? PaywallConfig.decodeWithDarkVariant(
                    doc, sanitize: { try JSONSerialization.data(withJSONObject: $0) }, decoder: JSONDecoder()) else {
                XCTFail("[\(f.id)] case \(name): the paywall did not decode")
                return NSNull()
            }
            let dark = (obj["dark"]?.foundation as? Bool) ?? false
            if dark && config.darkVariant == nil { XCTFail("[\(f.id)] case \(name): no dark variant was decoded") }
            let drawn = config.resolved(for: dark ? .dark : .light)
            guard let style = drawn.sections.first?.style else {
                XCTFail("[\(f.id)] case \(name): the first section has no style")
                return NSNull()
            }
            let container: ElementStyleConfig?
            if obj["target"]?.stringValue == "element" {
                container = obj["element"]?.stringValue.flatMap { style.elements?[$0]?.container }
            } else {
                container = style.container
            }
            guard let container else {
                XCTFail("[\(f.id)] case \(name): no container decoded")
                return NSNull()
            }
            return container.uniformCornerRadius
        }
    }

    // MARK: paywall_segmented_price_ink

    /**
     The colour of a `segmented_toggle`'s selected price line: the REAL `PaywallConfig` decode of the plans section's
     style, then the REAL `PaywallSegmentedPriceInk.hex` with the case's flat page colour.
     */
    func runPaywallSegmentedPriceInk(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_paywall_segmented_price_ink needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let obj = c.objectValue ?? [:]
            let page = obj["page"]?.stringValue
            var section: [String: Any] = ["id": "s", "type": "plans", "config": ["plan_display_style": "segmented_toggle"]]
            if let style = obj["style"]?.foundation { section["style"] = style }
            let doc: [String: Any] = ["id": "fx", "layout": ["type": "stack", "background": ["type": "color", "value": page ?? ""],
                                                             "sections": [section]]]
            guard let data = try? JSONSerialization.data(withJSONObject: doc),
                  let config = try? JSONDecoder().decode(PaywallConfig.self, from: data),
                  let decoded = config.sections.first else {
                XCTFail("[\(f.id)] the paywall did not decode")
                return "decode-failed"
            }
            return PaywallSegmentedPriceInk.hex(sectionStyle: decoded.style, pageBackgroundHex: page)
        }
    }

    // MARK: paywall_single_hero_border

    /// Which `single_hero` card draws the accent border: the REAL `PaywallSingleHero.heroIndex` and `heroBorderSelected`
    /// for the hero, `PlanCard`'s `isSelected` (`selectedPlanId == plan.id`) for the cards under "More options".
    func runPaywallSingleHeroBorder(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_paywall_single_hero_border needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let obj = c.objectValue ?? [:]
            let plans = (obj["plans"]?.arrayValue ?? []).map { ($0.objectValue?["id"]?.stringValue ?? "", $0.objectValue?["is_default"]?.boolValue == true) }
            let selected = obj["selected"]?.stringValue
            let hero = PaywallSingleHero.heroIndex(plans.map(\.1))
            let accent = plans.enumerated().filter { i, p in
                i == hero ? PaywallSingleHero.heroBorderSelected(heroId: p.0, selectedId: selected) : selected == p.0
            }.map(\.element.0)
            return "hero=\(plans.indices.contains(hero) ? plans[hero].0 : "-") accent=\(accent.joined(separator: ","))"
        }
    }

    // MARK: paywall_single_hero_price_ink

    /// The hero card's price colour: the REAL `PaywallSingleHero.heroPriceHex` (the call the single_hero arm makes).
    func runPaywallSingleHeroPriceInk(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_paywall_single_hero_price_ink needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let o = c.objectValue ?? [:]
            return PaywallSingleHero.heroPriceHex(selected: o["selected"]?.boolValue == true, styleColor: o["style_color"]?.stringValue,
                                                  accentHex: "#6366F1", pageBackgroundHex: o["page"]?.stringValue)
        }
    }
}
