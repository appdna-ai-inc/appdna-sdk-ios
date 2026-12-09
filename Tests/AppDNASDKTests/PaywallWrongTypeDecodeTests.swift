import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 A paywall value stored with the WRONG TYPE costs that value only (`PaywallDecodeRepair`): the setting takes its
 default and the section, the other sections and the paywall are kept, through the production decode
 (`PaywallConfig.decodeWithDarkVariant`). RED before: a wrong type in a `layout.sections` entry dropped that section;
 in `dismiss`, `layout.scroll_cue` or a root `sections` entry the decode threw and the paywall was not presentable.
 CONTROLS: the same document with every value well typed honours every value; a document that is not a paywall at
 all (no repair can help) still fails; and the repaired paywall is DRAWN, as many ink pixels as the well-typed one.
 Shared fixture `dto_parsing/paywall_wrong_type_falls_back`.
*/
@MainActor
final class PaywallWrongTypeDecodeTests: XCTestCase {
    private let size = CGSize(width: 393, height: 852)

    private func doc(layout: [String: Any] = [:], dismiss: [String: Any] = [:], first: [String: Any] = [:], root: Bool = false) -> [String: Any] {
        var a: [String: Any] = ["title": "Unlock everything", "consent_font_size": 14]
        a.merge(first) { $1 }
        let sections: [[String: Any]] = [
            ["id": "a", "type": "features", "config": a],
            ["id": "b", "type": "features", "config": ["title": "Second section"]],
        ]
        var lay: [String: Any] = ["type": "stack", "scroll_cue": false, "background": ["type": "color", "value": "#FFFFFF"]]
        lay.merge(layout) { $1 }
        var d: [String: Any] = ["id": "wrong_types", "name": "wrong_types", "dismiss": ["allowed": true, "glyph": "chevron"].merging(dismiss) { $1 }]
        if root { d["sections"] = sections } else { lay["sections"] = sections }
        d["layout"] = lay
        return d
    }

    private func decode(_ d: [String: Any]) throws -> PaywallConfig {
        try PaywallConfig.decodeWithDarkVariant(d, sanitize: { try JSONSerialization.data(withJSONObject: $0) }, decoder: JSONDecoder())
    }

    func testControlEveryWellTypedValueIsHonoured() throws {
        let c = try decode(doc())
        XCTAssertEqual(c.sections.count, 2)
        XCTAssertEqual(c.layout?.scroll_cue, false)
        XCTAssertEqual(c.dismiss?.glyph, "chevron")
        XCTAssertEqual(c.sections.first?.data?.consentFontSize, 14)
    }

    func testAWrongTypeInDismissOrScrollCueUnsetsOnlyThatValue() throws {
        let cue = try decode(doc(layout: ["scroll_cue": "sometimes"]))
        XCTAssertNil(cue.layout?.scroll_cue, "a word for the flag is unset (the cue's default)")
        XCTAssertEqual(cue.sections.count, 2)
        XCTAssertEqual(cue.dismiss?.glyph, "chevron")
        let glyph = try decode(doc(dismiss: ["glyph": 7]))
        XCTAssertNil(glyph.dismiss?.glyph, "a number for the glyph is unset")
        XCTAssertEqual(glyph.dismiss?.allowed, true, "the rest of dismiss is kept")
        XCTAssertEqual(glyph.layout?.scroll_cue, false)
    }

    func testAWrongTypeInASectionKeepsTheSection() throws {
        for bad: [String: Any] in [["consent_font_size": "large"], ["quote_style": "bold"], ["pinned_overlays_body": ["on": true]]] {
            let c = try decode(doc(first: bad))
            XCTAssertEqual(c.sections.count, 2, "\(bad): the section is kept")
            XCTAssertEqual(c.sections.first?.data?.title, "Unlock everything", "\(bad): its other values are kept")
        }
        XCTAssertNil(try decode(doc(first: ["consent_font_size": "large"])).sections.first?.data?.consentFontSize)
    }

    func testAWrongTypeUnderRootSectionsKeepsThePaywall() throws {
        let c = try decode(doc(first: ["text_wrap": 5, "consent_font_size": "large"], root: true))
        XCTAssertEqual(c.sections.count, 2)
        XCTAssertNil(c.sections.first?.data?.consentFontSize)
        XCTAssertEqual(c.sections.first?.data?.title, "Unlock everything")
    }

    func testControlADocumentNoRepairCanSaveStillFails() {
        // Not JSON at all: the error names no value to remove, so the decode fails as it always did.
        XCTAssertThrowsError(try PaywallDecodeRepair.decode(PaywallConfig.self, [:], sanitize: { _ in Data("nope".utf8) }, decoder: JSONDecoder()))
    }

    func testTheRepairedPaywallIsDrawn() throws {
        func ink(_ config: PaywallConfig) throws -> Int {
            let view = PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
                .frame(width: size.width, height: size.height)
            let host = UIHostingController(rootView: view)
            host.overrideUserInterfaceStyle = .light
            let window = UIWindow(frame: CGRect(origin: .zero, size: size))
            window.rootViewController = host
            window.makeKeyAndVisible()
            host.view.layoutIfNeeded()
            let cg = try XCTUnwrap(SettledRender.image(of: host.view, size: size, minimum: 0.8).cgImage)
            var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
            _ = px.withUnsafeMutableBytes { buf in
                CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                    .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            }
            var n = 0
            for i in stride(from: 0, to: px.count, by: 4) where px[i] < 120 && px[i + 1] < 120 && px[i + 2] < 120 { n += 1 }
            window.isHidden = true
            return n
        }
        let good = try ink(decode(doc(root: true)))
        let repaired = try ink(decode(doc(dismiss: ["glyph": 7], first: ["consent_font_size": "large"], root: true)))
        print("[d30] ink: good \(good), repaired \(repaired)")
        XCTAssertGreaterThan(good, 500, "control: the harness sees the paywall's text")
        XCTAssertGreaterThan(repaired, good / 2, "the repaired paywall draws its sections (good \(good), repaired \(repaired))")
    }
}
