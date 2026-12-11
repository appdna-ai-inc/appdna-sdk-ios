import SwiftUI
import UIKit
import XCTest
@testable import AppDNASDK

/// The real time wheel's hour and minute columns loop, as the system time wheel's do: at 12:00 and at 00:00 there are rows
/// ABOVE the band (11 above 12, 59 above 00), a tap on one of them stores it, and VoiceOver's adjust wraps past the ends.
/// The day and month columns loop too (owner decision): at 1 January 31 sits above the 1st and December above January.
/// THE CONTROL: the year column, which stays finite, shows nothing above its first year through the same reader, so a pass
/// is not a reader that finds rows above every band.
final class DateWheelLoopRenderTests: XCTestCase {
    private let host = DateWheelTestHost()
    private var savedZone: TimeZone?
    override func setUp() { super.setUp(); savedZone = AppDNA.appTimeZone; AppDNA.appTimeZone = nil }
    override func tearDown() { host.tearDown(); AppDNA.appTimeZone = savedZone; super.tearDown() }

    /// The labels drawn inside the column's window above its band, nearest the band last.
    private func above(_ wheel: WheelScrollView) -> [String] {
        guard let window = wheel.superview else { return [] }
        let labels = DateWheelTestHost.all(UILabel.self, in: wheel)
        guard let rowHeight = labels.first?.bounds.height, rowHeight > 0 else { return [] }
        let bandTop = window.bounds.midY - rowHeight / 2
        var rows: [(frame: CGRect, text: String)] = []
        for label in labels {
            let frame: CGRect = label.convert(label.bounds, to: window)
            if frame.maxY > 0 && frame.maxY <= bandTop + 1 { rows.append((frame: frame, text: label.text ?? "")) }
        }
        rows.sort { (a: (frame: CGRect, text: String), b: (frame: CGRect, text: String)) -> Bool in a.frame.minY < b.frame.minY }
        if rows.isEmpty { describeColumn(wheel, window: window, labels: labels) }
        return rows.map { $0.text }
    }

    /// What the column holds when nothing is found above its band, so a failing run says why: where it is scrolled,
    /// and the rows nearest the band.
    private func describeColumn(_ wheel: WheelScrollView, window: UIView, labels: [UILabel]) {
        let name: String = wheel.accessibilityLabel ?? "?"
        let value: String = wheel.accessibilityValue ?? "nil"
        print("[DateWheelLoop] \(name) value=\(value) window=\(window.bounds) rows=\(labels.count)")
        print("[DateWheelLoop]   offset=\(wheel.contentOffset.y) inset=\(wheel.contentInset.top) contentHeight=\(wheel.contentSize.height)")
        let mid = window.bounds.midY
        var near: [(distance: CGFloat, line: String)] = []
        for label in labels {
            let frame: CGRect = label.convert(label.bounds, to: window)
            near.append((distance: abs(frame.midY - mid), line: "\(label.text ?? "") window=\(frame) content=\(label.frame)"))
        }
        near.sort { (a: (distance: CGFloat, line: String), b: (distance: CGFloat, line: String)) -> Bool in a.distance < b.distance }
        for row in near.prefix(5) { print("[DateWheelLoop]   \(row.line)") }
    }

    private func wheel(_ name: String, _ view: UIView) throws -> WheelScrollView {
        try XCTUnwrap(DateWheelTestHost.wheel(name, in: view), "no \(name) column")
    }

    func testANoonTimeWheelHasRowsAboveTheHourAndMinuteBands() throws {
        let view = host.showWheel(try DateWheelTestHost.block(["picker_mode": "time", "time_format": "12h"]), store: .init()).view!
        let hour = try wheel("Hour", view), minute = try wheel("Minute", view)
        XCTAssertEqual(hour.accessibilityValue, "12")
        XCTAssertEqual(minute.accessibilityValue, "00")
        XCTAssertEqual(above(hour).last, "11", "11 sits above 12: \(above(hour))")
        XCTAssertEqual(above(minute).last, "59", "59 sits above 00: \(above(minute))")
    }

    func testAMidnightTwentyFourHourWheelHasRowsAboveTheBands() throws {
        let store = DateWheelTestHost.Store()
        store.inputs["born"] = "2026-11-10T00:00:00Z"
        let view = host.showWheel(try DateWheelTestHost.block(["picker_mode": "time", "time_format": "24h"]), store: store).view!
        let hour = try wheel("Hour", view), minute = try wheel("Minute", view)
        XCTAssertEqual(hour.accessibilityValue, "00")
        XCTAssertEqual(above(hour).last, "23", "23 sits above 00: \(above(hour))")
        XCTAssertEqual(above(minute).last, "59", "59 sits above 00: \(above(minute))")
    }

