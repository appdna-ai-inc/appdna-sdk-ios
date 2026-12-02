import SwiftUI
import UIKit
import XCTest
@testable import AppDNASDK

/// #2737 — `field_config.wheel_column_order` fixes the order of the themed date wheel's columns and
/// `wheel_month_format: "full"` names the months in full, read back from the real wheel in a key window (each column's
/// VoiceOver label and value). RED before: the columns always took the locale's order (en_US: Month, Day, Year) and the
/// month drum always drew the short name. THE CONTROL: unset still draws Month, Day, Year with "Jan".
final class DateWheelColumnsLookRenderTests: XCTestCase {
    private var windows: [UIWindow] = []
    override func tearDown() {
        windows.forEach { $0.isHidden = true }
        windows.removeAll()
        super.tearDown()
    }

    private func columns(_ fc: [String: Any]) throws -> [(name: String, value: String)] {
        let json: [String: Any] = ["id": "w", "type": "date_wheel_picker", "field_id": "born", "picker_mode": "date", "highlight_color": "#FF0000",
                                   "default_date_value": "2000-01-01", "wheel_height": 200,
                                   "field_config": (["picker_variant": "wheel"] as [String: Any]).merging(fc) { _, new in new }]
        let block = try JSONDecoder().decode(ContentBlock.self, from: JSONSerialization.data(withJSONObject: json))
        var inputs: [String: Any] = [:]
        let binding = Binding<[String: Any]>(get: { inputs }, set: { inputs = $0 })
        let host = UIHostingController(rootView: AnyView(DateWheelPickerBlockView(block: block, inputValues: binding)
            .environment(\.calendar, Calendar(identifier: .gregorian))
            .environment(\.locale, Locale(identifier: "en_US"))
            .frame(width: 360, height: 260)))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 360, height: 260))
        window.rootViewController = host
        window.makeKeyAndVisible()
        windows.append(window)
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        host.view.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        var out: [WheelScrollView] = []
        func walk(_ v: UIView) { if let w = v as? WheelScrollView { out.append(w) }; v.subviews.forEach(walk) }
        walk(host.view)
        return out
            .sorted { $0.convert($0.bounds, to: nil).minX < $1.convert($1.bounds, to: nil).minX }
            .map { ($0.accessibilityLabel ?? "", $0.accessibilityValue ?? "") }
    }

    func testDayFirstWithFullMonthNames() throws {
        let c = try columns(["wheel_column_order": "dmy", "wheel_month_format": "full"])
        XCTAssertEqual(c.map(\.name), ["Day", "Month", "Year"])
        XCTAssertEqual(c.map(\.value), ["1", "January", "2000"])
    }

    func testYearFirst() throws {
        XCTAssertEqual(try columns(["wheel_column_order": "ymd"]).map(\.name), ["Year", "Month", "Day"])
    }

    func testTheControlUnsetKeepsTheLocaleOrderAndShortNames() throws {
        let c = try columns([:])
        XCTAssertEqual(c.map(\.name), ["Month", "Day", "Year"])
        XCTAssertEqual(c.first?.value, "Jan")
    }
}
