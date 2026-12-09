import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 THE REBUILD-GAP LOOKS, RENDERED through the real renderers in a key window (`HostedStep`) and OPERATED
 (activate = a VoiceOver double-tap, which runs the same action a touch does). Android has the same checks
 (`SurveyContentItemsRenderTest`, `PaywallRebuildLooksRenderTest`); the decodes are pinned by the shared fixtures
 `survey_content_items`, `paywall_rebuild_looks` and `message_close_button_position`.

 Survey: `max_selections` draws a counter and ignores a pick past the limit; an `info` item is drawn, takes no answer
 and never holds Submit; `header_title` draws a header whose close dismisses and replaces "Not now".
 Paywall: `grouped_list` draws one card of abutting rows whose selection follows a tap; `badge_position: top-banner`
 draws a strip the card's width (pixels, through the whole renderer); an image with `bleed` reaches the screen edge
 (pixels). Message: `close_button_position: leading` puts the close at the top left and it dismisses.
 A SwiftUI ScrollView's contents are invisible to this harness's accessibility reader (a paywall body, a several-question
 survey screen), so what lives inside one is either hosted directly (the view the renderer draws) or read as pixels.
 Each check carries its control. Synthetic content only.
*/
@MainActor
final class RebuildGapsRenderTests: XCTestCase {

    // MARK: - helpers

    private func identifier(_ o: NSObject) -> String? {
        let sel = NSSelectorFromString("accessibilityIdentifier")
        guard o.responds(to: sel) else { return nil }
        return o.perform(sel)?.takeUnretainedValue() as? String
    }
    private func element(_ h: HostedStep, id: String) -> NSObject? { h.elements().first { identifier($0) == id } }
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

    private func pixel(_ image: UIImage, x: CGFloat, y: CGFloat) -> (r: Int, g: Int, b: Int) {
        let cg = image.cgImage!
        var px = [UInt8](repeating: 0, count: 4)
        let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let sx = x * CGFloat(cg.width) / 393, sy = y * CGFloat(cg.height) / 852
        ctx.draw(cg, in: CGRect(x: -sx, y: -(CGFloat(cg.height) - sy - 1), width: CGFloat(cg.width), height: CGFloat(cg.height)))
        return (Int(px[0]), Int(px[1]), Int(px[2]))
    }

    // MARK: - survey

    private final class SurveyCalls { var result: SurveyResult? }

