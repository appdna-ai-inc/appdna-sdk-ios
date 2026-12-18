import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 `background.image_pin_top`: a step's background picture stays at the top, as wide as the screen and as high as its own shape makes it,
 over the background's colour, through the REAL flow host. The red 400 x 300 picture ends at three quarters of the width on a short and
 on a tall phone. THE CONTROL: unset, it fills both. Mirrors Android `PicturePinTopRenderTest`.
*/
@MainActor
final class PicturePinTopRenderTests: XCTestCase {
    /// The SDK installs its own image cache as `URLCache.shared` the first time the prefetcher runs, and the renderer reads that one:
    /// a picture stored before then sits in a cache about to be replaced, and the step draws no picture at all. Installed first, as
    /// `AlignedImageFitRenderTests` does (a `data:` URL needs no network).
    private func installSDKImageCache() {
        guard let probe = URL(string: "data:,image-cache-install") else { return }
        let done = XCTestExpectation(description: "prefetcher ready")
        ImagePreloader.prefetch(urls: [probe], timeout: 1) { done.fulfill() }
        _ = XCTWaiter.wait(for: [done], timeout: 3)
    }

    private func picture() throws -> String {
        installSDKImageCache()
        let pic = CGSize(width: 400, height: 300)
        let data = try XCTUnwrap(UIGraphicsImageRenderer(size: pic).image { c in UIColor.red.setFill(); c.fill(CGRect(origin: .zero, size: pic)) }.pngData())
        let u = try XCTUnwrap(URL(string: "https://pin-top.invalid/red.png"))
        let response = try XCTUnwrap(HTTPURLResponse(url: u, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "image/png", "Cache-Control": "max-age=3600"]))
        URLCache.shared.storeCachedResponse(CachedURLResponse(response: response, data: data), for: URLRequest(url: u))
        XCTAssertNotNil(URLCacheImageResolver.resolve(u), "CONTROL: the cached picture resolves the way the renderer reads it")
        return u.absoluteString
    }

    /// The last red row at the left edge in points, and whether the row under it is the background's blue.
    private func draw(_ size: CGSize, _ extra: String) throws -> (end: CGFloat, blueUnder: Bool) {
        let url = try picture()
        let json = ##"{"id":"f","name":"f","version":1,"settings":{"show_progress":false,"dismiss_allowed":false,"allow_back":false},"steps":[{"id":"a","type":"custom","layout":{"background":{"type":"image","image_url":"\##(url)","color":"#0000FF"\##(extra)},"content_blocks":[{"id":"t","type":"text","text":" "}]}}]}"##
        let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
        let view = OnboardingFlowHost(flow: flow, delegate: nil, eventTracker: nil, onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in },
                                      onStepSkipped: { _, _ in }, onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in })
            .frame(width: size.width, height: size.height)
        let h = HostedStep(view.environment(\.colorScheme, .light), size: size)
        defer { h.close() }
        h.spin(0.8)
        let cg = try XCTUnwrap(SettledRender.image(of: h.host.view, size: size, minimum: 0.6, timeout: 6).cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        let scale = CGFloat(cg.width) / size.width
        func at(_ y: Int) -> (UInt8, UInt8, UInt8) { let i = (y * cg.width + 8) * 4; return (px[i], px[i + 1], px[i + 2]) }
        var last = -1
        for y in 0..<cg.height { let c = at(y); if c.0 > 220 && c.1 < 60 && c.2 < 60 { last = y } }
        XCTAssertGreaterThan(last, 0, "the picture is drawn")
        let under = last + 4 < cg.height ? at(last + 4) : (0, 0, 0)
        return (CGFloat(last + 1) / scale, under.2 > 200 && under.0 < 80)
    }

    func testAPinnedPictureEndsAtItsOwnHeightOnBothPhones() throws {
        for size in [CGSize(width: 375, height: 667), CGSize(width: 393, height: 852)] {
            let d = try draw(size, ##","image_pin_top":true"##)
            NSLog("[pin-top] \(size) ends \(d.end)")
            XCTAssertEqual(d.end, size.width * 0.75, accuracy: 1.5, "three quarters of the width")
            XCTAssertTrue(d.blueUnder, "the background's colour under it")
        }
    }

    func testControlUnsetFillsTheScreen() throws {
        for size in [CGSize(width: 375, height: 667), CGSize(width: 393, height: 852)] {
            XCTAssertEqual(try draw(size, "").end, size.height, accuracy: 1)
        }
    }
}
