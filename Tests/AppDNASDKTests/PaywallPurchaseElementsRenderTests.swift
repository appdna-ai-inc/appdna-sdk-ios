import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 THE PURCHASE ELEMENTS, RENDERED through the real `PaywallRenderer` in a key window (`HostedStep`) and OPERATED
 (activate = a VoiceOver double-tap, which runs the same action a touch does). Android has the same checks
 (`PaywallPurchaseElementsRenderTest`); the decodes are pinned by the shared fixtures `paywall_purchase_elements` and
 `paywall_plan_text_tokens`.

 A consent checkbox gates the CTA (a tap before ticking buys nothing, after ticking buys the selected plan); the CTA
 draws its second line; `{{plan.*}}` text names the selected plan and follows a plan tap; the icon-disc timeline draws
 its discs (pixels, hosted directly: a ScrollView's contents are invisible to this harness's accessibility reader, so
 the plans are pinned to the bottom zone and the timeline is hosted on its own). Each check carries its control.
 Synthetic content only.
*/
@MainActor
final class PaywallPurchaseElementsRenderTests: XCTestCase {

    private final class Calls { var bought: [String] = [] }

    private func button(_ h: HostedStep, _ match: (String) -> Bool) -> NSObject? {
        h.elements().first { match($0.accessibilityLabel ?? "") && $0.accessibilityTraits.contains(.button) }
            ?? h.elements().first { match($0.accessibilityLabel ?? "") }
    }
    private func press(_ h: HostedStep, _ match: (String) -> Bool) {
        _ = h.wait(HostedStep.lookupTimeout) { self.button(h, match) != nil }
        _ = button(h, match)?.accessibilityActivate()
        h.spin(0.4)
    }
    private func shown(_ h: HostedStep, _ text: String) -> Bool { h.labels().contains { $0.contains(text) } }

