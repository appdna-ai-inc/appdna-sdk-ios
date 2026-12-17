import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 FIVE VARIANT LOOKS, RENDERED and OPERATED in a key window (`HostedStep`; activate = a VoiceOver double-tap, which runs
 the same action a touch does): a title in the row of the back / close controls (through the whole `PaywallRenderer`:
 the row sits outside its ScrollView), a price-first grouped row with a check only on the selected row
 (`GroupedPlanListView`, which the renderer draws for `grouped_list`), the rating's star colour with the caption under
 the stars (`SocialProof`), a testimonial with the avatar left of the quote (`PaywallAvatarLeadingTestimonial`), and a
 survey question's image as a small circle (pixels through the whole `SurveyContainerView`). The rules are pinned by
 the shared fixtures `paywall_variant_looks` and `survey_question_image_style`. Each check carries its control.
 Synthetic content only.
*/
@MainActor
final class VariantLooksRenderTests: XCTestCase {

    private func decode(_ sections: String, dismiss: String = #"{ "allowed": true, "style": "x_button" }"#) throws -> PaywallConfig {
        let json = """
        { "id": "pw_var", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [\(sections)] },
          "dismiss": \(dismiss), "cta": { "text": "Continue", "style": { "bg_color": "#111111", "text_color": "#FFFFFF" } } }
        """
        return try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
    }

    private func identifier(_ o: NSObject) -> String? {
        let sel = NSSelectorFromString("accessibilityIdentifier")
        guard o.responds(to: sel) else { return nil }
        return o.perform(sel)?.takeUnretainedValue() as? String
    }

