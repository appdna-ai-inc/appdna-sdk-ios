import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 A walk of the two surfaces the release-2 walk (`CoverageReleaseTwoWalkTests`: survey, messages, paywall) does not
 cover, hosted in a key window and OPERATED through the accessibility tree: a server-driven screen with paywall, survey,
 message and onboarding sections (the onboarding one holding blocks four containers deep), and a two-step onboarding
 flow whose first step holds the same nesting (in the pinned zone: a package test's accessibility tree publishes an
 onboarding step's pinned zone and not its scroll view, StepViewDriverTests, so that is where a control can be operated).
 A Screen's scroll view publishes no labels here either, so the screen is drawn whole through `ScreenRenderer` for its
 frame, and its sections are operated drawn one under the other through the same `SectionRegistry` renderers. Each tap is read back (the action the screen reported, the step the flow
 moved to, the value a field stored) and each screen is written as a PNG.

 Opt-in: writes only when `.walk-cov/` exists next to this package, and skips otherwise. Synthetic content (Rule 11).
*/
@MainActor
final class DebugStackSurfacesWalkTests: XCTestCase {

    private var out: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".walk-cov")
    }

    override func setUpWithError() throws {
        try super.setUpWithError()
        guard FileManager.default.fileExists(atPath: out.path) else {
            throw XCTSkip("[walk-cov] no \(out.path) — opt-in walk not requested")
        }
        SectionRegistry.shared.registerBuiltInSections()
    }

    private func shot(_ hosted: HostedStep, _ name: String) {
        let image = SettledRender.image(of: hosted.host.view, size: CGSize(width: 393, height: 852), minimum: 0.4, timeout: 4)
        try? image.pngData()?.write(to: out.appendingPathComponent("\(name).png"))
        print("[walk-cov] wrote \(name).png labels=\(hosted.labels())")
    }

    private func contains(_ h: HostedStep, _ s: String) -> Bool { h.labels().contains(where: { $0.contains(s) }) }

    private static let nested = """
      {"id":"st1","type":"stack","stack_children":[
        {"id":"rw1","type":"row","row_direction":"vertical","spacing":8,"children":[
          {"id":"st2","type":"stack","stack_children":[
            {"id":"rw2","type":"row","row_direction":"horizontal","spacing":8,"children":[
              {"id":"hd","type":"heading","text":"Nested heading","level":2},
              {"id":"bd","type":"badge","badge_text":"Deep badge"}]}]},
          {"id":"tx","type":"text","text":"Body copy under the heading"},
          {"id":"bt","type":"button","text":"Nested continue","action":"next"}]}]}
    """

    func testWalkAServerDrivenScreenWithNestedSections() throws {
        final class Actions { var all: [String] = [] }
        let actions = Actions()
        let json = """
        {"id":"scr_walk","name":"walk","sections":[
          {"id":"s1","type":"paywall_header","data":{"title":"Screen header","subtitle":"A subtitle"}},
          {"id":"s2","type":"paywall_features","data":{"features":["Feature one","Feature two"]}},
          {"id":"s3","type":"paywall_plans","data":{"plans":[
            {"id":"annual","product_id":"premium_annual","name":"Annual","price":"39.99"},
            {"id":"monthly","product_id":"premium_monthly","name":"Monthly","price":"6.99"}]}},
          {"id":"s5","type":"onboarding_step","data":{"content_blocks":[\(Self.nested)]}},
          {"id":"s6","type":"survey_question","data":{"type":"yes_no","text":"Would you train with a friend?"}},
          {"id":"s7","type":"message_modal","data":{"title":"A message title","body":"A message body"}}
        ]}
        """
        let config = try JSONDecoder().decode(ScreenConfig.self, from: Data(json.utf8))
        let holder = ScreenContextHolder(context: SectionContext(screenId: "scr_walk", onAction: { a in actions.all.append("\(a)") }))
        let h = HostedStep(ScreenRenderer(config: config, context: holder).environment(\.colorScheme, .light))
        h.spin(0.8)
        shot(h, "stack-screen-1-open")
        h.close()
        // The same sections through the same renderers, outside the Screen's scroll view, so they can be operated.
        let sections = VStack(spacing: 12) {
            ForEach(Array((config.sections ?? []).enumerated()), id: \.offset) { _, section in
                SectionRegistry.shared.render(section: section, context: holder.sectionContext)
            }
        }
        let h2 = HostedStep(sections.environment(\.colorScheme, .light))
        defer { h2.close() }
        h2.spin(0.8)
        shot(h2, "stack-screen-2-sections")
        for t in ["Nested heading", "Body copy under the heading", "Annual", "Monthly", "Would you train with a friend?"] {
            XCTAssertTrue(contains(h2, t), "'\(t)' drawn: \(h2.labels())")
        }
        XCTAssertTrue(h2.tap("plan") { $0.contains("Monthly") }, "plan row operable: \(h2.labels())")
        XCTAssertTrue(h2.wait(2) { actions.all.contains { $0.contains("plan_selected") && $0.contains("monthly") } }, "plan selected: \(actions.all)")
        XCTAssertTrue(h2.tap("nested button") { $0 == "Nested continue" }, "nested button operable: \(h2.labels())")
        XCTAssertTrue(h2.wait(2) { actions.all.contains { $0 == "next" } }, "the nested button reports next: \(actions.all)")
        XCTAssertTrue(h2.tap("yes") { $0 == "Yes" }, "survey section operable: \(h2.labels())")
        XCTAssertTrue(h2.wait(2) { actions.all.contains { $0.contains("survey_answer") } }, "the answer is reported: \(actions.all)")
        shot(h2, "stack-screen-3-after-taps")
        print("[walk-cov] screen actions: \(actions.all)")
    }

    func testWalkAnOnboardingFlowWithNestedBlocks() throws {
        final class Seen { var completed: [String: Any]?; var viewed: [String] = [] }
        let seen = Seen()
        let json = """
        {"id":"f","name":"f","version":1,"settings":{"show_progress":true},"steps":[
          {"id":"s1","type":"custom","layout":{"background":{"type":"color","color":"#FFFFFF"},"content_blocks":[
            \(Self.nested.replacingOccurrences(of: #"{"id":"st1","type":"stack","#, with: #"{"id":"st1","type":"stack","zone":"bottom","#)),
            {"id":"in","type":"input_text","field_id":"name","label":"Your name","placeholder":"Type here"}]}},
          {"id":"s2","type":"custom","layout":{"background":{"type":"color","color":"#FFFFFF"},"content_blocks":[
            {"id":"h2","type":"heading","text":"Second step","level":1},
            {"id":"fin","type":"button","text":"Finish","action":"next","zone":"bottom"}]}}]}
        """
        let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
        let view = OnboardingFlowHost(flow: flow, delegate: nil, eventTracker: nil, onStepViewed: { id, _ in seen.viewed.append(id) },
                                      onStepCompleted: { _, _, _ in }, onStepSkipped: { _, _ in },
                                      onFlowCompleted: { r in seen.completed = r }, onFlowDismissed: { _, _ in })
        let h = HostedStep(view.environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(0.8)
        shot(h, "stack-onboarding-1-step1")
        for t in ["Nested heading", "Deep badge", "Body copy under the heading", "Nested continue"] {
            XCTAssertTrue(contains(h, t), "'\(t)' drawn: \(h.labels())")
        }
        XCTAssertTrue(h.tap("nested continue") { $0 == "Nested continue" }, "nested button operable: \(h.labels())")
        // The second step's heading sits in its scroll view (unpublished here); its pinned Finish button and the
        // flow's own step-viewed callback say the flow moved on.
        XCTAssertTrue(h.wait(4) { seen.viewed.contains("s2") && self.contains(h, "Finish") }, "the nested button advances the flow: \(seen.viewed) \(h.labels())")
        shot(h, "stack-onboarding-2-step2")
        XCTAssertTrue(h.tap("finish") { $0 == "Finish" })
        XCTAssertTrue(h.wait(3) { seen.completed != nil }, "the flow completes")
        print("[walk-cov] onboarding viewed=\(seen.viewed) completed=\(seen.completed.map { "\($0)" } ?? "nil")")
    }
}
