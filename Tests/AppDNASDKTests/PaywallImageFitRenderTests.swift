// PaywallImageFitRenderTests.swift
//
// A paywall `image` section authored `image_fit: "contain"` draws the WHOLE picture inside its box, as
// the console previews it. iOS always drew it `.aspectRatio(contentMode: .fill)` and clipped, so a short strip (a row
// of rating stars, 16 high) was blown up to the column width and only the middle slice of each star showed: a row of
// wide trapezoids.
//
// Read off a real `PaywallRenderer` in a key window (the `PaywallLayoutLooksRenderTests` harness) with a local 5:1
// picture (a solid colour nothing else on the page uses), served from `URLCache.shared` the way a prefetched image is.
// Each case renders a pair: the look, and the `cover` CONTROL (today's look), so the measurement sees the difference.
//
// NEGATIVE CONTROL: the harness must see the picture at all; under `cover` it spans the column width.
//
// All content is synthetic.
//
// © 2026 AppDNA AI, Inc.

import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

@MainActor
final class PaywallImageFitRenderTests: XCTestCase {

    private let size = CGSize(width: 393, height: 852)
    /// The page's side padding (the default 24): the column is 345 wide.
    private let column: CGFloat = 393 - 2 * PaywallPage.defaultPadding
    private static let pictureSize = CGSize(width: 500, height: 100)   // 5:1, like a row of five stars
    private let pictureHex = "#FF00AA"

    // MARK: harness

    private static func picturePNG() throws -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: pictureSize, format: format).image { ctx in
            UIColor(red: 1, green: 0, blue: 0xAA / 255.0, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: pictureSize))
        }
        return try XCTUnwrap(image.pngData(), "CONTROL: the synthetic picture encodes")
    }

    /// The SDK installs its own image cache as `URLCache.shared` the first time the prefetcher runs; store the picture after.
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

    private func config(url: URL, height: Int, fit: String?) throws -> PaywallConfig {
        let f = fit.map { "\"image_fit\": \"\($0)\"," } ?? ""
        let json = """
        {
          "id": "render_image_fit",
          "layout": {
            "type": "stack",
            "background": { "type": "color", "value": "#FFFFFF" },
            "sections": [
              { "type": "image", "config": { \(f) "image_url": "\(url.absoluteString)", "height": \(height), "corner_radius": 0 } },
              { "type": "header", "config": { "title": "BELOW", "title_style": { "color": "#0000FF", "font_size": 30 } } }
            ]
          }
        }
        """
        return try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
    }

    private func render(_ config: PaywallConfig) -> UIImage {
        let paywall = PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
        let host = UIHostingController(rootView: AnyView(paywall.frame(width: size.width, height: size.height)))
        host.view.bounds = CGRect(origin: .zero, size: size)
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        return SettledRender.image(of: host.view, size: size, minimum: 0.6)
    }

    /// The bounding box (points) of every pixel within `tolerance` of `hex`, or nil.
    private func box(_ image: UIImage, colour hex: String, tolerance: Int = 40) -> CGRect? {
        guard let cg = image.cgImage else { return nil }
        let want = hex.dropFirst()
        let r = Int(want.prefix(2), radix: 16) ?? 0, g = Int(want.dropFirst(2).prefix(2), radix: 16) ?? 0
        let b = Int(want.dropFirst(4).prefix(2), radix: 16) ?? 0
        let w = cg.width, h = cg.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
        for y in 0..<h { for x in 0..<w {
            let i = (y * w + x) * 4
            if abs(Int(px[i]) - r) <= tolerance, abs(Int(px[i + 1]) - g) <= tolerance, abs(Int(px[i + 2]) - b) <= tolerance {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        } }
        guard maxX >= 0 else { return nil }
        let s = CGFloat(w) / size.width
        return CGRect(x: CGFloat(minX) / s, y: CGFloat(minY) / s, width: CGFloat(maxX - minX + 1) / s, height: CGFloat(maxY - minY + 1) / s)
    }

    // MARK: cases

    /// A 5:1 strip in a section 40 high: `contain` draws it whole (200 x 40), centred in the column; the `cover` CONTROL
    /// crops it to the whole column width (345 x 40), which is the defect (each star blown up to the column).
    func testContainDrawsTheWholeStripCentredAndCoverCropsIt() throws {
        let url = try Self.cachedPictureURL()
        guard let cover = box(render(try config(url: url, height: 40, fit: nil)), colour: pictureHex) else {
            return XCTFail("NEGATIVE CONTROL: the harness must see the picture under cover")
        }
        XCTAssertEqual(cover.width, column, accuracy: 3, "CONTROL cover: the strip is cropped to the column width (\(cover))")
        XCTAssertEqual(cover.height, 40, accuracy: 2, "CONTROL cover: the authored height (\(cover))")

        let contain = try XCTUnwrap(box(render(try config(url: url, height: 40, fit: "contain")), colour: pictureHex),
                                    "contain: the picture draws")
        XCTAssertEqual(contain.width, 200, accuracy: 3, "contain: the whole 5:1 strip, 5 x its 40 height (\(contain))")
        XCTAssertEqual(contain.height, 40, accuracy: 2, "contain: as tall as the box (\(contain))")
        XCTAssertEqual(contain.midX, size.width / 2, accuracy: 3, "contain: centred in the column (\(contain))")
        XCTAssertLessThan(contain.width, cover.width - 100, "contain is far narrower than the cropped cover")
    }

    /// In a section 200 high, a 5:1 strip at the column width is ~71 high: `contain` hugs it, as the console's
    /// `maxHeight` box does, so the next section follows right below the picture instead of after a 200-high box.
    /// Not a red/green case on iOS: `cover` already sized its box min(column / ratio, height) here (the Mac red run on
    /// the cover mutant measured the same 70.7). It pins that `contain`, drawn through `PaywallPictureBox`, keeps it.
    /// The gap to the next title is the header's own top padding and line ascent (~63 measured), far below a 200 box.
    func testContainHugsThePictureUpToTheAuthoredHeight() throws {
        let url = try Self.cachedPictureURL()
        let page = render(try config(url: url, height: 200, fit: "contain"))
        let contain = try XCTUnwrap(box(page, colour: pictureHex))
        XCTAssertEqual(contain.width, column, accuracy: 3, "contain: the strip at the column width (\(contain))")
        XCTAssertEqual(contain.height, column / 5, accuracy: 3, "contain: its own height at the column width (\(contain))")
        let below = try XCTUnwrap(box(page, colour: "#0000FF"), "CONTROL: the next section's title draws")
        XCTAssertLessThan(below.minY - contain.maxY, 100, "contain: the next section follows the picture, not a 200-high box (\(contain) / \(below))")
    }

    func testFillStretchesToTheBox() throws {
        let url = try Self.cachedPictureURL()
        let fill = try XCTUnwrap(box(render(try config(url: url, height: 40, fit: "fill")), colour: pictureHex))
        XCTAssertEqual(fill.width, column, accuracy: 3, "fill: the column width (\(fill))")
        XCTAssertEqual(fill.height, 40, accuracy: 2, "fill: the authored height (\(fill))")
    }
}
