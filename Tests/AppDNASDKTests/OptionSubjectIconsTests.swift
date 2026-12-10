import XCTest
import UIKit
@testable import AppDNASDK

/*
 Option-list subject icons (transport, household, money, everyday life) draw on iOS: each Lucide name has Lucide's own
 glyph (LucideGlyphs, generated from the lucide-react package the console draws) and an SF Symbol fallback that this
 system really has, so an option list can use ONE icon system instead of colour emoji. Pinned by the shared fixture
 icon_name_resolution too. Control: a name no table knows has neither.
*/
final class OptionSubjectIconsTests: XCTestCase {
    private let names = ["car","bike","bus","tram-front","footprints","car-taxi-front","baby","paw-print","landmark","piggy-bank","shopping-cart","target","life-buoy","handshake","sprout","utensils","plane","stethoscope","graduation-cap","trees","house","headphones","play","smartphone","clapperboard","coffee","dumbbell","book-open","briefcase","tv","gamepad-2","bed", "compass", "motorbike", "scooter"]

    func testEverySubjectHasLucidesOwnGlyph() {
        let missing = names.filter { LucideGlyphs.nodes[IconMapping.lucideKey($0)] == nil }
        XCTAssertEqual(missing, [], "names with no Lucide glyph data")
    }

    func testEverySubjectHasAnSFSymbolThisSystemDraws() {
        for n in names {
            guard let sf = IconMapping.lucideToSFSymbol[n] else { XCTFail("no SF mapping for \(n)"); continue }
            XCTAssertNotNil(UIImage(systemName: sf), "\(n) -> \(sf) is not a system symbol")
        }
    }

    func testOutlineStyleDrawsLucidesStrokeEvenForANameDrawnSolidElsewhere() {
        let ref = IconReference(library: "lucide", name: "message-circle", color: nil, size: nil)
        let outline = OptionIconLook.resolve(ref, ["option_icon_style": "outline"])!
        let plain = OptionIconLook.resolve(ref, [:])!
        XCTAssertNotNil(OptionIconLook.strokeNodes(outline))
        XCTAssertTrue(outline.outline)
        // CONTROL: unset keeps the default look (the SF Symbol ladder).
        XCTAssertNil(OptionIconLook.strokeNodes(plain))
    }

    func testControlUnknownName() {
        XCTAssertNil(IconMapping.lucideToSFSymbol["no-such-glyph"])
        XCTAssertNil(LucideGlyphs.nodes["no-such-glyph"])
    }
}