    private func image(_ h: HostedStep) -> UIImage {
        SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.6, timeout: 6)
    }

    /// Every pixel matching `match`, as points (393 x 852 frame).
    private func points(_ img: UIImage, _ match: (UInt8, UInt8, UInt8) -> Bool) throws -> [CGPoint] {
        let cg = try XCTUnwrap(img.cgImage)
        let w = cg.width, h = cg.height
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        let ctx = try XCTUnwrap(CGContext(data: &buf, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        var out: [CGPoint] = []
        let sx = 393 / CGFloat(w), sy = 852 / CGFloat(h)
        for y in stride(from: 0, to: h, by: 1) {
            for x in stride(from: 0, to: w, by: 1) {
                let i = (y * w + x) * 4
                if match(buf[i], buf[i + 1], buf[i + 2]) { out.append(CGPoint(x: CGFloat(x) * sx, y: CGFloat(y) * sy)) }
            }
        }
        return out
    }

    // MARK: nav-row title

    func testANavTitleSitsOnTheCloseControlsRowCentred() throws {
        let config = try decode(#"{ "id": "p", "type": "plans", "config": { "plan_display_style": "grouped_list", "plans": [ { "id": "a", "product_id": "app.synthetic.a", "label": "500 credits", "price_display": "$10.00", "use_store_price": false, "is_default": true } ] } }"#,
                                dismiss: #"{ "allowed": true, "style": "x_button", "nav_title": { "text": "Buy more credits", "font_weight": "semibold" } }"#)
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in }).environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(0.8)
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { h.has(label: "Buy more credits") }, "labels: \(h.labels())")
        let title = try XCTUnwrap(h.elements().first { $0.accessibilityLabel == "Buy more credits" }?.accessibilityFrame)
        let close = try XCTUnwrap(h.elements().first { ($0.accessibilityLabel ?? "").lowercased().contains("close") && $0.accessibilityTraits.contains(.button) }?.accessibilityFrame, "labels: \(h.labels())")
        XCTAssertNotNil(h.elements().first { identifier($0) == "paywall.nav_title" })
        XCTAssertEqual(title.midY, close.midY, accuracy: 6, "the title \(title) is on the close control's row \(close)")
        XCTAssertEqual(title.midX, 196.5, accuracy: 8, "the title is centred: \(title)")
        XCTAssertTrue(h.elements().contains { $0.accessibilityLabel == "Buy more credits" && $0.accessibilityTraits.contains(.header) }, "the title is a heading")
    }

    func testControlABlankNavTitleDrawsNothing() throws {
        let config = try decode(#"{ "id": "h", "type": "header", "config": { "title": "Go further" } }"#,
                                dismiss: #"{ "allowed": true, "style": "x_button", "nav_title": { "text": "   " } }"#)
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in }).environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(0.8)
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { h.labels().contains { $0.lowercased().contains("close") } }, "labels: \(h.labels())")
        XCTAssertNil(h.elements().first { identifier($0) == "paywall.nav_title" }, "\(h.labels())")
    }

    // MARK: price-first grouped rows

    private struct Selecting<Content: View>: View {
        @State var selected: String?
        let content: (String?, @escaping (String) -> Void) -> Content
        var body: some View { content(selected) { selected = $0 } }
    }

    private func groupedList(_ extra: String) throws -> HostedStep {
        let config = try decode(##"{ "id": "p", "type": "plans", "config": { "plan_display_style": "grouped_list", "selected_border_color": "#00FF00", \##(extra) "plans": [ { "id": "a", "product_id": "app.synthetic.a", "label": "500 credits", "price_display": "$10.00", "use_store_price": false, "is_default": false }, { "id": "b", "product_id": "app.synthetic.b", "label": "2,000 credits", "price_display": "$25.00", "use_store_price": false, "is_default": true } ] } }"##)
        let section = try XCTUnwrap(config.sections.first)
        let plans = try XCTUnwrap(section.data?.plans)
        let style = PlanCardStyle(from: section.data)
        let h = HostedStep(Selecting(selected: "b") { sel, pick in
            GroupedPlanListView(plans: plans, selectedPlanId: sel, selectPlan: pick, loc: { _, v in v }, cardStyle: style, pageBackgroundHex: "#FFFFFF").padding(20)
        }.background(Color.white).environment(\.colorScheme, .light))
        h.spin(0.6)
        return h
    }

    private func greenPixels(_ h: HostedStep) throws -> Int {
        try points(image(h)) { r, g, b in r < 40 && g > 215 && b < 40 }.count
    }

    func testAPriceFirstRowLeadsWithThePriceAndTheCheckFollowsATap() throws {
        let h = try groupedList(#""row_style": "price_first", "selection_indicator": "check","#); defer { h.close() }
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { h.labels().contains { $0.contains("500 credits") } }, "labels: \(h.labels())")
        let row = try XCTUnwrap(h.labels().first { $0.contains("500 credits") })
        XCTAssertTrue(row.hasPrefix("$10.00"), "the row reads price first: \(row)")
        let selected = { h.elements().filter { $0.accessibilityTraits.contains(.selected) }.compactMap(\.accessibilityLabel) }
        XCTAssertEqual(selected().count, 1); XCTAssertTrue(selected().first?.contains("2,000 credits") ?? false, "\(selected())")
        let checkPixels = try greenPixels(h)
        XCTAssertGreaterThan(checkPixels, 10, "the check is drawn in the selection colour")
        XCTAssertTrue(h.tap("the 500 row") { $0.contains("500 credits") })
        XCTAssertTrue(h.wait(2) { selected().first?.contains("500 credits") ?? false }, "after the tap: \(selected())")
        XCTAssertEqual(selected().count, 1)
        // CONTROL inside the test: the default radio row draws a filled disc, far more selection colour than a bare check.
        let radio = try groupedList(""); defer { radio.close() }
        _ = radio.wait(HostedStep.lookupTimeout) { radio.labels().contains { $0.contains("500 credits") } }
        let radioPixels = try greenPixels(radio)
        XCTAssertLessThan(Double(checkPixels), Double(radioPixels) * 0.6, "a bare check (\(checkPixels)) vs a filled radio (\(radioPixels))")
        let radioRow = try XCTUnwrap(radio.labels().first { $0.contains("500 credits") })
        XCTAssertTrue(radioRow.hasPrefix("500 credits"), "the standard row reads label first: \(radioRow)")
    }

    // MARK: rating

    private func rating(_ extra: String) throws -> (UIImage, CGRect) {
        let config = try decode(#"{ "id": "s", "type": "social_proof", "config": { "sub_type": "app_rating", "rating": 5, "text": "Loved by readers" \#(extra) } }"#)
        let section = try XCTUnwrap(config.sections.first)
        let h = HostedStep(VStack { SocialProof(data: section.data, sectionStyle: section.style); Spacer() }.padding(.top, 40).background(Color.white).environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(0.6)
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { h.has(label: "Loved by readers") }, "labels: \(h.labels())")
        let caption = try XCTUnwrap(h.elements().first { $0.accessibilityLabel == "Loved by readers" }?.accessibilityFrame)
        return (image(h), caption)
    }

    func testTheRatingDrawsItsStarsInStarColorWithTheCaptionBelow() throws {
        let (img, caption) = try rating(##", "star_color": "#FF00FF", "caption_position": "below""##)
        let magenta = try points(img) { r, g, b in r > 200 && g < 60 && b > 200 }
        XCTAssertGreaterThan(magenta.count, 30, "the stars are drawn in star_color")
        let starsBottom = magenta.map(\.y).max() ?? 0
        XCTAssertGreaterThanOrEqual(caption.minY, starsBottom - 1, "the caption \(caption) is under the stars (bottom \(starsBottom))")
    }

    func testControlTheDefaultRatingIsGoldWithTheCaptionAbove() throws {
        let (img, caption) = try rating("")
        XCTAssertEqual(try points(img) { r, g, b in r > 200 && g < 60 && b > 200 }.count, 0, "no magenta without star_color")
        let gold = try points(img) { r, g, b in r > 230 && g > 170 && g < 210 && b < 80 }
        XCTAssertGreaterThan(gold.count, 30, "gold stars by default")
        let starsTop = gold.map(\.y).min() ?? 0
        XCTAssertLessThanOrEqual(caption.maxY, starsTop + 1, "the caption \(caption) is above the stars (top \(starsTop))")
    }

    // MARK: testimonial

    func testAnAvatarLeadingTestimonialPutsTheAvatarLeftOfTheQuote() throws {
        let config = try decode(#"{ "id": "t", "type": "testimonial", "config": { "layout": "avatar_leading", "quote": "A synthetic quote that wraps onto a second line in the card.", "author_name": "A. Reviewer" } }"#)
        let section = try XCTUnwrap(config.sections.first)
        XCTAssertTrue(PaywallVariantLooks.testimonialAvatarLeading(section.data?.layout))
        let h = HostedStep(VStack { PaywallAvatarLeadingTestimonial(data: section.data, style: section.style, loc: { _, v in v }, pageBackgroundHex: "#FFFFFF"); Spacer() }
            .padding(.top, 40).background(Color.white).environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(0.6)
        let quoteText = "A synthetic quote that wraps onto a second line in the card."
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { h.has(label: quoteText) }, "labels: \(h.labels())")
        let quote = try XCTUnwrap(h.elements().first { $0.accessibilityLabel == quoteText }?.accessibilityFrame)
        let author = try XCTUnwrap(h.elements().first { $0.accessibilityLabel == "— A. Reviewer" }?.accessibilityFrame)
        XCTAssertGreaterThan(quote.minX, 16 + 16 + 40 + 8, "the quote starts right of the 40pt avatar: \(quote)")
        XCTAssertEqual(author.minX, quote.minX, accuracy: 1, "left-aligned under the quote")
        XCTAssertGreaterThan(author.minY, quote.maxY - 1)
        // The avatar's initials disc (accent at 20%) is drawn left of the quote.
        let disc = try points(image(h)) { r, g, b in abs(Int(r) - 0xE0) < 14 && abs(Int(g) - 0xE0) < 14 && b > 240 }
        XCTAssertGreaterThan(disc.count, 200, "the avatar disc is drawn")
        XCTAssertLessThan(disc.map(\.x).max() ?? 999, quote.minX, "the disc is left of the quote")
    }

    // MARK: survey avatar

    private static let avatarURL = "https://cdn.example.com/synthetic/variant-avatar-red.png"

    private func seedRed() {
        let png = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { c in UIColor.red.setFill(); c.fill(CGRect(x: 0, y: 0, width: 40, height: 40)) }.pngData()!
        let url = URL(string: Self.avatarURL)!
        URLCache.shared.storeCachedResponse(CachedURLResponse(response: HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "image/png"])!, data: png), for: URLRequest(url: url))
    }

    private func surveyRed(_ style: String?) throws -> (bbox: CGRect, title: CGRect) {
        seedRed()
        let st = style.map { #", "image_style": "\#($0)""# } ?? ""
        let json = """
        { "name": "synthetic", "survey_type": "custom",
          "questions": [ { "id": "q1", "type": "yes_no", "text": "Was it easy?", "required": true, "image_url": "\(Self.avatarURL)"\(st) } ],
          "trigger_rules": { "event": "e" },
          "appearance": { "presentation": "fullscreen", "dismiss_allowed": true, "show_progress": false, "theme": { "background_color": "#FFFFFF", "text_color": "#111111" } } }
        """
        let config = try JSONDecoder().decode(SurveyConfig.self, from: Data(json.utf8))
        let h = HostedStep(SurveyContainerView(config: config, completion: { _ in }).environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(1.0)
        XCTAssertTrue(h.wait(HostedStep.lookupTimeout) { h.labels().contains { $0.contains("Was it easy?") } }, "labels: \(h.labels())")
        let title = try XCTUnwrap(h.elements().first { ($0.accessibilityLabel ?? "").contains("Was it easy?") }?.accessibilityFrame)
        let red = try points(image(h)) { r, g, b in r > 220 && g < 40 && b < 40 }
        XCTAssertGreaterThan(red.count, 100, "control harness: the image is drawn")
        let xs = red.map(\.x), ys = red.map(\.y)
        return (CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!), title)
    }

    func testASurveyAvatarImageIsASmallCircleAtTheLeadingEdge() throws {
        let (box, title) = try surveyRed("avatar")
        XCTAssertEqual(box.width, 40, accuracy: 3, "40pt across: \(box)")
        XCTAssertEqual(box.height, 40, accuracy: 3, "40pt tall: \(box)")
        XCTAssertLessThanOrEqual(box.maxY, title.minY + 1, "above the question \(title)")
        XCTAssertLessThan(box.minX, 60, "at the leading edge: \(box)")
    }

    func testControlTheDefaultSurveyImageIsTheWideBanner() throws {
        let (box, _) = try surveyRed(nil)
        XCTAssertGreaterThan(box.width, 100, "the banner is wide: \(box)")
    }
}
