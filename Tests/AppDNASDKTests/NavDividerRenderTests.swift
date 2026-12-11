import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 `nav_divider` draws a hairline across the full width at the foot of the chrome column, RENDERED through the real
 `OnboardingFlowHost` and read back as pixels (a magenta line, a pure blue heading). RED before: the host drew no line
 under the chrome, so no full-width magenta row existed. THE CONTROL (same test): unset draws no magenta row, and the
 heading starts at the same height with and without the line (it takes no height). Mirrors Android `NavDividerRenderTest`.
*/
@MainActor
final class NavDividerRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 852)

    private func render(divider: String?) throws -> (lineRows: [CGFloat], headingTop: CGFloat) {
        let settings = divider.map { ##","nav_divider":"## + $0 } ?? ""
        let json = ##"{"id":"f","name":"f","version":1,"settings":{"show_progress":false,"dismiss_allowed":true"## + settings + ##"},"steps":[{"id":"s","type":"custom","layout":{"content_blocks":[{"id":"h","type":"heading","text":"HHHH","style":{"font_size":30,"color":"#0000FF"}}]}}]}"##
        let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
        let view = OnboardingFlowHost(flow: flow, delegate: nil, eventTracker: nil, onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in },
                                      onStepSkipped: { _, _ in }, onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in })
            .frame(width: size.width, height: size.height).background(Color.white)
        // Hosted in a real window and read once the step has SETTLED: a single synchronous snapshot raced the flow
        // host's first frames, and on a slower simulator (CI's iPhone 16) the step content was not drawn yet while the
        // chrome already was.
        let h = HostedStep(view.environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(0.8)
        let cg = try XCTUnwrap(SettledRender.image(of: h.host.view, size: size, minimum: 0.6, timeout: 6).cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        let scale = CGFloat(cg.width) / size.width
        func magenta(_ x: Int, _ y: Int) -> Bool { let i = (y * cg.width + x) * 4; return px[i] > 220 && px[i + 1] < 40 && px[i + 2] > 220 }
        var rows: [CGFloat] = []
        var heading: CGFloat = -1
        for y in 0..<cg.height {
            if magenta(2, y) && magenta(cg.width / 2, y) && magenta(cg.width - 3, y) { rows.append(CGFloat(y) / scale) }
            if heading < 0 { for x in 0..<cg.width { let i = (y * cg.width + x) * 4; if px[i] < 80 && px[i + 1] < 80 && px[i + 2] > 200 { heading = CGFloat(y) / scale; break } } }
        }
        return (rows, heading)
    }

    func testTheLineRunsFullWidthAtTheChromeFootInNoHeight() throws {
        let with = try render(divider: ##"{"color":"#FF00FF","thickness":2}"##)
        let without = try render(divider: nil)
        XCTAssertFalse(with.lineRows.isEmpty, "a full-width magenta line is drawn under the chrome")
        XCTAssertLessThan(with.lineRows.last ?? 999, with.headingTop, "the line sits above the heading")
        XCTAssertTrue(without.lineRows.isEmpty, "CONTROL: unset draws no line")
        XCTAssertEqual(with.headingTop, without.headingTop, accuracy: 0.5, "the line takes no height")
    }

    func testAStepHidesTheFlowsLine() throws {
        let json = ##"{"id":"f","name":"f","version":1,"settings":{"nav_divider":{"color":"#FF00FF"}},"steps":[{"id":"s","type":"custom","layout":{"nav_divider":{"hidden":true}}}]}"##
        let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
        XCTAssertNil(StepPresentation.resolve(settings: flow.settings, step: flow.steps.first).navDivider)
        XCTAssertEqual(StepPresentation.resolve(settings: flow.settings, step: nil).navDivider?.color, "#FF00FF")
    }
}
