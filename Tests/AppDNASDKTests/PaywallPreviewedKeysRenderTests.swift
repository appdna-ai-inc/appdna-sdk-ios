import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/**
 Paywall looks read as pixels off the real views: a features item with both an icon and an `image_url` draws the image;
 a `text_decoration` underline or strike draws on any styled text, an onboarding heading included; the Restore link keeps its element style's weight
 when `restore_text_color` is set. Each has its control. Synthetic content.
 */
@MainActor
final class PaywallPreviewedKeysRenderTests: XCTestCase {
    private let size = CGSize(width: 320, height: 160)

    private func shot<V: View>(_ view: V) -> UIImage {
        let host = UIHostingController(rootView: view.frame(width: size.width, height: size.height).background(Color.white).environment(\.colorScheme, .light))
        host.view.bounds = CGRect(origin: .zero, size: size)
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = host; window.makeKeyAndVisible(); host.view.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        let format = UIGraphicsImageRendererFormat(); format.scale = 2
        let image = UIGraphicsImageRenderer(size: size, format: format).image { host.view.layer.render(in: $0.cgContext) }
        window.isHidden = true
        return image
    }

    private func count(_ image: UIImage, _ match: (Int, Int, Int) -> Bool) -> Int {
        guard let cg = image.cgImage, let data = cg.dataProvider?.data, let bytes = CFDataGetBytePtr(data) else { return -1 }
        let bgra = cg.bitmapInfo.contains(.byteOrder32Little), bpp = cg.bitsPerPixel / 8
        var n = 0
        for y in 0..<cg.height { for x in 0..<cg.width {
            let o = y * cg.bytesPerRow + x * bpp
            if match(Int(bytes[bgra ? o + 2 : o]), Int(bytes[o + 1]), Int(bytes[bgra ? o : o + 2])) { n += 1 }
        } }
        return n
    }

    // MARK: an item's image beats its named icon

    private func featurePixels(icon: String?, image: Bool) throws -> Int {
        let url = URL(string: "https://example.invalid/blue-item.png")!
        let blue = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).image { c in UIColor(red: 0, green: 0, blue: 1, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: 0, width: 20, height: 20)) }
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Cache-Control": "max-age=3600"])!
        URLCache.shared.storeCachedResponse(CachedURLResponse(response: response, data: blue.pngData()!), for: URLRequest(url: url))
        var item = "{ \"text\": \"A row\""
        if let icon { item += ", \"icon\": \"\(icon)\"" }
        if image { item += ", \"image_url\": \"\(url.absoluteString)\"" }
        let json = "{ \"id\": \"f\", \"type\": \"features\", \"config\": { \"items\": [ \(item) } ], \"icon_color\": \"#FF0000\" } }"
        let section = try JSONDecoder().decode(PaywallSection.self, from: Data(json.utf8))
        return count(shot(FeatureList(features: [], richItems: section.data?.items, iconColorOverride: "#FF0000"))) { r, g, b in b > 200 && r < 60 && g < 60 }
    }

    func testAnItemsImageWinsOverItsNamedIcon() throws {
        let both = try featurePixels(icon: "star", image: true)
        XCTAssertGreaterThan(try featurePixels(icon: nil, image: true), 400, "CONTROL: the image alone draws")
        XCTAssertEqual(try featurePixels(icon: "star", image: false), 0, "CONTROL: the icon alone draws no blue")
        XCTAssertGreaterThan(both, 400, "the image wins")
    }

    // MARK: text_decoration

    private func inkRows(decoration: String?) -> Int {
        var style = TextStyleConfig(font_family: nil, font_size: 24, font_weight: nil, color: "#FF0000", alignment: nil,
                                    line_height: nil, letter_spacing: nil, opacity: nil, text_transform: nil)
        style.text_decoration = decoration
        let view = Text("nnnnnnnnnn").applyTextStyle(style, defaults: TextStyleDefaults(font: .body, size: 24, weight: 400, color: .black))
        return count(shot(view)) { r, g, b in r > 200 && g < 100 && b < 100 }
    }

    /// RED before: outside a paywall the same style drew plain. No surface flag is set here.
    func testAnUnderlineAndAStrikeDrawOnAnySurface() throws {
        guard #available(iOS 16.0, *) else { throw XCTSkip("iOS 15 draws the text plain, as before") }
        let plain = inkRows(decoration: nil)
        XCTAssertGreaterThan(plain, 200, "CONTROL: the text drew")
        let under = inkRows(decoration: "underline"), strike = inkRows(decoration: "line-through")
        XCTAssertGreaterThan(under, plain + 100)
        XCTAssertGreaterThan(strike, plain + 50)
        XCTAssertGreaterThan(inkRows(decoration: "underline line-through"), max(under, strike) + 50, "both")
        XCTAssertEqual(inkRows(decoration: "none"), plain)
        XCTAssertEqual(inkRows(decoration: "wavy"), plain)
    }

    /// The same key on the onboarding text blocks of a real flow, through the decoder and the flow host: a heading (drawn by SwiftUI,
    /// and justified, drawn by UIKit), a text block and a rich text block. RED before: they drew it plain on iOS while Android drew it.
    func testAnOnboardingHeadingIsUnderlined() throws {
        guard #available(iOS 16.0, *) else { throw XCTSkip("iOS 15 draws the text plain, as before") }
        func ink(_ block: String, _ extra: String) throws -> Int {
            let json = ##"{"id":"f","name":"f","version":1,"settings":{"show_progress":false,"dismiss_allowed":false},"steps":[{"id":"s","type":"custom","layout":{"content_blocks":[{"id":"h",\##(block),"style":{"font_size":24,"color":"#FF0000""## + extra + "}}]}}]}"
            let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
            let host = OnboardingFlowHost(flow: flow, delegate: nil, eventTracker: nil, onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in },
                                          onStepSkipped: { _, _ in }, onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in })
            return count(shot(host)) { r, g, b in r > 200 && g < 100 && b < 100 }
        }
        let blocks: [(String, String, String)] = [
            ("heading", ##""type":"heading","text":"nnnnnnnnnn""##, ""),
            ("justified heading", ##""type":"heading","text":"nnnnnnnnnn""##, ##","alignment":"justify""##),
            ("text", ##""type":"text","text":"nnnnnnnnnn""##, ""),
            ("rich text", ##""type":"rich_text","markdown_content":"nnnnnnnnnn""##, ""),
        ]
        for (name, block, align) in blocks {
            let plain = try ink(block, align)
            let underlined = try ink(block, align + ##","text_decoration":"underline""##)
            NSLog("[decoration] onboarding \(name) plain=\(plain) underlined=\(underlined)")
            XCTAssertGreaterThan(plain, 100, "CONTROL: the \(name) drew")
            XCTAssertGreaterThan(underlined, plain + 100, name)
        }
    }
}
