// DesignSystemLayoutRenderTests.swift
//
// DOES THE DEVICE DRAW THE DESIGN SYSTEM'S SPACING AND INPUT TOKENS? The shared fixture
// `design_system_spacing_input` pins the decode and the resolution; this draws them. The real OnboardingFlowHost, in a real
// key window (the PercentWidthAloneRenderTests shape), synthetic content (Rule 11):
//
//   dark    a text field with `field_style.dark`, drawn in a dark window, is pixel-identical to a field that simply
//           authors those dark colours as its light ones (D == E), and differs from the same field without its dark
//           map (D != N: the negative control). Light appearance is untouched by the map (L == M).
//
// © 2026 AppDNA AI, Inc.

import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

@MainActor
final class DesignSystemLayoutRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 852)

    private func flow(settings: String, blocks: String) throws -> OnboardingFlowConfig {
        let json = #"{"id":"ds_probe","name":"Design system probe","version":1,"settings":"# + settings
            + #","steps":[{"id":"s1","type":"custom","config":{"content_blocks":["# + blocks
            + #"]}},{"id":"s2","type":"welcome","config":{"title":"End"}}]}"#
        return try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
    }

    private func host(_ flow: OnboardingFlowConfig, _ style: UIUserInterfaceStyle = .light) -> (UIWindow, UIHostingController<OnboardingFlowHost>) {
        _ = A11yAutomation.enabled
        let host = UIHostingController(rootView: OnboardingFlowHost(
            flow: flow, delegate: nil, eventTracker: nil, onStepViewed: { _, _ in },
            onStepCompleted: { _, _, _ in }, onStepSkipped: { _, _ in },
            onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in }))
        host.overrideUserInterfaceStyle = style
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.overrideUserInterfaceStyle = style
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        return (window, host)
    }

    // MARK: field_style.dark, drawn

    private func field(_ style: String) -> String {
        #"{"id":"mail","type":"input_email","field_placeholder":"Email probe","field_style":"# + style + "}"
    }

    private func render(_ flow: OnboardingFlowConfig, _ style: UIUserInterfaceStyle) throws -> Data {
        let (window, host) = self.host(flow, style)
        defer { window.isHidden = true }
        host.view.bounds = CGRect(origin: .zero, size: size)
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        let image = SettledRender.image(of: host.view, size: size, minimum: 0.8)
        return try XCTUnwrap(image.pngData())
    }

    func testADarkDeviceDrawsTheFieldsDarkHalfAndALightOneIsUntouched() throws {
        let page = ##"{"background":{"type":"color","color":"#FFFFFF"}}"##
        let light = ##""background_color":"#F4F1EC","border_color":"#D9D2C7","text_color":"#2B2118","placeholder_color":"#6E6155","corner_radius":12,"border_width":2"##
        let withDark = try flow(settings: page, blocks: field("{" + light + ##","dark":{"background_color":"#1E1A17","border_color":"#FF00FF","placeholder_color":"#00FF00"}}"##))
        let darkAsLight = try flow(settings: page, blocks: field(##"{"background_color":"#1E1A17","border_color":"#FF00FF","text_color":"#2B2118","placeholder_color":"#00FF00","corner_radius":12,"border_width":2}"##))
        let noDark = try flow(settings: page, blocks: field("{" + light + "}"))

        let D = try render(withDark, .dark)
        let E = try render(darkAsLight, .dark)
        let N = try render(noDark, .dark)
        XCTAssertNotEqual(D, N, "negative control: the dark map changes what a dark device draws")
        XCTAssertEqual(D, E, "in dark, the field draws its dark colours exactly as if they were authored as its look")
        XCTAssertEqual(try render(withDark, .light), try render(noDark, .light), "light appearance ignores the dark map")
    }
}