    private func paywall(cta: String) throws -> (HostedStep, Calls) {
        let json = """
        { "id": "pw_pe", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "p", "type": "plans", "zone": "bottom", "config": { "plans": [
              { "id": "y", "product_id": "app.synthetic.year", "label": "Annual", "price_display": "$59.99", "period": "year",
                "use_store_price": false, "is_default": true, "trial": { "duration_days": 14, "label": "14 days free" } },
              { "id": "m", "product_id": "app.synthetic.month", "label": "Monthly", "price_display": "$9.99", "period": "month",
                "use_store_price": false, "is_default": false } ] } },
            { "id": "c", "type": "cta", "config": { \(cta) } } ] },
          "cta": { "text": "Start trial", "style": { "bg_color": "#111111", "text_color": "#FFFFFF" } } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let calls = Calls()
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { plan, _ in calls.bought.append(plan.id) },
                                           onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        h.spin(0.8)
        _ = h.wait(HostedStep.lookupTimeout) { self.shown(h, "Start trial") }
        return (h, calls)
    }

    func testTheConsentCheckboxGatesTheCTAUntilItIsTicked() throws {
        let (h, calls) = try paywall(cta: #""consent_text": "I agree to the terms of renewal", "cta_subtitle": "Cancel anytime""#)
        defer { h.close() }
        press(h) { $0.contains("Start trial") }
        XCTAssertEqual(calls.bought, [], "a tap before ticking bought something")
        press(h) { $0 == "I agree to the terms of renewal" }
        press(h) { $0.contains("Start trial") }
        _ = h.wait(2) { !calls.bought.isEmpty }
        XCTAssertEqual(calls.bought, ["y"], "after ticking, the CTA buys the selected plan: \(h.labels())")
    }

    func testControlWithoutConsentTheCTABuysAtOnce() throws {
        let (h, calls) = try paywall(cta: #""cta_action": "purchase""#)
        defer { h.close() }
        XCTAssertFalse(shown(h, "I agree"))
        press(h) { $0.contains("Start trial") }
        _ = h.wait(2) { !calls.bought.isEmpty }
        XCTAssertEqual(calls.bought, ["y"])
    }

    func testTheCTADrawsItsSecondLineAndPlanTokensFollowTheSelection() throws {
        let (h, _) = try paywall(cta: #""cta_subtitle": "then {{plan.price}} per {{plan.period}}""#)
        defer { h.close() }
        XCTAssertTrue(shown(h, "then $59.99 per year"), "the default plan's subline: \(h.labels())")
        XCTAssertFalse(shown(h, "{{plan."), "a literal token was drawn")
        press(h) { $0.contains("Monthly") && !$0.contains("Start trial") }
        _ = h.wait(2) { self.shown(h, "then $9.99 per month") }
        XCTAssertTrue(shown(h, "then $9.99 per month"), "the subline follows the tap: \(h.labels())")
    }

    // MARK: - timeline

    private func orangePixels(_ view: some View) -> Int {
        let h = HostedStep(view.environment(\.colorScheme, .light).background(Color.white))
        defer { h.close() }
        h.spin(0.6)
        let img = SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.6, timeout: 6)
        guard let cg = img.cgImage else { return 0 }
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        guard let ctx = CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0 }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        var n = 0
        for i in stride(from: 0, to: buf.count, by: 4) where abs(Int(buf[i]) - 0xF9) < 12 && abs(Int(buf[i + 1]) - 0x73) < 12 && abs(Int(buf[i + 2]) - 0x16) < 12 { n += 1 }
        return n
    }

    private func timelineData(_ marker: String) throws -> PaywallSectionData {
        let json = """
        { \(marker) "items": [
            { "title": "Today", "subtitle": "Full access", "icon": "lock", "icon_bg_color": "#F97316" },
            { "title": "Day 12", "subtitle": "A reminder", "icon": "bell", "icon_bg_color": "#F97316" },
            { "title": "Day 14", "subtitle": "You are charged", "icon": "star", "icon_bg_color": "#F97316" } ] }
        """
        return try JSONDecoder().decode(PaywallSectionData.self, from: Data(json.utf8))
    }

    func testAnIconDiscTimelineDrawsItsDiscs() throws {
        let data = try timelineData(#""marker_style": "icon_disc", "disc_size": 40,"#)
        XCTAssertTrue(PaywallPurchaseElements.isIconDisc(data))
        let view = PaywallIconDiscTimeline(items: data.items ?? [], data: data, pageBackgroundHex: "#FFFFFF", text: { _, s in s })
        let h = HostedStep(view); defer { h.close() }
        h.spin(0.4)
        XCTAssertTrue(shown(h, "You are charged"), "\(h.labels())")
        // Three 40pt discs at the 2x-3x scale of the render are thousands of pixels of the authored fill.
        XCTAssertGreaterThan(orangePixels(view), 1000)
    }

    func testControlTheDotTimelineDrawsNoDisc() throws {
        let data = try timelineData("")
        XCTAssertFalse(PaywallPurchaseElements.isIconDisc(data))
        // The same items through the icon-disc view with no fill authored and no colour: nothing orange anywhere.
        let plain = try JSONDecoder().decode(PaywallSectionData.self, from: Data(#"{ "items": [ { "title": "Today" } ] }"#.utf8))
        XCTAssertEqual(orangePixels(PaywallIconDiscTimeline(items: plain.items ?? [], data: plain, pageBackgroundHex: "#FFFFFF", text: { _, s in s })), 0)
    }

    // MARK: - legal emphasis

    func testLegalTextDrawsItsBoldAndKeepsItsLink() {
        let text = "**Auto-renews.** See the [Terms](https://example.com/terms)"
        XCTAssertTrue(legalHasEmphasis(text))
        let a = legalMarkdownLinks(text, linkColor: .blue)
        XCTAssertEqual(String(a.characters), "Auto-renews. See the Terms", "the markers are not drawn")
        XCTAssertTrue(a.runs.contains { $0.link?.absoluteString == "https://example.com/terms" }, "the link is kept")
        XCTAssertTrue(a.runs.contains { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true }, "a bold run")
    }

    func testControlLegalTextWithALinkAloneKeepsTheLegalParser() {
        let text = "See the [Terms](terms) and 5 * 3"
        XCTAssertFalse(legalHasEmphasis(text))
        let a = legalMarkdownLinks(text)
        XCTAssertEqual(String(a.characters), "See the Terms and 5 * 3")
        XCTAssertTrue(a.runs.contains { $0.link?.absoluteString == "terms" })
    }

    // MARK: - : restore placement, footer row, trailing price

    private final class Restores { var count = 0 }

    private func paywall2(plans extra: String, cta: String, dismiss: String = "") throws -> (HostedStep, Restores) {
        let json = """
        { "id": "pw_r2", \(dismiss) "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "p", "type": "plans", "zone": "bottom", "config": { \(extra) "plans": [
              { "id": "w", "product_id": "app.synthetic.week", "label": "Weekly", "price_display": "$6.98", "period": "per week",
                "use_store_price": false, "is_default": false, "features": ["Offline mode"] },
              { "id": "y", "product_id": "app.synthetic.year", "label": "Annually", "price_display": "$0.60", "period": "per week",
                "use_store_price": false, "is_default": true, "badge": "SPECIAL OFFER", "features": ["Offline mode", "Extra themes"] } ] } },
            { "id": "c", "type": "cta", "config": { \(cta) } } ] },
          "cta": { "text": "Start trial", "style": { "bg_color": "#111111", "text_color": "#FFFFFF" } } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let restores = Restores()
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: { restores.count += 1 },
                                           onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        h.spin(0.8)
        _ = h.wait(HostedStep.lookupTimeout) { self.shown(h, "Start trial") }
        return (h, restores)
    }

    func testRestoreAtTheTopRightIsDrawnOnceAndRestores() throws {
        let (h, restores) = try paywall2(plans: "", cta: #""show_restore": true, "restore_text": "Restore", "restore_position": "top_right""#,
                                         dismiss: #""dismiss": { "allowed": true, "position": "top_right" },"#)
        defer { h.close() }
        _ = h.wait(3) { self.shown(h, "Restore") }
        XCTAssertEqual(h.labels().filter { $0 == "Restore" }.count, 1, "one Restore, in the corner: \(h.labels())")
        press(h) { $0 == "Restore" }
        _ = h.wait(2) { restores.count > 0 }
        XCTAssertEqual(restores.count, 1)
    }

    func testTheFooterRowHoldsTheNoteAndRestore() throws {
        let (h, restores) = try paywall2(plans: "", cta: #""show_restore": true, "restore_text": "Restore purchase", "restore_position": "footer_row", "footer_note_text": "Pay with a benefits card", "footer_note_icon": "check-circle""#)
        defer { h.close() }
        XCTAssertTrue(shown(h, "Pay with a benefits card"), "\(h.labels())")
        press(h) { $0 == "Restore purchase" }
        _ = h.wait(2) { restores.count > 0 }
        XCTAssertEqual(restores.count, 1)
    }

    func testATrailingStackedPriceDrawsItsPeriodAndControlInlineDoesToo() throws {
        let (h, _) = try paywall2(plans: #""price_layout": "trailing_stacked", "plan_display_style": "grouped_list","#, cta: #""cta_action": "purchase""#)
        defer { h.close() }
        XCTAssertTrue(shown(h, "per week"), "\(h.labels())")
        XCTAssertTrue(PaywallPurchaseElements.isTrailingStackedPrice("trailing-stacked"))
        XCTAssertFalse(PaywallPurchaseElements.isTrailingStackedPrice("headline_stacked"))
    }

    func testABottomBannerIsAPositionAndPlanBoundRowsFollowThePlan() {
        XCTAssertEqual(PaywallPlanBadge.cardPosition("bottom-banner"), "bottom_banner")
        let rows = PaywallPurchaseElements.planFeatureRows(features: ["Offline mode", "Extra themes"], items: nil, filter: "excluded", planFeatures: ["offline mode "])
        XCTAssertEqual(rows.features, [])
        XCTAssertEqual(rows.items?.map { $0.displayText ?? "" }, ["Extra themes"])
        XCTAssertEqual(rows.items?.first?.included, false)
        let control = PaywallPurchaseElements.planFeatureRows(features: ["A"], items: nil, filter: nil, planFeatures: ["B"])
        XCTAssertEqual(control.features, ["A"])
    }

    // MARK: - judging defects: header alignment, one text_link dismiss

    func testALeftHeaderTitleIsABlockAtTheLeftEdgeAndCentreIsUnchanged() {
        XCTAssertEqual(PaywallBlockAlignment.edge("left"), .leading)
        XCTAssertEqual(PaywallBlockAlignment.edge("Right"), .trailing)
        XCTAssertNil(PaywallBlockAlignment.edge("center"))
        XCTAssertNil(PaywallBlockAlignment.edge(nil))
    }

    func testTheTextLinkDismissIsDrawnOnceUnderTheCTA() throws {
        let withExtra = try JSONDecoder().decode(PaywallConfig.self, from: Data("""
        { "id": "p", "dismiss": { "allowed": true, "style": "text_link" }, "layout": { "type": "stack", "sections": [
          { "id": "c", "type": "cta", "config": { "extra_buttons": [ { "text": "NO THANKS", "action": "dismiss", "style": "text" } ] } } ] } }
        """.utf8))
        XCTAssertFalse(PaywallPurchaseElements.drawsTextLinkDismiss(style: withExtra.dismiss?.style, config: withExtra))
        let alone = try JSONDecoder().decode(PaywallConfig.self, from: Data("""
        { "id": "p", "dismiss": { "allowed": true, "style": "text_link", "text": "No thanks" }, "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
          { "id": "c", "type": "cta", "config": {} } ] }, "cta": { "text": "Start trial" } }
        """.utf8))
        XCTAssertTrue(PaywallPurchaseElements.drawsTextLinkDismiss(style: alone.dismiss?.style, config: alone))
        let h = HostedStep(PaywallRenderer(config: alone, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(0.8)
        _ = h.wait(HostedStep.lookupTimeout) { self.shown(h, "No thanks") }
        XCTAssertEqual(h.labels().filter { $0 == "No thanks" }.count, 1, "\(h.labels())")
    }

    // MARK: - re-judge fixes

    func testFeaturesHeadingChipsAndTheSegmentedPriceLineDecode() throws {
        let f = try JSONDecoder().decode(PaywallSectionData.self, from: Data(##"{ "title": " What's included ", "layout_type": "chips", "show_selected_price": false, "card_bg_color": "#2C3AA8", "body": "A body" }"##.utf8))
        XCTAssertEqual(PaywallPurchaseElements.featuresTitle(f), "What's included")
        XCTAssertTrue(PaywallPurchaseElements.isChipsLayout(f))
        XCTAssertEqual(f.showSelectedPrice, false)
        XCTAssertEqual(f.cardBgColor, "#2C3AA8")
        XCTAssertEqual(f.body, "A body")
        let control = try JSONDecoder().decode(PaywallSectionData.self, from: Data("{}".utf8))
        XCTAssertNil(PaywallPurchaseElements.featuresTitle(control))
        XCTAssertFalse(PaywallPurchaseElements.isChipsLayout(control))
    }

    func testFeatureChipsDrawEveryRowAndTheHeading() {
        let data = try? JSONDecoder().decode(PaywallSectionData.self, from: Data(##"{ "item_text_color": "#111111" }"##.utf8))
        let h = HostedStep(PaywallFeatureChips(title: "What's included", chips: ["First item", "Second item"], data: data,
                                               titleStyle: nil, pageBackgroundHex: "#FFFFFF"))
        defer { h.close() }
        h.spin(0.4)
        XCTAssertTrue(shown(h, "What's included"), "\(h.labels())")
        XCTAssertTrue(shown(h, "First item") && shown(h, "Second item"), "\(h.labels())")
    }

    // MARK: - segmented toggle colours

    private func identifierOf(_ o: NSObject) -> String? {
        let sel = NSSelectorFromString("accessibilityIdentifier")
        guard o.responds(to: sel) else { return nil }
        return o.perform(sel)?.takeUnretainedValue() as? String
    }

    func testAColouredSegmentedToggleIsTheCustomControlAndSelects() throws {
        let (h, _) = try paywall2(plans: ##""plan_display_style": "segmented_toggle", "selected_bg_color": "#00C853", "selected_text_color": "#FF00FF", "unselected_bg_color": "#F5F0EC","##,
                                  cta: #""cta_action": "purchase""#)
        defer { h.close() }
        _ = h.wait(HostedStep.lookupTimeout) { h.elements().contains { self.identifierOf($0) == "paywall.plans.segment" } }
        let segments = h.elements().filter { identifierOf($0) == "paywall.plans.segment" }
        XCTAssertEqual(segments.count, 2, "the custom control draws a segment per plan: \(h.labels())")
        XCTAssertTrue(segments.contains { $0.accessibilityTraits.contains(.selected) && ($0.accessibilityLabel ?? "").contains("Annually") })
        _ = segments.first { ($0.accessibilityLabel ?? "").contains("Weekly") }?.accessibilityActivate()
        h.spin(0.5)
        XCTAssertTrue(shown(h, "Weekly"), "\(h.labels())")
        let after = h.elements().filter { identifierOf($0) == "paywall.plans.segment" }
        XCTAssertTrue(after.contains { $0.accessibilityTraits.contains(.selected) && ($0.accessibilityLabel ?? "").contains("Weekly") },
                      "the tapped segment is selected")
        // Pixels as well as the tree: the authored pill (#00C853, a green nothing else on the page uses) is drawn, and the
        // native picker never draws it. (A dark grey pill was too close to the native picker's own text and antialiasing.)
        XCTAssertGreaterThan(pixels(in: h, r: 0x00, g: 0xC8, b: 0x53), 300, "the authored selected pill is drawn")
    }

    /// How many pixels of the hosted paywall are this colour (within a small tolerance).
    private func pixels(in h: HostedStep, r: Int, g: Int, b: Int) -> Int {
        let img = SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.6, timeout: 6)
        guard let cg = img.cgImage else { return 0 }
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        guard let ctx = CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0 }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        var n = 0
        for i in stride(from: 0, to: buf.count, by: 4)
        where abs(Int(buf[i]) - r) < 8 && abs(Int(buf[i + 1]) - g) < 8 && abs(Int(buf[i + 2]) - b) < 8 { n += 1 }
        return n
    }

    func testControlAnUncolouredSegmentedToggleKeepsTheNativePicker() throws {
        let (h, _) = try paywall2(plans: #""plan_display_style": "segmented_toggle","#, cta: #""cta_action": "purchase""#)
        defer { h.close() }
        h.spin(0.5)
        XCTAssertFalse(h.elements().contains { identifierOf($0) == "paywall.plans.segment" }, "no custom segments without the colour keys")
        XCTAssertLessThan(pixels(in: h, r: 0x00, g: 0xC8, b: 0x53), 20, "CONTROL: the native picker draws no authored pill colour")
        XCTAssertEqual(PaywallSegmentedLook.resolve(nil, accent: "#6366F1").custom, false)
    }

    /// `segmented_width: hug` sizes the coloured control to its names: its track (a blue nothing else uses) covers clearly
    /// fewer pixels than the same control at `fill`. The `fill` render is the control in the same test.
    func testAHuggingSegmentedToggleIsNarrowerThanAFillingOne() throws {
        func track(_ width: String) throws -> Int {
            let (h, _) = try paywall2(plans: ##""plan_display_style": "segmented_toggle", "selected_bg_color": "#00C853", "unselected_bg_color": "#2962FF", "segmented_width": "\##(width)","##,
                                      cta: #""cta_action": "purchase""#)
            defer { h.close() }
            _ = h.wait(HostedStep.lookupTimeout) { h.elements().contains { self.identifierOf($0) == "paywall.plans.segment" } }
            return pixels(in: h, r: 0x29, g: 0x62, b: 0xFF)
        }
        let fill = try track("fill"), hug = try track("hug")
        XCTAssertGreaterThan(fill, 300, "CONTROL: the harness sees the filling track")
        XCTAssertGreaterThan(hug, 100, "the hugging track is drawn")
        XCTAssertLessThan(Double(hug), Double(fill) * 0.8, "hug \(hug) px must be clearly narrower than fill \(fill) px")
    }

    // MARK: - v6 fixes: an empty plan-bound list, a one-line footer Restore

    func testAPlanBoundListTheSelectedPlanLeavesEmptyDrawsNoHeading() throws {
        let json = """
        { "id": "pw_empty", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "p", "type": "plans", "zone": "bottom", "config": { "plans": [
              { "id": "y", "product_id": "app.synthetic.year", "label": "Annually", "price_display": "$59.99", "use_store_price": false,
                "is_default": true, "features": ["First item", "Second item"] } ] } },
            { "id": "fx", "type": "features", "zone": "bottom", "config": { "title": "Not included heading", "plan_filter": "excluded",
              "items": [ { "text": "First item" }, { "text": "Second item" } ] } },
            { "id": "fi", "type": "features", "zone": "bottom", "config": { "title": "Included heading", "plan_filter": "included",
              "items": [ { "text": "First item" }, { "text": "Second item" } ] } },
            { "id": "c", "type": "cta", "config": {} } ] },
          "cta": { "text": "Start trial", "style": { "bg_color": "#111111", "text_color": "#FFFFFF" } } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(0.8)
        _ = h.wait(HostedStep.lookupTimeout) { self.shown(h, "Included heading") }
        XCTAssertTrue(shown(h, "Included heading"), "CONTROL: the list with rows draws its heading: \(h.labels())")
        XCTAssertFalse(shown(h, "Not included heading"), "the empty excluded list draws no heading: \(h.labels())")
    }

    func testTheFooterRowRestoreStaysOnOneLine() throws {
        let (h, _) = try paywall2(plans: "", cta: #""show_restore": true, "restore_text": "Restore purchase", "restore_position": "footer_row", "footer_note_text": "Use an eligible benefits card", "footer_note_icon": "check-circle""#)
        defer { h.close() }
        _ = h.wait(HostedStep.lookupTimeout) { self.button(h, { $0 == "Restore purchase" }) != nil }
        let frame = try XCTUnwrap(button(h, { $0 == "Restore purchase" })?.accessibilityFrame, "\(h.labels())")
        XCTAssertLessThan(frame.height, 34, "one line of 15pt text plus its padding, not two: \(frame)")
        XCTAssertTrue(shown(h, "Use an eligible benefits card"), "the note is drawn beside it: \(h.labels())")
    }

    // MARK: - the pinned panel

    func testAnAuthoredPinnedPanelIsDrawnBehindThePinnedGroup() throws {
        let (h, _) = try paywall2(plans: "", cta: "\"pinned_panel_color\": \"#E8D9B5\", \"pinned_panel_radius\": 24")
        defer { h.close() }
        XCTAssertGreaterThan(pixels(in: h, r: 0xE8, g: 0xD9, b: 0xB5), 20_000, "the panel fills behind the pinned plans and CTA")
    }

    func testControlNoPinnedPanelKeepsThePageBehindThePinnedGroup() throws {
        let (h, _) = try paywall2(plans: "", cta: "\"cta_action\": \"purchase\"")
        defer { h.close() }
        XCTAssertLessThan(pixels(in: h, r: 0xE8, g: 0xD9, b: 0xB5), 50, "no panel colour without the key")
    }

    /// #2866 — `pinned_panel_top_inset`: the space between the panel's top edge and the first pinned row. At 0 the
    /// pinned group is the same height and bottom-anchored, so the panel is 20pt shorter: about 20 × the screen's
    /// width fewer panel-coloured points than unset (20, the CONTROL), and the CONTROL's own panel is drawn.
    func testPinnedPanelTopInsetZeroDrawsThePanel20ptShorter() throws {
        let unset = try paywall2(plans: "", cta: "\"pinned_panel_color\": \"#E8D9B5\", \"cta_action\": \"purchase\"")
        let full = pixels(in: unset.0, r: 0xE8, g: 0xD9, b: 0xB5)
        unset.0.close()
        let zero = try paywall2(plans: "", cta: "\"pinned_panel_color\": \"#E8D9B5\", \"cta_action\": \"purchase\", \"pinned_panel_top_inset\": 0")
        let short = pixels(in: zero.0, r: 0xE8, g: 0xD9, b: 0xB5)
        zero.0.close()
        XCTAssertGreaterThan(full, 20_000, "CONTROL: the panel is drawn")
        // 20pt × ~393pt at scale >= 1, less the rounded corners: at least 6,000 points.
        XCTAssertGreaterThan(full - short, 6_000, "inset 0: the panel is about 20pt shorter (\(full) -> \(short))")
        XCTAssertEqual(PaywallPurchaseElements.pinnedPanelTopInset(nil), 0, "no panel: no inset")
    }

    // MARK: - the grouped list's selected check

    func testAGroupedListWhoseBorderIsTheCardFillStillShowsTheSelectedCheck() throws {
        let plans = "\"plan_display_style\": \"grouped_list\", \"selected_border_color\": \"#3A3740\", \"unselected_bg_color\": \"#3A3740\", \"selected_text_color\": \"#00C853\","
        let (h, _) = try paywall2(plans: plans, cta: "\"cta_action\": \"purchase\"")
        defer { h.close() }
        // The border is the card's own fill, so the check takes selected_text_color instead of vanishing into the card.
        XCTAssertGreaterThan(pixels(in: h, r: 0x00, g: 0xC8, b: 0x53), 150, "the selected check is drawn, in selected_text_color")
    }

    func testControlAGroupedListWithADistinctBorderDrawsTheCheckInIt() throws {
        let plans = "\"plan_display_style\": \"grouped_list\", \"selected_border_color\": \"#FF00FF\", \"unselected_bg_color\": \"#3A3740\", \"selected_text_color\": \"#00C853\","
        let (h, _) = try paywall2(plans: plans, cta: "\"cta_action\": \"purchase\"")
        defer { h.close() }
        XCTAssertGreaterThan(pixels(in: h, r: 0xFF, g: 0x00, b: 0xFF), 150, "CONTROL: an authored border that differs from the card is the check colour")
    }

    // MARK: - wrapped chips

    /// In a narrow column the chips wrap, and the section reports every row (not one), so the next section is laid
    /// out below them rather than over them.
    func testChipsInANarrowColumnReportEveryWrappedRow() throws {
        let data = try JSONDecoder().decode(PaywallSectionData.self, from: Data("{ \"item_font_size\": 16 }".utf8))
        func height(_ chips: [String]) -> CGFloat {
            UIHostingController(rootView: PaywallFeatureChips(title: nil, chips: chips, data: data, titleStyle: nil, pageBackgroundHex: "#FFFFFF"))
                .sizeThatFits(in: CGSize(width: 220, height: CGFloat.greatestFiniteMagnitude)).height
        }
        let one = height(["Synthetic chip 1"])
        let six = height((1...6).map { "Synthetic chip \($0)" })
        // About 150pt per chip in a 188pt row (220 less 2 x 16): one per row, six rows plus five 8pt gaps.
        XCTAssertGreaterThanOrEqual(six, one * 6 + 5 * 8 - 2, "every wrapped row counts: six \(six) vs one \(one)")
    }
}
