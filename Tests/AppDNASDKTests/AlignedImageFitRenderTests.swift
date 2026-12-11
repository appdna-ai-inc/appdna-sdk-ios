// AlignedImageFitRenderTests.swift
//
// A FILLED, centred `image` block with no `element_width`, rendered in the REAL step container
// (`OnboardingFlowHost` → `ThreeZoneStepLayout`) at phone size, once per `image_fit`. Reads the box the
// PICTURE is drawn in, not the block's frame.
//
// What the console preview draws for the same block (and so what this pins on iOS):
//   - `cover` (the default): the full step column, `height` tall;
//   - `contain` / `fit` / `none`: the picture at its own size, centred.
//
// The picture is served the way a prefetched image is: its bytes are put in `URLCache.shared` for its URL, which
// `BundledAsyncPhaseImage` reads synchronously before it would go to the network. So the test needs no network and
// the image reaches the `.success` phase the same way it does on a device after the prefetch.
//
// NEGATIVE CONTROL: the same `cover` block whose URL is NOT cached and cannot load (a non-routable host). The image
// never reaches `.success`, and the picture's colour must not be found: if it were, the harness would be reading
// something other than the picture, and the positive cases would prove nothing.
//
// All content is synthetic: a solid 160x100 picture in a colour nothing else on the step uses.
//
// © 2026 AppDNA AI, Inc.

import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

@MainActor
final class AlignedImageFitRenderTests: XCTestCase {

    private typealias Host = TwoScreenLayoutRenderTests.Host

    private static let pictureHex = "#FF00FF"
    private static let pictureSize = CGSize(width: 160, height: 100)
    private static let blockHeight = 100

    override func tearDown() {
        SessionDataStore.shared.clearAll()
        super.tearDown()
    }

    /// A solid picture at scale 1 (so 160x100 pixels is 160x100 points), as PNG bytes.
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

    /// The SDK installs its own image cache as `URLCache.shared` the first time the prefetcher is used, and the
    /// renderer reads that one. A picture stored before then sits in a cache that is about to be replaced, so the first
    /// image in a run went to the network and drew the failure placeholder. Install it first, through the prefetcher
    /// (a `data:` URL needs no network), so the picture is stored where a device's prefetch stores it.
    private static func installSDKImageCache() {
        guard let probe = URL(string: "data:,image-cache-install") else { return }
        let done = XCTestExpectation(description: "prefetcher ready")
        ImagePreloader.prefetch(urls: [probe], timeout: 1) { done.fulfill() }
        _ = XCTWaiter.wait(for: [done], timeout: 3)
    }

    /// Puts the picture in the shared URL cache for a fresh URL, as the prefetch does, and returns that URL.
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

