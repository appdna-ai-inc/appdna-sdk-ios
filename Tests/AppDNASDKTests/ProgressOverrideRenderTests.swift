import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 #2781 — a step's own `progress_override` (root → layout → config) is the fill of the continuous bar on that step.
 Pinned here: the REAL decoder reads it on every rung, the SDK's config cache keeps it across a cold start, and the
 bar the host draws (`ContinuousProgressBar`, fed `NavChrome.progressFraction` by `OnboardingRenderer.progress`) is
 drawn that full, read back as pixels. THE CONTROL, in the same test: the step without the key resolves no override
 and the bar at a third draws a third red, so the measure can tell the two apart. Mirrors Android
 `ProgressOverrideHostTest`. Synthetic data only.
*/
@MainActor
final class ProgressOverrideRenderTests: XCTestCase {
    private func flow(_ steps: String) throws -> OnboardingFlowConfig {
        try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(#"{"id":"f","name":"f","version":1,"settings":{"progress_style":"continuous_bar"},"steps":\#(steps)}"#.utf8))
    }

    /// The share of the bar drawn red (the fill) against green (the track).
    private func redShare(_ progress: CGFloat) throws -> Double {
        let size = CGSize(width: 300, height: 20)
        let view = ContinuousProgressBar(progress: progress, color: Color(hex: "#FF0000"), trackColor: Color(hex: "#00FF00"), height: 8)
            .frame(width: size.width, height: size.height).background(Color.white)
        var image: UIImage?
        let done = expectation(description: "snapshot")
        Snapshotting<AnyView, UIImage>.image(layout: .fixed(width: size.width, height: size.height), traits: .init(userInterfaceStyle: .light))
            .snapshot(AnyView(view)).run { image = $0; done.fulfill() }
        wait(for: [done], timeout: 10)
        let cg = try XCTUnwrap(image?.cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        var red = 0, green = 0
        for i in stride(from: 0, to: px.count, by: 4) {
            if px[i] > 200 && px[i + 1] < 60 && px[i + 2] < 60 { red += 1 }
            if px[i + 1] > 200 && px[i] < 60 && px[i + 2] < 60 { green += 1 }
        }
        XCTAssertGreaterThan(red + green, 500, "harness: the bar is visible")
        return Double(red) / Double(red + green)
    }

    func testAStepsOwnOverrideIsTheBarsFill() throws {
        let f = try flow(#"[{"id":"a","type":"info","config":{}},{"id":"b","type":"info","progress_override":1,"config":{}},{"id":"c","type":"info","layout":{"progress_override":0.5}},{"id":"d","type":"info","layout":{"progress_override":"0.5"}}]"#)
        let fractions = f.steps.enumerated().map { NavChrome.resolve(settings: f.settings, step: $1, stepIndex: $0, totalSteps: 4).progressFraction }
        XCTAssertEqual(fractions, [nil, 1, 0.5, nil], "CONTROL: no key, no override; a string is not a number")

        let again = try JSONDecoder().decode(OnboardingFlowConfig.self, from: JSONEncoder().encode(f))
        XCTAssertEqual(again.steps[2].progress_override, 0.5, "the config cache keeps the key across a cold start")

        let control = try redShare(1.0 / 3)
        let full = try redShare(fractions[1] ?? 0)
        let half = try redShare(fractions[2] ?? 0)
        NSLog("[progress-override] control=\(control) full=\(full) half=\(half)")
        XCTAssertEqual(control, 1.0 / 3, accuracy: 0.06, "CONTROL: a third of the bar")
        XCTAssertGreaterThan(full, 0.97, "progress_override 1 draws the whole bar")
        XCTAssertEqual(half, 0.5, accuracy: 0.06)
    }
}
