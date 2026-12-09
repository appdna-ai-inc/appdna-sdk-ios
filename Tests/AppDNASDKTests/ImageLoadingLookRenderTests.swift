import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// `ImageLoadingLook`: the shimmer draws its band (mid-sweep, pinned); Reduce Motion draws the base fill with no band;
/// a FAILED image block draws nothing but keeps its size. Read on a red page.
@MainActor
final class ImageLoadingLookRenderTests: G10RenderCase {
    let base: Match = { r, g, b in r > 238 && r < 252 && g >= 5 && g < 16 && b >= 5 && b < 16 }
    let band: Match = { r, g, b in r > 220 && r < 245 && g >= 18 && g < 45 && b >= 18 && b < 45 }
    let pureRed: Match = { r, g, b in r > 250 && g < 3 && b < 3 }
    let blue: Match = { r, g, b in r < 10 && g < 10 && b > 245 }

    private func page<V: View>(_ v: V) -> some View {
        VStack(spacing: 0) { v; Color(red: 0, green: 0, blue: 1).frame(height: 20); Spacer(minLength: 0) }
            .frame(width: size.width, height: size.height).background(Color(red: 1, green: 0, blue: 0))
    }

    func testTheShimmerDrawsItsBandAndReduceMotionDoesNot() throws {
        let moving = try pixels(page(ImageLoadingShimmer(reduceMotion: false, startSweep: 0.5, animated: false).frame(height: 100)))
        let still = try pixels(page(ImageLoadingShimmer(reduceMotion: true, startSweep: 0.5, animated: false).frame(height: 100)))
        let mb = count(moving, band), sb = count(still, band), sBase = count(still, base)
        NSLog("[g10-image-shimmer] moving band=\(mb) still band=\(sb) still base=\(sBase)")
        XCTAssertGreaterThan(sBase, 20000, "control: the static fill is drawn and read")
        XCTAssertGreaterThan(mb, 2000, "the shimmer draws a lighter band across the block")
        XCTAssertEqual(sb, 0, "Reduce Motion: no band, only the base fill")
    }

    func testAFailedImageDrawsNothingAndKeepsItsSize() throws {
        let renderer = ContentBlockRendererView(blocks: [], onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
        let failed = try pixels(page(renderer.imageStandIn(failed: true, aspect: nil, height: 140)))
        let loading = try pixels(page(renderer.imageStandIn(failed: false, aspect: nil, height: 140)))
        NSLog("[g10-image-failed] failed base=\(count(failed, base)) band=\(count(failed, band)) loading base=\(count(loading, base))")
        XCTAssertGreaterThan(count(loading, base), 20000, "control: the harness sees the loading fill")
        XCTAssertEqual(count(failed, base) + count(failed, band), 0, "a failed image draws no fill")
        let bar = try XCTUnwrap(box(failed, blue))
        XCTAssertEqual(bar.minY, 140, accuracy: 1.5, "a failed image keeps its height, so nothing below it moves")
    }
}
