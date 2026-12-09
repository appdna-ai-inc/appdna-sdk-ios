import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 flows10 v10 — an authored back glyph `←` at 26 pt is drawn as a vector arrow (`NavBackArrow`, the lucide arrow-left
 geometry the console and Android draw), not as the system font's arrow, whose width is the font's own. THE CONTROL,
 in the same test: the same character drawn as text the way `NavGlyph` drew it before measures a different width (19 pt
 on the iOS 26 system font; narrower on older ones), so the measurement can tell the two apart. Mirrors Android `NavBackGlyphRenderTest`. Synthetic data only.
*/
@MainActor
final class NavBackGlyphRenderTests: XCTestCase {
    private let size = CGSize(width: 120, height: 80)

    /// The width (points) of the red pixels drawn.
    private func redWidth(_ view: some View) throws -> CGFloat {
        let framed = view.padding(20).frame(width: size.width, height: size.height).background(Color.white)
        var image: UIImage?
        let done = expectation(description: "snapshot")
        Snapshotting<AnyView, UIImage>.image(layout: .fixed(width: size.width, height: size.height), traits: .init(userInterfaceStyle: .light))
            .snapshot(AnyView(framed)).run { image = $0; done.fulfill() }
        wait(for: [done], timeout: 10)
        let cg = try XCTUnwrap(image?.cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        var minX = Int.max, maxX = -1
        for y in 0..<cg.height { for x in 0..<cg.width {
            let i = (y * cg.width + x) * 4
            if px[i] > 180 && px[i + 1] < 110 && px[i + 2] < 110 { minX = min(minX, x); maxX = max(maxX, x) }
        } }
        XCTAssertGreaterThanOrEqual(maxX, 0, "red pixels were drawn")
        return CGFloat(maxX - minX + 1) * size.width / CGFloat(cg.width)
    }

    func testAnAuthoredLeftArrowDrawsAVectorArrowIconSizeWide() throws {
        let vector = try redWidth(NavGlyph(glyph: "\u{2190}", color: .red, size: 26))
        let text = try redWidth(Text("\u{2190}").font(.system(size: 26, weight: .semibold)).foregroundColor(.red))
        NSLog("[nav-back-glyph] vector=\(vector) text=\(text)")
        // (14 shaft + 2 stroke caps) / 24 of 26pt = 17.33: exactly the vector geometry.
        XCTAssertEqual(vector, 26 * 16 / 24, accuracy: 0.7, "the vector arrow spans its 26 pt box (shaft 5...19 on 24 + caps)")
        XCTAssertGreaterThan(abs(text - vector), 1, "CONTROL: the text arrow measures differently from the vector one, so the width above names the vector")
        XCTAssertEqual(NavBackGlyph.resolve("Back"), "text")
        XCTAssertEqual(NavBackGlyph.resolve(nil), "default")
    }
}
