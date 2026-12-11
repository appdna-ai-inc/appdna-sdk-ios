import XCTest
import CoreGraphics
@testable import AppDNASDK

/// The shared image box contract (`render-contract/image_box.contract.json`: an image with an aspect ratio and a height,
/// the ratio wins and the height is a maximum), every case through the REAL resolver the image block reads. The pixels
/// are measured in `ImageRatioBoxRenderTests`.
final class ImageBoxContractTests: XCTestCase {
    /// Every case of the shared contract through the REAL resolver the image block reads (`ImageRatioBox`).
    func testEveryContractCase() throws {
        let root = try XCTUnwrap(SharedFixtureTests.fixturesRootURL(), "packages/sdk-shared-fixtures is found")
        let data = try Data(contentsOf: root.appendingPathComponent("render-contract/image_box.contract.json"))
        let contract = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let cases = try XCTUnwrap(contract["cases"] as? [[String: Any]])
        XCTAssertGreaterThanOrEqual(cases.count, 14, "the contract's cases are read")
        for c in cases {
            let id = c["id"] as? String ?? "?"
            let expect = try XCTUnwrap(c["expect"] as? [String: Any], id)
            let box = try XCTUnwrap(ImageRatioBox.resolve(columnWidth: CGFloat((c["column_width"] as? NSNumber)?.doubleValue ?? 0),
                                                          height: (c["height"] as? NSNumber)?.doubleValue,
                                                          aspectRatio: c["aspect_ratio"] as? String,
                                                          elementWidth: (c["element_width"] as? String) ?? (c["element_width"] as? NSNumber).map { "\($0)" },
                                                          imageFrame: c["image_frame"] as? String), "\(id): a ratio box")
            XCTAssertEqual(Double(box.width), (expect["width"] as? NSNumber)?.doubleValue ?? -1, accuracy: 1, "\(id) width")
            XCTAssertEqual(Double(box.height), (expect["height"] as? NSNumber)?.doubleValue ?? -1, accuracy: 1, "\(id) height")
            XCTAssertEqual(Double(box.minX), (expect["x"] as? NSNumber)?.doubleValue ?? -1, accuracy: 1, "\(id) x")
        }
        XCTAssertNil(ImageRatioBox.resolve(columnWidth: 345, height: 200, aspectRatio: nil), "no ratio: not a ratio box")
        XCTAssertNil(ImageRatioBox.resolve(columnWidth: 345, height: 200, aspectRatio: "auto"), "auto: not a ratio box")
        let sized = try XCTUnwrap(ImageRatioBox.resolve(columnWidth: 345, height: 120, aspectRatio: "16:9", elementWidth: "120px"), "a set width is a ratio box too")
        XCTAssertEqual(Double(sized.width), 120, accuracy: 0.1, "a set width caps the width")
        XCTAssertEqual(Double(sized.height), 67.5, accuracy: 0.1, "the ratio holds inside a set width")
        XCTAssertNil(ImageRatioBox.resolve(columnWidth: 345, height: 24, aspectRatio: "1:1", elementWidth: "24px"), "an icon width keeps its square")
        XCTAssertNil(ImageRatioBox.resolve(columnWidth: 345, height: 200, aspectRatio: "1:1", imageFrame: "glow"), "a frame keeps its sizing")
    }
}
