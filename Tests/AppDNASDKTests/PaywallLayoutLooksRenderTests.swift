// PaywallLayoutLooksRenderTests.swift
//
// flows10 v12 — paywall layout looks, RENDERED: a real `PaywallRenderer` in a real key window (the
// `DividerLabelRenderTests` harness), the pixels read back. Every case renders a pair: the look, and
// the same document without its key (the control, which is today's look).
//
// © 2026 AppDNA AI, Inc.

import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

@MainActor
final class PaywallLayoutLooksRenderTests: XCTestCase {

    private let size = CGSize(width: 393, height: 852)
    /// Nothing else on the page is this colour, so its pixels are the element under test.
    private let ink = "#FF00AA"

    override func setUp() async throws {
        try await super.setUp()
        _ = renderPNG(featuresConfig(layoutType: nil))
    }

    // MARK: harness

    private func decode(_ json: String) -> PaywallConfig {
        try! JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
    }

    /// `fillsWindow`: the paywall fills the window and sees its safe area, as a presented one does. A fixed-size frame the
    /// height of the window is centred in the safe area instead, so its top edge is not the window's top edge.
    private func renderPNG(_ config: PaywallConfig, fillsWindow: Bool = false) -> UIImage {
        let paywall = PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
        let host = UIHostingController(rootView: fillsWindow ? AnyView(paywall) : AnyView(paywall.frame(width: size.width, height: size.height)))
        host.view.bounds = CGRect(origin: .zero, size: size)
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        return SettledRender.image(of: host.view, size: size, minimum: 0.6)
    }

    /// The bounding box (in points) of every pixel within `tolerance` of `hex`, or nil when there is none.
    private func box(_ image: UIImage, colour hex: String, tolerance: Int = 40) -> CGRect? {
        guard let cg = image.cgImage else { return nil }
        let want = hex.dropFirst()
        let r = Int(want.prefix(2), radix: 16) ?? 0
        let g = Int(want.dropFirst(2).prefix(2), radix: 16) ?? 0
        let b = Int(want.dropFirst(4).prefix(2), radix: 16) ?? 0
        let w = cg.width, h = cg.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
        for y in 0..<h {
            for x in 0..<w {
                let i = (y * w + x) * 4
                if abs(Int(px[i]) - r) <= tolerance, abs(Int(px[i + 1]) - g) <= tolerance, abs(Int(px[i + 2]) - b) <= tolerance {
                    minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
                }
            }
        }
        guard maxX >= 0 else { return nil }
        let s = CGFloat(w) / size.width
        return CGRect(x: CGFloat(minX) / s, y: CGFloat(minY) / s, width: CGFloat(maxX - minX + 1) / s, height: CGFloat(maxY - minY + 1) / s)
    }

    // MARK: features layout_type: centered

    private func featuresConfig(layoutType: String?) -> PaywallConfig {
        let lt = layoutType.map { "\"layout_type\": \"\($0)\"," } ?? ""
        return decode("""
        {
          "id": "render_features_centered",
          "layout": {
            "type": "stack",
            "background": { "type": "color", "value": "#FFFFFF" },
            "sections": [
              { "type": "features", "config": { \(lt) "item_text_color": "\(ink)", "icon_color": "\(ink)",
                "items": [ { "title": "Short", "icon": "check" } ] } },
              { "type": "cta", "config": { "cta": { "text": "Continue" } } }
            ]
          }
        }
        """)
    }

    /// `centered` puts the one short row's middle at the page's middle; unset it sits at the leading edge.
    func testCenteredFeaturesRowSitsInTheMiddle() {
        guard let list = box(renderPNG(featuresConfig(layoutType: nil)), colour: ink),
              let centred = box(renderPNG(featuresConfig(layoutType: "centered")), colour: ink) else {
            return XCTFail("the features row drew no ink")
        }
        // The control: the list starts within the page padding + the list's own inset.
        XCTAssertLessThan(list.minX, 60, "unset: the row starts at the leading edge (\(list))")
        XCTAssertEqual(centred.midX, size.width / 2, accuracy: 8, "centered: the row's middle is the page's (\(centred))")
        XCTAssertGreaterThan(centred.minX, list.minX + 80, "centered moved the row right of the leading edge")
    }

    // MARK: image_frame: phone

    private func imageConfig(frame: Bool) -> PaywallConfig {
        let f = frame ? "\"image_frame\": \"phone\", \"image_frame_color\": \"\(ink)\"," : ""
        return decode("""
        {
          "id": "render_image_phone_frame",
          "layout": {
            "type": "stack",
            "background": { "type": "color", "value": "#FFFFFF" },
            "sections": [
              { "type": "image", "config": { \(f) "image_url": "https://example.invalid/shot.png", "height": 300 } },
              { "type": "cta", "config": { "cta": { "text": "Continue" } } }
            ]
          }
        }
        """)
    }

