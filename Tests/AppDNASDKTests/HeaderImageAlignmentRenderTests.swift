import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// A paywall header's image sits where `image_alignment` says, capped at `image_max_height`: a wide magenta wordmark
/// (4:1, so 30pt tall is 120pt wide) authored `leading` starts at the column's leading edge; the control, `center`, is
/// centred. RENDERED through the real `PaywallRenderer` and read back as pixels.
@MainActor
final class HeaderImageAlignmentRenderTests: XCTestCase {
    private func ink(_ align: String, alt: Bool = false, authoredShape: Bool = false) throws -> CGRect? {
        let pic = CGSize(width: 400, height: 100)
        let png = UIGraphicsImageRenderer(size: pic).image { c in UIColor.magenta.setFill(); c.fill(CGRect(origin: .zero, size: pic)) }.pngData()!
        let u = URL(string: "https://g10-fidelity.invalid/hdr-mark.png")!
        URLCache.shared.storeCachedResponse(CachedURLResponse(response: HTTPURLResponse(url: u, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "image/png"])!, data: png), for: URLRequest(url: u))
        // `authoredShape`: the header as a real walk authors it: a spacer above, a two-line left title tighter than its
        // natural line, a left subtitle, top_inset 0 and Alt Text (synthetic copy).
        let header = authoredShape
            ? ##"{ "id": "sp", "type": "spacer", "config": { "height": 93 } }, { "id": "h", "type": "header", "config": { "title": "First line\nSecond line", "subtitle": "A short synthetic subtitle under the title", "title_style": { "font_size": 40, "font_weight": 700, "color": "#222222", "alignment": "left", "line_height": 1.12 }, "subtitle_style": { "font_size": 14, "font_weight": 600, "color": "#222222", "alignment": "left" }, "image_url": "\##(u.absoluteString)", "image_alignment": "\##(align)", "image_max_height": 30, "alt": "brand mark", "top_inset": 0 } }, { "id": "g", "type": "spacer", "config": { "height": 11 } },"##
            : ##"{ "id": "h", "type": "header", "config": { "title": "Plans", "image_url": "\##(u.absoluteString)", "image_alignment": "\##(align)", "image_max_height": 30\##(alt ? #", "alt": "brand mark""# : "") } },"##
        let json = """
        { "id": "pw_hdr_img", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" }, "sections": [
            \(header)
            { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#FF8800", "text_color": "#FFFFFF" } } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let h = HostedStep(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            .environment(\.colorScheme, .light))
        defer { h.close() }
        h.spin(0.8)
        _ = h.wait(HostedStep.lookupTimeout) { h.labels().contains { $0.contains("Continue") } }
        let size = CGSize(width: 393, height: 852)
        let cg = try XCTUnwrap(SettledRender.image(of: h.host.view, size: size, minimum: 0.6, timeout: 6).cgImage)
        let w = cg.width, hgt = cg.height, scale = CGFloat(w) / size.width
        var buf = [UInt8](repeating: 0, count: w * hgt * 4)
        let ctx = try XCTUnwrap(CGContext(data: &buf, width: w, height: hgt, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: hgt))
        var x0 = Int.max, y0 = Int.max, x1 = -1, y1 = -1
        for y in 0..<hgt { for x in 0..<w { let i = (y * w + x) * 4
            if buf[i] > 220 && buf[i + 1] < 40 && buf[i + 2] > 220 { x0 = min(x0, x); y0 = min(y0, y); x1 = max(x1, x); y1 = max(y1, y) } } }
        guard x1 >= 0 else { return nil }
        return CGRect(x: CGFloat(x0) / scale, y: CGFloat(y0) / scale, width: CGFloat(x1 - x0 + 1) / scale, height: CGFloat(y1 - y0 + 1) / scale)
    }

    /// PROBE (bisect, round E: leading drawn centred inside the renderer, at the leading edge alone): the magenta mark's
    /// minX in (a) HeaderSection in a ScrollView column like the body's, (b) the same with the close inset the renderer
    /// passes, (c) the renderer with no dismiss and layout padding 0.
    func testProbeWhereTheLeadingImageGetsCentred() throws {
        let pic = CGSize(width: 400, height: 100)
        let png = UIGraphicsImageRenderer(size: pic).image { c in UIColor.magenta.setFill(); c.fill(CGRect(origin: .zero, size: pic)) }.pngData()!
        let u = URL(string: "https://g10-fidelity.invalid/hdr-mark3.png")!
        URLCache.shared.storeCachedResponse(CachedURLResponse(response: HTTPURLResponse(url: u, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "image/png"])!, data: png), for: URLRequest(url: u))
        let data = try JSONDecoder().decode(PaywallSectionData.self, from: Data(#"{"title":"Plans","image_url":"https://g10-fidelity.invalid/hdr-mark3.png","image_alignment":"leading","image_max_height":30}"#.utf8))
        func minX(_ v: some View) throws -> CGFloat {
            let h = HostedStep(v.frame(width: 393, height: 852).background(Color.white))
            defer { h.close() }
            h.spin(0.8)
            let cg = try XCTUnwrap(SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.3, timeout: 4).cgImage)
            var buf = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
            CGContext(data: &buf, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            var x0 = Int.max
            for y in 0..<cg.height { for x in 0..<cg.width { let i = (y * cg.width + x) * 4
                if buf[i] > 220 && buf[i + 1] < 40 && buf[i + 2] > 220 { x0 = min(x0, x) } } }
            return x0 == Int.max ? -1 : CGFloat(x0) / (CGFloat(cg.width) / 393)
        }
        let a = try minX(ScrollView { VStack(spacing: 0) { HeaderSection(data: data, loc: nil, sectionStyle: nil) }.frame(maxWidth: .infinity).padding(20) })
        let b = try minX(ScrollView { VStack(spacing: 0) { HeaderSection(data: data, loc: nil, sectionStyle: nil, closeInset: 48, topInset: 40) }.frame(maxWidth: .infinity).padding(20) })
        let json = ##"{ "id": "pw_probe", "dismiss": { "allowed": false }, "layout": { "type": "stack", "padding": 0, "background": { "type": "color", "value": "#FFFFFF" }, "sections": [ { "id": "h", "type": "header", "config": { "title": "Plans", "image_url": "https://g10-fidelity.invalid/hdr-mark3.png", "image_alignment": "leading", "image_max_height": 30 } }, { "id": "c", "type": "cta", "config": { "cta_action": "purchase" } } ] }, "cta": { "text": "Continue" } }"##
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let sec = config.sections.first
        NSLog("[g10-hdr-probe2] renderer section imageAlignment=\(String(describing: sec?.data?.imageAlignment)) type=\(String(describing: sec?.type))")
        let c = try minX(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in }).environment(\.colorScheme, .light))
        NSLog("[g10-hdr-probe2] scrollColumn=\(a) withCloseInset=\(b) rendererNoDismissPad0=\(c)")
    }

    /// PROBE: which layout centres a leading image in a scroll column. Each variant is drawn in the
    /// probe's ScrollView column (padding 20); logs the magenta ink's minX and width (leading = 20).
    func testProbeLeadingImageVariantsInAScrollColumn() throws {
        let pic = CGSize(width: 400, height: 100)
        let ui = UIGraphicsImageRenderer(size: pic).image { c in UIColor.magenta.setFill(); c.fill(CGRect(origin: .zero, size: pic)) }
        let u = URL(string: "https://g10-fidelity.invalid/hdr-mark4.png")!
        URLCache.shared.storeCachedResponse(CachedURLResponse(response: HTTPURLResponse(url: u, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "image/png"])!, data: ui.pngData()!), for: URLRequest(url: u))
        let img = Image(uiImage: ui)
        func ink(_ v: some View, scroll: Bool = true) throws -> String {
            let body: AnyView = scroll
                ? AnyView(ScrollView { VStack(spacing: 0) { v }.frame(maxWidth: .infinity).padding(20) })
                : AnyView(VStack(spacing: 0) { v; Spacer() }.padding(20))
            let h = HostedStep(body.frame(width: 393, height: 852).background(Color.white))
            defer { h.close() }
            h.spin(0.6)
            let cg = try XCTUnwrap(SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.3, timeout: 4).cgImage)
            var buf = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
            CGContext(data: &buf, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            var x0 = Int.max, x1 = -1, y0 = Int.max, y1 = -1
            for y in 0..<cg.height { for x in 0..<cg.width { let i = (y * cg.width + x) * 4
                if buf[i] > 220 && buf[i + 1] < 40 && buf[i + 2] > 220 { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y) } } }
            let sc = CGFloat(cg.width) / 393
            return x1 < 0 ? "none" : String(format: "minX=%.1f w=%.1f h=%.1f", CGFloat(x0) / sc, CGFloat(x1 - x0 + 1) / sc, CGFloat(y1 - y0 + 1) / sc)
        }
        let data = try JSONDecoder().decode(PaywallSectionData.self, from: Data(#"{"title":"Plans","image_url":"https://g10-fidelity.invalid/hdr-mark4.png","image_alignment":"leading","image_max_height":30}"#.utf8))
        var out: [String] = []
        out.append(try "P1 header " + ink(HeaderSection(data: data, loc: nil, sectionStyle: nil)))
        out.append(try "P1b header noScroll " + ink(HeaderSection(data: data, loc: nil, sectionStyle: nil), scroll: false))
        let row = img.resizable().scaledToFit().frame(maxHeight: 30).frame(maxWidth: .infinity, alignment: .leading)
        out.append(try "P2 row+title " + ink(VStack(spacing: 8) { row; Text("Plans") }))
        out.append(try "P3 row " + ink(row))
        out.append(try "P4 bundled row " + ink(BundledAsyncImage(url: u) { $0.resizable().scaledToFit().frame(maxHeight: 30) } placeholder: { Color.clear.frame(height: 30) }
            .frame(maxWidth: .infinity, alignment: .leading)))
        out.append(try "P5 oneFrame " + ink(img.resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 30, alignment: .leading)))
        out.append(try "P6 hstack " + ink(HStack(spacing: 0) { img.resizable().scaledToFit().frame(maxHeight: 30); Spacer(minLength: 0) }))
        out.append(try "P7 fixedH " + ink(img.resizable().scaledToFit().frame(height: 30).frame(maxWidth: .infinity, alignment: .leading)))
        out.append(try "P8 vstackLeading " + ink(VStack(alignment: .leading, spacing: 8) { row; Text("Plans") }))
        out.append(try "P9 row fixedV " + ink(img.resizable().scaledToFit().frame(maxHeight: 30).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)))
        for line in out { NSLog("[g10-hdr-variants] \(line)") }
    }

    /// PROBE (bisect): the same header drawn directly in a 393pt column, outside the paywall renderer.
    func testProbeTheHeaderAloneInAFixedColumn() throws {
        let pic = CGSize(width: 400, height: 100)
        let png = UIGraphicsImageRenderer(size: pic).image { c in UIColor.magenta.setFill(); c.fill(CGRect(origin: .zero, size: pic)) }.pngData()!
        let u = URL(string: "https://g10-fidelity.invalid/hdr-mark2.png")!
        URLCache.shared.storeCachedResponse(CachedURLResponse(response: HTTPURLResponse(url: u, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "image/png"])!, data: png), for: URLRequest(url: u))
        let data = try JSONDecoder().decode(PaywallSectionData.self, from: Data(#"{"title":"Plans","image_url":"https://g10-fidelity.invalid/hdr-mark2.png","image_alignment":"leading","image_max_height":30}"#.utf8))
        NSLog("[g10-hdr-img-probe] decoded imageAlignment=\(String(describing: data.imageAlignment)) maxHeight=\(String(describing: data.imageMaxHeight))")
        let view = VStack { HeaderSection(data: data, loc: nil, sectionStyle: nil); Spacer() }.frame(width: 393, height: 852).background(Color.white)
        let h = HostedStep(view)
        defer { h.close() }
        h.spin(0.5)
        let cg = try XCTUnwrap(SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.3, timeout: 4).cgImage)
        var buf = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        CGContext(data: &buf, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
            .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        var x0 = Int.max
        for y in 0..<cg.height { for x in 0..<cg.width { let i = (y * cg.width + x) * 4
            if buf[i] > 220 && buf[i + 1] < 40 && buf[i + 2] > 220 { x0 = min(x0, x) } } }
        NSLog("[g10-hdr-img-probe] alone minX=\(CGFloat(x0) / (CGFloat(cg.width) / 393))")
    }

    func testALeadingHeaderImageStartsAtTheLeadingEdge() throws {
        let centre = try XCTUnwrap(try ink("center"), "control: the header image is drawn")
        let leading = try XCTUnwrap(try ink("leading"), "the leading header image is drawn")
        NSLog("[g10-hdr-img] centre=\(centre) leading=\(leading)")
        XCTAssertEqual(centre.height, 30, accuracy: 2, "control: capped at image_max_height")
        XCTAssertEqual(centre.midX, 393 / 2, accuracy: 3, "control: centre is centred")
        // The header's column: the page padding (24) plus, for a first-section header under the default close control,
        // that control's footprint (the inset Android draws too), so 68 here; centred would be 136.7.
        let column = PaywallPage.defaultPadding + PaywallHeaderInset.resolve(nil, isFirstSection: true)
        XCTAssertEqual(leading.minX, column, accuracy: 2, "a leading image starts at the column's leading edge, not centred")
        let withAlt = try XCTUnwrap(try ink("leading", alt: true), "the leading header image with Alt Text is drawn")
        NSLog("[g10-hdr-img] leadingWithAlt=\(withAlt)")
        XCTAssertEqual(withAlt.minX, column, accuracy: 2, "Alt Text does not change where the image sits")
    }

    /// The header as a walk authors it (spacer above, tight left title, subtitle, top_inset 0): still at the leading edge.
    func testALeadingHeaderImageInAnAuthoredHeaderStartsAtTheLeadingEdge() throws {
        let leading = try XCTUnwrap(try ink("leading", authoredShape: true), "the leading header image is drawn")
        let centre = try XCTUnwrap(try ink("center", authoredShape: true), "control: the centred header image is drawn")
        NSLog("[g10-hdr-img] authored centre=\(centre) leading=\(leading)")
        XCTAssertEqual(centre.midX, 393 / 2, accuracy: 3, "control: centre is centred")
        XCTAssertLessThan(leading.minX, 40, "a leading image in an authored header starts at the column's leading edge")
    }
}
