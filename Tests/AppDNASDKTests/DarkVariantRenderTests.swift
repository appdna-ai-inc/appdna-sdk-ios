// DarkVariantRenderTests.swift
//
// DOES A DARK-MODE DEVICE DRAW THE PAYWALL'S DARK COLOURS? Rendered, and compared.
//
// The shared fixture `design_system_dark_surfaces` pins the decode and the resolution, but it draws nothing, and the dark
// variant is a claim about what a user sees. So the paywall is drawn the way `PaywallManager` draws it —
// `PaywallAppearanceResolved` around a real `PaywallRenderer`, in a real key window — under each appearance, and the
// renders are compared (pixels, as `StorePriceRenderTests` does, for the reason recorded there):
//
//     D   the paywall WITH its dark maps, dark appearance
//     E   a paywall that simply authors the dark colours as its light ones, no dark maps, dark appearance
//     N   the paywall WITHOUT its dark maps, dark appearance
//     L   the paywall WITH its dark maps, light appearance
//     M   the paywall WITHOUT its dark maps, light appearance
//
// D == E says what was drawn in dark IS the dark colours, to the pixel. D != N is the negative control: the dark maps
// changed the screen (a blank or unchanged render cannot satisfy both). L == M says light appearance is untouched.
//
// © 2026 AppDNA AI, Inc.

import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

@MainActor
final class DarkVariantRenderTests: XCTestCase {

    private let size = CGSize(width: 393, height: 852)

    /// A white page (authored, so it is the same in both appearances), one plan, and a CTA. Synthetic (Rule 11).
    private func doc(button: String, label: String, border: String, dark: Bool) -> [String: Any] {
        var style: [String: Any] = ["bg_color": button, "text_color": label, "corner_radius": 8]
        var plans: [String: Any] = [
            "plans": [["id": "p1", "label": "Monthly", "price_display": "$1.00", "product_id": "synthetic.monthly", "is_default": true]],
            "selected_border_color": border,
        ]
        if dark {
            style["dark"] = ["bg_color": "#1B5E20", "text_color": "#FFFF00"]
            plans["dark"] = ["selected_border_color": "#0000FF"]
        }
        return [
            "id": "render_dark_variant",
            "cta": ["text": "Continue", "style": style],
            "layout": [
                "type": "stack",
                "background": ["type": "color", "value": "#FFFFFF"],
                "sections": [
                    ["id": "plans", "type": "plans", "config": plans],
                    ["id": "cta", "type": "cta", "config": [:] as [String: Any]],
                ],
            ],
        ]
    }

    /// The production decode, called by name.
    private func decode(_ d: [String: Any]) throws -> PaywallConfig {
        try PaywallConfig.decodeWithDarkVariant(d, sanitize: { try JSONSerialization.data(withJSONObject: $0) }, decoder: JSONDecoder())
    }

    /// Drawn as `PaywallManager` draws it, with the window in `style`.
    private func render(_ config: PaywallConfig, _ style: UIUserInterfaceStyle) throws -> Data {
        let view = PaywallAppearanceResolved(config: config) { config in
            PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
        }.frame(width: size.width, height: size.height)
        let host = UIHostingController(rootView: view)
        host.overrideUserInterfaceStyle = style
        host.view.bounds = CGRect(origin: .zero, size: size)
        host.view.backgroundColor = .clear
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.overrideUserInterfaceStyle = style
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        let image = SettledRender.image(of: host.view, size: size, minimum: 0.8)
        return try XCTUnwrap(image.pngData())
    }

    func testADarkModeDeviceDrawsTheDarkColoursAndALightOneIsUntouched() throws {
        let withDark = try decode(doc(button: "#E4572E", label: "#FFFFFF", border: "#E4572E", dark: true))
        let withoutDark = try decode(doc(button: "#E4572E", label: "#FFFFFF", border: "#E4572E", dark: false))
        let darkAuthoredAsLight = try decode(doc(button: "#1B5E20", label: "#FFFF00", border: "#0000FF", dark: false))
        XCTAssertNotNil(withDark.darkVariant, "a paywall with dark maps must decode a dark variant")
        XCTAssertNil(withoutDark.darkVariant, "a paywall without dark maps has no variant")

        let d = try render(withDark, .dark)
        let e = try render(darkAuthoredAsLight, .dark)
        let n = try render(withoutDark, .dark)
        let l = try render(withDark, .light)
        let m = try render(withoutDark, .light)

        XCTAssertNotEqual(d, n, "the dark maps must CHANGE what a dark-mode device draws; identical renders mean they were ignored")
        XCTAssertEqual(d, e, "in dark appearance the paywall must draw exactly its dark colours")
        XCTAssertEqual(l, m, "in light appearance the dark maps must change nothing")
    }

    /// 🔴 The store-price shape one level down: the store's prices must reach the dark variant too, or a dark-mode device draws
    /// the authored price while a light one draws the store's. Through the presenter's own `applyingStoreFacts`.
    func testStorePricesReachTheDarkVariant() throws {
        let withDark = try decode(doc(button: "#E4572E", label: "#FFFFFF", border: "#E4572E", dark: true))
        let facts = ["synthetic.monthly": StorePriceLookup.StoreFacts(price: "STORE-9.99", periodIso: "P1M", trialIso: nil, amount: 9.99)]
        let applied = withDark.applyingStoreFacts(facts)
        let lightPlan = applied.sections.first(where: { $0.type == "plans" })?.data?.plans?.first
        let darkPlan = applied.resolved(for: .dark).sections.first(where: { $0.type == "plans" })?.data?.plans?.first
        XCTAssertEqual(lightPlan?.resolvedStorePrice, "STORE-9.99")
        XCTAssertEqual(darkPlan?.resolvedStorePrice, "STORE-9.99", "the dark variant must carry the store's price as well")
    }
}
