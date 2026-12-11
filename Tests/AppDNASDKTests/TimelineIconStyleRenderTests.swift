import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 RENDERED through the real `PaywallRenderer` in a key window and read back as pixels: an icon-disc timeline's
 `icon_style: outline` draws each glyph as its outline symbol (`lock.open`, `bell`, `hand.thumbsup`), which lays down
 less ink than the filled symbols drawn when the key is unset (the CONTROL, in the same test). The titles and bodies are
 drawn light so only the glyphs are counted. Android `TimelineIconStyleRenderTest` is the same; the rule is pinned by the
 shared fixture `paywall_purchase_elements` (`timeline_icon_style`). Synthetic content only.
*/
@MainActor
final class TimelineIconStyleRenderTests: XCTestCase {

    private func glyphInk(_ extra: String) throws -> Int {
        let json = """
        { "id": "pw_2848", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "t", "type": "timeline", "config": { "marker_style": "icon_disc", "disc_size": 48,
              "title_text_color": "#CCCCCC", "subtitle_text_color": "#CCCCCC", "items": [
              { "title": "Today", "subtitle": "Step one", "icon": "unlock", "icon_color": "#111111", "icon_bg_color": "#FFFFFF" },
              { "title": "Later", "subtitle": "Step two", "icon": "bell", "icon_color": "#111111", "icon_bg_color": "#FFFFFF" },
              { "title": "Last", "subtitle": "Step three", "icon": "thumbs-up", "icon_color": "#111111", "icon_bg_color": "#FFFFFF" } ] \(extra) } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#FF8800", "text_color": "#FFFFFF" } } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(0.8)
        _ = h.wait(HostedStep.lookupTimeout) { h.labels().contains { $0.contains("Continue") } }
        let img = SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.6, timeout: 6)
        guard let cg = img.cgImage else { return 0 }
        let w = cg.width, hgt = cg.height
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        guard let ctx = CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0 }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        var n = 0
        for i in stride(from: 0, to: buf.count, by: 4) {
            let r: Int = Int(buf[i]), g: Int = Int(buf[i + 1]), b: Int = Int(buf[i + 2])
            if r < 80, g < 80, b < 80 { n += 1 }
        }
        return n
    }

    func testOutlineGlyphsLayDownLessInkThanTheFilledDefault() throws {
        let filled = try glyphInk("")
        XCTAssertGreaterThan(filled, 100, "CONTROL: the filled glyphs are drawn")
        let outline = try glyphInk(#", "icon_style": "outline""#)
        XCTAssertGreaterThan(outline, 30, "CONTROL: the outline glyphs are drawn too, not dropped")
        XCTAssertLessThan(outline, filled - filled / 5, "outline glyphs: \(outline) vs filled \(filled)")
        let unknown = try glyphInk(#", "icon_style": "hollow""#)
        XCTAssertEqual(Double(unknown), Double(filled), accuracy: Double(filled) * 0.05, "CONTROL: an unknown word keeps filled")
    }

    /// An `outline` disc with a Lucide name draws LUCIDE's own outline (the console's glyph): its ink equals the same
    /// three glyphs drawn by `LucideGlyphView` at the disc's icon size (CONTROL: that reference row is drawn), within 10%.
    func testAnOutlineDiscDrawsLucidesOwnGlyph() throws {
        func magentaInk(_ view: some View, _ size: CGSize) throws -> Int {
            let h = HostedStep(view.frame(width: size.width, height: size.height).background(Color.white))
            defer { h.close() }
            h.spin(0.8)
            let cg = try XCTUnwrap(SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.3, timeout: 6).cgImage)
            var buf = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
            CGContext(data: &buf, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            var n = 0
            for i in stride(from: 0, to: buf.count, by: 4) where buf[i] > 200 && buf[i + 1] < 90 && buf[i + 2] > 200 { n += 1 }
            return n
        }
        let json = """
        { "id": "pw_lucide", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            { "id": "t", "type": "timeline", "config": { "marker_style": "icon_disc", "disc_size": 48, "icon_style": "outline",
              "title_text_color": "#CCCCCC", "subtitle_text_color": "#CCCCCC", "connector_color": "#FFFFFF", "items": [
              { "title": "Today", "subtitle": "Step one", "icon": "unlock", "icon_color": "#FF00FF", "icon_bg_color": "#FFFFFF" },
              { "title": "Later", "subtitle": "Step two", "icon": "bell", "icon_color": "#FF00FF", "icon_bg_color": "#FFFFFF" },
              { "title": "Last", "subtitle": "Step three", "icon": "thumbs-up", "icon_color": "#FF00FF", "icon_bg_color": "#FFFFFF" } ] } },
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#FF8800", "text_color": "#FFFFFF" } } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let drawn = try magentaInk(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light), CGSize(width: 393, height: 852))
        let reference = try magentaInk(VStack(spacing: 30) {
            ForEach(["unlock", "bell", "thumbs-up"], id: \.self) { n in
                LucideGlyphView(nodes: LucideGlyphs.nodes[n] ?? [], size: 24).foregroundColor(Color(red: 1, green: 0, blue: 1))
            }
        }, CGSize(width: 393, height: 852))
        NSLog("[g10-timeline-lucide] drawn=\(drawn) reference=\(reference)")
        XCTAssertGreaterThan(reference, 100, "CONTROL: the reference Lucide glyphs are drawn")
        XCTAssertEqual(Double(drawn), Double(reference), accuracy: Double(reference) * 0.1, "the discs draw Lucide's outline glyphs")
    }

    func testOutlineSymbolNamesExist() {
        XCTAssertEqual(IconMapping.outlineSymbolName("lock.open.fill"), "lock.open")
        XCTAssertEqual(IconMapping.outlineSymbolName("hand.thumbsup.fill"), "hand.thumbsup")
        XCTAssertEqual(IconMapping.outlineSymbolName("bell"), "bell")
        for name in ["unlock", "bell", "thumbs-up", "star", "lock", "shield", "users", "heart", "clock"] {
            let sf = IconMapping.lucideToSFSymbol[name]!
            XCTAssertNotNil(UIImage(systemName: IconMapping.outlineSymbolName(sf)), "\(name) -> \(sf) has an outline symbol")
        }
    }

    func testResolver() throws {
        let none = try JSONDecoder().decode(PaywallSectionData.self, from: Data("{}".utf8))
        XCTAssertEqual(PaywallPurchaseElements.timelineIconStyle(none), "filled")
        let out = try JSONDecoder().decode(PaywallSectionData.self, from: Data(#"{"icon_style":" Outline "}"#.utf8))
        XCTAssertEqual(PaywallPurchaseElements.timelineIconStyle(out), "outline")
        let chip = try JSONDecoder().decode(PaywallSectionData.self, from: Data(#"{"footer_note_icon_style":"OUTLINE"}"#.utf8))
        XCTAssertEqual(PaywallPurchaseElements.footerNoteIconStyle(chip), "outline")
        XCTAssertEqual(PaywallPurchaseElements.footerNoteIconStyle(none), "filled")
    }
}
