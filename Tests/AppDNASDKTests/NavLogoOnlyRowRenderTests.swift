import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 A nav row that shows ONLY a logo (no back, no close, no progress) is as tall as a row with a control, so the step's
 content starts below it, RENDERED through the real `OnboardingFlowHost` and read back as pixels: the step's heading is
 pure blue and its first blue row is found. RED before: the logo-only row was 0 tall (its leading slot is a width-only
 Spacer and the logo an overlay), so the heading started a whole row higher than under a row with a close button.
 THE CONTROLS (same test): with no row at all the heading starts higher still, so the harness can see a row's height;
 and the close-button row is the reference the logo-only row must equal. Mirrors Android `NavLogoOnlyRowRenderTest`.
*/
@MainActor
final class NavLogoOnlyRowRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 852)

    private func headingTop(_ settings: String) throws -> CGFloat {
        let json = ##"{"id":"f","name":"f","version":1,"settings":"## + settings + ##","steps":[{"id":"s","type":"custom","layout":{"hide_back":true,"content_blocks":[{"id":"h","type":"heading","text":"HHHH","style":{"font_size":30,"color":"#0000FF"}}]}}]}"##
        let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
        let view = OnboardingFlowHost(flow: flow, delegate: nil, eventTracker: nil, onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in },
                                      onStepSkipped: { _, _ in }, onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in })
        let h = HostedStep(view.environment(\.colorScheme, .light).background(Color.white))
        defer { h.close() }
        let end = Date().addingTimeInterval(10)
        repeat {
            if let top = try blueTop(SettledRender.image(of: h.host.view, size: size)) { return top }
        } while Date() < end
        XCTFail("the heading is drawn: \(h.labels())")
        return 0
    }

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

    func testALogoOnlyRowIsAsTallAsARowWithAControl() throws {
        // The logo URL never loads in a test; the row shows because a logo is authored, as on a device mid-load.
        let logoOnly = try headingTop(##"{"show_progress":false,"allow_back":false,"dismiss_allowed":false,"nav_logo_url":"https://example.invalid/logo.png","nav_logo_height":24}"##)
        let withClose = try headingTop(##"{"show_progress":false,"allow_back":false,"dismiss_allowed":true}"##)
        let noRow = try headingTop(##"{"show_progress":false,"allow_back":false,"dismiss_allowed":false}"##)
        print("[nav-logo-row] heading top: logo-only \(logoOnly), close row \(withClose), no row \(noRow)")
        XCTAssertGreaterThan(withClose - noRow, 30, "control: a row with a close button pushes the content down by a row (close \(withClose), none \(noRow))")
        XCTAssertEqual(logoOnly, withClose, accuracy: 1.5, "a logo-only row is a control's height (logo-only \(logoOnly), close row \(withClose))")
    }
}
