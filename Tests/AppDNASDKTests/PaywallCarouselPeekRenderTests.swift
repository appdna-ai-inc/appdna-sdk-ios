import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// A `carousel_cards` pager draws each card at 80% of its column, so the next card peeks at the trailing edge, as the
/// console previews it; a `name_row` pager rests on the leading edge, a stacked one in the middle. The cards are flat
/// colours (magenta, then blue) in a 345pt column, read back as pixels.
@MainActor
final class PaywallCarouselPeekRenderTests: G10RenderCase {
    private let blue: Match = { r, g, b in r < 40 && g < 40 && b > 220 }

    private func pager(_ layout: String) -> some View {
        VStack {
            PaywallCardPager(count: 3, initialPage: 0, height: 120, dotHex: "#000000", layout: layout, showDots: false) { i in
                (i == 0 ? Color(red: 1, green: 0, blue: 1) : Color(red: 0, green: 0, blue: 1))
            }
            .frame(width: 345)
            Spacer()
        }
        .frame(width: size.width, height: size.height).background(Color.white)
    }

    func testTheNextCardPeeksAndTheSnapFollowsTheLayout() throws {
        let column = (size.width - 345) / 2
        let row = try pixels(pager("name_row")), stacked = try pixels(pager("stacked"))
        let first = try XCTUnwrap(box(row, magenta), "control: the first card is drawn")
        let next = try XCTUnwrap(box(row, blue), "the next card peeks")
        let centred = try XCTUnwrap(box(stacked, magenta), "the stacked first card is drawn")
        NSLog("[g10-carousel] column=\(column) first=\(first) next=\(next) centred=\(centred)")
        XCTAssertEqual(first.width, 276, accuracy: 1.5, "a card is 80% of the 345pt column")
        XCTAssertEqual(first.minX, column, accuracy: 1.5, "a name_row card rests on the leading edge")
        XCTAssertEqual(next.minX, first.maxX, accuracy: 1.5, "the next card starts where the first ends")
        XCTAssertEqual(centred.midX, size.width / 2, accuracy: 1.5, "a stacked card rests in the middle")
    }
}
