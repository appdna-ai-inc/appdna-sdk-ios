// SharedFixtureDrivers+Messages.swift
//
// iOS drivers for the in-app message fixture kinds. Dispatched from `SharedFixtureTests.drive`'s
// default branch. Every value asserted is produced by a REAL SDK symbol:
//
//   decode_message_cta   REAL: `MessageConfig` decoding (the same `JSONDecoder` decode the config and
//                        pending-message paths run) → `content.cta_action`, and `CTAAction.linkToOpen`,
//                        the link both tap handlers (`MessageManager`, `PendingMessageListener`) open.
//   decode_message_hero  REAL: `MessageConfig` decoding → `MessageContent.resolved(for:)` (what
//                        `MessageRenderer` hands the views) → `image_url`, the field ModalView /
//                        FullscreenView draw the hero from.
//   resolve_message_dismiss REAL: `MessageConfig` decoding → `MessageDismissPolicy(content:)`, the rule
//                        all four message views gate the ✕, `dismiss_text` and the backdrop tap on
//   decode_pending_delivery REAL: `PendingMessageListener.decodeDelivery(data:now:)`, the decode the
//                        listener runs on every delivery document (expiry filter, message decode,
//                        degraded fallback).
//
// © 2026 AppDNA AI, Inc.

import Foundation
import XCTest
@testable import AppDNASDK

extension SharedFixtureTests {