    private func flow(imageURL: URL, fit: String?) throws -> OnboardingFlowConfig {
        let fitKey = fit.map { ##","image_fit":"\##($0)""## } ?? ""
        let block = ##"{"id":"img","type":"image","image_url":"\##(imageURL.absoluteString)","horizontal_align":"center","height":\##(Self.blockHeight)\##(fitKey)}"##
        let json = ##"{"id":"image_fit_shape","name":"Image fit shape","version":1,"settings":{"show_progress":false,"allow_back":false,"dismiss_allowed":false,"background":{"type":"color","color":"#FFFFFF"}},"steps":[{"id":"s_img","type":"custom","config":{"background":{"type":"color","value":"#FFFFFF"},"content_blocks":["##
            + block + ##"]}},{"id":"s_end","type":"welcome","config":{"title":"End"}}]}"##
        return try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
    }

    /// The picture's painted box for one `image_fit`, settled, or nil when the picture's colour is not drawn.
    private func pictureBox(url: URL, fit: String?, cached: Bool = true) throws -> (box: CGRect?, width: CGFloat) {
        let h = Host(onboarding(try flow(imageURL: url, fit: fit)), TwoScreenLayoutRenderTests.phone)
        defer { h.close() }
        h.spin(0.8)
        h.settle()
        let box = h.colourBox(Self.pictureHex, tolerance: 12)
        func f(_ v: CGFloat) -> String { String(format: "%.1f", Double(v)) }
        let ink = Self.inkBox(h)
        let stillCached = URLCacheImageResolver.resolve(url) != nil
        NSLog("%@", "[image-fit] fit=\(fit ?? "(default)") cache-after-render=\(stillCached)")
        if cached { XCTAssertTrue(stillCached, "CONTROL fit=\(fit ?? "(default)"): the picture left the cache the renderer reads; the render went to the network") }
        NSLog("%@", "[image-fit] fit=\(fit ?? "(default)") picture=\(box.map { "x=\(f($0.minX))..\(f($0.maxX)) w=\(f($0.width)) h=\(f($0.height))" } ?? "NOT DRAWN") ink=\(ink) window=\(f(h.window.bounds.width))")
        return (box, h.window.bounds.width)
    }

    /// Diagnostic: the box of every pixel that is not the white page, and the colour at its centre.
    private static func inkBox(_ h: Host) -> String {
        let size = h.window.bounds.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in h.host.view.layer.render(in: ctx.cgContext) }
        guard let cg = image.cgImage else { return "no-render" }
        let w = cg.width, hgt = cg.height
        var px = [UInt8](repeating: 0, count: w * hgt * 4)
        guard let ctx = CGContext(data: &px, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return "no-ctx" }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        var minX = Int.max, maxX = -1, minY = Int.max, maxY = -1
        for y in 0..<hgt { for x in 0..<w {
            let i = (y * w + x) * 4
            if px[i] < 235 || px[i + 1] < 235 || px[i + 2] < 235 { minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y) }
        } }
        guard maxX >= 0 else { return "none" }
        let cx = (minX + maxX) / 2, cy = (minY + maxY) / 2, i = (cy * w + cx) * 4
        return "x=\(minX)..\(maxX) y=\(minY)..\(maxY) centre=rgb(\(px[i]),\(px[i + 1]),\(px[i + 2]))"
    }

    private func column(_ width: CGFloat) -> (inset: CGFloat, width: CGFloat) {
        let inset = CGFloat(BlockFullBleed.stepHorizontalInset(screenWidth: Double(width)))
        return (inset, width - 2 * inset)
    }

    /// The `cover` expectation: the picture fills the step column, `height` tall. Non-throwing, so the negative
    /// control can run exactly these assertions under `XCTExpectFailure`.
    private func assertFillsColumn(_ r: (box: CGRect?, width: CGFloat), _ label: String) {
        guard let box = r.box else { return XCTFail("\(label): the picture is not drawn") }
        let col = column(r.width)
        XCTAssertEqual(box.minX, col.inset, accuracy: 2, "\(label): the picture starts at \(box.minX), not the step inset \(col.inset)")
        XCTAssertEqual(box.width, col.width, accuracy: 2, "\(label): the picture is \(box.width) wide, not the column's \(col.width)")
        XCTAssertEqual(box.height, CGFloat(Self.blockHeight), accuracy: 2, "\(label): the picture is \(box.height) tall")
    }

    func testCoverFillsTheStepColumn() throws {
        for fit in [nil, "cover"] as [String?] {
            assertFillsColumn(try pictureBox(url: try Self.cachedPictureURL(), fit: fit), "fit=\(fit ?? "(default)")")
        }
    }

    func testContainFitAndNoneDrawThePictureAtItsOwnSizeCentred() throws {
        for fit in ["contain", "fit", "none"] {
            let r = try pictureBox(url: try Self.cachedPictureURL(), fit: fit)
            guard let box = r.box else { XCTFail("fit=\(fit): the picture is not drawn"); continue }
            XCTAssertEqual(box.width, Self.pictureSize.width, accuracy: 2, "fit=\(fit): the picture is \(box.width) wide, not its own \(Self.pictureSize.width)")
            XCTAssertEqual(box.height, Self.pictureSize.height, accuracy: 2, "fit=\(fit): the picture is \(box.height) tall")
            XCTAssertEqual(box.midX, r.width / 2, accuracy: 2, "fit=\(fit): the picture is not centred (mid x \(box.midX) of \(r.width))")
        }
    }

    /// NEGATIVE CONTROL: the `cover` assertions FAIL for a picture that never loads. `XCTExpectFailure` is strict: had
    /// the harness found the picture's colour anyway, this test would fail, and the positive cases would prove nothing.
    func testTheCoverAssertionFailsForAPictureThatNeverLoads() throws {
        let never = try XCTUnwrap(URL(string: "https://10.255.255.1/synthetic/\(UUID().uuidString).png"))
        XCTAssertNil(URLCacheImageResolver.resolve(never), "CONTROL: the never-loading URL is not in the cache")
        let r = try pictureBox(url: never, fit: "cover", cached: false)
        XCTAssertNil(r.box, "the picture's colour was found for an image that cannot have loaded")
        XCTExpectFailure("a picture that never loads cannot fill the column") {
            assertFillsColumn(r, "never-loading cover")
        }
    }
}
