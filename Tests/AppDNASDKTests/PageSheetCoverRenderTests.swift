import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// A page-sheet step whose background is a `cover` picture keeps the sheet where `top_inset` puts it (below the top safe
/// area), with the backdrop colour above it, as the console draws it. RENDERED through the real `OnboardingFlowHost` in a
/// key window (real safe area) and read back as pixels: the picture is pure blue, the backdrop pure yellow.
@MainActor
final class PageSheetCoverRenderTests: G10RenderCase {
    private let blue: Match = { r, g, b in r < 50 && g < 50 && b > 200 }
    private let yellow: Match = { r, g, b in r > 220 && g > 200 && b < 60 }

    private func render(sheet: Bool) throws -> (blue: CGRect?, yellow: CGRect?, top: CGFloat, screen: CGSize) {
        let pic = CGSize(width: 1179, height: 2556)  // a phone-shaped picture
        let png = UIGraphicsImageRenderer(size: pic).image { c in UIColor.blue.setFill(); c.fill(CGRect(origin: .zero, size: pic)) }.pngData()!
        let u = URL(string: "https://g10-fidelity.invalid/sheet-cover.png")!
        URLCache.shared.storeCachedResponse(CachedURLResponse(response: HTTPURLResponse(url: u, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "image/png"])!, data: png), for: URLRequest(url: u))
        let sheetJSON = sheet ? ##","page_sheet":{"backdrop_color":"#FFE000","top_inset":12,"corner_radius":12,"peek":false}"## : ""
        let json = """
        {"id":"f","name":"f","version":1,"settings":{"show_progress":false},"steps":[{"id":"s","type":"custom","hide_progress":true,"hide_back":true,
         "layout":{"background":{"type":"image","image_url":"\(u.absoluteString)","image_fit":"cover","color":"#0000FF"}\(sheetJSON),
          "content_blocks":[{"id":"t","type":"text","text":"Working","style":{"font_size":22,"color":"#FFFFFF","alignment":"center"}}]}}]}
        """
        let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
        let view = OnboardingFlowHost(flow: flow, delegate: nil, eventTracker: nil, onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in },
                                      onStepSkipped: { _, _ in }, onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in })
        let bounds = UIScreen.main.bounds
        let host = UIHostingController(rootView: view.environment(\.colorScheme, .light))
        let window = UIWindow(frame: bounds)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        var b: CGRect?, y: CGRect?
        let end = Date().addingTimeInterval(10)
        repeat {
            let cg = try XCTUnwrap(SettledRender.image(of: host.view, size: bounds.size).cgImage)
            var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
            _ = px.withUnsafeMutableBytes { buf in
                CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                    .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            }
            let r: Pixels = (px, cg.width, cg.height, CGFloat(cg.width) / bounds.width)
            // the centre column only: the rounded corners and the status bar glyphs stay out of the reading
            let mid = CGRect(x: bounds.width / 2 - 20, y: 0, width: 40, height: bounds.height)
            b = box(r, within: mid, blue); y = box(r, within: mid, yellow)
        } while b == nil && Date() < end
        return (b, y, window.safeAreaInsets.top, bounds.size)
    }

    func testACoverPictureSheetStartsBelowTheSafeArea() throws {
        let bleed = try render(sheet: false)
        let sheet = try render(sheet: true)
        NSLog("[g10-sheet-cover] top=\(sheet.top) bleed=\(String(describing: bleed.blue)) sheet=\(String(describing: sheet.blue)) backdrop=\(String(describing: sheet.yellow))")
        // CONTROL: full-bleed, the picture covers the screen from its very top; and the window has a real safe area.
        XCTAssertGreaterThan(sheet.top, 20, "control: the window has a top safe area")
        XCTAssertEqual(try XCTUnwrap(bleed.blue).minY, 0, accuracy: 1.5, "control: a full-bleed cover picture starts at the top")
        let card = try XCTUnwrap(sheet.blue, "the sheet's picture is drawn")
        let backdrop = try XCTUnwrap(sheet.yellow, "the backdrop is drawn above the sheet")
        XCTAssertEqual(backdrop.minY, 0, accuracy: 1.5, "the backdrop runs under the status bar")
        XCTAssertEqual(card.minY, sheet.top + 12, accuracy: 2, "the sheet starts top_inset below the safe area")
        XCTAssertGreaterThan(card.maxY, sheet.screen.height - 4, "the sheet reaches the screen's foot")
    }
}
