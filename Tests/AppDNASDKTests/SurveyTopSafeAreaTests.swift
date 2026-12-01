import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 #2376 — a full-screen survey's TOP safe area (under the status bar) drew BLACK: the survey keeps its background out of
 the top inset on purpose (a gradient must not run under the status bar), the hosting view is clear, and a full-screen
 presentation leaves nothing behind it. It now takes the survey's solid surface colour.

 Rendered in a real key window whose safe area has a top inset (the simulator's status bar), and read back as pixels:
 a pixel inside the top inset must be the survey's background, not clear. The harness control asserts the window really
 HAS a top inset; without one the test could only pass for the wrong reason. Synthetic content (Rule 11).
*/
@MainActor
final class SurveyTopSafeAreaTests: XCTestCase {

    private func pixel(_ image: UIImage, x: CGFloat, y: CGFloat) -> (r: Int, g: Int, b: Int, a: Int) {
        let cg = image.cgImage!
        var px = [UInt8](repeating: 0, count: 4)
        let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let sx = x * image.scale, sy = y * image.scale
        ctx.draw(cg, in: CGRect(x: -sx, y: -(CGFloat(cg.height) - sy - 1), width: CGFloat(cg.width), height: CGFloat(cg.height)))
        return (Int(px[0]), Int(px[1]), Int(px[2]), Int(px[3]))
    }

    private func survey(_ theme: String) throws -> SurveyConfig {
        let json = #"""
        { "id": "s", "name": "synthetic", "survey_type": "custom",
          "questions": [ { "id": "q1", "type": "single_choice", "text": "What brought you here today?", "required": true,
                           "options": [ { "id": "a", "text": "Build a habit" }, { "id": "b", "text": "Learn something" } ] } ],
          "appearance": { "presentation": "fullscreen", "dismiss_allowed": true, "theme": THEME } }
        """#.replacingOccurrences(of: "THEME", with: theme)
        return try JSONDecoder().decode(SurveyConfig.self, from: Data(json.utf8))
    }

    private func render(_ config: SurveyConfig) -> (UIImage, CGFloat) {
        let host = UIHostingController(rootView: SurveyContainerView(config: config, completion: { _ in }).environment(\.colorScheme, .light))
        host.view.backgroundColor = .clear
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        let image = SettledRender.image(of: host.view, size: window.bounds.size, minimum: 0.6, timeout: 4)
        return (image, host.view.safeAreaInsets.top)
    }

    func testTheTopSafeAreaTakesTheSurveysSolidColour() throws {
        let (image, top) = render(try survey(##"{ "background_color": "#0F172A", "text_color": "#F8FAFC" }"##))
        try XCTSkipUnless(top >= 20, "harness control: this window has no top safe area (\(top)pt), so the strip cannot be measured")
        let p = pixel(image, x: 30, y: top / 2)
        print("[2376] solid top=\(top) pixel=\(p)")
        XCTAssertEqual(p.a, 255, "the top safe area is not painted (alpha \(p.a)): a full-screen presentation shows black there")
        XCTAssertTrue(abs(p.r - 0x0F) <= 3 && abs(p.g - 0x17) <= 3 && abs(p.b - 0x2A) <= 3, "the top strip is \(p), not the survey's #0F172A")
    }

    func testAGradientSurveysTopStripIsItsFirstStopNotTheGradient() throws {
        let theme = ##"{ "gradient": { "type": "linear", "angle": 180, "stops": [ { "color": "#7C3AED", "position": 0 }, { "color": "#0EA5E9", "position": 100 } ] }, "text_color": "#FFFFFF" }"##
        let (image, top) = render(try survey(theme))
        try XCTSkipUnless(top >= 20, "harness control: no top safe area (\(top)pt)")
        let p = pixel(image, x: 30, y: top / 2)
        print("[2376] gradient top=\(top) pixel=\(p)")
        XCTAssertEqual(p.a, 255, "the top safe area is not painted (alpha \(p.a))")
        XCTAssertTrue(abs(p.r - 0x7C) <= 4 && abs(p.g - 0x3A) <= 4 && abs(p.b - 0xED) <= 4, "the top strip is \(p), not the first stop #7C3AED")
    }
}
