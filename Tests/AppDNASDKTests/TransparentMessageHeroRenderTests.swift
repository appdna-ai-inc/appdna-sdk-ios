// TransparentMessageHeroRenderTests.swift
//
// A message hero with REAL transparency (a cut-out illustration) is drawn on the message's own background: the
// modal card's `background_color`, the full-screen page's, and `dark.background_color` in the dark appearance. The
// image gate judges a transparent hero on exactly that colour, so what a phone draws behind the cut-out must be it,
// never a placeholder grey or white.
//
// The picture is served the way a prefetched image is (its bytes in the SDK's URL cache, as AlignedImageFitRenderTests
// does). Its left half is fully transparent and its right half a solid colour nothing else on the surface uses, so
// the test finds the picture (proof it loaded) and reads the pixel the transparent half covers.
//
// NEGATIVE CONTROL: the same surface with an OPAQUE picture whose left half is white (what a hero flattened onto
// white looks like). The same pixel must then read white: a harness that could not see the picture's left half would
// pass the positive cases for nothing.
//
// All content is synthetic.
//
// © 2026 AppDNA AI, Inc.

import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

@MainActor
final class TransparentMessageHeroRenderTests: XCTestCase {

    private typealias Host = TwoScreenLayoutRenderTests.Host

    private static let markerHex = "#FF00FF"
    private static let card = (r: 0x12, g: 0x34, b: 0x56)
    private static let darkCard = (r: 0x3A, g: 0x0A, b: 0x2A)

