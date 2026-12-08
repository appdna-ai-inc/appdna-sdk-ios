import XCTest
@testable import AppDNASDK

extension SharedFixtureTests {
    // resolve_number_wheel_rows REAL: `NumberWheelRows`, which `WheelPickerBlockView` sizes the drum and the row pitch
    // from and `WheelScrollView` insets its rows by. [height, end padding, row pitch] per case.
    func runNumberWheelRows(_ f: Fixture, _ h: Harness) {
        guard let cases = f.action.raw["cases"]?.arrayValue else {
            XCTFail("[\(f.id)] resolve_number_wheel_rows needs action.cases")
            return
        }
        h.state["results"] = cases.map { c -> Any in
            let o = c.objectValue ?? [:]
            let wheelHeight = o["wheel_height"]?.doubleValue
            let visibleItems = (o["visible_items"]?.doubleValue).map { Int($0) }
            guard let drum = NumberWheelRows.drumHeight(wheelHeight: wheelHeight, visibleItems: visibleItems),
                  let row = NumberWheelRows.rowPitch(visibleItems: visibleItems) else {
                XCTFail("[\(f.id)] a case without visible_items is the legacy drum (number_wheel_rows_legacy, Android only)")
                return NSNull()
            }
            return [Double(drum), Double(NumberWheelRows.endPadding(drum: drum, row: row)), Double(row)] as [Any]
        }
    }
}
