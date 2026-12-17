// CenterZoneImageInsetRenderTests.swift
//
// #3474: an `image` block (`image_fit` cover, `corner_radius` 16, no bleed) on a step whose blocks are ALL in the
// CENTER zone, rendered in the REAL step container (`OnboardingFlowHost` → `ThreeZoneStepLayout`, which takes its
// `onlyCenterContent` branch) at phone size. The picture is a wide landscape (800 x 100 at a 100 pt height), so a
// cover box that sized itself to fill BOTH proposed dimensions would be 800 pt wide.
//
// What Android and the console preview draw for the same block, and so what this pins on iOS: the picture fills the
// step COLUMN (inset by the step's side padding, never the screen), and its corners are rounded (the top-left corner
// pixel is the page, not the picture).
//
// Before the fix iOS drew it from x = 0 to the window's width with square corners; the top-zone control drew it
// inset. NEGATIVE CONTROL: the same center-zone block authored `field_config.bleed_sides: true` IS edge to edge with
// square corners, so the inset assertions must FAIL for it (`XCTExpectFailure`, strict); had they passed, this harness
// could not tell an inset image from a bled one.
//
// The picture is served from `URLCache.shared` exactly as `AlignedImageFitRenderTests` does (a device's prefetch).
// All content is synthetic.
//
// © 2026 AppDNA AI, Inc.

import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

@MainActor
final class CenterZoneImageInsetRenderTests: XCTestCase {

    private typealias Host = TwoScreenLayoutRenderTests.Host

    private static let pictureHex = "#FF00FF"
    private static let pictureSize = CGSize(width: 800, height: 100)
    private static let blockHeight = 100

    override func tearDown() {
        SessionDataStore.shared.clearAll()
        super.tearDown()
    }

