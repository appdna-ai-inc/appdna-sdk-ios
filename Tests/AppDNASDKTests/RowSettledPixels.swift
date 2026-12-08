import SwiftUI
import UIKit
import XCTest

/// A SwiftUI view laid out in a real key window and drawn once it stops changing (`SettledRender.image`), read back as
/// RGBA pixels. A one-pass snapshot captures `RowPercentScope`'s (#2750) unsettled first pass, where the row has not yet
/// fed its measured width back through `@State`: red and green looked the same there.
@MainActor
enum RowSettledPixels {
    static func pixels<V: View>(_ view: V, size: CGSize) -> (px: [UInt8], width: Int, height: Int, scale: CGFloat) {
        // No safe area: in a real key window a ScrollView insets its content by the status bar, which moved the heading out
        // of the band a test reads (the control read 330 = no ink). The step owns its own insets; this measures the content.
        let host = UIHostingController(rootView: AnyView(view.frame(width: size.width, height: size.height).background(Color.white).ignoresSafeArea()))
        if #available(iOS 16.4, *) { host.safeAreaRegions = [] }
        host.view.bounds = CGRect(origin: .zero, size: size)
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        let image = SettledRender.image(of: host.view, size: size, minimum: 0.6)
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
