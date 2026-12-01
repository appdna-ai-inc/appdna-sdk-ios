import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 IS A MODAL MESSAGE / PAYWALL AUTHORED AS A BOTTOM SHEET DRAWN AS ONE?

 The shared fixture `dto_parsing/surface_presentation` pins the resolution. This is the render half: the REAL
 `MessageRenderer` (modal) and `PresentedSurface` around a paywall-shaped view, in a key window, read back as
 geometry (a sheet's content sits at the bottom of the window, a card's in the middle) and pixels (the backdrop in
 its authored colour). Red against the previous renderer: `presentation` was not decoded, so every modal drew as
 the centred card on a 40% black dim — the sheet assertions fail and the backdrop reads black, not the authored blue.
*/
@MainActor
final class SurfacePresentationRenderTests: XCTestCase {

    private func message(_ presentation: String?) throws -> HostedStep {
        let p = presentation.map { ##", "presentation": \##($0)"## } ?? ""
        let json = """
        { "name": "synthetic", "message_type": "modal",
          "content": { "title": "A synthetic title", "body": "Body copy", "cta_text": "Continue",
                       "background_color": "#FFFFFF", "text_color": "#111111"\(p) },
          "trigger_rules": { "event": "e" } }
        """
        let config = try JSONDecoder().decode(MessageConfig.self, from: Data(json.utf8))
        let hosted = HostedStep(MessageRenderer(messageId: "m", config: config, onCTATap: {}, onDismiss: {})
            .environment(\.colorScheme, .light))
        hosted.spin(1.0)
        return hosted
    }

    private func frame(_ hosted: HostedStep, _ label: String) -> CGRect? {
        _ = hosted.wait(HostedStep.lookupTimeout) { hosted.has(label: label) }
        return hosted.elements().first(where: { $0.accessibilityLabel == label })?.accessibilityFrame
    }

    private func rgb(_ hosted: HostedStep, at p: CGPoint) throws -> (Int, Int, Int) {
        let image = SettledRender.image(of: hosted.host.view, size: CGSize(width: 393, height: 852), minimum: 0.4, timeout: 4)
        let cg = try XCTUnwrap(image.cgImage)
        var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = bytes.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8,
                      bytesPerRow: cg.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        let x = Int(p.x * image.scale), y = Int(p.y * image.scale), i = (y * cg.width + x) * 4
        return (Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]))
    }

    func testAModalAuthoredAsABottomSheetSitsAtTheBottom() throws {
        let sheet = try message(#"{ "style": "bottom_sheet" }"#); defer { sheet.close() }
        let cta = try XCTUnwrap(frame(sheet, "Continue"), "labels: \(sheet.labels())")
        if cta.maxY <= 852 - 140 {
            // Diagnostics for a failure: every element's frame, and the picture.
            let image = SettledRender.image(of: sheet.host.view, size: CGSize(width: 393, height: 852), minimum: 0.4, timeout: 4)
            try? image.pngData()?.write(to: URL(fileURLWithPath: "/tmp/wcov-sheet-diag.png"))
            print("[sheet-diag] \(sheet.elements().map { "\($0.accessibilityLabel ?? "-")@\($0.accessibilityFrame)" })")
        }
        XCTAssertGreaterThan(cta.maxY, 852 - 140, "a sheet's CTA sits near the bottom; it is at \(cta)")
        // Flush with the bottom edge: the bottom row is the sheet (its fill or its CTA), never the grey backdrop.
        let (br, bg, bb) = try rgb(sheet, at: CGPoint(x: 196, y: 846))
        XCTAssertFalse(abs(br - bg) < 12 && abs(bg - bb) < 12 && br < 200, "the sheet reaches the bottom edge; (196, 846) reads (\(br),\(bg),\(bb))")
        let card = try message(nil); defer { card.close() }
        let ccta = try XCTUnwrap(frame(card, "Continue"))
        XCTAssertLessThan(ccta.maxY, 852 - 160, "control: the classic modal's CTA is mid-screen; it is at \(ccta)")
    }

    func testTheBackdropTakesItsAuthoredColourAndOpacity() throws {
        // Over a hosted window with no app behind it, a full-opacity blue backdrop reads blue at the top of the screen.
        let blue = try message(##"{ "style": "bottom_sheet", "backdrop_color": "#1D4ED8", "backdrop_opacity": 1 }"##); defer { blue.close() }
        let (r, g, b) = try rgb(blue, at: CGPoint(x: 196, y: 60))
        XCTAssertTrue(b > 180 && r < 80 && g < 120, "backdrop at the top reads (\(r),\(g),\(b)), want #1D4ED8")
        let dim = try message(nil); defer { dim.close() }
        let (r2, _, b2) = try rgb(dim, at: CGPoint(x: 196, y: 60))
        XCTAssertFalse(b2 > 180 && r2 < 80, "control: the classic dim is not blue")
    }

    func testAPaywallShapedViewInASheetIsBoundedAndFullScreenIsNot() throws {
        let sheet = ResolvedSurfacePresentation.resolve(
            try JSONDecoder().decode(SurfacePresentationConfig.self, from: Data(#"{ "style": "bottom_sheet", "height": "medium" }"#.utf8)),
            dismissible: true)
        let hosted = HostedStep(PresentedSurface(presentation: sheet, greedy: true, fill: .white, onDismiss: {}) {
            Color.red.overlay(Text("Paywall marker"))
        })
        hosted.spin(1.0); defer { hosted.close() }
        let m = try XCTUnwrap(frame(hosted, "Paywall marker"), "labels: \(hosted.labels())")
        XCTAssertGreaterThan(m.minY, 852 * 0.45, "a medium sheet's content starts in the lower half; at \(m)")
        // The default backdrop is a 40% black dim over the (white) window: grey, never the paywall's red (255, 0, 0).
        let (r, g, b) = try rgb(hosted, at: CGPoint(x: 196, y: 100))
        XCTAssertTrue(abs(r - g) < 30 && abs(r - b) < 30, "the top of the screen is backdrop, not the paywall's red; it reads (\(r),\(g),\(b))")
        let full = HostedStep(PresentedSurface(presentation: .resolve(nil, dismissible: true), onDismiss: {}) {
            Color.red.overlay(Text("Paywall marker"))
        })
        full.spin(0.6); defer { full.close() }
        let (fr, _, _) = try rgb(full, at: CGPoint(x: 196, y: 100))
        XCTAssertGreaterThan(fr, 200, "control: full screen is the surface itself")
    }

    func testASwipeDownClosesPastItsThresholdOnly() {
        XCTAssertTrue(PresentedSurface<EmptyView>.swipeCloses(translation: 121, predicted: 121), "a drag past 120pt closes")
        XCTAssertTrue(PresentedSurface<EmptyView>.swipeCloses(translation: 40, predicted: 300), "a fling closes")
        XCTAssertFalse(PresentedSurface<EmptyView>.swipeCloses(translation: 80, predicted: 200), "a short drag springs back")
        XCTAssertFalse(PresentedSurface<EmptyView>.swipeCloses(translation: -200, predicted: -400), "a drag up never closes")
    }

    /// Hosted the way an app hosts it (no forced frame, the device's safe area): the sheet's fill runs under the home
    /// indicator and its last control stays above it.
    func testASheetKeepsItsLastControlAboveTheHomeIndicator() throws {
        let json = """
        { "name": "synthetic", "message_type": "modal",
          "content": { "title": "A synthetic title", "body": "Body copy", "cta_text": "Continue",
                       "background_color": "#FFFFFF", "text_color": "#111111", "button_color": "#16A34A",
                       "presentation": { "style": "bottom_sheet" } },
          "trigger_rules": { "event": "e" } }
        """
        let config = try JSONDecoder().decode(MessageConfig.self, from: Data(json.utf8))
        let host = UIHostingController(rootView: MessageRenderer(messageId: "m", config: config, onCTATap: {}, onDismiss: {})
            .environment(\.colorScheme, .light))
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))
        let size = window.bounds.size
        let inset = window.safeAreaInsets.bottom
        let image = SettledRender.image(of: host.view, size: size, minimum: 0.4, timeout: 4)
        let cg = try XCTUnwrap(image.cgImage)
        var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = bytes.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        func px(_ x: CGFloat, _ y: CGFloat) -> (Int, Int, Int) {
            let i = (Int(y * image.scale) * cg.width + Int(x * image.scale)) * 4
            return (Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]))
        }
        // The lowest row of the green CTA, scanning up a column inside the button but clear of its label.
        var lowestGreen: CGFloat = -1
        var y = size.height - 1
        while y > size.height * 0.4 { let (r, g, b) = px(40, y); if g > 130 && r < 60 && b < 110 { lowestGreen = y; break }; y -= 1 }
        print("[sheet-inset] window \(size) inset \(inset) lowest CTA row \(lowestGreen)")
        XCTAssertGreaterThan(lowestGreen, 0, "the CTA was found")
        XCTAssertLessThan(lowestGreen, size.height - inset, "the CTA ends above the home indicator (inset \(inset))")
        XCTAssertGreaterThan(lowestGreen, size.height * 0.75, "the CTA sits at the bottom of the screen")
        let (r, g, b) = px(size.width / 2, size.height - 2)
        XCTAssertTrue(r > 240 && g > 240 && b > 240, "the sheet's white fill runs under the home indicator; it reads (\(r),\(g),\(b))")
    }

    /**
     A `fit` sheet is as tall as its content (G6 walk, 2026-12-01): a generated message-shaped sheet (a rich title, a
     body, a three-row check list, a CTA and a quiet link) opened at the full cap on wcp-sim, its content at the top and
     the lower half an empty white band. Hosted the way an app hosts it. The sheet's white fill must start no more
     than the grab handle's band above the title, and the bottom of the sheet must be the content's (the quiet link
     sits near the bottom edge). Control: the same content authored `large` IS the tall sheet, so the harness can see
     the defect.
     */
    func testAFitSheetIsAsTallAsItsContent() throws {
        func host(_ height: String) throws -> (UIWindow, UIHostingController<AnyView>) {
            let json = """
            { "name": "synthetic", "message_type": "modal",
              "content": { "title": "Tonight's [ritual](color:C9A35B) is ready", "body": "Take a few quiet minutes to look back and set one intention for the days ahead.",
                           "cta_text": "Start now", "secondary_cta_text": "Not now", "button_color": "#C9A35B", "button_text_color": "#0B1026",
                           "corner_radius": 28, "title_font_size": 22, "body_font_size": 17, "dismiss_allowed": true,
                           "content_blocks": [ { "id": "list_1", "type": "list", "list_style": "check",
                                                 "items": ["First synthetic row", "Second synthetic row", "Third synthetic row"] } ],
                           "presentation": { "style": "bottom_sheet", "height": "\(height)", "backdrop": "dim", "corner_radius": 28, "backdrop_opacity": 0.5 } },
              "trigger_rules": { "event": "e" } }
            """
            let config = try JSONDecoder().decode(MessageConfig.self, from: Data(json.utf8))
            let host = UIHostingController(rootView: AnyView(MessageRenderer(messageId: "m", config: config, onCTATap: {}, onDismiss: {})
                .environment(\.colorScheme, .light)))
            host.view.backgroundColor = .clear
            let window = UIWindow(frame: UIScreen.main.bounds)
            window.backgroundColor = .black
            window.rootViewController = host
            window.makeKeyAndVisible()
            RunLoop.current.run(until: Date().addingTimeInterval(1.5))
            return (window, host)
        }
        /// The first row, scanning down the left margin, that is the sheet's white fill.
        func whiteTop(_ host: UIViewController, _ size: CGSize) throws -> CGFloat {
            let image = SettledRender.image(of: host.view, size: size, minimum: 0.4, timeout: 4)
            let cg = try XCTUnwrap(image.cgImage)
            var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
            _ = bytes.withUnsafeMutableBytes { buf in
                CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                    .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            }
            var y: CGFloat = 0
            while y < size.height {
                let i = (Int(y * image.scale) * cg.width + Int(40 * image.scale)) * 4
                if bytes[i] > 235 && bytes[i + 1] > 235 && bytes[i + 2] > 235 { return y }
                y += 1
            }
            return size.height
        }
        let (fw, fh) = try host("fit"); defer { fw.isHidden = true }
        let size = fw.bounds.size
        let fitTop = try whiteTop(fh, size)
        let labels = A11yTree.read([fh.view]).map { "\($0.accessibilityLabel ?? "-")@\($0.accessibilityFrame)" }
        print("[sheet-fit] window \(size) fit white top \(fitTop) \(labels)")
        let link = try XCTUnwrap(A11yTree.read([fh.view]).first { $0.accessibilityLabel == "Not now" }?.accessibilityFrame, "labels: \(labels)")
        XCTAssertGreaterThan(link.maxY, size.height - fw.safeAreaInsets.bottom - 40, "the quiet link is at the bottom of a fit sheet: \(link)")
        XCTAssertGreaterThan(fitTop, size.height * 0.3, "a fit sheet starts where its content starts, not near the top of the screen (white from \(fitTop))")

        let (lw, lh) = try host("large"); defer { lw.isHidden = true }
        let largeTop = try whiteTop(lh, size)
        print("[sheet-fit] large white top \(largeTop)")
        XCTAssertLessThan(largeTop, size.height * 0.2, "control: a large sheet is the tall one (white from \(largeTop))")
    }
}
