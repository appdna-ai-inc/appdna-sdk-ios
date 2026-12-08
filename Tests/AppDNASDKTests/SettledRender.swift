import SwiftUI
import UIKit
import XCTest

/// A SwiftUI view rendered in a real key window after the run loop has SETTLED, read back as pixels.
/// Snapshotting renders one layout pass; a view that measures itself and feeds the size back through `@State`
/// (`RowPercentScope`, #2750) is captured in its first, unsettled pass there: red and green looked the same.
@MainActor
enum SettledRender {
    /// RGBA bytes (premultiplied, row-major) and the pixel width/height, of `view` laid out at `size` in a key window.
    static func pixels<V: View>(_ view: V, size: CGSize) -> (px: [UInt8], width: Int, height: Int, scale: CGFloat) {
        let host = UIHostingController(rootView: AnyView(view.frame(width: size.width, height: size.height).background(Color.white)))
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = host
        window.isHidden = false
        window.makeKeyAndVisible()
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        host.view.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        let format = UIGraphicsImageRendererFormat(); format.scale = 2
        let image = UIGraphicsImageRenderer(bounds: host.view.bounds, format: format).image { _ in
            host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
        }
        window.isHidden = true
        let cg = image.cgImage!
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        return (px, cg.width, cg.height, CGFloat(cg.width) / size.width)
    }
}
