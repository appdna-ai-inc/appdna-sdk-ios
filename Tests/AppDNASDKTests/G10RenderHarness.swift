import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 The shared harness of the G10 device-fidelity render tests: blocks RENDERED through the real `ContentBlockRendererView` and read back as pixels.
 Every test carries a control in the same test that shows the harness can see the thing under test, so an empty or
 blank capture fails rather than passes. Synthetic data only (Rule 11).
*/
@MainActor
class G10RenderCase: XCTestCase {
    let size = CGSize(width: 393, height: 400)

    typealias Pixels = (px: [UInt8], w: Int, h: Int, scale: CGFloat)
    typealias Match = (UInt8, UInt8, UInt8) -> Bool

    func pixels<V: View>(_ view: V, height: CGFloat? = nil) throws -> Pixels {
        let h = height ?? size.height
        var image: UIImage?
        let done = expectation(description: "snapshot")
        let strategy = Snapshotting<AnyView, UIImage>.image(
            layout: .fixed(width: size.width, height: h),
            traits: .init(userInterfaceStyle: .light)
        )
        strategy.snapshot(AnyView(view)).run { image = $0; done.fulfill() }
        wait(for: [done], timeout: 10)
        let cg = try XCTUnwrap(image?.cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            let ctx = CGContext(
                data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8,
                bytesPerRow: cg.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
            ctx?.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        return (px, cg.width, cg.height, CGFloat(cg.width) / size.width)
    }

    func render(_ raw: [[String: Any]], values: [String: Any] = [:], background: Color = .white, height: CGFloat? = nil) throws -> some View {
        let data = try JSONSerialization.data(withJSONObject: raw)
        let blocks = try JSONDecoder().decode([ContentBlock].self, from: data)
        return VStack {
            Spacer()
            ContentBlockRendererView(
                blocks: blocks, onAction: { _, _ in },
                toggleValues: .constant([:]), inputValues: .constant(values)
            )
            .padding(24)
            Spacer()
        }
        .frame(width: size.width, height: height ?? size.height)
        .background(background)
    }

    /// The bounding box, in points, of the pixels matching `match`, optionally only inside `within` (points).
    func box(_ r: Pixels, within: CGRect? = nil, _ match: Match) -> CGRect? {
        var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
        let x0 = within.map { max(0, Int($0.minX * r.scale)) } ?? 0
        let x1 = within.map { min(r.w, Int($0.maxX * r.scale)) } ?? r.w
        let y0 = within.map { max(0, Int($0.minY * r.scale)) } ?? 0
        let y1 = within.map { min(r.h, Int($0.maxY * r.scale)) } ?? r.h
        guard x0 < x1, y0 < y1 else { return nil }
        for y in y0..<y1 {
            for x in x0..<x1 {
                let i = (y * r.w + x) * 4
                if match(r.px[i], r.px[i + 1], r.px[i + 2]) {
                    minX = min(minX, x); minY = min(minY, y); maxX = max(maxX, x); maxY = max(maxY, y)
                }
            }
        }
        guard maxX >= 0 else { return nil }
        return CGRect(x: CGFloat(minX) / r.scale, y: CGFloat(minY) / r.scale,
                      width: CGFloat(maxX - minX + 1) / r.scale, height: CGFloat(maxY - minY + 1) / r.scale)
    }

    /// How many pixels match, optionally only inside `within` (points).
    func count(_ r: Pixels, within: CGRect? = nil, _ match: Match) -> Int {
        let x0 = within.map { max(0, Int($0.minX * r.scale)) } ?? 0
        let x1 = within.map { min(r.w, Int($0.maxX * r.scale)) } ?? r.w
        let y0 = within.map { max(0, Int($0.minY * r.scale)) } ?? 0
        let y1 = within.map { min(r.h, Int($0.maxY * r.scale)) } ?? r.h
        guard x0 < x1, y0 < y1 else { return 0 }
        var n = 0
        for y in y0..<y1 {
            for x in x0..<x1 {
                let i = (y * r.w + x) * 4
                if match(r.px[i], r.px[i + 1], r.px[i + 2]) { n += 1 }
            }
        }
        return n
    }

    let magenta: Match = { r, g, b in r > 220 && g < 50 && b > 220 }
    let nearWhite: Match = { r, g, b in r > 246 && g > 246 && b > 246 }
}