    /// Returns `true` when this file owns `fixture.action.kind` (and drove it).
    @MainActor
    func driveMessageFixtures(_ f: Fixture, _ h: Harness) async -> Bool {
        switch f.action.kind {
        case "decode_message_cta": runDecodeMessageCta(f, h)
        case "decode_message_hero": runDecodeMessageHero(f, h)
        // the design system's light/dark pairs (SharedFixtureDrivers+DarkPairs.swift).
        case "resolve_dark_pairs": runResolveDarkPairs(f, h)
        case "decode_pending_delivery": runDecodePendingDelivery(f, h)
        // The ids the journey in-app message listener follows (SharedFixtureDrivers+PendingFollow.swift).
        case "follow_pending_messages": runFollowPendingMessages(f, h)
        // A config-driven message triggered with no foreground scene (SharedFixtureDrivers+HoldConfigMessages.swift).
        case "hold_config_messages": await runHoldConfigMessages(f, h)
        case "callbacks_after_surface_closed": await runCallbacksAfterSurfaceClosed(f, h)
        case "resolve_message_dismiss": runResolveMessageDismiss(f, h)
        case "resolve_survey_dismiss_lock": runResolveSurveyDismissLock(f, h)
        // a flow's and a paywall's dark appearance (SharedFixtureDrivers+DarkVariant.swift).
        case "resolve_dark_variant": runResolveDarkVariant(f, h)
        case "resolve_dark_page": runResolveDarkPage(f, h)
        case "resolve_promo_field": runResolvePromoField(f, h)
        case "resolve_design_system_layout": runResolveDesignSystemLayout(f, h)
        // Paywall image alt text (driver in SharedFixtureDrivers+PaywallImageAlt.swift).
        case "resolve_paywall_image_alt": runPaywallImageAlt(f, h)
        // A paywall image section's image_fit (driver in SharedFixtureDrivers+PaywallImageAlt.swift).
        case "resolve_paywall_image_fit": runPaywallImageFit(f, h)
        // an unauthored paywall CTA label weight (SharedFixtureDrivers+PaywallCtaWeight.swift).
        case "resolve_paywall_cta_label_weight": runPaywallCtaLabelWeight(f, h)
        // The trial badge and plan accent colours (driver in SharedFixtureDrivers+PaywallImageAlt.swift).
        case "resolve_paywall_trial_badge_color": runPaywallTrialBadgeColor(f, h)
        // A plan badge's solid or gradient fill (driver in SharedFixtureDrivers+PaywallImageAlt.swift).
        case "resolve_paywall_badge_fill": runPaywallBadgeFill(f, h)
        // whether and where a plan layout draws a plan's badge (SharedFixtureDrivers+PaywallImageAlt.swift).
        case "resolve_paywall_plan_badge": runPaywallPlanBadge(f, h)
        case "resolve_paywall_comparison_table_style": runPaywallComparisonTableStyle(f, h)
        // What a failed paywall purchase shows, by error type (driver in SharedFixtureDrivers+PaywallImageAlt.swift).
        case "resolve_post_purchase_failure": runPostPurchaseFailure(f, h)
        // no on_success: close only while still presented (driver in SharedFixtureDrivers+PaywallImageAlt.swift).
        case "resolve_post_purchase_success_absent": runPostPurchaseSuccessAbsent(f, h)
        // A paywall media section's playback and a message's animation / video hero (SharedFixtureDrivers+MediaHero.swift).
        case "resolve_paywall_media_section": runPaywallMediaSection(f, h)
        case "resolve_message_hero_media": runMessageHeroMedia(f, h)
        case "resolve_onboarding_image_alt": runOnboardingImageAlt(f, h)
        case "resolve_screen_image_alt": runScreenImageAlt(f, h)
        // A screen's default ink (driver in SharedFixtureDrivers+PaywallImageAlt.swift).
        case "resolve_screen_surface_ink": runScreenSurfaceInk(f, h)
        // A served screen / flow document through the REAL ScreenManager loader (SharedFixtureDrivers+ServedScreens.swift).
        case "load_served_screen": runLoadServedScreen(f, h)
        case "resolve_option_label_markdown": runOptionLabelMarkdown(f, h)
        case "resolve_date_wheel": runDateWheel(f, h)
        case "resolve_step_block_gap": runStepBlockGap(f, h)
        case "resolve_line_height_pitch": runLineHeightPitch(f, h)
        case "resolve_paywall_spacer_spacing": runPaywallSpacerSpacing(f, h)
        case "resolve_paywall_restore_font_size": runPaywallRestoreFontSize(f, h)
        case "resolve_paywall_section_box": runPaywallSectionBox(f, h)
        case "resolve_paywall_text_pitch": runPaywallTextPitch(f, h)
        case "resolve_progress_bar_inset": runProgressBarInset(f, h)
        case "resolve_block_margin_placement": runBlockMarginPlacement(f, h)
        case "resolve_image_block_box": runImageBlockBox(f, h)
        case "resolve_image_max_height_box": runImageMaxHeightBox(f, h)
        case "resolve_paywall_check_weight": runPaywallCheckWeight(f, h)
        case "resolve_laurel_size": runLaurelSize(f, h)
        case "resolve_paywall_carousel": runPaywallCarousel(f, h)
        case "resolve_paywall_carousel_rest": runPaywallCarouselRest(f, h)
        case "resolve_paywall_plan_row_alignment": runPlanRowAlignment(f, h)
        case "resolve_paywall_timeline_pitch": runTimelinePitch(f, h)
        case "resolve_paywall_grab_handle": runGrabHandle(f, h)
        // A sheet / card paywall's sheet fill (SharedFixtureDrivers+PaywallSheetFill.swift).
        case "resolve_paywall_sheet_fill": runPaywallSheetFill(f, h)
        // A vertical number wheel's authored drum and row pitch (SharedFixtureDrivers+NumberWheelRows.swift).
        case "resolve_number_wheel_rows": runNumberWheelRows(f, h)
        case "resolve_container_children": runContainerChildren(f, h)
        case "resolve_rating_answer": runRatingAnswer(f, h)
        case "resolve_loading_variant": runLoadingVariant(f, h)
        case "resolve_loading_spinner_colour": runLoadingVariant(f, h, spinner: true)
        case "resolve_custom_view_fallback": runCustomViewFallback(f, h)
        case "resolve_warning_banner_ink": runWarningBannerInk(f, h)
        case "resolve_button_label_ink": runButtonLabelInk(f, h)
        case "resolve_button_label_weight": runButtonLabelWeight(f, h)
        case "resolve_form_field_label_weight": runFormFieldLabelWeight(f, h)
        case "resolve_step_horizontal_inset": runStepHorizontalInset(f, h)
        case "resolve_image_loading_look": runImageLoadingLook(f, h)
        case "resolve_row_fill": runRowFill(f, h)
        case "resolve_row_child_width": runRowChildWidth(f, h)
        case "resolve_dropdown_field_ink": runDropdownFieldInk(f, h)
        case "resolve_summary_tile_fit": runSummaryTileFit(f, h)
        case "resolve_gallery_title_ink": runGalleryTitleInk(f, h)
        case "build_push_token_body": runPushTokenBody(f, h)
        case "resolve_block_container_style": runBlockContainerStyle(f, h)
        // Where a top-level badge lands across its column (SharedFixtureDrivers+BadgePlacement.swift).
        case "measure_badge_placement": await runBadgePlacement(f, h)
        // A single-line text input's border, error over focus over resting (SharedFixtureDrivers+TextInputBorder.swift).
        case "resolve_text_input_border": runTextInputBorder(f, h)
        // A block's size, a bare number included (SharedFixtureDrivers+ElementSize.swift).
        case "resolve_element_size": runElementSize(f, h)
        // A row's percentage children (SharedFixtureDrivers+RowPercent.swift).
        case "resolve_row_percent_widths": runRowPercentWidths(f, h)
        // Keys whose type depends on the element they sit on (SharedFixtureDrivers+SharedTypeKeys.swift).
        case "decode_shared_type_keys": runSharedTypeKeys(f, h)
        // Live validation through the host (SharedFixtureDrivers+RemoteValidation.swift).
        case "remote_validation_script": runRemoteValidationScript(f, h)
        case "decode_validation_result": runDecodeValidationResult(f, h)
        // A segmented answer's line limit (SharedFixtureDrivers+SegmentedLabel.swift).
        case "resolve_segmented_label": runSegmentedLabel(f, h)
        // The record-mode placement matrix (SharedFixtureDrivers+BlockPlacement.swift).
        case "measure_block_placement": await runBlockPlacement(f, h)
        // A block_style margin of either sign (SharedFixtureDrivers+BlockMargin.swift).
        case "measure_block_margin": await runBlockMargin(f, h)
        // Every tracked event (SDK and host) → message / survey triggers (SharedFixtureDrivers+Triggers.swift).
        case "dispatch_triggers": runDispatchTriggers(f, h)
        default: return false
        }
        return true
    }