    /// The bezel draws in `image_frame_color`, 80% of the 345 pt column wide (276), centred; unset draws none of it.
    func testPhoneFrameDrawsTheBezel() {
        XCTAssertNil(box(renderPNG(imageConfig(frame: false)), colour: ink), "control: no frame, no bezel ink")
        guard let device = box(renderPNG(imageConfig(frame: true)), colour: ink) else {
            return XCTFail("image_frame: phone drew no bezel")
        }
        XCTAssertEqual(device.width, 276, accuracy: 3, "the device is 80% of the column (\(device))")
        XCTAssertEqual(device.midX, size.width / 2, accuracy: 3, "the device is centred (\(device))")
        XCTAssertEqual(device.height, 300, accuracy: 4, "the device is cut at the section's 300 pt foot (\(device))")
    }

    // MARK: header badge_text

    private func headerConfig(badge: Bool) -> PaywallConfig {
        let b = badge ? "\"badge_text\": \"PRO\", \"badge_position\": \"top_right\", \"badge_bg_color\": \"\(ink)\"," : ""
        return decode("""
        {
          "id": "render_header_badge",
          "dismiss": { "allowed": true, "style": "text_link" },
          "layout": {
            "type": "stack",
            "background": { "type": "color", "value": "#FFFFFF" },
            "sections": [
              { "type": "header", "config": { \(b) "title": "Short title" } },
              { "type": "cta", "config": { "cta": { "text": "Continue" } } }
            ]
          }
        }
        """)
    }

    /// `top_right`: the filled pill sits at the column's right edge (393 − 20), above the title; unset draws no pill.
    func testHeaderBadgeDrawsAtTheTopRight() {
        XCTAssertNil(box(renderPNG(headerConfig(badge: false)), colour: ink), "control: no badge_text, no badge ink")
        guard let pill = box(renderPNG(headerConfig(badge: true)), colour: ink) else {
            return XCTFail("badge_text drew no badge")
        }
        XCTAssertEqual(pill.maxX, size.width - 24, accuracy: 3, "the badge's right edge is the column's, inside the 24 page padding (\(pill))")
        XCTAssertGreaterThan(pill.width, 30, "a pill around the words (\(pill))")
    }

    /// A centred, styled header (title and subtitle styles, `alignment: center`, a gradient italic badge): the badge
    /// still sits at the column's right edge. A header authored this way drew its `top_right` badge centred above the
    /// title, while the console and Android drew it at the right.
    private func centredStyledHeaderConfig() -> PaywallConfig {
        decode("""
        {
          "id": "render_header_badge_centred",
          "dismiss": { "allowed": true, "style": "text_link" },
          "layout": {
            "type": "stack",
            "background": { "type": "color", "value": "#FFFFFF" },
            "sections": [
              { "type": "header", "config": {
                  "badge_text": "PRO", "badge_position": "top_right", "badge_italic": true, "badge_bg_color": "\(ink)",
                  "title": "Short title", "subtitle": "A subtitle under it", "alignment": "center",
                  "title_style": { "font_size": 28, "font_weight": 700, "alignment": "center", "color": "#111111" },
                  "subtitle_style": { "font_size": 15, "alignment": "center", "color": "#555555" } } },
              { "type": "cta", "config": { "cta": { "text": "Continue" } } }
            ]
          }
        }
        """)
    }

    func testHeaderBadgeDrawsAtTheTopRightOfACentredStyledHeader() {
        guard let pill = box(renderPNG(centredStyledHeaderConfig()), colour: ink) else {
            return XCTFail("badge_text drew no badge")
        }
        XCTAssertEqual(pill.maxX, size.width - 24, accuracy: 3, "the badge's right edge is the column's, inside the 24 page padding (#2850) (\(pill))")
        XCTAssertGreaterThan(pill.minX, size.width / 2 + 40, "the badge is not centred (\(pill))")
    }

    // MARK: image bleed_top

    /// The image URL does not load in a test, so the section's container fill (#FF00AA) marks the image's box.
    private func heroConfig(bleedTop: Bool) -> PaywallConfig {
        let b = bleedTop ? "\"bleed_top\": true," : ""
        return decode("""
        {
          "id": "render_image_top_bleed",
          "layout": {
            "type": "stack",
            "background": { "type": "color", "value": "#FFFFFF" },
            "sections": [
              { "type": "image", "style": { "container": { "background": { "type": "color", "color": "\(ink)" } } },
                "config": { \(b) "bleed": true, "image_url": "https://example.invalid/hero.png", "height": 300 } },
              { "type": "header", "config": { "title": "Below the hero" } },
              { "type": "cta", "config": { "cta": { "text": "Continue" } } }
            ]
          }
        }
        """)
    }

    /// `bleed_top` first: the hero's box starts at the top edge and its foot stays where it was; unset it starts below
    /// the page's 24 pt top padding (and the status bar, when the window has one).
    func testBleedTopRunsTheHeroToTheTopEdge() {
        guard let control = box(renderPNG(heroConfig(bleedTop: false), fillsWindow: true), colour: ink),
              let hero = box(renderPNG(heroConfig(bleedTop: true), fillsWindow: true), colour: ink) else {
            return XCTFail("the hero's box drew no ink")
        }
        XCTAssertGreaterThanOrEqual(control.minY, 23, "control: below the top padding (\(control))")
        XCTAssertLessThan(hero.minY, 1, "bleed_top: the hero starts at the top edge (\(hero))")
        XCTAssertEqual(hero.maxY, control.maxY, accuracy: 2, "the hero's foot stays where it was")
    }
}
