import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 A nav-row `icon` accessory's `button_size` (circle diameter) and `border_width` (ring weight), RENDERED through the real
 `OnboardingFlowHost` and read back as pixels: the magenta ring's bounding box and its stroke thickness on the centre row.
 RED before: the host always framed the button 32pt with a 1.5pt ring, so an authored 22 / 3 measured as the default.
 THE CONTROL (same test): unset draws the shipped 32 / 1.5 ring. Mirrors Android `NavIconButtonSizeRenderTest`.
*/
@MainActor
final class NavIconButtonSizeRenderTests: XCTestCase {
    private let size = CGSize(width: 393, height: 852)

    /// (ring width in pt, stroke thickness in pt on the ring's centre row)
    private func ring(_ extra: String) throws -> (width: CGFloat, stroke: CGFloat) {
        let json = ##"{"id":"f","name":"f","version":1,"settings":{"show_progress":false,"dismiss_allowed":true,"nav_accessory":{"type":"icon","text":" ","border_color":"#FF00FF""## + extra + ##"}},"steps":[{"id":"s","type":"custom","layout":{"content_blocks":[{"id":"h","type":"heading","text":"H"}]}}]}"##
        let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
        let view = OnboardingFlowHost(flow: flow, delegate: nil, eventTracker: nil, onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in },
                                      onStepSkipped: { _, _ in }, onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in })
            .frame(width: size.width, height: size.height).background(Color.white)
        var image: UIImage?
        let done = expectation(description: "snapshot")
        Snapshotting<AnyView, UIImage>.image(layout: .fixed(width: size.width, height: size.height), traits: .init(userInterfaceStyle: .light))
            .snapshot(AnyView(view)).run { image = $0; done.fulfill() }
        wait(for: [done], timeout: 10)
        let cg = try XCTUnwrap(image?.cgImage)
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = px.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        let scale = CGFloat(cg.width) / size.width
        func magenta(_ x: Int, _ y: Int) -> Bool { let i = (y * cg.width + x) * 4; return px[i] > 160 && px[i + 1] < 110 && px[i + 2] > 160 }
        var minX = Int.max, maxX = -1, minY = Int.max, maxY = -1
        for y in 0..<min(cg.height, Int(200 * scale)) { for x in 0..<cg.width where magenta(x, y) {
            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y) } }
        XCTAssertGreaterThanOrEqual(maxX, 0, "a magenta ring is drawn in the nav row")
        let cy = (minY + maxY) / 2
        var run = 0
        var x = minX
        while x <= maxX && magenta(x, cy) { run += 1; x += 1 }
        return (CGFloat(maxX - minX + 1) / scale, CGFloat(run) / scale)
    }

    func testAnAuthoredCircleSizeAndRingWeightAreDrawn() throws {
        let authored = try ring(##","button_size":22,"border_width":3"##)
        let control = try ring("")
        // SwiftUI's stroke straddles the circle's edge: the outer width is the diameter plus the ring weight.
        XCTAssertEqual(authored.width, 25, accuracy: 1.5, "an authored 22pt circle with a 3pt ring")
        XCTAssertEqual(authored.stroke, 3, accuracy: 1, "an authored 3pt ring")
        XCTAssertEqual(control.width, 33.5, accuracy: 1.5, "CONTROL: unset is the shipped 32pt circle")
        XCTAssertEqual(control.stroke, 1.5, accuracy: 1, "CONTROL: unset is the shipped 1.5pt ring")
    }

    func testTheResolverClampsAndIgnoresStrings() throws {
        let json = ##"{"type":"icon","button_size":200,"border_width":0.1}"##
        let raw = try JSONDecoder().decode(NavAccessory.self, from: Data(json.utf8))
        let a = try XCTUnwrap(NavChrome.resolveAccessory(raw, stepIndex: 0, totalSteps: 1))
        XCTAssertEqual(a.buttonSize, 64); XCTAssertEqual(a.borderWidth, 0.5)
        let s = try JSONDecoder().decode(NavAccessory.self, from: Data(##"{"type":"icon","button_size":"22"}"##.utf8))
        XCTAssertNil(NavChrome.resolveAccessory(s, stepIndex: 0, totalSteps: 1)?.buttonSize)
    }
}
