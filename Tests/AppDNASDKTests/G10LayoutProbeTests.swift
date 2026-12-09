import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 Layout PROBES (a bottom-sheet row, a card stack): the real step / blocks rendered, the boxes logged as
 `[g10-probe …]`, and the console's geometry asserted. Synthetic flows with flat colours standing in for photos.
*/
@MainActor
final class G10LayoutProbeTests: G10RenderCase {

    // MARK: a bottom-zone row with background_bleed_bottom: edge

    private func sheetFlow(imageBackground: Bool) -> String {
        let bg = imageBackground
            ? ##"{"type":"image","image_url":"https://g10-fidelity.invalid/bg.png","image_fit":"cover"}"##
            : ##"{"type":"color","color":"#00FF00"}"##
        return ##"""
        {"id":"f","name":"f","version":1,"settings":{"show_progress":false,"allow_back":true},"steps":[{"id":"s","type":"custom","hide_progress":true,
         "layout":{"background":\##(bg),"content_blocks":[
          {"id":"sp","type":"spacer","spacer_height":430},
          {"id":"row","type":"row","row_direction":"vertical","spacing":10,"zone":"bottom",
           "field_config":{"bg_color":"#3A3633","corner_radius":12,"row_padding":28,"background_bleed_left":"edge","background_bleed_right":"edge","background_bleed_bottom":"edge"},
           "children":[
            {"id":"h","type":"heading","text":"A TWO LINE TITLE FOR THE SHEET","style":{"font_size":25,"font_weight":900,"color":"#FFFFFF","alignment":"center"}},
            {"id":"t","type":"text","text":"A line of body copy under the title.","style":{"font_size":15,"color":"#FFFFFF","alignment":"center"}},
            {"id":"b","type":"button","text":"GO","action":"next","bg_color":"#FF00FF","text_color":"#FFFFFF","button_height":48}
           ]}]}}]}
        """##
    }

    private func screenHost<V: View>(_ view: V) -> (UIWindow, UIViewController) {
        let bounds = UIScreen.main.bounds
        let host = UIHostingController(rootView: view)
        let window = UIWindow(frame: bounds)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        return (window, host)
    }

    private func sheetBoxes(imageBackground: Bool) throws -> (sheet: CGRect?, button: CGRect?, screen: CGSize, insets: UIEdgeInsets) {
        let png = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 80)).image { c in
            UIColor.green.setFill(); c.fill(CGRect(x: 0, y: 0, width: 40, height: 80))
        }.pngData()!
        let u = URL(string: "https://g10-fidelity.invalid/bg.png")!
        URLCache.shared.storeCachedResponse(CachedURLResponse(response: HTTPURLResponse(url: u, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "image/png"])!, data: png), for: URLRequest(url: u))
        let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(sheetFlow(imageBackground: imageBackground).utf8))
        let view = OnboardingFlowHost(flow: flow, delegate: nil, eventTracker: nil, onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in },
                                      onStepSkipped: { _, _ in }, onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in })
        let (window, host) = screenHost(view.environment(\.colorScheme, .light))
        defer { window.isHidden = true }
        let screen = UIScreen.main.bounds.size
        var sheet: CGRect?, button: CGRect?
        let end = Date().addingTimeInterval(10)
        repeat {
            let image = SettledRender.image(of: host.view, size: screen)
            let cg = try XCTUnwrap(image.cgImage)
            var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
            _ = px.withUnsafeMutableBytes { buf in
                CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                    .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            }
            let r: Pixels = (px, cg.width, cg.height, CGFloat(cg.width) / screen.width)
            sheet = box(r) { r, g, b in abs(Int(r) - 0x3A) < 6 && abs(Int(g) - 0x36) < 6 && abs(Int(b) - 0x33) < 6 }
            button = box(r, magenta)
        } while (sheet == nil || button == nil) && Date() < end
        return (sheet, button, screen, window.safeAreaInsets)
    }

    func testABottomSheetRowSitsAboveTheHomeIndicatorAndBleedsToTheEdge() throws {
        for image in [false, true] {
            let r = try sheetBoxes(imageBackground: image)
            NSLog("[g10-probe sheet image=\(image)] screen=\(r.screen) insets=\(r.insets) sheet=\(String(describing: r.sheet)) button=\(String(describing: r.button))")
            let sheet = try XCTUnwrap(r.sheet, "the sheet is drawn"), button = try XCTUnwrap(r.button, "the button is drawn")
            XCTAssertEqual(sheet.maxY, r.screen.height, accuracy: 1.5, "the sheet bleeds to the screen's bottom edge (image=\(image))")
            // Console: row padding 28 under the button, the zone's 8, and the home indicator's inset under that.
            XCTAssertGreaterThanOrEqual(r.screen.height - button.maxY, 28 + 8 + r.insets.bottom - 1.5,
                                        "the button sits its padding above the home indicator (image=\(image))")
        }
    }

    // MARK: a card stack followed by a row of cards

    private func cardStack() -> [[String: Any]] {
        let chip: (String) -> [String: Any] = { t in
            ["id": "c\(t)", "type": "text", "element_width": "auto", "text": t,
             "block_style": ["border_width": 1, "border_color": "#FFFFFF", "border_radius": 4, "padding_top": 1, "padding_bottom": 1, "padding_left": 5, "padding_right": 5],
             "style": ["font_size": 12, "font_weight": 500, "color": "#FFFFFF", "line_height": 1.2]]
        }
        return [
            ["id": "stk", "type": "stack", "height": 230, "alignment": "top_leading", "block_style": ["border_radius": 12, "margin_top": 14],
             "children": [
                ["id": "img", "type": "image", "image_url": "https://g10-fidelity.invalid/blue.png", "height": 230, "corner_radius": 12, "image_fit": "cover"],
                ["id": "rb", "type": "row", "row_direction": "vertical", "spacing": 0,
                 "block_style": ["padding_left": 14, "padding_right": 14, "padding_bottom": 4], "field_config": ["stack_align": "bottom_left"],
                 "children": [
                    ["id": "hh", "type": "heading", "text": "Card title", "style": ["font_size": 16, "font_weight": 700, "color": "#FFFFFF"]],
                    ["id": "chips", "type": "row", "row_direction": "horizontal", "spacing": 6, "wrap": true, "row_child_fill": false,
                     "children": [chip("12 weeks"), chip("Kit"), chip("Paced")]],
                 ]],
             ]],
            ["id": "below", "type": "row", "row_direction": "horizontal", "spacing": 8, "block_style": ["background_color": "#FF00FF"],
             "children": [["id": "sp2", "type": "spacer", "spacer_height": 60]]],
        ]
    }

    func testACardStackKeepsTheBlockGapToTheNextRow() throws {
        let png = UIGraphicsImageRenderer(size: CGSize(width: 80, height: 60)).image { c in
            UIColor.blue.setFill(); c.fill(CGRect(x: 0, y: 0, width: 80, height: 60))
        }.pngData()!
        let u = URL(string: "https://g10-fidelity.invalid/blue.png")!
        URLCache.shared.storeCachedResponse(CachedURLResponse(response: HTTPURLResponse(url: u, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "image/png"])!, data: png), for: URLRequest(url: u))
        let r = try pixels(render(cardStack(), height: 600), height: 600)
        let blue: Match = { r, g, b in r < 40 && g < 40 && b > 200 }
        let card = box(r, blue)
        let next = box(r, magenta)
        let white = card.flatMap { box(r, within: $0, nearWhite) }
        NSLog("[g10-probe cards] card=\(String(describing: card)) next=\(String(describing: next)) whiteInCard=\(String(describing: white))")
        let c = try XCTUnwrap(card, "the card is drawn"), n = try XCTUnwrap(next, "the next row is drawn")
        XCTAssertEqual(c.height, 230, accuracy: 1.5, "the card is its authored height")
        XCTAssertEqual(n.minY - c.maxY, 12, accuracy: 2, "the renderer's 12pt block gap separates the card and the next row")
    }

    // MARK: a corner badge on a stacked picture card (the badge is the first child of a padded vertical row)

    func testACornerBadgeSitsOnTheCardsTopEdge() throws {
        let png = UIGraphicsImageRenderer(size: CGSize(width: 80, height: 60)).image { c in
            UIColor.blue.setFill(); c.fill(CGRect(x: 0, y: 0, width: 80, height: 60))
        }.pngData()!
        let u = URL(string: "https://g10-fidelity.invalid/blue.png")!
        URLCache.shared.storeCachedResponse(CachedURLResponse(response: HTTPURLResponse(url: u, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "image/png"])!, data: png), for: URLRequest(url: u))
        let chip: [String: Any] = ["id": "c1", "type": "badge", "element_width": "auto", "badge_text": "Chip", "badge_bg_color": "#00000000", "badge_text_color": "#FFFFFF", "badge_corner_radius": 4]
        let raw: [[String: Any]] = [[
            "id": "stk", "type": "stack", "height": 270, "alignment": "top_leading", "block_style": ["border_radius": 12],
            "children": [
                ["id": "img", "type": "image", "image_url": "https://g10-fidelity.invalid/blue.png", "height": 270, "corner_radius": 12, "image_fit": "cover"],
                ["id": "row", "type": "row", "row_direction": "vertical", "spacing": 8,
                 "block_style": ["padding_left": 14, "padding_right": 14, "padding_bottom": 14],
                 "children": [
                    ["id": "tag", "type": "badge", "badge_text": "Corner", "badge_bg_color": "#FF00FF", "badge_text_color": "#FFFFFF", "badge_corner_radius": 0, "horizontal_align": "left", "horizontal_offset": -14],
                    ["id": "sp", "type": "spacer", "spacer_height": 71],
                    ["id": "hd", "type": "heading", "text": "Card title", "style": ["font_size": 20, "font_weight": 700, "color": "#FFFFFF"], "horizontal_align": "left"],
                    ["id": "chips", "type": "row", "row_direction": "horizontal", "spacing": 6, "children": [chip]],
                    ["id": "go", "type": "button", "text": "SELECT", "bg_color": "#FFFFFF", "text_color": "#000000", "button_height": 36],
                 ]],
            ],
        ]]
        let r = try pixels(render(raw, height: 600), height: 600)
        let blue: Match = { r, g, b in r < 40 && g < 40 && b > 200 }
        let card = box(r, blue)
        let badge = box(r, magenta)
        NSLog("[g10-probe badge] card=\(String(describing: card)) badge=\(String(describing: badge))")
        let c = try XCTUnwrap(card, "the card is drawn"), b = try XCTUnwrap(badge, "the badge is drawn")
        XCTAssertEqual(b.minY, c.minY, accuracy: 1.5, "the badge sits on the card's top edge")
        XCTAssertEqual(b.minX, c.minX, accuracy: 1.5, "the badge sits on the card's left edge")
    }

    // MARK: a full-screen cover background picture keeps its own top band

    func testACoverBackgroundIsNotShiftedUp() throws {
        // A phone-shaped picture (1179 x 2556): its top tenth red, the rest blue. Drawn `cover` on the screen, the red
        // band is a tenth of the screen tall, from the very top.
        let size = CGSize(width: 1179, height: 2556)
        let png = UIGraphicsImageRenderer(size: size).image { c in
            UIColor.blue.setFill(); c.fill(CGRect(origin: .zero, size: size))
            UIColor.red.setFill(); c.fill(CGRect(x: 0, y: 0, width: size.width, height: size.height / 10))
        }.pngData()!
        let u = URL(string: "https://g10-fidelity.invalid/cover.png")!
        URLCache.shared.storeCachedResponse(CachedURLResponse(response: HTTPURLResponse(url: u, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "image/png"])!, data: png), for: URLRequest(url: u))
        let json = ##"""
        {"id":"f","name":"f","version":1,"settings":{"show_progress":false},"steps":[{"id":"s","type":"custom","hide_progress":true,
         "layout":{"background":{"type":"image","image_url":"https://g10-fidelity.invalid/cover.png","image_fit":"cover"},
          "content_blocks":[{"id":"t","type":"text","text":"Working","style":{"font_size":22,"color":"#FFFFFF","alignment":"center"}}]}}]}
        """##
        let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: Data(json.utf8))
        let view = OnboardingFlowHost(flow: flow, delegate: nil, eventTracker: nil, onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in },
                                      onStepSkipped: { _, _ in }, onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in })
        let bounds = UIScreen.main.bounds
        let host = UIHostingController(rootView: view.environment(\.colorScheme, .light))
        let window = UIWindow(frame: bounds)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        var redBox: CGRect?, blueBox: CGRect?
        let end = Date().addingTimeInterval(10)
        repeat {
            let image = SettledRender.image(of: host.view, size: bounds.size)
            let cg = try XCTUnwrap(image.cgImage)
            var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
            _ = px.withUnsafeMutableBytes { buf in
                CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                    .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            }
            let r: Pixels = (px, cg.width, cg.height, CGFloat(cg.width) / bounds.width)
            redBox = box(r) { r, g, b in r > 200 && g < 50 && b < 50 }
            blueBox = box(r) { r, g, b in r < 50 && g < 50 && b > 200 }
        } while (redBox == nil || blueBox == nil) && Date() < end
        NSLog("[g10-probe cover] screen=\(bounds.size) insets=\(window.safeAreaInsets) red=\(String(describing: redBox)) blue=\(String(describing: blueBox))")
        let red = try XCTUnwrap(redBox, "the picture's top band is drawn"), blue = try XCTUnwrap(blueBox, "control: the picture is drawn")
        XCTAssertGreaterThan(blue.maxY, bounds.height - 4, "control: the picture reaches the screen's foot")
        XCTAssertEqual(red.minY, 0, accuracy: 1.5, "the band starts at the top")
        XCTAssertEqual(red.height, bounds.height / 10, accuracy: 3, "the band is a tenth of the screen: the picture is not enlarged and shifted up")
    }

    // MARK: a program card over a row of two smaller cards (images with a gradient scrim, badges, locks, chip rows)

    private func seed(_ url: String, _ color: UIColor) {
        let png = UIGraphicsImageRenderer(size: CGSize(width: 80, height: 60)).image { c in
            color.setFill(); c.fill(CGRect(x: 0, y: 0, width: 80, height: 60))
        }.pngData()!
        let u = URL(string: url)!
        URLCache.shared.storeCachedResponse(CachedURLResponse(response: HTTPURLResponse(url: u, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "image/png"])!, data: png), for: URLRequest(url: u))
    }

    private func card(_ id: String, url: String, height: Int, title: String, chips: Bool, offsetY: Int, margin: Int?) -> [String: Any] {
        let chip: (String) -> [String: Any] = { t in
            ["id": "\(id)c\(t)", "type": "text", "element_width": "auto", "text": t,
             "block_style": ["border_width": 1, "border_color": "#FFFFFF", "border_radius": 4, "padding_top": 1, "padding_bottom": 1, "padding_left": 5, "padding_right": 5],
             "style": ["font_size": 12, "font_weight": 500, "color": "#FFFFFF", "alignment": "left", "line_height": 1.2]]
        }
        var inner: [[String: Any]] = [["id": "\(id)h", "type": "heading", "text": title, "style": ["font_size": chips ? 16 : 13, "font_weight": 700, "color": "#FFFFFF", "alignment": "left"], "horizontal_align": "left"]]
        if chips {
            inner.append(["id": "\(id)chips", "type": "row", "row_direction": "horizontal", "spacing": 6, "wrap": true, "row_child_fill": false,
                          "horizontal_align": "left", "children": [chip("Twelve"), chip("Kit"), chip("Paced")]])
        }
        var style: [String: Any] = ["border_radius": 12]
        if let margin { style["margin_top"] = margin }
        return [
            "id": id, "type": "stack", "height": height, "alignment": "top_leading", "block_style": style,
            "children": [
                ["id": "\(id)i", "type": "image", "image_url": url, "height": height, "corner_radius": 12, "image_fit": "cover",
                 "field_config": ["overlay_gradient": ["direction": "to_bottom", "stops": [["color": "#000000", "position": 35, "opacity": 0], ["color": "#000000", "position": 100, "opacity": 0.2]]]]],
                ["id": "\(id)b", "type": "badge", "badge_text": "Tag", "badge_bg_color": "#333333", "badge_text_color": "#FFFFFF", "badge_corner_radius": 0,
                 "horizontal_align": "left", "field_config": ["stack_align": "top_left"]],
                ["id": "\(id)r", "type": "row", "row_direction": "vertical", "spacing": 0, "children": inner,
                 "block_style": ["padding_left": 14, "padding_right": 14, "padding_bottom": chips ? 4 : 2], "field_config": ["stack_align": "bottom_left"]],
                ["id": "\(id)l", "type": "icon", "icon_ref": ["library": "lucide", "name": "lock", "color": "#FFFFFF", "size": 16], "icon_alignment": "center",
                 "field_config": ["stack_align": "center", "stack_offset_y": offsetY], "icon_size": 16],
            ],
        ]
    }

    func testAProgramCardKeepsItsGapAndItsChipsSitAboveItsFoot() throws {
        seed("https://g10-fidelity.invalid/c1.png", .blue)
        seed("https://g10-fidelity.invalid/c2.png", .green)
        seed("https://g10-fidelity.invalid/c3.png", .red)
        let raw: [[String: Any]] = [
            card("p", url: "https://g10-fidelity.invalid/c1.png", height: 230, title: "Program title", chips: true, offsetY: -34, margin: 14),
            ["id": "two", "type": "row", "row_direction": "horizontal", "spacing": 8, "children": [
                card("m", url: "https://g10-fidelity.invalid/c2.png", height: 150, title: "Left card", chips: false, offsetY: -12, margin: nil),
                card("n", url: "https://g10-fidelity.invalid/c3.png", height: 150, title: "Right card", chips: false, offsetY: -12, margin: nil),
            ]],
        ]
        let r = try pixels(render(raw, height: 700), height: 700)
        let blue: Match = { r, g, b in r < 60 && g < 60 && b > 150 }
        let green: Match = { r, g, b in r < 60 && g > 150 && b < 60 }
        let program = try XCTUnwrap(box(r, blue), "the program card is drawn")
        let left = try XCTUnwrap(box(r, green), "the left card is drawn")
        // the chips' white borders inside the program card's lower third
        // Inset past the card's 12pt rounded corners, where the white page shows through and is not a chip.
        let chips = box(r, within: CGRect(x: program.minX + 14, y: program.maxY - 60, width: program.width - 28, height: 60), nearWhite)
        NSLog("[g10-probe program] program=\(program) left=\(left) chipsInk=\(String(describing: chips))")
        XCTAssertEqual(program.height, 230, accuracy: 1.5, "the program card is its authored height")
        XCTAssertEqual(left.minY - program.maxY, 12, accuracy: 2, "the renderer's 12pt gap separates the cards")
        if let chips { XCTAssertGreaterThanOrEqual(program.maxY - chips.maxY, 3, "the chips sit inside the card, above its foot") }
    }

    // MARK: centr-13 shape: where each part of a top_leading picture card's content column sits

    /// The C2 walk read the card's button ending ~50pt above the card's foot (console ~26). This logs every part's frame
    /// (tag, heading, chip box, button) against the card, so the device column can be compared with the console's part
    /// by part. Its assertions are the console's own geometry for a `top_leading` stack: the column starts at the card's
    /// top edge and the parts follow each other `spacing` apart, with the spacers' heights; the empty band under the
    /// button is the card's height minus the column, as it is in the console.
    func testATopLeadingCardColumnIsLaidOutFromTheTop() throws {
        seed("https://g10-fidelity.invalid/c13.png", .blue)
        let chip: (String) -> [String: Any] = { id in
            ["id": id, "type": "badge", "element_width": "auto", "badge_text": "Chip", "badge_bg_color": "#00000000", "badge_text_color": "#FFFF00",
             "badge_corner_radius": 4, "block_style": ["border_width": 1, "border_color": "#FFFF00", "border_radius": 4]]
        }
        let raw: [[String: Any]] = [[
            "id": "stk", "type": "stack", "height": 270, "alignment": "top_leading", "block_style": ["border_radius": 12],
            "children": [
                ["id": "img", "type": "image", "image_url": "https://g10-fidelity.invalid/c13.png", "height": 270, "corner_radius": 12, "image_fit": "cover"],
                ["id": "col", "type": "row", "row_direction": "vertical", "spacing": 8,
                 "block_style": ["padding_left": 14, "padding_right": 14, "padding_bottom": 14],
                 "children": [
                    ["id": "tag", "type": "badge", "badge_text": "Corner", "badge_bg_color": "#FF00FF", "badge_text_color": "#FFFFFF", "badge_corner_radius": 0, "horizontal_align": "left", "horizontal_offset": -14],
                    ["id": "sp", "type": "spacer", "spacer_height": 71],
                    ["id": "hd", "type": "heading", "text": "Card title", "style": ["font_size": 20, "font_weight": 700, "color": "#00FF00", "alignment": "left"], "horizontal_align": "left"],
                    ["id": "sp1", "type": "spacer", "spacer_height": 1],
                    ["id": "chips", "type": "row", "row_direction": "horizontal", "spacing": 6, "wrap": true, "row_child_fill": false, "horizontal_align": "left",
                     "children": [chip("c1"), chip("c2")]],
                    ["id": "go", "type": "button", "text": "SELECT", "action": "next", "bg_color": "#FF0000", "text_color": "#000000", "button_height": 36],
                 ]],
            ],
        ]]
        let r = try pixels(render(raw, height: 600), height: 600)
        let blue: Match = { r, g, b in r < 60 && g < 60 && b > 150 }
        let green: Match = { r, g, b in r < 80 && g > 200 && b < 80 }
        let yellow: Match = { r, g, b in r > 200 && g > 200 && b < 80 }
        let red: Match = { r, g, b in r > 220 && g < 40 && b < 40 }
        let card = try XCTUnwrap(box(r, blue), "the card is drawn")
        let tag = try XCTUnwrap(box(r, magenta), "the tag is drawn")
        let title = try XCTUnwrap(box(r, green), "the title is drawn")
        let chips = try XCTUnwrap(box(r, yellow), "the chips are drawn")
        let button = try XCTUnwrap(box(r, red), "the button is drawn")
        NSLog("[g10-probe c13] card=\(card) tag=\(tag) title=\(title) chips=\(chips) button=\(button) "
              + "tagH=\(tag.height) chipH=\(chips.height) footBand=\(card.maxY - button.maxY) column=\(button.maxY - card.minY + 14)")
        XCTAssertEqual(tag.minY, card.minY, accuracy: 1.5, "the column starts at the card's top edge (#3129)")
        XCTAssertEqual(button.height, 36, accuracy: 1.5, "the button is its authored height")
        XCTAssertEqual(button.minY - chips.maxY, 8, accuracy: 2, "the button sits `spacing` under the chips")
    }
}
