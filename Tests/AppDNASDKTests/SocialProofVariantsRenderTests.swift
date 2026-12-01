// SocialProofVariantsRenderTests.swift
//
// RENDERED through the real `PaywallRenderer` and the real `ContentBlockRendererView`, read back as pixels and
// through the accessibility tree: a paywall social_proof section with sub_type award draws its awards between laurel
// branches in the authored laurel colour; stats draw their figures; a social_proof content block draws a press-logo
// row of wordmarks. Controls in the same tests: the same awards in black draw no magenta (the harness can see the
// colour), and an app_rating section draws no variant row. Android `SocialProofVariantsRenderTest` is the same check;
// `dto_parsing/social_proof_variants` pins the resolver on both. Synthetic content only.
import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

@MainActor
final class SocialProofVariantsRenderTests: XCTestCase {

    private let size = CGSize(width: 393, height: 852)

    private func host<V: View>(_ view: V) -> UIHostingController<AnyView> {
        let host = UIHostingController(rootView: AnyView(view.frame(width: size.width, height: size.height)))
        host.view.bounds = CGRect(origin: .zero, size: size)
        host.view.backgroundColor = .white
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        return host
    }

    private func paywallHost(_ config: String) throws -> UIHostingController<AnyView> {
        let json = """
        { "id": "render_sp", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" },
          "sections": [ { "id": "sp", "type": "social_proof", "config": \(config) } ] },
          "cta": { "text": "Continue", "style": { "bg_color": "#222222", "text_color": "#FFFFFF" } } }
        """
        let decoded = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        return host(PaywallRenderer(config: decoded, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in }))
    }

    /// The section's accessibility tree, read from the view `PaywallRenderer` draws for the section, fed the decoded
    /// section data exactly as the renderer feeds it. Hosted directly: `PaywallRenderer` draws its sections in a ScrollView,
    /// whose contents this harness cannot read (it exposes only the close and the CTA), so the pixels above go through
    /// the whole renderer and the tree goes through the section.
    private func paywallTree(_ config: String) throws -> HostedStep {
        let json = """
        { "id": "render_sp", "layout": { "type": "stack", "background": { "type": "color", "value": "#FFFFFF" },
          "sections": [ { "id": "sp", "type": "social_proof", "config": \(config) } ] } }
        """
        let decoded = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let section = try XCTUnwrap(decoded.sections.first { $0.type == "social_proof" })
        let data = section.data
        let view: AnyView
        if let resolved = SocialProofVariants.resolve(subType: data?.subType, proofItems: data?.proofItems?.value) {
            // what `PaywallRenderer` draws for award / stats / logos, with the arguments it passes.
            view = AnyView(SocialProofVariantView(resolved: resolved, caption: data?.text, ink: PaywallTextDefaults.readable(on: "#FFFFFF"),
                                                  accentHex: data?.accentColor, textHex: data?.textColor))
        } else {
            view = AnyView(SocialProof(data: data, sectionStyle: section.style))  // app_rating, as the renderer's default
        }
        let h = HostedStep(view.padding(20).background(Color.white).environment(\.colorScheme, .light))
        h.spin(0.6)
        return h
    }

    private func magenta(_ host: UIHostingController<AnyView>) throws -> Int {
        let cg = try XCTUnwrap(SettledRender.image(of: host.view, size: size, minimum: 0.8).cgImage)
        let w = cg.width, h = cg.height
        var b = [UInt8](repeating: 0, count: w * h * 4)
        b.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        var n = 0
        for y in 0..<Int(Double(h) * 0.55) {
            for x in 0..<w {
                let i = (y * w + x) * 4
                if b[i] > 180 && b[i + 1] < 110 && b[i + 2] > 180 { n += 1 }
            }
        }
        return n
    }

    private let awards = ##"{ "sub_type": "award", "proof_items": [ { "title": "Synthetic Award", "subtitle": "Featured" }, { "title": "Second Prize", "subtitle": "2026" } ], "accent_color": "#COLOUR" }"##

    func testAnAwardSectionDrawsLaurelsInTheLaurelColour() throws {
        let pink = try paywallHost(awards.replacingOccurrences(of: "#COLOUR", with: "#FF00FF"))
        let m = try magenta(pink)
        print("[social-proof] ios award laurels magenta=\(m)")
        XCTAssertGreaterThan(m, 300, "the laurels are not drawn in the authored laurel colour")
        // CONTROL: the same awards in black draw no magenta, so the count above is the laurels.
        let black = try paywallHost(awards.replacingOccurrences(of: "#COLOUR", with: "#000000"))
        XCTAssertEqual(try magenta(black), 0)
        let tree = try paywallTree(awards.replacingOccurrences(of: "#COLOUR", with: "#FF00FF")); defer { tree.close() }
        XCTAssertTrue(tree.wait(4) { tree.has(label: "Synthetic Award, Featured") }, "award item not in the tree: \(tree.labels())")
        XCTAssertTrue(tree.has(label: "Second Prize, 2026"), "award item not in the tree: \(tree.labels())")
    }

    func testAStatsSectionDrawsItsFiguresAndAnAppRatingSectionDrawsNoVariant() throws {
        let stats = try paywallTree(#"{ "sub_type": "stats", "proof_items": [ { "title": "10M+", "subtitle": "users" }, { "title": "4.8", "subtitle": "rating" }, { "subtitle": "dropped" } ] }"#)
        defer { stats.close() }
        XCTAssertTrue(stats.wait(4) { stats.has(label: "10M+ users") }, "stat not drawn: \(stats.labels())")
        XCTAssertTrue(stats.has(label: "4.8 rating"), "stat not drawn: \(stats.labels())")
        XCTAssertFalse(stats.labels().contains { $0.contains("dropped") })
        // CONTROL: app_rating keeps its own branch: its caption, no variant row.
        let rating = try paywallTree(#"{ "sub_type": "app_rating", "rating": 4.5, "text": "Loved by readers" }"#)
        defer { rating.close() }
        XCTAssertTrue(rating.wait(4) { rating.labels().contains { $0.contains("Loved by readers") } }, "control did not draw: \(rating.labels())")
        XCTAssertFalse(rating.has(label: "10M+ users"))
    }

    func testASocialProofBlockDrawsAPressLogoRow() throws {
        let json = #"""
        { "id": "sp", "type": "social_proof", "text": "As featured in",
          "field_config": { "sub_type": "logos", "proof_items": [ { "title": "Daily Ledger" }, { "title": "Tech Weekly" } ] } }
        """#
        let block = try JSONDecoder().decode(ContentBlock.self, from: Data(json.utf8))
        XCTAssertEqual(block.type, .social_proof)
        let h = HostedStep(ContentBlockRendererView(blocks: [block], onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
            .background(Color.white).environment(\.colorScheme, .light))
        defer { h.close() }
        XCTAssertTrue(h.wait(4) { h.has(label: "Daily Ledger") }, "logo wordmark not drawn: \(h.labels())")
        XCTAssertTrue(h.has(label: "Tech Weekly"), "logo wordmark not drawn: \(h.labels())")
        XCTAssertTrue(h.labels().contains { $0.contains("AS FEATURED IN") }, "caption not drawn: \(h.labels())")
    }

    // flows10 — avatars: up to five round photos overlapping, a 2pt ring in the ring colour, the caption BELOW the row
    // in sentence case; an item without a photo is not drawn. Android `SocialProofAvatarsRenderTest` is the same check.
    func testASocialProofBlockDrawsOverlappingAvatarsWithTheCaptionBelow() throws {
        let json = #"""
        { "id": "sp_av", "type": "social_proof", "text": "Joined by many people",
          "field_config": { "sub_type": "avatars", "avatar_size": 64, "ring_color": "#FF00FF", "proof_items": [
            { "title": "Member A", "image_url": "https://cdn.example.com/p1.jpg" }, { "title": "no photo" },
            { "title": "Member B", "image_url": "https://cdn.example.com/p2.jpg" } ] } }
        """#
        let block = try JSONDecoder().decode(ContentBlock.self, from: Data(json.utf8))
        let h = HostedStep(ContentBlockRendererView(blocks: [block], onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant([:]))
            .background(Color.white).environment(\.colorScheme, .light))
        defer { h.close() }
        XCTAssertTrue(h.wait(4) { h.has(label: "Member A") }, "avatar not drawn: \(h.labels())")
        XCTAssertTrue(h.has(label: "Member B"), "avatar not drawn: \(h.labels())")
        XCTAssertFalse(h.has(label: "no photo"), "an item without a photo was drawn: \(h.labels())")
        XCTAssertTrue(h.labels().contains { $0.contains("Joined by many people") }, "caption not drawn in sentence case: \(h.labels())")
        XCTAssertEqual(SocialProofVariants.avatarSize(64), 64)
        XCTAssertEqual(SocialProofVariants.avatarSize(nil), 44)
        XCTAssertEqual(SocialProofVariants.avatarSize(200), 96)
        XCTAssertEqual(SocialProofVariants.avatarOverlap(44), 12)
        XCTAssertEqual(SocialProofVariants.avatarOverlap(64), 17)
    }

    func testTheAvatarRingIsDrawnInTheRingColour() throws {
        let resolved = try XCTUnwrap(SocialProofVariants.resolve(subType: "avatars", proofItems: [
            ["title": "Member A", "image_url": "https://cdn.example.com/p1.jpg"],
            ["title": "Member B", "image_url": "https://cdn.example.com/p2.jpg"],
            ["title": "Member C", "image_url": "https://cdn.example.com/p3.jpg"],
        ]))
        func row(_ ring: String?) -> some View {
            SocialProofVariantView(resolved: resolved, caption: "Joined by many people", ink: Color(hex: "#111111"), ringHex: ring)
                .padding(.top, 80).frame(maxHeight: .infinity, alignment: .top).background(Color.white)
        }
        let pink = try magenta(host(row("#FF00FF")))
        print("[social-proof] ios avatar ring magenta=\(pink)")
        XCTAssertGreaterThan(pink, 300, "the avatar ring is not drawn in the ring colour")
        // CONTROL: unset, the ring is white under dark ink, so no magenta.
        XCTAssertEqual(try magenta(host(row(nil))), 0)
    }
}
