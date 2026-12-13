// PaywallImageRatioBoxRenderTests.swift
//
// A paywall `image` section authored with an `aspect_ratio` draws a box of exactly that ratio, and its `height` (240
// when unset) is a maximum, centred in the column (shared contract `render-contract/paywall_image_box.contract.json`).
// Before, the ratio was not read: every phone drew a column-wide band at the height.
//
// Read off a real `PaywallRenderer` in a key window with a local landscape picture in a solid colour nothing else on
// the page uses. CONTROL: with no ratio the picture spans the column at the authored height.
//
// All content is synthetic.
//
// © 2026 AppDNA AI, Inc.

import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

@MainActor
final class PaywallImageRatioBoxRenderTests: XCTestCase {

    private let size = CGSize(width: 393, height: 852)
    /// The page's side padding (the default 24): the column is 345 wide.
    private let column: CGFloat = 393 - 2 * PaywallPage.defaultPadding
    private static let pictureSize = CGSize(width: 600, height: 400)   // a landscape photo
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

    private func config(url: URL, height: Int?, ratio: String?) throws -> PaywallConfig {
        let f = (ratio.map { "\"aspect_ratio\": \"\($0)\"," } ?? "") + (height.map { "\"height\": \($0)," } ?? "")
        let json = """
        {
          "id": "render_image_ratio",
          "layout": {
            "type": "stack",
            "background": { "type": "color", "value": "#FFFFFF" },
            "sections": [
              { "type": "image", "config": { \(f) "image_url": "\(url.absoluteString)", "corner_radius": 0 } },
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

    func testTheRatioWinsAndTheHeightIsAMaximum() throws {
        let url = try Self.cachedPictureURL()
        let control = try XCTUnwrap(box(render(try config(url: url, height: 150, ratio: nil)), colour: pictureHex),
                                    "NEGATIVE CONTROL: the harness sees the picture with no ratio")
        XCTAssertEqual(control.width, column, accuracy: 3, "CONTROL: no ratio is the column width (\(control))")
        XCTAssertEqual(control.height, 150, accuracy: 2, "CONTROL: no ratio is the authored height (\(control))")

        let cases: [(String, Int?, String, CGFloat, CGFloat)] = [
            ("1:1 no height", nil, "1:1", 240, 240),
            ("1:1 height 120", 120, "1:1", 120, 120),
            ("16:9 no height", nil, "16:9", column, column * 9 / 16),
            ("16:9 height 150", 150, "16:9", 150 * 16 / 9, 150),
            ("4:3 height 240", 240, "4:3", 320, 240),
        ]
        for (name, h, r, w, ht) in cases {
            let drawn = try XCTUnwrap(box(render(try config(url: url, height: h, ratio: r)), colour: pictureHex), "\(name): the picture draws")
            NSLog("[g10-pw-ratio] \(name) drawn=\(drawn)")
            XCTAssertEqual(drawn.width, w, accuracy: 3, "\(name): width (\(drawn))")
            XCTAssertEqual(drawn.height, ht, accuracy: 3, "\(name): height (\(drawn))")
            XCTAssertEqual(drawn.midX, size.width / 2, accuracy: 3, "\(name): centred in the column (\(drawn))")
        }
    }
}
