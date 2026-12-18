import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 A SLOT WITH AN ASSIGNED SCREEN DRAWS THAT SCREEN'S SECTIONS.

 `AppDNAScreenSlot` is the SwiftUI view that every host draws a slot with: the React Native `AppdnaScreenSlotView`
 hosts it in a `UIHostingController` (AppdnaScreenSlotHostView.swift), Flutter's platform view does the same. Until
 this test, only its parts were covered: the slot RESOLVES to its screen (`ServedScreenLoadingTests`), and sections
 draw through `SectionRegistry` (`SectionRegistryFilledTests`). Nothing drew the slot itself with content, and the
 offline host-app walks cannot seed a slot screen without Firestore. This seeds `ScreenManager` the way the
 index load does (served documents through `documentLoader`), draws `AppDNAScreenSlot("probe_slot")` in a key window
 and reads the accessibility tree.

 Controls: the harness can see text at all (a plain `Text`), and a slot with no assignment draws nothing although the
 same screen is cached. Synthetic content.
*/
@MainActor
final class ScreenSlotRenderTests: XCTestCase {

    private static let line = "A synthetic slot line"
    private var docs: [String: [String: Any]] = [:]

    override func setUp() {
        super.setUp()
        ScreenManager.shared.reset()
        docs = ["screens/scr_slot": [
            "id": "scr_slot", "version": 1, "name": "Slot probe", "default_locale": "en",
            "updated_at": "2026-12-14T10:00:00.000Z",
            "config": ["presentation": "inline", "layout": ["type": "scroll"], "sections": [
                ["id": "s1", "type": "content_blocks", "data": ["blocks": [
                    ["id": "h", "type": "heading", "text": Self.line, "level": 2],
                ]]],
            ]],
        ]]
        ScreenManager.shared.documentLoader = { [unowned self] kind, id, done in done(self.docs["\(kind)/\(id)"]) }
    }

    override func tearDown() {
        ScreenManager.shared.documentLoader = nil
        ScreenManager.shared.reset()
        super.tearDown()
    }

    /// The index the console publishes, with or without the slot's assignment; the screen is listed either way.
    private func loadIndex(assigned: Bool) throws {
        var json: [String: Any] = ["screens": [["id": "scr_slot", "name": "Slot probe"]]]
        if assigned { json["slots"] = [["slot_name": "probe_slot", "screen_id": "scr_slot"]] }
        ScreenManager.shared.updateIndex(try JSONDecoder().decode(ScreenIndex.self, from: JSONSerialization.data(withJSONObject: json)))
        let cached = expectation(description: "the screen is cached")
        func poll() { ScreenManager.shared.getCachedScreen("scr_slot") != nil ? cached.fulfill() : DispatchQueue.main.async(execute: poll) }
        poll()
        wait(for: [cached], timeout: 5)
    }

    private func draws(_ hosted: HostedStep, _ text: String, within timeout: TimeInterval) -> Bool {
        hosted.wait(timeout) { hosted.labels().contains(where: { $0.contains(text) }) }
    }

    func testTheHarnessCanSeeText() {
        let hosted = HostedStep(Text("A harness control line").environment(\.colorScheme, .light))
        defer { hosted.close() }
        XCTAssertTrue(draws(hosted, "A harness control line", within: HostedStep.lookupTimeout), "labels: \(hosted.labels())")
    }

    func testASlotWithAnAssignedScreenDrawsItsSections() throws {
        try loadIndex(assigned: true)
        XCTAssertEqual(ScreenManager.shared.screenForSlot("probe_slot")?.screenId, "scr_slot")
        let hosted = HostedStep(AppDNAScreenSlot("probe_slot").environment(\.colorScheme, .light))
        defer { hosted.close() }
        XCTAssertTrue(draws(hosted, Self.line, within: HostedStep.lookupTimeout), "labels: \(hosted.labels())")
    }

    func testASlotWithNoAssignmentDrawsNothing() throws {
        try loadIndex(assigned: false)
        XCTAssertNotNil(ScreenManager.shared.getCachedScreen("scr_slot"), "control: the screen itself is there")
        let hosted = HostedStep(AppDNAScreenSlot("probe_slot").environment(\.colorScheme, .light))
        defer { hosted.close() }
        hosted.spin(1.5)
        XCTAssertFalse(draws(hosted, Self.line, within: 1), "labels: \(hosted.labels())")
    }
}
