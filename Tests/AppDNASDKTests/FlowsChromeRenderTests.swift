import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 flows10 — the onboarding top chrome (back disc + label, accessory), the month calendar's authored ink and the toggle
 label's weight, RENDERED and read back as pixels (captured the way the committed goldens are), each against a
 control that proves the harness can see the difference. The shared fixtures pin the resolution
 (`onboarding_nav_chrome`, `calendar_month_model`, `toggle_label_style`); these pin that the views draw it, and that
 the SDK's config cache keeps the new keys across a cold start.
*/
@MainActor
final class FlowsChromeRenderTests: XCTestCase {

    private func pixels(_ view: some View, size: CGSize, match: (UInt8, UInt8, UInt8) -> Bool) throws -> Int {
        var image: UIImage?
        let done = expectation(description: "snapshot")
        Snapshotting<AnyView, UIImage>.image(layout: .fixed(width: size.width, height: size.height), traits: .init(userInterfaceStyle: .light))
            .snapshot(AnyView(view)).run { image = $0; done.fulfill() }
        wait(for: [done], timeout: 10)
        let cg = try XCTUnwrap(image?.cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        var n = 0
        for i in stride(from: 0, to: px.count, by: 4) where match(px[i], px[i + 1], px[i + 2]) { n += 1 }
        return n
    }

    private let redPx = { (r: UInt8, g: UInt8, b: UInt8) in r > 200 && g < 60 && b < 60 }
    private let darkPx = { (r: UInt8, g: UInt8, b: UInt8) in r < 80 && g < 80 && b < 80 }

    private func flow(_ settings: String, steps: String = #"[{"id":"s1","type":"info","config":{}}]"#) throws -> OnboardingFlowConfig {
        try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(#"{"id":"f","name":"f","version":1,"settings":\#(settings),"steps":\#(steps)}"#.utf8))
    }

    // MARK: chrome

    func testBackDiscDrawsAndAbsentKeysDrawNone() throws {
        let withDisc = try flow(##"{"back_button_style":{"background_color":"#FF0000","label":"Back"}}"##)
        let plain = try flow("{}")
        func face(_ f: OnboardingFlowConfig) -> some View {
            NavBackFace(chrome: NavChrome.resolve(settings: f.settings, step: f.steps.first, stepIndex: 0, totalSteps: 1),
                        glyph: nil, color: Color(hex: "#111111"), size: 16)
                .frame(width: 200, height: 60).background(Color.white)
        }
        let disc = try pixels(face(withDisc), size: CGSize(width: 200, height: 60), match: redPx)
        let none = try pixels(face(plain), size: CGSize(width: 200, height: 60), match: redPx)
        XCTAssertGreaterThan(disc, 500, "the disc behind the glyph must draw")
        XCTAssertEqual(none, 0, "no disc without background_color")
        let labelled = try pixels(face(withDisc), size: CGSize(width: 200, height: 60), match: darkPx)
        let bare = try pixels(face(plain), size: CGSize(width: 200, height: 60), match: darkPx)
        XCTAssertGreaterThan(labelled, bare + 50, "the Back label must draw beside the glyph")
    }

    func testAStepAccessoryReplacesTheFlowsAndNoneHidesIt() throws {
        let f = try flow(
            #"{"nav_accessory":{"type":"step_counter"}}"#,
            steps: #"[{"id":"a","type":"info","config":{}},{"id":"b","type":"info","layout":{"nav_accessory":{"type":"none"}}},{"id":"c","type":"info","nav_accessory":{"type":"link","text":"Have an account?","emphasis_text":"Sign in","action":"go_to_step","action_value":"a"}}]"#
        )
        let r = f.steps.enumerated().map { NavChrome.resolve(settings: f.settings, step: $1, stepIndex: $0, totalSteps: 3).accessory }
        XCTAssertEqual(r[0]?.text, "Step 1 of 3")
        XCTAssertNil(r[1])
        XCTAssertEqual(r[2]?.emphasis, "Sign in")
        XCTAssertEqual(r[2]?.action, "go_to_step")
    }

    func testTheConfigCacheKeepsTheChromeKeys() throws {
        let f = try flow(
            ##"{"progress_placement":"nav_row","progress_height":16,"nav_logo_url":"https://example.com/l.png","nav_logo_height":30,"back_button_style":{"label":"Back","background_color":"#EEEEEE"},"nav_accessory":{"type":"pill","text":"EN"}}"##,
            steps: #"[{"id":"a","type":"info","layout":{"nav_accessory":{"type":"skip"}}}]"#
        )
        let again = try JSONDecoder().decode(OnboardingFlowConfig.self, from: JSONEncoder().encode(f))
        let a = NavChrome.resolve(settings: f.settings, step: f.steps[0], stepIndex: 0, totalSteps: 1)
        let b = NavChrome.resolve(settings: again.settings, step: again.steps[0], stepIndex: 0, totalSteps: 1)
        XCTAssertEqual(a, b, "a cold start from the cache must draw the same chrome")
        XCTAssertEqual(b.summary, "nav_row|16|Back@17/#EEEEEE@40|skip:Skip@14>skip|https://example.com/l.png@30|-|ink:-,-")
        XCTAssertEqual(NavChrome.resolve(settings: again.settings, step: nil, stepIndex: 0, totalSteps: 1).accessory?.type, "pill")
    }

    // MARK: calendar

    private func calendar(_ fc: String) throws -> some View {
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: Data(#"[{"id":"c","type":"calendar_month","field_id":"d","field_config":\#(fc)}]"#.utf8))
        return ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
            .padding(16).frame(width: 393, height: 420).background(Color.white)
            .environment(\.googleAttributionBackdrop, .plain(hex: "#FFFFFF"))
    }

    func testCalendarInkDrawsOnALightStep() throws {
        let size = CGSize(width: 393, height: 420)
        let inked = try pixels(calendar(##"{"month_label":"August 2025","days_in_month":31,"start_offset":5,"day_color":"#1F1F1F","weekday_color":"#1F1F1F","month_label_color":"#1F1F1F"}"##), size: size, match: darkPx)
        let shipped = try pixels(calendar(#"{"month_label":"August 2025","days_in_month":31,"start_offset":5}"#), size: size, match: darkPx)
        XCTAssertGreaterThan(inked, shipped + 1000, "authored ink must draw the calendar on white (the shipped ink is white)")
    }

    func testCalendarArrowsAndGreyedFutureResolve() {
        let m = CalendarMonthModel(fieldConfig: ["month_label": AnyCodable("August 2025"), "days_in_month": AnyCodable(31),
                                                 "start_offset": AnyCodable(5), "today": AnyCodable(21),
                                                 "show_nav_arrows": AnyCodable(true), "disable_future": AnyCodable(true)], nav: 1)
        XCTAssertEqual(m.months.first?.label, "August 2025", "› cannot pass today's month")
        XCTAssertEqual(m.months.first?.disabledFrom, 22)
        XCTAssertFalse(m.canNext)
        XCTAssertTrue(m.useIso)
    }

    // MARK: toggle label

    func testToggleLabelWeightDraws() throws {
        func toggle(_ weight: String) throws -> some View {
            let blocks = try JSONDecoder().decode([ContentBlock].self, from: Data(##"[{"id":"t","type":"input_toggle","field_id":"r","field_label":"WWWWWWWWWW","field_style":{"label_font_size":20,"label_font_weight":"\##(weight)","label_color":"#000000"}}]"##.utf8))
            return ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
                .padding(16).frame(width: 393, height: 80).background(Color.white)
                .environment(\.googleAttributionBackdrop, .plain(hex: "#FFFFFF"))
        }
        let size = CGSize(width: 393, height: 80)
        let bold = try pixels(toggle("bold"), size: size, match: darkPx)
        let light = try pixels(toggle("light"), size: size, match: darkPx)
        XCTAssertGreaterThan(bold, light + 100, "the authored bold weight must draw heavier than light")
    }

    // MARK: — swipe pager, page sheet, header band, title + icon

    func testSwipeDecisionAndStepFlagsDecode() throws {
        let f = try flow("{}", steps: #"[{"id":"a","type":"info","layout":{"swipe_advances":true}},{"id":"b","type":"info","swipe_advances":true,"config":{}},{"id":"c","type":"info","config":{}}]"#)
        let flags = f.steps.map { StepPresentation.resolve(settings: f.settings, step: $0).swipeAdvances }
        XCTAssertEqual(flags, [true, true, false])
        XCTAssertEqual(StepPresentation.swipeDecision(dx: -120, dy: 10, swipeAdvances: true, canGoBack: false), "next")
        XCTAssertEqual(StepPresentation.swipeDecision(dx: 120, dy: 10, swipeAdvances: true, canGoBack: true), "back")
        XCTAssertNil(StepPresentation.swipeDecision(dx: -90, dy: 80, swipeAdvances: true, canGoBack: true), "a scroll is not a page")
        XCTAssertNil(StepPresentation.swipeDecision(dx: -200, dy: 0, swipeAdvances: false, canGoBack: true))
        // The cache keeps the flags (a cold start pages the same).
        let again = try JSONDecoder().decode(OnboardingFlowConfig.self, from: JSONEncoder().encode(f))
        XCTAssertEqual(again.steps.map { $0.swipe_advances == true }, [true, true, false])
    }

    func testPageSheetDrawsTheBackdropAboveARoundedCard() throws {
        let sheet = StepPresentation.Sheet(backdropColor: "#FF0000", topInset: 40, cornerRadius: 16, peek: false, peekColor: nil)
        func framed(_ s: StepPresentation.Sheet?) -> some View {
            Color.clear.frame(width: 200, height: 200)
                .modifier(PageSheetFrame(sheet: s, background: Color.white))
        }
        let size = CGSize(width: 200, height: 260)
        let withSheet = try pixels(framed(sheet), size: size, match: redPx)
        let without = try pixels(framed(nil), size: size, match: redPx)
        XCTAssertGreaterThan(withSheet, 200 * 30, "the backdrop must show above the sheet")
        XCTAssertEqual(without, 0, "no sheet, no backdrop")
    }

    func testTitleIconAndBandResolveAndPersist() throws {
        let f = try flow(
            ##"{"nav_title":{"text":"Step {current}","font_weight":"bold"},"nav_accessory":{"type":"icon","border_color":"#111111"},"header_band":{"color":"#EEEEEE"}}"##,
            steps: ##"[{"id":"a","type":"info","config":{}},{"id":"b","type":"info","layout":{"nav_title":{"text":""},"header_band":{"hidden":true},"page_sheet":{"backdrop_color":"#F5A623"}}}]"##
        )
        let again = try JSONDecoder().decode(OnboardingFlowConfig.self, from: JSONEncoder().encode(f))
        for g in [f, again] {
            XCTAssertEqual(NavChrome.resolve(settings: g.settings, step: g.steps[0], stepIndex: 0, totalSteps: 2).summary,
                           "top|4|-/-|icon:⋯@18#ring=#111111>none|-|Step 1@17/bold|ink:-,-")
            XCTAssertNil(NavChrome.resolve(settings: g.settings, step: g.steps[1], stepIndex: 1, totalSteps: 2).title)
            XCTAssertEqual(StepPresentation.resolve(settings: g.settings, step: g.steps[0]).summary, "swipe:0|sheet:-|band:#EEEEEE@12")
            XCTAssertEqual(StepPresentation.resolve(settings: g.settings, step: g.steps[1]).summary, "swipe:0|sheet:#F5A623@12/r12/peek:default|band:-")
        }
    }

    // MARK: header band behind the status bar (whole host, phone-shaped)

    private func phonePixel(_ flowJSON: String, x: Int, y: Int) throws -> (UInt8, UInt8, UInt8) {
        let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(flowJSON.utf8))
        let view = AnyView(OnboardingFlowHost(flow: flow, delegate: nil, eventTracker: nil, initialStepIndex: 0,
                                              onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in }, onStepSkipped: { _, _ in },
                                              onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in }).environment(\.colorScheme, .light))
        let hosted = PhoneFrameHost(view)
        hosted.spin(1.0)
        let image = SettledRender.image(of: hosted.host.view, size: PhoneFrameHost.size, minimum: 0.2, timeout: 0.3)
        hosted.close()
        let cg = try XCTUnwrap(image.cgImage)
        let scale = CGFloat(cg.width) / PhoneFrameHost.size.width
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        let i = (Int(CGFloat(y) * scale) * cg.width + Int(CGFloat(x) * scale)) * 4
        return (px[i], px[i + 1], px[i + 2])
    }

    private func bandFlow(_ band: String) -> String {
        ##"{"id":"f","name":"f","version":1,"settings":{"show_progress":true,"progress_style":"continuous_bar","allow_back":false,"dismiss_allowed":false},"steps":[{"id":"s","type":"custom","layout":{"background":{"type":"color","color":"#FFFFFF"},"##"# + band + #""content_blocks":[{"id":"h","type":"heading","text":"Band probe"}]}}]}"#
    }

    /// The band runs from the screen's top edge: a pixel inside the 59 pt status bar is the band's colour, and so is
    /// one inside the progress row. THE CONTROL: with no band the status bar shows the step's white.
    func testTheHeaderBandFillsBehindTheStatusBar() throws {
        let red = { (p: (UInt8, UInt8, UInt8)) in p.0 > 200 && p.1 < 60 && p.2 < 60 }
        let withBand = bandFlow(##""header_band":{"color":"#FF0000","bottom_padding":16},"##)
        XCTAssertTrue(red(try phonePixel(withBand, x: 200, y: 20)), "the status-bar strip must be the band's colour")
        XCTAssertTrue(red(try phonePixel(withBand, x: 6, y: PhoneFrameHost.insets.top.toInt + 10)), "the chrome rows sit on the band")
        XCTAssertFalse(red(try phonePixel(bandFlow(""), x: 200, y: 20)), "control: no band, no red")
    }

    // MARK: page indicator dash widths, drawn

    /// The inactive dots draw `inactive_dot_width` wide (equal dashes with the rectangle shape). Measured as drawn
    /// pixels of the inactive colour. THE CONTROL: without the key they are `dot_size` squares.
    func testInactiveDotsDrawTheirAuthoredWidth() throws {
        func indicator(_ extra: String) throws -> some View {
            let blocks = try JSONDecoder().decode([ContentBlock].self, from: Data((##"[{"id":"d","type":"page_indicator","dot_count":3,"active_index":0,"dot_shape":"rectangle","dot_size":4,"dot_spacing":6,"active_dot_width":24,"active_color":"#000000","inactive_color":"#FF0000""## + extra + "}]").utf8))
            return ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
                .padding(16).frame(width: 300, height: 60).background(Color.white)
                .environment(\.googleAttributionBackdrop, .plain(hex: "#FFFFFF"))
        }
        let size = CGSize(width: 300, height: 60)
        let dashes = try pixels(indicator(#","inactive_dot_width":24"#), size: size, match: redPx)
        let dots = try pixels(indicator(""), size: size, match: redPx)
        NSLog("[page-dots] dashes=\(dashes) dots=\(dots)")
        XCTAssertGreaterThan(dashes, dots * 4, "two 24-wide dashes must draw ~6x the red of two 4-wide dots")
        XCTAssertGreaterThan(dots, 0, "control: the dots draw at all")
    }

    // MARK: back control on the first step (whole host)

    private func redCount(_ flowJSON: String) throws -> Int {
        let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(flowJSON.utf8))
        let view = AnyView(OnboardingFlowHost(flow: flow, delegate: nil, eventTracker: nil, initialStepIndex: 0,
                                              onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in }, onStepSkipped: { _, _ in },
                                              onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in }).environment(\.colorScheme, .light))
        let hosted = PhoneFrameHost(view)
        hosted.spin(1.0)
        let image = SettledRender.image(of: hosted.host.view, size: PhoneFrameHost.size, minimum: 0.2, timeout: 0.3)
        hosted.close()
        let cg = try XCTUnwrap(image.cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        var n = 0
        for i in stride(from: 0, to: px.count, by: 4) where redPx(px[i], px[i + 1], px[i + 2]) { n += 1 }
        return n
    }

    private func firstStepFlow(showOnFirst: Bool) -> String {
        ##"{"id":"f","name":"f","version":1,"settings":{"show_progress":false,"allow_back":true,"dismiss_allowed":false,"back_button_style":{"icon":"‹","icon_color":"#FFFFFF","background_color":"#FF0000","background_size":34,"show_on_first":"## + (showOnFirst ? "true" : "false") + ##"},"nav_title":{"text":"Title probe"}},"steps":[{"id":"a","type":"custom","layout":{"background":{"type":"color","color":"#FFFFFF"},"content_blocks":[{"id":"h","type":"heading","text":"First"}]}},{"id":"b","type":"custom","layout":{"content_blocks":[{"id":"h2","type":"heading","text":"Second"}]}}]}"##
    }

    /// `show_on_first` draws the back disc on the flow's first step, beside a nav title. THE CONTROL: without it the
    /// first step has nothing to go back to and draws no disc.
    func testShowOnFirstDrawsTheBackDiscOnTheFirstStep() throws {
        let with = try redCount(firstStepFlow(showOnFirst: true))
        let without = try redCount(firstStepFlow(showOnFirst: false))
        NSLog("[back-on-first] with=\(with) without=\(without)")
        XCTAssertGreaterThan(with, 500, "the 34 pt red disc must draw on step 1")
        XCTAssertEqual(without, 0, "control: no show_on_first, no disc on step 1")
    }
}

private extension CGFloat { var toInt: Int { Int(self) } }
