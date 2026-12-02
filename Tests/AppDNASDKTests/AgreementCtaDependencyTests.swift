import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK
import SnapshotTesting

/*
 An Agreement holding several consents (none required) gates the CTA with `all_selected`. Each consent is stored at
 `<field_id>.<consent_id>`; the dependency read `field_id` alone, saw nothing picked, and left the button inactive
 with every box ticked, so the user could not get past the step.

 Through the REAL `CtaDependencies.met` and the REAL `ContentBlockRendererView`, read back as pixels. THE CONTROLS:
 two of three ticked keeps it inactive; the old storage shape (a value under `field_id` only) is not a tick.
*/
@MainActor
final class AgreementCtaDependencyTests: XCTestCase {

    private let blocksJSON = """
    [
      { "id": "agree", "type": "agreement", "field_id": "consents",
        "field_config": { "consents": [
          { "id": "tos", "text": "I accept the terms." },
          { "id": "pp", "text": "I have read the privacy notice." },
          { "id": "health", "text": "Process the data I log." } ] } },
      { "id": "cta", "type": "button", "text": "Next", "action": "next", "bg_color": "#00809D", "text_color": "#FFFFFF",
        "field_config": { "cta_dependencies": [ { "block_id": "agree", "condition": "all_selected" } ] } }
    ]
    """

    private func blocks() throws -> [ContentBlock] {
        try JSONDecoder().decode([ContentBlock].self, from: Data(blocksJSON.utf8))
    }

    private let allTicked: [String: Any] = ["consents.tos": true, "consents.pp": true, "consents.health": true]

    func testEveryBoxTickedEnablesTheCta() throws {
        let b = try blocks()
        let cta = try XCTUnwrap(b.first { $0.id == "cta" })
        XCTAssertTrue(CtaDependencies.met(button: cta, blocks: b, inputValues: allTicked), "every consent ticked: active")
        XCTAssertFalse(CtaDependencies.met(button: cta, blocks: b, inputValues: ["consents.tos": true, "consents.pp": true, "consents.health": false]),
                       "control: one unticked keeps it inactive")
        XCTAssertFalse(CtaDependencies.met(button: cta, blocks: b, inputValues: ["consents": true]),
                       "control: a value under field_id alone is not a consent")
        XCTAssertEqual(CtaDependencies.answer(of: try XCTUnwrap(b.first { $0.id == "agree" }), inputValues: allTicked).options, ["tos", "pp", "health"])
    }

    private func tealPixels(_ values: [String: Any]) throws -> Int {
        let size = CGSize(width: 393, height: 360)
        let view = ContentBlockRendererView(blocks: try blocks(), onAction: { _, _ in }, toggleValues: .constant([:]), inputValues: .constant(values))
            .padding(16).frame(width: size.width, height: size.height).background(Color.white)
            .environment(\.googleAttributionBackdrop, .plain(hex: "#FFFFFF"))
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
        // The CTA's own fill at full strength (#00809D); the inactive button draws it at 40% over white.
        var n = 0
        for i in stride(from: 0, to: px.count, by: 4) where abs(Int(px[i]) - 0x00) < 12 && abs(Int(px[i + 1]) - 0x80) < 12 && abs(Int(px[i + 2]) - 0x9D) < 12 { n += 1 }
        return n
    }

    func testTheRenderedCtaTurnsActiveOnlyWhenEveryBoxIsTicked() throws {
        let active = try tealPixels(allTicked)
        let twoOfThree = try tealPixels(["consents.tos": true, "consents.pp": true])
        NSLog("[agreement-cta] active=\(active) twoOfThree=\(twoOfThree)")
        XCTAssertGreaterThan(active, twoOfThree + 2000, "the CTA draws in its full colour once every consent is ticked")
    }
}