    /// A tap on 59, above 00, stores 59 in the same format as any other pick, and the column recentres with rows above it.
    func testTappingTheRowAboveZeroStoresIt() throws {
        let store = DateWheelTestHost.Store()
        store.inputs["born"] = "2026-11-10T10:00:00Z"
        let view = host.showWheel(try DateWheelTestHost.block(["picker_mode": "time", "time_format": "24h"]), store: store).view!
        let minute = try wheel("Minute", view)
        let window = try XCTUnwrap(minute.superview)
        let row = try XCTUnwrap(DateWheelTestHost.all(UILabel.self, in: minute)
            .filter { $0.text == "59" }
            .min { abs($0.convert($0.bounds, to: window).midY - window.bounds.midY) < abs($1.convert($1.bounds, to: window).midY - window.bounds.midY) })
        minute.tapRow(atY: row.frame.midY)
        host.settle(1.0)
        XCTAssertEqual(DateWheelTestHost.wheel("Minute", in: view)?.accessibilityValue, "59")
        XCTAssertEqual(store.inputs["born"] as? String, "10:59:00Z")
        XCTAssertEqual(above(try wheel("Minute", view)).last, "58")
    }

    /// VoiceOver's adjust wraps with the column: down from 00 is 59, up from 59 is 00.
    func testVoiceOverAdjustWrapsPastTheEnds() throws {
        let store = DateWheelTestHost.Store()
        store.inputs["born"] = "2026-11-10T10:00:00Z"
        let view = host.showWheel(try DateWheelTestHost.block(["picker_mode": "time", "time_format": "24h"]), store: store).view!
        try wheel("Minute", view).accessibilityDecrement()
        host.settle()
        XCTAssertEqual(DateWheelTestHost.wheel("Minute", in: view)?.accessibilityValue, "59")
        XCTAssertEqual(store.inputs["born"] as? String, "10:59:00Z")
        try wheel("Minute", view).accessibilityIncrement()
        host.settle()
        XCTAssertEqual(DateWheelTestHost.wheel("Minute", in: view)?.accessibilityValue, "00")
        XCTAssertEqual(store.inputs["born"] as? String, "10:00:00Z")
    }

    func testAFirstOfJanuaryWheelHasRowsAboveTheDayAndMonthBands() throws {
        let view = host.showWheel(try DateWheelTestHost.block(["default_date_value": "2000-01-01", "min_date": "1920-01-01", "max_date": "2015-12-31"]),
                                  store: .init()).view!
        let day = try wheel("Day", view), month = try wheel("Month", view)
        XCTAssertEqual(day.accessibilityValue, "1")
        XCTAssertEqual(month.accessibilityValue, "Jan")
        XCTAssertEqual(above(day).last, "31", "31 sits above the 1st: \(above(day))")
        XCTAssertEqual(above(month).last, "Dec", "December sits above January: \(above(month))")
    }

    func testTheControlTheYearColumnStaysFinite() throws {
        let view = host.showWheel(try DateWheelTestHost.block(["default_date_value": "1920-01-15", "min_date": "1920-01-01", "max_date": "2015-12-31"]),
                                  store: .init()).view!
        let year = try wheel("Year", view)
        XCTAssertEqual(year.accessibilityValue, "1920")
        XCTAssertEqual(above(year), [], "nothing above the first year")
    }

    /// The wheel stores the date it opened on, but marks it untouched, so a CTA gated on it stays inactive until the user
    /// moves the wheel (owner decision). THE CONTROL: the same stored answer without the mark holds the gate.
    func testAnUntouchedDefaultDoesNotSatisfyTheGateUntilTheWheelMoves() throws {
        let store = DateWheelTestHost.Store()
        let block = try DateWheelTestHost.block(["default_date_value": "2000-01-01"])
        let view = host.showWheel(block, store: store).view!
        host.settle()
        let button = try JSONDecoder().decode(ContentBlock.self, from: JSONSerialization.data(withJSONObject: [
            "id": "go", "type": "button", "text": "Continue", "action": "next",
            "field_config": ["cta_dependencies": [["block_id": "w", "condition": "answered"]]]]))
        XCTAssertEqual(store.inputs["born"] as? String, "2000-01-01", "the opening date is stored")
        XCTAssertEqual(store.inputs["born_untouched"] as? Bool, true, "and marked untouched")
        XCTAssertFalse(CtaDependencies.met(button: button, blocks: [block], inputValues: store.inputs), "an untouched default does not satisfy the gate")
        var unmarked = store.inputs; unmarked.removeValue(forKey: "born_untouched")
        XCTAssertTrue(CtaDependencies.met(button: button, blocks: [block], inputValues: unmarked), "control: the same answer, chosen, holds")
        let day = try wheel("Day", view)
        day.accessibilityIncrement()
        host.settle()
        XCTAssertEqual(store.inputs["born"] as? String, "2000-01-02", "the move is stored")
        XCTAssertNil(store.inputs["born_untouched"], "a moved wheel is no longer untouched")
        XCTAssertTrue(CtaDependencies.met(button: button, blocks: [block], inputValues: store.inputs), "the moved wheel satisfies the gate")
    }
}