    private func survey(limit: Int?, header: String?) throws -> (HostedStep, SurveyCalls) {
        let lim = limit.map { #", "max_selections": \#($0), "selection_caption": "Choose up to \#($0)""# } ?? ""
        let hdr = header.map { #", "header_title": "\#($0)""# } ?? ""
        let json = """
        { "name": "synthetic", "survey_type": "custom",
          "questions": [
            { "id": "q1", "type": "multi_choice", "text": "What stood out?", "required": true,
              "choice_config": { "options": [ { "id": "a", "label": "Speed" }, { "id": "b", "label": "Comfort" }, { "id": "c", "label": "Price" } ]\(lim) } },
            { "id": "i1", "type": "info", "text": "Does anything need fixing?", "subtitle": "A synthetic paragraph.", "required": true } ],
          "trigger_rules": { "event": "e" },
          "appearance": { "presentation": "fullscreen", "dismiss_allowed": true, "show_progress": false\(hdr),
                          "theme": { "background_color": "#FFFFFF", "text_color": "#111111" } } }
        """
        let config = try JSONDecoder().decode(SurveyConfig.self, from: Data(json.utf8))
        let calls = SurveyCalls()
        let h = HostedStep(SurveyContainerView(config: config, completion: { calls.result = $0 }).environment(\.colorScheme, .light))
        h.spin(1.0)
        _ = h.wait(HostedStep.lookupTimeout) { self.shown(h, "What stood out?") }
        return (h, calls)
    }

    private func submitted(_ calls: SurveyCalls) -> [SurveyAnswer]? {
        if case .completed(let a)? = calls.result { return a }
        return nil
    }

    func testALimitedChoiceIgnoresAPickPastItsLimitAndAnInfoItemNeverHoldsSubmit() throws {
        let (h, calls) = try survey(limit: 2, header: nil); defer { h.close() }
        XCTAssertTrue(shown(h, "Choose up to 2"), "caption: \(h.labels())")
        XCTAssertTrue(shown(h, "0/2"), "counter starts at 0/2: \(h.labels())")
        press(h) { $0.hasSuffix("Speed") }; press(h) { $0.hasSuffix("Comfort") }
        XCTAssertTrue(h.wait(2) { self.shown(h, "2/2") }, "two picks: \(h.labels())")
        press(h) { $0.hasSuffix("Price") }
        XCTAssertTrue(shown(h, "2/2"), "a third pick is ignored: \(h.labels())")
        XCTAssertFalse(h.elements().contains { ($0.accessibilityLabel ?? "").hasSuffix("Price") && $0.accessibilityTraits.contains(.selected) },
                       "Price is not selected")
        press(h) { $0 == "Next" }
        // The info item: drawn (heading + paragraph), no answer control, and Submit goes through although it is
        // authored required. (Sharing one screen with a question is drawn in the rebuild walk frame S1.)
        XCTAssertTrue(h.wait(3) { self.shown(h, "Does anything need fixing?") }, "info heading: \(h.labels())")
        XCTAssertTrue(shown(h, "A synthetic paragraph."), "info paragraph: \(h.labels())")
        press(h) { $0 == "Submit" }
        _ = h.wait(3) { calls.result != nil }
        let answers = try XCTUnwrap(submitted(calls), "the info item (authored required) held Submit: \(String(describing: calls.result))")
        XCTAssertEqual(answers.map(\.question_id), ["q1"], "only the question is submitted")
        XCTAssertEqual(answers.first?.answer as? [String], ["a", "b"])
    }

    func testControlWithoutALimitEveryPickIsTakenAndNoCounterIsDrawn() throws {
        let (h, calls) = try survey(limit: nil, header: nil); defer { h.close() }
        XCTAssertNil(element(h, id: "survey.selection.counter"))
        XCTAssertFalse(shown(h, "/2"))
        press(h) { $0.hasSuffix("Speed") }; press(h) { $0.hasSuffix("Comfort") }; press(h) { $0.hasSuffix("Price") }
        press(h) { $0 == "Next" }
        press(h) { $0 == "Submit" }
        _ = h.wait(3) { calls.result != nil }
        XCTAssertEqual(submitted(calls)?.first?.answer as? [String], ["a", "b", "c"])
    }

    func testTheHeaderBarDrawsItsTitleAndItsCloseDismisses() throws {
        let (h, calls) = try survey(limit: nil, header: "  Ride highlights "); defer { h.close() }
        XCTAssertTrue(h.has(label: "Ride highlights"), "the header title, trimmed: \(h.labels())")
        XCTAssertFalse(shown(h, "Not now"), "the header's close replaces Not now")
        press(h) { $0 == "Close" }
        _ = h.wait(3) { calls.result != nil }
        guard case .dismissed? = calls.result else { return XCTFail("close did not dismiss: \(String(describing: calls.result))") }
    }

    func testControlWithoutAHeaderTitleThereIsNoHeaderAndNotNowIsBack() throws {
        let (h, _) = try survey(limit: nil, header: "   "); defer { h.close() }
        XCTAssertNil(element(h, id: "survey.header.title"))
        XCTAssertTrue(shown(h, "Not now"), "\(h.labels())")
    }

    // MARK: - paywall

    private func paywall(_ sections: String) throws -> HostedStep {
        let json = """
        { "id": "pw_rb", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [\(sections)] },
          "cta": { "text": "Continue", "style": { "bg_color": "#111111", "text_color": "#FFFFFF" } } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        h.spin(0.8)
        return h
    }

    private func plans(_ extra: String) -> String {
        #"{ "id": "p", "type": "plans", "config": { \#(extra) "plans": [ { "id": "week", "product_id": "app.synthetic.week", "label": "Weekly", "price_display": "$4.99", "use_store_price": false, "is_default": false }, { "id": "year", "product_id": "app.synthetic.year", "label": "Yearly", "price_display": "$29.99", "use_store_price": false, "is_default": true, "badge": "3 DAYS FREE" } ] } }"#
    }

    private func selectedPlans(_ h: HostedStep) -> [String] {
        h.elements().filter { $0.accessibilityTraits.contains(.selected) }.compactMap(\.accessibilityLabel)
    }

    private struct Selecting<Content: View>: View {
        @State var selected: String?
        let content: (String?, @escaping (String) -> Void) -> Content
        var body: some View { content(selected) { selected = $0 } }
    }

    private func decodedPlans(_ extra: String) throws -> [PaywallPlan] {
        let json = #"{ "id": "pw_rb", "layout": { "type": "stack", "sections": [ "# + plans(extra) + " ] } }"
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        return try XCTUnwrap(config.sections.first { $0.type == "plans" }?.data?.plans)
    }

    /// `GroupedPlanListView` is what `PaywallRenderer` draws for `grouped_list`; hosted directly with a live selection
    /// (the renderer's ScrollView hides its contents from this harness). The renderer's dispatch to it is in the
    /// rebuild walk frame P1.
    func testGroupedListIsOneCardOfRowsAndTheSelectionFollowsATap() throws {
        let plans = try decodedPlans(#""plan_display_style": "grouped_list","#)
        let h = HostedStep(Selecting(selected: "year") { sel, pick in
            GroupedPlanListView(plans: plans, selectedPlanId: sel, selectPlan: pick, loc: { _, v in v },
                                cardStyle: PlanCardStyle(), pageBackgroundHex: "#FFFFFF").padding(20)
        }.background(Color.white).environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(0.6)
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { self.shown(h, "Weekly") }, "\(h.labels())")
        XCTAssertEqual(selectedPlans(h).count, 1, "\(selectedPlans(h))")
        XCTAssertTrue(selectedPlans(h).first?.contains("Yearly") ?? false, "default selected: \(selectedPlans(h))")
        let week = try XCTUnwrap(h.elements().first { ($0.accessibilityLabel ?? "").contains("Weekly") }?.accessibilityFrame)
        let year = try XCTUnwrap(h.elements().first { ($0.accessibilityLabel ?? "").contains("Yearly") }?.accessibilityFrame)
        XCTAssertEqual(week.width, year.width, accuracy: 1, "rows share the card width: \(week) / \(year)")
        XCTAssertGreaterThan(year.minY, week.minY, "rows stack in one card")
        XCTAssertLessThanOrEqual(year.minY - week.maxY, 2, "rows abut (a hairline, no card gap): \(week) / \(year)")
        press(h) { $0.contains("Weekly") }
        XCTAssertTrue(h.wait(2) { self.selectedPlans(h).first?.contains("Weekly") ?? false }, "after the tap: \(selectedPlans(h))")
        XCTAssertEqual(selectedPlans(h).count, 1)
    }

    /// CONTROL for the abutting rows: two `PlanCard`s (vertical_stack) are separate cards with a gap.
    func testControlVerticalStackCardsHaveAGap() throws {
        let plans = try decodedPlans(#""plan_display_style": "vertical_stack","#)
        let h = HostedStep(VStack(spacing: 12) { ForEach(Array(plans.enumerated()), id: \.element.id) { i, p in
            PlanCard(plan: p, isSelected: p.id == "year", onSelect: {}, planIndex: i) } }.padding(20).background(Color.white))
        defer { h.close() }
        h.spin(0.6)
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { self.shown(h, "Weekly") }, "\(h.labels())")
        let week = try XCTUnwrap(h.elements().first { ($0.accessibilityLabel ?? "").contains("Weekly") }?.accessibilityFrame)
        let year = try XCTUnwrap(h.elements().first { ($0.accessibilityLabel ?? "").contains("Yearly") }?.accessibilityFrame)
        XCTAssertGreaterThan(year.minY - week.maxY, 6, "separate cards: \(week) / \(year)")
    }

    /// The badge fill as pure green, through the WHOLE renderer, read as pixels: a top banner is a green run the
    /// card's width; the straddling pill (control) is a short one.
    private func widestGreenRun(_ position: String) throws -> CGFloat {
        let h = try paywall(plans(##""plan_display_style": "vertical_stack", "badge_position": "\##(position)", "badge_bg_color": "#00FF00", "badge_text_color": "#00FF00","##))
        defer { h.close() }
        let img = SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.6, timeout: 6)
        let cg = try XCTUnwrap(img.cgImage)
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        let ctx = try XCTUnwrap(CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        var best = 0
        for y in 0..<hgt {
            var run = 0
            for x in 0..<w {
                let i = (y * w + x) * 4
                if buf[i] < 40 && buf[i + 1] > 215 && buf[i + 2] < 40 { run += 1; best = max(best, run) } else { run = 0 }
            }
        }
        return CGFloat(best) * 393 / CGFloat(w)
    }

    func testTopBannerIsAStripTheCardsWidth() throws {
        let run = try widestGreenRun("top-banner")
        XCTAssertGreaterThanOrEqual(run, 320, "the banner spans the card (393 less the page padding): \(run)pt")
    }

    func testControlTopRightKeepsAShortPill() throws {
        let run = try widestGreenRun("top-right")
        XCTAssertGreaterThan(run, 20, "control harness: the pill is seen at all: \(run)pt")
        XCTAssertLessThan(run, 200, "the pill hugs its text: \(run)pt")
    }

    /// Plans as the FIRST section with an x_button: the close control floats over the top corner, and the body
    /// reserves room so the first plan card (its green badge pill) starts below the close button. Through the whole
    /// renderer: the close frame from the accessibility tree (it sits outside the ScrollView), the badge as pixels.
    func testTheCloseControlIsNotOverAFirstPlanCard() throws {
        let json = """
        { "id": "pw_close", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [\(plans(##""plan_display_style": "vertical_stack", "badge_position": "top-right", "badge_bg_color": "#00FF00", "badge_text_color": "#00FF00","##))] },
          "dismiss": { "allowed": true, "style": "x_button" },
          "cta": { "text": "Continue", "style": { "bg_color": "#111111", "text_color": "#FFFFFF" } } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(0.8)
        _ = h.wait(HostedStep.lookupTimeout) { self.button(h, { $0.lowercased().contains("close") }) != nil }
        let close = try XCTUnwrap(button(h, { $0.lowercased().contains("close") })?.accessibilityFrame, "no close: \(h.labels())")
        let img = SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.6, timeout: 6)
        let cg = try XCTUnwrap(img.cgImage)
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        let ctx = try XCTUnwrap(CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        var firstGreen: Int?
        outer: for y in 0..<hgt { for x in 0..<w { let i = (y * w + x) * 4
            if buf[i] < 40 && buf[i + 1] > 215 && buf[i + 2] < 40 { firstGreen = y; break outer } } }
        let badgeTop = CGFloat(try XCTUnwrap(firstGreen, "control harness: the badge pill is seen")) * 852 / CGFloat(hgt)
        print("[close-first] ios close=\(close) firstBadgeY=\(badgeTop)")
        XCTAssertGreaterThanOrEqual(badgeTop, close.minY + close.height * 0.5,
                                    "the first plan's badge (top \(badgeTop)pt) is not under the close button \(close)")
    }

    private static let imageURL = "https://cdn.example.com/synthetic/rebuild-gap-red.png"

    private func seedRedImage() {
        let png = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { c in
            UIColor.red.setFill(); c.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }.pngData()!
        let url = URL(string: Self.imageURL)!
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "image/png"])!
        URLCache.shared.storeCachedResponse(CachedURLResponse(response: response, data: png), for: URLRequest(url: url))
    }

    private func imageFrame(bleed: Bool) throws -> UIImage {
        seedRedImage()
        let b = bleed ? #", "bleed": true, "fade_bottom": true"# : #", "fade_bottom": true"#
        let h = try paywall(#"{ "id": "i", "type": "image", "config": { "image_url": "\#(Self.imageURL)", "height": 200\#(b) } }, "# + plans(""))
        defer { h.close() }
        return SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.6, timeout: 6)
    }

    private func reddest(_ image: UIImage, x: CGFloat) -> Int {
        // the image's rows sit somewhere in the top 300pt: the most-red sample down that column.
        stride(from: 10, through: 300, by: 5).map { y -> Int in let p = pixel(image, x: x, y: CGFloat(y)); return p.r - (p.g + p.b) / 2 }.max() ?? 0
    }

    func testABleedingImageReachesTheScreenEdge() throws {
        let frame = try imageFrame(bleed: true)
        XCTAssertGreaterThan(reddest(frame, x: 196), 150, "the image is drawn (centre column)")
        XCTAssertGreaterThan(reddest(frame, x: 4), 150, "bleed: the red image reaches x = 4pt")
    }

    func testControlAnInsetImageLeavesThePageAtItsSide() throws {
        let frame = try imageFrame(bleed: false)
        XCTAssertGreaterThan(reddest(frame, x: 196), 150, "control harness: the image is drawn (centre column)")
        XCTAssertLessThan(reddest(frame, x: 4), 40, "inset: the page shows at x = 4pt")
    }

    // MARK: - message close corner

    private func message(position: String?) throws -> (HostedStep, () -> Int) {
        let p = position.map { #", "close_button_position": "\#($0)""# } ?? ""
        let json = """
        { "name": "synthetic", "message_type": "modal",
          "content": { "title": "A synthetic title", "body": "A short synthetic body.", "cta_text": "Continue",
                       "background_color": "#FFFFFF", "text_color": "#111111"\(p) },
          "trigger_rules": { "event": "e" } }
        """
        let config = try JSONDecoder().decode(MessageConfig.self, from: Data(json.utf8))
        var dismissed = 0
        let h = HostedStep(MessageRenderer(messageId: "m", config: config, onCTATap: {}, onDismiss: { dismissed += 1 })
            .environment(\.colorScheme, .light))
        h.spin(1.2)
        return (h, { dismissed })
    }

    private func closeAndTitle(_ h: HostedStep) throws -> (CGRect, CGRect) {
        _ = h.wait(HostedStep.lookupTimeout) { self.button(h, { $0.lowercased().contains("close") }) != nil && h.has(label: "A synthetic title") }
        let close = try XCTUnwrap(button(h, { $0.lowercased().contains("close") })?.accessibilityFrame, "no close: \(h.labels())")
        let title = try XCTUnwrap(h.elements().first { $0.accessibilityLabel == "A synthetic title" }?.accessibilityFrame)
        return (close, title)
    }

    func testALeadingCloseSitsTopLeftAndDismisses() throws {
        let (h, dismissed) = try message(position: "leading"); defer { h.close() }
        let (close, title) = try closeAndTitle(h)
        XCTAssertLessThan(close.midX, title.midX, "close \(close) is left of the title's centre \(title)")
        XCTAssertLessThan(close.midX, 196, "close is in the left half: \(close)")
        press(h) { $0.lowercased().contains("close") }
        XCTAssertTrue(h.wait(3) { dismissed() > 0 }, "the leading close dismisses")
    }

    func testControlWithoutAPositionTheCloseSitsTopRight() throws {
        let (h, _) = try message(position: nil); defer { h.close() }
        let (close, _) = try closeAndTitle(h)
        XCTAssertGreaterThan(close.midX, 196, "default corner is the right: \(close)")
    }
}
