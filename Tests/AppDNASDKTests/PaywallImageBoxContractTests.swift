import XCTest
import CoreGraphics
@testable import AppDNASDK

/// The shared paywall image box contract (`render-contract/paywall_image_box.contract.json`: a paywall image section
/// with an aspect ratio, the ratio wins and the height is a maximum), every case through the REAL resolver. The pixels
/// are measured in `PaywallImageRatioBoxRenderTests`.
final class PaywallImageBoxContractTests: XCTestCase {
    func testEveryContractCase() throws {
        let root = try XCTUnwrap(SharedFixtureTests.fixturesRootURL(), "packages/sdk-shared-fixtures is found")
        let data = try Data(contentsOf: root.appendingPathComponent("render-contract/paywall_image_box.contract.json"))
        let contract = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let cases = try XCTUnwrap(contract["cases"] as? [[String: Any]])
        XCTAssertGreaterThanOrEqual(cases.count, 8, "the contract's cases are read")
        for c in cases {
            let id = c["id"] as? String ?? "?"
            let expect = try XCTUnwrap(c["expect"] as? [String: Any], id)
            let box = try XCTUnwrap(PaywallImageRatioBox.resolve(columnWidth: CGFloat((c["column_width"] as? NSNumber)?.doubleValue ?? 0),
                                                                 height: (c["height"] as? NSNumber)?.doubleValue,
                                                                 aspectRatio: c["aspect_ratio"] as? String,
                                                                 hasPicture: !((c["image_url"] as? String)?.isEmpty ?? false)), "\(id): a box")
            XCTAssertEqual(Double(box.width), (expect["width"] as? NSNumber)?.doubleValue ?? -1, accuracy: 1, "\(id) width")
            XCTAssertEqual(Double(box.height), (expect["height"] as? NSNumber)?.doubleValue ?? -1, accuracy: 1, "\(id) height")
            XCTAssertEqual(Double(box.minX), (expect["x"] as? NSNumber)?.doubleValue ?? -1, accuracy: 1, "\(id) x")
        }
        XCTAssertNil(PaywallImageRatioBox.resolve(columnWidth: 345, height: 240, aspectRatio: nil), "no ratio: not a ratio box")
        XCTAssertNil(PaywallImageRatioBox.resolve(columnWidth: 345, height: 240, aspectRatio: "1:1", bleed: true), "bleed keeps its band")
        XCTAssertNil(PaywallImageRatioBox.resolve(columnWidth: 345, height: 240, aspectRatio: "1:1", heroTop: true), "a bleed_top hero keeps its band")
        XCTAssertNil(PaywallImageRatioBox.resolve(columnWidth: 345, height: 240, aspectRatio: "1:1", imageFrame: "phone"), "a phone frame keeps its frame")
    }
}