    private static func picturePNG() throws -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: pictureSize, format: format).image { ctx in
            UIColor(red: 1, green: 0, blue: 1, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: pictureSize))
        }
        return try XCTUnwrap(image.pngData(), "CONTROL: the synthetic picture encodes")
    }

    private static func installSDKImageCache() {
        guard let probe = URL(string: "data:,image-cache-install") else { return }
        let done = XCTestExpectation(description: "prefetcher ready")
        ImagePreloader.prefetch(urls: [probe], timeout: 1) { done.fulfill() }
        _ = XCTWaiter.wait(for: [done], timeout: 3)
    }

    private static func cachedPictureURL() throws -> URL {
        installSDKImageCache()
        let url = try XCTUnwrap(URL(string: "https://assets.example.com/synthetic/\(UUID().uuidString).png"))
        let response = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                                     headerFields: ["Content-Type": "image/png", "Cache-Control": "max-age=3600"]))
        URLCache.shared.storeCachedResponse(CachedURLResponse(response: response, data: try picturePNG()), for: URLRequest(url: url))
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
    private func flow(imageURL: URL, zone: String?, bleedSides: Bool = false) throws -> OnboardingFlowConfig {
        let zoneKey = zone.map { ##","zone":"\##($0)""## } ?? ""
        let bleed = bleedSides ? ##","field_config":{"bleed_sides":true}"## : ""
        let image = ##"{"id":"hero","type":"image","image_url":"\##(imageURL.absoluteString)","image_fit":"cover","height":\##(Self.blockHeight),"corner_radius":16"## + zoneKey + bleed + "}"
        let text = ##"{"id":"t","type":"text","text":"Synthetic caption""## + zoneKey + "}"
        let json = ##"{"id":"center_zone_image","name":"Center zone image","version":1,"settings":{"show_progress":false,"allow_back":false,"dismiss_allowed":false,"background":{"type":"color","color":"#FFFFFF"}},"steps":[{"id":"s_img","type":"custom","config":{"background":{"type":"color","value":"#FFFFFF"},"content_blocks":["##
            + image + "," + text + ##"]}},{"id":"s_end","type":"welcome","config":{"title":"End"}}]}"##
        return try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
    }

    private struct Drawn {
        let box: CGRect?
        let windowWidth: CGFloat
        /// Whether the pixel one point inside the box's top-left corner is the picture.
        let cornerIsPicture: Bool
        /// Whether the pixel at the box's left edge, half way down, is the picture (the control for the corner read).
        let leftMidIsPicture: Bool
    }

    private func draw(_ label: String, zone: String?, bleedSides: Bool = false) throws -> Drawn {
        let url = try Self.cachedPictureURL()
        let h = Host(onboarding(try flow(imageURL: url, zone: zone, bleedSides: bleedSides)), TwoScreenLayoutRenderTests.phone)
        defer { h.close() }
        h.spin(0.8)
        h.settle()
        let box = h.colourBox(Self.pictureHex, tolerance: 12)
        let px = Self.pixels(h)
        func isPicture(_ x: Int, _ y: Int) -> Bool {
            guard x >= 0, y >= 0, x < px.w, y < px.h else { return false }
            let i = (y * px.w + x) * 4
            return abs(Int(px.data[i]) - 255) <= 12 && Int(px.data[i + 1]) <= 12 && abs(Int(px.data[i + 2]) - 255) <= 12
        }
        let corner = box.map { isPicture(Int($0.minX) + 1, Int($0.minY) + 1) } ?? false
        let leftMid = box.map { isPicture(Int($0.minX) + 1, Int($0.midY)) } ?? false
        func f(_ v: CGFloat) -> String { String(format: "%.1f", Double(v)) }
        NSLog("%@", "[center-zone-image] \(label) picture=\(box.map { "x=\(f($0.minX))..\(f($0.maxX)) w=\(f($0.width)) h=\(f($0.height))" } ?? "NOT DRAWN") corner-is-picture=\(corner) left-mid-is-picture=\(leftMid) window=\(f(h.window.bounds.width))")
        return Drawn(box: box, windowWidth: h.window.bounds.width, cornerIsPicture: corner, leftMidIsPicture: leftMid)
    }

    private static func pixels(_ h: Host) -> (data: [UInt8], w: Int, h: Int) {
        let size = h.window.bounds.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in h.host.view.layer.render(in: ctx.cgContext) }
        guard let cg = image.cgImage else { return ([], 0, 0) }
        let w = cg.width, hgt = cg.height
        var px = [UInt8](repeating: 0, count: w * hgt * 4)
        guard let ctx = CGContext(data: &px, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return ([], 0, 0) }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        return (px, w, hgt)
    }

    /// The expectation for an un-bled cover image: the step column, `height` tall, rounded. Non-throwing, so the
    /// negative control can run exactly these assertions under `XCTExpectFailure`.
    private func assertInsetAndRounded(_ d: Drawn, _ label: String) {
        guard let box = d.box else { return XCTFail("\(label): the picture is not drawn") }
        let inset = CGFloat(BlockFullBleed.stepHorizontalInset(screenWidth: Double(d.windowWidth)))
        XCTAssertEqual(box.minX, inset, accuracy: 2, "\(label): the picture starts at x=\(box.minX), not the step inset \(inset)")
        XCTAssertEqual(box.width, d.windowWidth - 2 * inset, accuracy: 2, "\(label): the picture is \(box.width) wide, not the column's \(d.windowWidth - 2 * inset)")
        // `height` is a maximum: in the top zone this 8:1 picture keeps its ratio (column / 8, as the console draws it);
        // its height is not what #3474 is about (#3477 tracks the platforms' difference there).
        XCTAssertGreaterThan(box.height, 20, "\(label): the picture is \(box.height) tall")
        XCTAssertLessThanOrEqual(box.height, CGFloat(Self.blockHeight) + 2, "\(label): the picture is \(box.height) tall, over its height \(Self.blockHeight)")
        XCTAssertTrue(d.leftMidIsPicture, "\(label) CONTROL: the picture's own left edge reads as the picture")
        XCTAssertFalse(d.cornerIsPicture, "\(label): the top-left corner is square (corner_radius 16 not applied)")
    }

    /// #3474: the reported case. Every block in the CENTER zone.
    func testACenterZoneCoverImageIsDrawnInTheColumnWithRoundedCorners() throws {
        assertInsetAndRounded(try draw("center", zone: "center"), "center zone")
    }

    /// CONTROL: the same block in the default top zone (the welcome / loading / preview steps of the report), drawn
    /// inset and rounded before and after the fix.
    func testTheSameImageInTheTopZoneIsDrawnInTheColumnWithRoundedCorners() throws {
        assertInsetAndRounded(try draw("top", zone: nil), "top zone")
    }

    /// NEGATIVE CONTROL: authored `bleed_sides`, the center-zone image IS edge to edge and square, so the inset
    /// assertions fail. Strict: if they passed, the harness could not see the defect it pins.
    func testTheInsetAssertionFailsForABledImage() throws {
        let d = try draw("center+bleed", zone: "center", bleedSides: true)
        let box = try XCTUnwrap(d.box, "CONTROL: the bled picture is drawn")
        XCTAssertEqual(box.minX, 0, accuracy: 2, "CONTROL: a bled image starts at the screen edge")
        XCTAssertEqual(box.width, d.windowWidth, accuracy: 2, "CONTROL: a bled image spans the screen")
        XCTExpectFailure("a bled image is neither inset nor rounded") {
            assertInsetAndRounded(d, "bled")
        }
    }
}
