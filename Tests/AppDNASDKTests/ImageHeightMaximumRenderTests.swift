// ImageHeightMaximumRenderTests.swift
//
// #3477 (owner, 17 Dec: an image block's `height` is a MAXIMUM that keeps the picture's proportions). An `image` block
// with no aspect ratio and no fixed size, rendered in the REAL step container (`OnboardingFlowHost`) at phone size, in
// the default TOP zone and in a step whose blocks are all in the CENTER zone (which proposes a concrete height to its
// children). Each picture is one solid colour, so its drawn box is read off the pixels.
//
//   - an 8:1 banner (800 x 100) at `height` 100: the column's width and column / 8 tall, in BOTH zones. Before the fix
//     the centre zone drew it 99 pt tall (the flexible `.frame(maxHeight:)` took the proposed height) and the top zone
//     41 pt;
//   - the same banner drawn `contain`: the same box;
//   - a 3:2 photo (600 x 400) at `height` 200: column / 1.5 is over 200, so the box stops at 200 and stays the column's
//     width (cover crops), in both zones.
//
// NEGATIVE CONTROL: the same banner with a px `element_width` and a `height` is a FIXED box (`ImageBlockBox`: exactly
// width x height, as the console draws it), so it is `height` tall and the ratio assertion must FAIL for it
// (`XCTExpectFailure`, strict); had it passed, this harness could not tell a kept ratio from a filled height.
//
// The pictures are served from `URLCache.shared` as `CenterZoneImageInsetRenderTests` does. All content is synthetic.
//
// © 2026 AppDNA AI, Inc.

import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

@MainActor
final class ImageHeightMaximumRenderTests: XCTestCase {

    private typealias Host = TwoScreenLayoutRenderTests.Host

    private static let pictureHex = "#FF00FF"

    override func tearDown() {
        SessionDataStore.shared.clearAll()
        super.tearDown()
    }

