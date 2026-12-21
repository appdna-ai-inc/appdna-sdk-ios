// PaywallImagePageOpaqueBaseRenderTests.swift
//
// A paywall whose page background is an IMAGE is never see-through: until the picture arrives (and when its fetch
// fails) the page is black, the colour an image page's default light text is chosen for. A sheet or card paywall is
// presented over the app (`.overFullScreen`, clear host view), so a clear placeholder would show the app behind the
// paywall's text. Android had that gap and now draws the same black base; this pins the iOS side.
//
// A real `PaywallRenderer` in a real key window, the pixels read back. The host view is OPAQUE WHITE, so a clear
// placeholder reads as white and fails: the assertion sees the difference. CONTROL: a picture that does load (a local
// file) is drawn over the base.
//
// © 2026 AppDNA AI, Inc.

import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

@MainActor
final class PaywallImagePageOpaqueBaseRenderTests: XCTestCase {

    private let size = CGSize(width: 393, height: 852)

    private func config(imageURL: String) -> PaywallConfig {
        let json = """
        { "id": "pw_image_base", "layout": { "type": "stack",
            "background": { "type": "image", "image_url": "\(imageURL)" }, "sections": [] }, "sections": [] }
        """
        return try! JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
    }

    private func render(_ config: PaywallConfig) -> UIImage {
        let paywall = PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
        let host = UIHostingController(rootView: paywall.frame(width: size.width, height: size.height))
        host.view.backgroundColor = .white
        host.view.bounds = CGRect(origin: .zero, size: size)
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        return SettledRender.image(of: host.view, size: size, minimum: 0.6)
    }

    /// RGB at points given as fractions of the frame (away from the close button).
    private func samples(_ image: UIImage) -> [(Int, Int, Int)] {
        guard let cg = image.cgImage else { return [] }
        let w = cg.width, h = cg.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return [] }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        // Typed literal and steps (Xcode 16 type-check time, #3668).
        let points: [(Double, Double)] = [(0.5, 0.5), (0.1, 0.3), (0.9, 0.7), (0.5, 0.95)]
        return points.map { (fx: Double, fy: Double) -> (Int, Int, Int) in
            let x: Int = Int(fx * Double(w - 1))
            let y: Int = Int(fy * Double(h - 1))
            let i: Int = (y * w + x) * 4
            return (Int(px[i]), Int(px[i + 1]), Int(px[i + 2]))
        }
    }

    private func assertBlack(_ name: String, _ image: UIImage) {
        let s = samples(image)
        print("[paywall-image-base] \(name) \(s)")
        XCTAssertEqual(s.count, 4)
        for (r, g, b) in s {
            XCTAssertTrue(r < 12 && g < 12 && b < 12, "\(name): the black base, not the white behind it: (\(r),\(g),\(b))")
        }
    }

    /// A host that never answers (a non-routable address): the picture is still loading when the frame is read.
    func testImagePageIsBlackWhileItsPictureIsLoading() {
        assertBlack("pending", render(config(imageURL: "https://10.255.255.1/never-arrives.png")))
    }

    /// A host that does not exist: the fetch fails.
    func testImagePageIsBlackWhenItsPictureFails() {
        assertBlack("failed", render(config(imageURL: "https://example.invalid/fails.png")))
    }

    /// CONTROL: the harness sees a picture that did arrive, drawn over the base.
    func testLoadedPictureIsDrawnOverTheBase() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("paywall-image-base-green.png")
        let img = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 200)).image { ctx in
            UIColor.green.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 100, height: 200))
        }
        try XCTUnwrap(img.pngData()).write(to: url)
        let s = samples(render(config(imageURL: url.absoluteString)))
        print("[paywall-image-base] loaded \(s)")
        for (r, g, b) in s { XCTAssertTrue(g > 200 && r < 60 && b < 60, "the picture is drawn: (\(r),\(g),\(b))") }
    }
}
