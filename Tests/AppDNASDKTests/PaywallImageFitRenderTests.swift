import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/// A paywall image section draws its picture as `image_fit` says, as the console's `object-fit` does: `contain` whole
/// and centred in its band, `cover` cropped to it. The picture is a wide magenta bar (4:1) in a 160pt band, read back as
/// pixels: contained, it is the column's width and a quarter of that tall; covered, it fills the band's height.
@MainActor
final class PaywallImageFitRenderTests: G10RenderCase {
    private func section(_ fit: String?) throws -> some View {
        let pic = CGSize(width: 400, height: 100)
        let png = UIGraphicsImageRenderer(size: pic).image { c in UIColor.magenta.setFill(); c.fill(CGRect(origin: .zero, size: pic)) }.pngData()!
        let u = URL(string: "https://g10-fidelity.invalid/pw-fit.png")!
        URLCache.shared.storeCachedResponse(CachedURLResponse(response: HTTPURLResponse(url: u, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "image/png"])!, data: png), for: URLRequest(url: u))
        let fitJSON = fit.map { #", "image_fit": "\#($0)""# } ?? ""
        let json = """
        { "id": "pw_fit", "layout": { "type": "stack", "sections": [
          { "type": "image", "config": { "image_url": "\(u.absoluteString)", "height": 160\(fitJSON) } }
        ] } }
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        let s = try XCTUnwrap(config.sections.first { $0.type == "image" })
        return VStack { PaywallImageSectionView(data: s.data, style: s.style).padding(.horizontal, 20); Spacer() }
            .frame(width: size.width, height: size.height).background(Color.white)
    }

    private func ink(_ fit: String?) throws -> CGRect {
        var found: CGRect?
        let end = Date().addingTimeInterval(5)
        repeat { found = box(try pixels(try section(fit)), magenta) } while found == nil && Date() < end
        return try XCTUnwrap(found, "the picture is drawn (\(fit ?? "unset"))")
    }

    func testContainDrawsThePictureWholeAndCoverCropsIt() throws {
        let cover = try ink(nil), contain = try ink("contain")
        NSLog("[g10-pw-fit] cover=\(cover) contain=\(contain)")
        // CONTROL: unset is cover, which fills the band's 160pt height.
        XCTAssertEqual(cover.height, 160, accuracy: 2, "control: a covered picture fills its band")
        XCTAssertEqual(contain.width, size.width - 40, accuracy: 2, "a contained picture is the column's width")
        XCTAssertEqual(contain.height, (size.width - 40) / 4, accuracy: 2, "and keeps its 4:1 shape, whole")
    }
}