    private static func picturePNG(_ size: CGSize) throws -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor(red: 1, green: 0, blue: 1, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
        }
        return try XCTUnwrap(image.pngData(), "CONTROL: the synthetic picture encodes")
    }

    private static func installSDKImageCache() {
        guard let probe = URL(string: "data:,image-cache-install") else { return }
        let done = XCTestExpectation(description: "prefetcher ready")
        ImagePreloader.prefetch(urls: [probe], timeout: 1) { done.fulfill() }
        _ = XCTWaiter.wait(for: [done], timeout: 3)
    }

    private static func cachedPictureURL(_ size: CGSize) throws -> URL {
        installSDKImageCache()
        let url = try XCTUnwrap(URL(string: "https://assets.example.com/synthetic/\(UUID().uuidString).png"))
        let response = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                                     headerFields: ["Content-Type": "image/png", "Cache-Control": "max-age=3600"]))
        URLCache.shared.storeCachedResponse(CachedURLResponse(response: response, data: try picturePNG(size)), for: URLRequest(url: url))
        XCTAssertNotNil(URLCacheImageResolver.resolve(url), "CONTROL: the cached picture resolves the way the renderer reads it")
        return url
    }

    private func onboarding(_ flow: OnboardingFlowConfig) -> AnyView {
        AnyView(OnboardingFlowHost(
            flow: flow, delegate: nil, eventTracker: nil,
            onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in }, onStepSkipped: { _, _ in },
            onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in }
        ))
    }

    /// One step: the image, then a short text, both in `zone` (nil = the default top zone).
    private func flow(imageURL: URL, zone: String?, fit: String, height: Int, extra: String = "") throws -> OnboardingFlowConfig {
        let zoneKey = zone.map { ##","zone":"\##($0)""## } ?? ""
        let image = ##"{"id":"hero","type":"image","image_url":"\##(imageURL.absoluteString)","image_fit":"\##(fit)","height":\##(height),"corner_radius":0"## + extra + zoneKey + "}"
        let text = ##"{"id":"t","type":"text","text":"Synthetic caption""## + zoneKey + "}"
        let json = ##"{"id":"image_height_max","name":"Image height max","version":1,"settings":{"show_progress":false,"allow_back":false,"dismiss_allowed":false,"background":{"type":"color","color":"#FFFFFF"}},"steps":[{"id":"s_img","type":"custom","config":{"background":{"type":"color","value":"#FFFFFF"},"content_blocks":["##
            + image + "," + text + ##"]}},{"id":"s_end","type":"welcome","config":{"title":"End"}}]}"##
        return try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
    }

    /// The drawn picture's box and the step column's width.
    private func draw(_ label: String, picture: CGSize, zone: String?, fit: String = "cover", height: Int, extra: String = "") throws -> (box: CGRect?, column: CGFloat) {
        let url = try Self.cachedPictureURL(picture)
        let h = Host(onboarding(try flow(imageURL: url, zone: zone, fit: fit, height: height, extra: extra)), TwoScreenLayoutRenderTests.phone)
        defer { h.close() }
        h.spin(0.8)
        h.settle()
        let box = h.colourBox(Self.pictureHex, tolerance: 12)
        let inset = CGFloat(BlockFullBleed.stepHorizontalInset(screenWidth: Double(h.window.bounds.width)))
        let column = h.window.bounds.width - 2 * inset
        func f(_ v: CGFloat) -> String { String(format: "%.1f", Double(v)) }
        NSLog("%@", "[image-height-max] \(label) picture=\(box.map { "x=\(f($0.minX))..\(f($0.maxX)) w=\(f($0.width)) h=\(f($0.height))" } ?? "NOT DRAWN") column=\(f(column))")
        return (box, column)
    }

    /// The box is `expectedWidth` wide and `expectedHeight` tall (non-throwing, so the control can run it under
    /// `XCTExpectFailure`).
    private func assertBox(_ d: (box: CGRect?, column: CGFloat), width expectedWidth: CGFloat, height expectedHeight: CGFloat, _ label: String) {
        guard let box = d.box else { return XCTFail("\(label): the picture is not drawn") }
        XCTAssertEqual(box.width, expectedWidth, accuracy: 2, "\(label): the picture is \(box.width) wide, not \(expectedWidth)")
        XCTAssertEqual(box.height, expectedHeight, accuracy: 2, "\(label): the picture is \(box.height) tall, not \(expectedHeight)")
    }

    private static let banner = CGSize(width: 800, height: 100)
    private static let photo = CGSize(width: 600, height: 400)

    func testAWideBannerKeepsItsRatioInTheTopZone() throws {
        let d = try draw("banner top", picture: Self.banner, zone: nil, height: 100)
        assertBox(d, width: d.column, height: d.column / 8, "banner, top zone")
    }

    /// The reported half: the centre zone proposes a height, and the box must not take it.
    func testAWideBannerKeepsItsRatioInTheCenterZone() throws {
        let d = try draw("banner center", picture: Self.banner, zone: "center", height: 100)
        assertBox(d, width: d.column, height: d.column / 8, "banner, center zone")
    }

    func testAContainedBannerKeepsItsRatioInTheCenterZone() throws {
        let d = try draw("banner contain center", picture: Self.banner, zone: "center", fit: "contain", height: 100)
        assertBox(d, width: d.column, height: d.column / 8, "contained banner, center zone")
    }

    /// The maximum: a 3:2 photo would be column / 1.5 (> 200) tall, so it stops at 200 and stays the column's width.
    func testAPhotoStopsAtItsHeightAndFillsTheColumnInBothZones() throws {
        let top = try draw("photo top", picture: Self.photo, zone: nil, height: 200)
        assertBox(top, width: top.column, height: 200, "photo, top zone")
        let center = try draw("photo center", picture: Self.photo, zone: "center", height: 200)
        assertBox(center, width: center.column, height: 200, "photo, center zone")
    }

    /// NEGATIVE CONTROL: a px width with a height is a FIXED box, `height` tall whatever the picture's ratio, so the
    /// kept-ratio assertion fails for it. Strict: if it passed, this harness could not see a filled height.
    func testTheRatioAssertionFailsForAFixedBox() throws {
        let d = try draw("banner fixed 300x100", picture: Self.banner, zone: "center", height: 100, extra: ##","element_width":"300px""##)
        let box = try XCTUnwrap(d.box, "CONTROL: the fixed-box picture is drawn")
        XCTAssertEqual(box.height, 100, accuracy: 2, "CONTROL: a fixed box is its authored height")
        XCTExpectFailure("a fixed box does not keep the picture's ratio") {
            assertBox(d, width: 300, height: 300 / 8, "fixed box")
        }
    }
}
