import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 WHERE A SURVEY QUESTION SITS, AND A QUESTION IMAGE BESIDE THE TITLE, through the REAL `SurveyContainerView` in a key
 window (`HostedStep`, 393 x 852). The decode and the rules are pinned by the shared fixtures
 `survey_question_alignment` and `survey_question_image_position`; this is the render half.

 A one-question fullscreen survey that fits: with no header and no progress bar the question is centred in the room
 above the buttons; under a header bar or the progress bar it starts at the top. Read from the question's own frame in
 the accessibility tree (a question that fits is not in a ScrollView). The image: a red PNG seeded in the URL cache;
 `image_position: trailing` draws it as a thumbnail to the RIGHT of the title (pixels), the default draws it ABOVE the
 title. Each check carries its control. Synthetic survey.
*/
@MainActor
final class SurveyQuestionLayoutRenderTests: XCTestCase {

    private static let imageURL = "https://cdn.example.com/synthetic/survey-layout-red.png"

    private func seedRedImage() {
        let png = UIGraphicsImageRenderer(size: CGSize(width: 60, height: 60)).image { c in
            UIColor.red.setFill(); c.fill(CGRect(x: 0, y: 0, width: 60, height: 60))
        }.pngData()!
        let url = URL(string: Self.imageURL)!
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "image/png"])!
        URLCache.shared.storeCachedResponse(CachedURLResponse(response: response, data: png), for: URLRequest(url: url))
    }

    private func survey(header: String? = nil, progress: Bool = false, image: String? = nil) throws -> HostedStep {
        let hdr = header.map { #", "header_title": "\#($0)""# } ?? ""
        let img = image.map { #", "image_url": "\#(Self.imageURL)", "image_position": "\#($0)""# } ?? ""
        let json = """
        { "name": "synthetic", "survey_type": "custom",
          "questions": [ { "id": "q1", "type": "yes_no", "text": "Was the visit easy?", "required": true\(img) } ],
          "trigger_rules": { "event": "e" },
          "appearance": { "presentation": "fullscreen", "dismiss_allowed": true, "show_progress": \(progress)\(hdr),
                          "theme": { "background_color": "#FFFFFF", "text_color": "#111111" } } }
        """
        let config = try JSONDecoder().decode(SurveyConfig.self, from: Data(json.utf8))
        let h = HostedStep(SurveyContainerView(config: config, completion: { _ in }).environment(\.colorScheme, .light))
        h.spin(1.0)
        _ = h.wait(HostedStep.lookupTimeout) { h.labels().contains { $0.contains("Was the visit easy?") } }
        return h
    }

    private func titleFrame(_ h: HostedStep) throws -> CGRect {
        try XCTUnwrap(h.elements().first { ($0.accessibilityLabel ?? "").contains("Was the visit easy?") }?.accessibilityFrame,
                      "no question title: \(h.labels())")
    }

    // MARK: alignment

    func testWithNoBarTheQuestionIsCentred() throws {
        let h = try survey(); defer { h.close() }
        let t = try titleFrame(h)
        print("[survey-layout] ios centre title=\(t)")
        XCTAssertGreaterThan(t.minY, 250, "centred in the room: the title starts well down the screen (\(t))")
    }

    func testUnderAHeaderBarTheQuestionStartsAtTheTop() throws {
        let h = try survey(header: "Highlights"); defer { h.close() }
        let t = try titleFrame(h)
        let header = try XCTUnwrap(h.elements().first { $0.accessibilityLabel == "Highlights" }?.accessibilityFrame)
        print("[survey-layout] ios header title=\(t) header=\(header)")
        XCTAssertLessThan(t.minY, 200, "under the header the question starts at the top (\(t))")
        XCTAssertGreaterThan(t.minY, header.maxY - 1, "below the header bar (\(header))")
    }

    func testUnderTheProgressBarTheQuestionStartsAtTheTop() throws {
        let h = try survey(progress: true); defer { h.close() }
        let t = try titleFrame(h)
        print("[survey-layout] ios progress title=\(t)")
        XCTAssertLessThan(t.minY, 200, "under the progress bar the question starts at the top (\(t))")
    }

    // MARK: image beside the title

    /// The red ink's horizontal and vertical extent in the frame.
    private func redExtent(_ h: HostedStep) throws -> (minX: CGFloat, maxX: CGFloat, minY: CGFloat, maxY: CGFloat)? {
        let img = SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.6, timeout: 6)
        let cg = try XCTUnwrap(img.cgImage)
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        let ctx = try XCTUnwrap(CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        var minX = w, maxX = -1, minY = hgt, maxY = -1
        for y in 0..<hgt { for x in 0..<w {
            let i = (y * w + x) * 4
            if buf[i] > 220 && buf[i + 1] < 40 && buf[i + 2] < 40 { minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y) }
        } }
        guard maxX >= 0 else { return nil }
        let s = 393 / CGFloat(w)
        return (CGFloat(minX) * s, CGFloat(maxX) * s, CGFloat(minY) * s, CGFloat(maxY) * s)
    }

    func testATrailingImageIsAThumbnailBesideTheTitle() throws {
        seedRedImage()
        let h = try survey(header: "Highlights", image: "trailing"); defer { h.close() }
        let t = try titleFrame(h)
        let red = try XCTUnwrap(try redExtent(h), "the thumbnail is drawn")
        print("[survey-layout] ios trailing red=\(red) title=\(t)")
        XCTAssertGreaterThan(red.minX, 393 / 2, "the thumbnail is on the right")
        XCTAssertEqual(red.maxX - red.minX, 56, accuracy: 4, "56pt wide")
        XCTAssertEqual(red.maxY - red.minY, 56, accuracy: 4, "56pt tall")
        XCTAssertLessThan(red.minY, t.maxY, "beside the title, not under it (title \(t))")
        XCTAssertGreaterThan(red.maxY, t.minY, "beside the title, not above it (title \(t))")
    }

    func testControlTheDefaultImageIsAboveTheTitle() throws {
        seedRedImage()
        let h = try survey(header: "Highlights", image: "top"); defer { h.close() }
        let t = try titleFrame(h)
        let red = try XCTUnwrap(try redExtent(h), "control harness: the image is drawn")
        print("[survey-layout] ios top red=\(red) title=\(t)")
        XCTAssertLessThanOrEqual(red.maxY, t.minY + 1, "above the title (title \(t))")
        XCTAssertGreaterThan(red.maxX - red.minX, 100, "a wide image, not a thumbnail")
    }
}
