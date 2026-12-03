import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 a step's `content_on_nav_row` starts its content at the top of the chrome rows, RENDERED through the real
 `OnboardingFlowHost` and read back as pixels: the step's heading is pure blue, and its first blue row is found with and
 without the key. RED before: the host stacked the chrome above the content whatever was authored, so both renders put
 the heading at the same height. THE CONTROL (same test): unset, the heading starts below the nav row, so the two layouts
 really differ by the chrome's height. Mirrors Android `ContentOnNavRowRenderTest`.
*/
@MainActor
final class ContentOnNavRowRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 852)

    private func headingTop(onNav: Bool) throws -> CGFloat {
        let layout = onNav ? #","content_on_nav_row":true"# : ""
        let json = ##"{"id":"f","name":"f","version":1,"settings":{"show_progress":false,"dismiss_allowed":true},"steps":[{"id":"s","type":"custom","layout":{"content_blocks":[{"id":"h","type":"heading","text":"HHHH","style":{"font_size":30,"color":"#0000FF"}}]"## + layout + "}}]}"
        let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
        let view = OnboardingFlowHost(flow: flow, delegate: nil, eventTracker: nil, onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in },
                                      onStepSkipped: { _, _ in }, onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in })
        // In a live window: the host keeps its step content transparent until its `.task` has prefetched the images, so a
        // one-shot snapshot of the first frame never holds the heading.
        let h = HostedStep(view.environment(\.colorScheme, .light).background(Color.white))
        defer { h.close() }
        let end = Date().addingTimeInterval(10)
        repeat {
            if let top = try blueTop(SettledRender.image(of: h.host.view, size: size)) { return top }
        } while Date() < end
        XCTFail("the heading is drawn: \(h.labels())")
        return 0
    }

    /// The first blue row of `image`, in points.
    private func blueTop(_ image: UIImage) throws -> CGFloat? {
        let cg = try XCTUnwrap(image.cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        for y in 0..<cg.height { for x in 0..<cg.width {
            let i = (y * cg.width + x) * 4
            if px[i] < 80 && px[i + 1] < 80 && px[i + 2] > 200 { return CGFloat(y) / (CGFloat(cg.width) / size.width) }
        } }
        return nil
    }

    func testTheHeadingStartsOnTheNavRowAndUnsetKeepsItBelow() throws {
        let on = try headingTop(onNav: true)
        let off = try headingTop(onNav: false)
        NSLog("[ifx navrow] on=\(on) off=\(off)")
        XCTAssertGreaterThan(off - on, 30, "on the nav row the heading starts a chrome's height higher (on \(on), off \(off))")
    }
}