    /// 200x100 at scale 1: the left half `left` (clear by default), the right half the marker colour.
    private static func picturePNG(left: UIColor = .clear) throws -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let size = CGSize(width: 200, height: 100)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            left.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
            UIColor(red: 1, green: 0, blue: 1, alpha: 1).setFill(); ctx.fill(CGRect(x: 100, y: 0, width: 100, height: 100))
        }
        return try XCTUnwrap(image.pngData(), "CONTROL: the synthetic picture encodes")
    }

    private static func installSDKImageCache() {
        guard let probe = URL(string: "data:,image-cache-install") else { return }
        let done = XCTestExpectation(description: "prefetcher ready")
        ImagePreloader.prefetch(urls: [probe], timeout: 1) { done.fulfill() }
        _ = XCTWaiter.wait(for: [done], timeout: 3)
    }

    private static func cachedPictureURL(left: UIColor = .clear) throws -> URL {
        installSDKImageCache()
        let url = try XCTUnwrap(URL(string: "https://assets.example.com/synthetic/\(UUID().uuidString).png"))
        let response = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                                     headerFields: ["Content-Type": "image/png", "Cache-Control": "max-age=3600"]))
        URLCache.shared.storeCachedResponse(CachedURLResponse(response: response, data: try picturePNG(left: left)), for: URLRequest(url: url))
        XCTAssertNotNil(URLCacheImageResolver.resolve(url), "CONTROL: the cached picture resolves the way the renderer reads it")
        return url
    }

    private func content(_ url: URL, dark: Bool) throws -> MessageContent {
        let darkKey = dark ? ##","dark":{"background_color":"#3A0A2A"}"## : ""
        let json = ##"{"title":"A synthetic title","body":"A synthetic body","cta_text":"Primary action","image_url":"\##(url.absoluteString)","background_color":"#123456","text_color":"#FFFFFF"\##(darkKey)}"##
        return try JSONDecoder().decode(MessageContent.self, from: Data(json.utf8))
    }

    /// The RGB 30 pt left of the marker half, at its mid-height, once the picture is drawn; nil when it never draws.
    private func besideMarker(_ view: AnyView) -> (r: Int, g: Int, b: Int)? {
        let h = Host(view, TwoScreenLayoutRenderTests.phone)
        defer { h.close() }
        h.spin(0.8)
        h.settle()
        guard let box = h.colourBox(Self.markerHex, tolerance: 12) else { return nil }
        h.spin(0.3)
        let size = h.window.bounds.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in h.host.view.layer.render(in: ctx.cgContext) }
        guard let cg = image.cgImage else { return nil }
        let w = cg.width, hgt = cg.height
        var px = [UInt8](repeating: 0, count: w * hgt * 4)
        guard let ctx = CGContext(data: &px, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        let x = Int(box.minX) - 30, y = Int(box.midY)
        guard x >= 0, y >= 0, x < w, y < hgt else { return nil }
        let i = (y * w + x) * 4
        NSLog("%@", "[transparent-hero] marker x=\(box.minX)..\(box.maxX) y=\(box.minY)..\(box.maxY) beside=rgb(\(px[i]),\(px[i + 1]),\(px[i + 2]))")
        return (Int(px[i]), Int(px[i + 1]), Int(px[i + 2]))
    }

    private func assertNear(_ got: (r: Int, g: Int, b: Int)?, _ want: (r: Int, g: Int, b: Int), _ label: String) {
        guard let got else { return XCTFail("\(label): the picture never drew (marker colour not found)") }
        XCTAssert(abs(got.r - want.r) <= 10 && abs(got.g - want.g) <= 10 && abs(got.b - want.b) <= 10,
                  "\(label): behind the transparent half is rgb(\(got.r),\(got.g),\(got.b)), not rgb(\(want.r),\(want.g),\(want.b))")
    }

    func testTransparentHeroShowsTheModalCardColour() throws {
        let c = try content(try Self.cachedPictureURL(), dark: false)
        assertNear(besideMarker(AnyView(ModalView(content: c, onCTATap: {}, onDismiss: {}))), Self.card, "modal")
    }

    func testTransparentHeroShowsTheFullscreenPageColour() throws {
        let c = try content(try Self.cachedPictureURL(), dark: false)
        assertNear(besideMarker(AnyView(FullscreenView(content: c, onCTATap: {}, onDismiss: {}))), Self.card, "fullscreen")
    }

    func testInTheDarkAppearanceTheTransparentHeroShowsTheDarkCardColour() throws {
        let c = try content(try Self.cachedPictureURL(), dark: true).resolved(for: .dark)
        assertNear(besideMarker(AnyView(ModalView(content: c, onCTATap: {}, onDismiss: {}))), Self.darkCard, "dark modal")
    }

    /// An onboarding slot image (an `image` block) on a step that inherits the flow's background.
    func testTransparentOnboardingImageShowsTheStepBackground() throws {
        let url = try Self.cachedPictureURL()
        let block = ##"{"id":"hero","type":"image","image_url":"\##(url.absoluteString)","height":200}"##
        let json = ##"{"id":"transparent_hero","name":"Transparent hero","version":1,"settings":{"show_progress":false,"allow_back":false,"dismiss_allowed":false,"background":{"type":"color","color":"#101820"}},"steps":[{"id":"s_img","type":"custom","config":{"content_blocks":["##
            + block + ##"]}},{"id":"s_end","type":"welcome","config":{"title":"End"}}]}"##
        let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
        let view = AnyView(OnboardingFlowHost(
            flow: flow, delegate: nil, eventTracker: nil,
            onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in }, onStepSkipped: { _, _ in },
            onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in }
        ))
        assertNear(besideMarker(view), (0x10, 0x18, 0x20), "onboarding step")
    }

    /// NEGATIVE CONTROL: an opaque picture whose left half is white reads white at the same pixel.
    func testControlAnOpaqueWhiteLeftPictureReadsWhite() throws {
        let c = try content(try Self.cachedPictureURL(left: .white), dark: false)
        let got = besideMarker(AnyView(ModalView(content: c, onCTATap: {}, onDismiss: {})))
        assertNear(got, (255, 255, 255), "control (white left half)")
        XCTExpectFailure("white is not the card colour") { assertNear(got, Self.card, "control vs card") }
    }
}
