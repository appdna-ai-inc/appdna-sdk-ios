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
        let withDisc = try flow(#"{"back_button_style":{"background_color":"#FF0000","label":"Back"}}"#)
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
            #"{"progress_placement":"nav_row","progress_height":16,"nav_logo_url":"https://example.com/l.png","nav_logo_height":30,"back_button_style":{"label":"Back","background_color":"#EEEEEE"},"nav_accessory":{"type":"pill","text":"EN"}}"#,
            steps: #"[{"id":"a","type":"info","layout":{"nav_accessory":{"type":"skip"}}}]"#
        )
        let again = try JSONDecoder().decode(OnboardingFlowConfig.self, from: JSONEncoder().encode(f))
        let a = NavChrome.resolve(settings: f.settings, step: f.steps[0], stepIndex: 0, totalSteps: 1)
        let b = NavChrome.resolve(settings: again.settings, step: again.steps[0], stepIndex: 0, totalSteps: 1)
        XCTAssertEqual(a, b, "a cold start from the cache must draw the same chrome")
        XCTAssertEqual(b.summary, "nav_row|16|Back@17/#EEEEEE@40|skip:Skip@14>skip|https://example.com/l.png@30")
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
        let inked = try pixels(calendar(#"{"month_label":"August 2025","days_in_month":31,"start_offset":5,"day_color":"#1F1F1F","weekday_color":"#1F1F1F","month_label_color":"#1F1F1F"}"#), size: size, match: darkPx)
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
            let blocks = try JSONDecoder().decode([ContentBlock].self, from: Data(#"[{"id":"t","type":"input_toggle","field_id":"r","field_label":"WWWWWWWWWW","field_style":{"label_font_size":20,"label_font_weight":"\#(weight)","label_color":"#000000"}}]"#.utf8))
            return ContentBlockRendererView(blocks: blocks, onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
                .padding(16).frame(width: 393, height: 80).background(Color.white)
                .environment(\.googleAttributionBackdrop, .plain(hex: "#FFFFFF"))
        }
        let size = CGSize(width: 393, height: 80)
        let bold = try pixels(toggle("bold"), size: size, match: darkPx)
        let light = try pixels(toggle("light"), size: size, match: darkPx)
        XCTAssertGreaterThan(bold, light + 100, "the authored bold weight must draw heavier than light")
    }
}
