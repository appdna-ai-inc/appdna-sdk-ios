import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// PROBE (prints, then asserts the console's shape): a bottom-zone vertical row authored as a sheet: a magenta fill with
/// `corner_radius` 24, `background_bleed_left/_right/_bottom: edge` and `blur_background`. The console draws it edge to
/// edge with rounded top corners. Rendered through the real `OnboardingFlowHost` in a key window; the page is white.
@MainActor
final class BottomSheetRowProbeTests: G10RenderCase {
    private func sheet(blur: Bool) throws -> (box: CGRect?, cornerInk: Bool, screen: CGSize) {
        let json = """
        {"id":"f","name":"f","version":1,"settings":{"show_progress":false},"steps":[{"id":"s","type":"custom","hide_progress":true,"hide_back":true,
         "layout":{"background":{"type":"color","color":"#FFFFFF"},"content_blocks":[
          {"id":"sh","type":"row","row_direction":"vertical","spacing":0,"zone":"bottom","children":[
            {"id":"h","type":"heading","text":"Sheet title","style":{"font_size":23,"color":"#FFFFFF","alignment":"center"}},
            {"id":"sp","type":"spacer","spacer_height":120}],
           "field_config":{"bg_color":"#FF00FF","corner_radius":24,"row_padding":0,"background_bleed_left":"edge","background_bleed_right":"edge","background_bleed_bottom":"edge","blur_background":\(blur)}}]}}]}
        """
        let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
        let view = OnboardingFlowHost(flow: flow, delegate: nil, eventTracker: nil, onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in },
                                      onStepSkipped: { _, _ in }, onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in })
        let bounds = UIScreen.main.bounds
        let host = UIHostingController(rootView: view.environment(\.colorScheme, .light))
        let window = UIWindow(frame: bounds); window.rootViewController = host; window.makeKeyAndVisible()
        defer { window.isHidden = true }
        var b: CGRect?; var corner = true
        let end = Date().addingTimeInterval(10)
        let pinkish: Match = { r, g, bl in r > 150 && bl > 150 && g < 120 }
        repeat {
            let cg = try XCTUnwrap(SettledRender.image(of: host.view, size: bounds.size).cgImage)
            var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
            _ = px.withUnsafeMutableBytes { buf in
                CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                    .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            }
            let r: Pixels = (px, cg.width, cg.height, CGFloat(cg.width) / bounds.width)
            b = box(r, pinkish)
            if let bb = b { corner = count(r, within: CGRect(x: bb.minX, y: bb.minY, width: 4, height: 4), pinkish) > 0 }
        } while b == nil && Date() < end
        return (b, corner, bounds.size)
    }

    func testASheetRowReachesTheEdgesWithRoundedTopCorners() throws {
        let plain = try sheet(blur: false), blurred = try sheet(blur: true)
        NSLog("[g10-probe sheetrow] plain=\(String(describing: plain.box)) plainCornerInk=\(plain.cornerInk) blur=\(String(describing: blurred.box)) blurCornerInk=\(blurred.cornerInk)")
        for (name, s) in [("plain", plain), ("blur", blurred)] {
            let b = try XCTUnwrap(s.box, "\(name): the sheet is drawn")
            XCTAssertEqual(b.minX, 0, accuracy: 1.5, "\(name): the sheet reaches the left edge")
            XCTAssertEqual(b.maxX, s.screen.width, accuracy: 1.5, "\(name): and the right edge")
            XCTAssertGreaterThan(b.maxY, s.screen.height - 2, "\(name): and the bottom edge")
            XCTAssertFalse(s.cornerInk, "\(name): its top corners are rounded (no fill in the corner's first 4pt)")
        }
    }
}