    // MARK: decode_message_cta

    /**
     A whole message is decoded, not a bare `CTAAction`: a CTA the decoder cannot read used to fail the
     ENCLOSING `MessageContent` (a bare-string `cta_action` dropped the message), and only decoding the
     message shows that.
     */
    private func runDecodeMessageCta(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] decode_message_cta needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let obj = c.objectValue ?? [:]
            let name = obj["name"]?.stringValue ?? "?"
            var content: [String: Any] = ["title": "t", "cta_text": "Open"]
            if let raw = obj["cta_action"] { content["cta_action"] = raw.foundation }
            let message: [String: Any] = ["name": name, "message_type": "modal", "content": content]
            guard let data = try? JSONSerialization.data(withJSONObject: message) else {
                XCTFail("[\(f.id)] case \(name): not serialisable")
                return NSNull()
            }
            let decoded: MessageConfig
            do {
                decoded = try JSONDecoder().decode(MessageConfig.self, from: data)
            } catch {
                XCTFail("[\(f.id)] case \(name): the message did not decode: \(error)")
                return NSNull()
            }
            guard let cta = decoded.content?.cta_action else { return NSNull() }
            return [
                // A missing type is reported as the tap handlers' analytics report it.
                "type": cta.type?.rawValue ?? "dismiss",
                "url": SharedFixtureTests.orNull(cta.url),
                "opens": SharedFixtureTests.orNull(cta.linkToOpen),
            ] as [String: Any]
        }
    }

    // MARK: decode_message_hero

    private func runDecodeMessageHero(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] decode_message_hero needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let obj = c.objectValue ?? [:]
            let name = obj["name"]?.stringValue ?? "?"
            guard let content = obj["content"]?.foundation as? [String: Any] else {
                XCTFail("[\(f.id)] case \(name): needs content")
                return NSNull()
            }
            let message: [String: Any] = ["name": name, "message_type": "modal", "content": content]
            guard let data = try? JSONSerialization.data(withJSONObject: message),
                  let decoded = try? JSONDecoder().decode(MessageConfig.self, from: data),
                  let decodedContent = decoded.content else {
                XCTFail("[\(f.id)] case \(name): the message did not decode")
                return NSNull()
            }
            return [
                "light": SharedFixtureTests.orNull(decodedContent.resolved(for: .light).image_url),
                "dark": SharedFixtureTests.orNull(decodedContent.resolved(for: .dark).image_url),
            ] as [String: Any]
        }
    }

    // MARK: decode_pending_delivery

    private func runDecodePendingDelivery(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] decode_pending_delivery needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let obj = c.objectValue ?? [:]
            guard let doc = obj["document"]?.foundation as? [String: Any],
                  let nowMs = obj["now_ms"]?.doubleValue else {
                XCTFail("[\(f.id)] case needs document and now_ms")
                return NSNull()
            }
            guard let config = PendingMessageListener.decodeDelivery(
                data: doc, now: Date(timeIntervalSince1970: nowMs / 1000.0)
            ) else { return NSNull() }
            let content = config.content
            return [
                "message_type": SharedFixtureTests.orNull(config.message_type?.rawValue),
                "title": SharedFixtureTests.orNull(content?.title),
                "cta_type": SharedFixtureTests.orNull(content?.cta_action?.type?.rawValue),
                "cta_opens": SharedFixtureTests.orNull(content?.cta_action?.linkToOpen),
                "image_url": SharedFixtureTests.orNull(content?.image_url),
                "background_color": SharedFixtureTests.orNull(content?.background_color),
            ] as [String: Any]
        }
    }

    // MARK: resolve_message_dismiss

    private func runResolveMessageDismiss(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_message_dismiss needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let obj = c.objectValue ?? [:]
            let name = obj["name"]?.stringValue ?? "?"
            guard let content = obj["content"]?.foundation as? [String: Any],
                  let at = obj["at_seconds"]?.arrayValue?.compactMap(\.doubleValue) else {
                XCTFail("[\(f.id)] case \(name): needs content and at_seconds")
                return NSNull()
            }
            let message: [String: Any] = ["name": name, "message_type": "modal", "content": content]
            guard let data = try? JSONSerialization.data(withJSONObject: message),
                  let decoded = try? JSONDecoder().decode(MessageConfig.self, from: data) else {
                // A wrong-typed field must not lose the message: that is one of the cases.
                XCTFail("[\(f.id)] case \(name): the message did not decode")
                return NSNull()
            }
            let policy = MessageDismissPolicy(content: decoded.content)
            return [
                "dismissable": at.map { policy.userMayDismiss(afterSeconds: $0) },
                "unlock_after": policy.unlockAfterSeconds.map { $0 as Any } ?? NSNull(),
            ] as [String: Any]
        }
    }

    // MARK: resolve_survey_dismiss_lock

    /// Whether the OS may take a survey off the screen: the REAL `SurveyConfig` decode, then the REAL `SurveyDismissLock`,
    /// the rule `SurveyRenderer.makeController` sets `isModalInPresentation` from.
    private func runResolveSurveyDismissLock(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_survey_dismiss_lock needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let obj = c.objectValue ?? [:]
            let name = obj["name"]?.stringValue ?? "?"
            var survey: [String: Any] = ["id": name, "name": name, "survey_type": "custom",
                                         "questions": [["id": "q1", "type": "nps", "text": "?"]],
                                         "trigger_rules": ["event": "e", "frequency": "every_time"]]
            if let appearance = obj["appearance"]?.foundation { survey["appearance"] = appearance }
            guard let data = try? JSONSerialization.data(withJSONObject: survey),
                  let decoded = try? JSONDecoder().decode(SurveyConfig.self, from: data) else {
                XCTFail("[\(f.id)] case \(name): the survey did not decode")
                return NSNull()
            }
            let lock = SurveyDismissLock(dismissAllowed: decoded.appearance?.dismiss_allowed)
            if obj["submitted"]?.boolValue == true { lock.submitted() }
            return lock.locked
        }
    }
}
