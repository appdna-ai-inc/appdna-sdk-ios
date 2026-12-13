import XCTest
import SwiftUI
@testable import AppDNASDK

/// a paywall page gradient follows CSS angles, as the console draws it (`linear-gradient(<angle>deg, …)`):
/// 180° runs top → bottom, 90° left → right. It used the maths convention, so 180° ran RIGHT → LEFT.
/// The page is red at its first stop and blue at its last, with no sections, so the sampled points are background only.
/// NEGATIVE CONTROL: restoring the `cos`/`sin` mapping in `pageGradientPoints` fails both render tests.
@MainActor
final class PaywallPageGradientAngleTests: XCTestCase {

    private func render(angle: Int, stops: String = ##"{"color":"#FF0000","position":0},{"color":"#0000FF","position":100}"##) throws -> (Double, Double) -> Int {
        let json = """
        {"id":"pw_angle","name":"Synthetic angle paywall","layout":{"type":"stack","background":{"type":"gradient",
         "gradient":{"type":"linear","angle":\(angle),"stops":[\(stops)]}},
         "sections":[]},"plans":[]}
        """
        let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(json.utf8))
        return try sample(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in }))
    }

    private func sample<V: View>(_ view: V) throws -> (Double, Double) -> Int {
        let host = UIHostingController(rootView: view)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 393, height: 852))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { ctx in host.view.layer.render(in: ctx.cgContext) }
        guard let cg = image.cgImage else { throw XCTSkip("no frame") }
        let w = cg.width, h = cg.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        // Red minus blue at a point given as fractions of the frame (y from the top): > 0 is the first stop's side.
        return { fx, fy in
            let x = Int(fx * Double(w - 1)), y = Int(fy * Double(h - 1))
            let i = (y * w + x) * 4
            return Int(px[i]) - Int(px[i + 2])
        }
    }

    func testA180DegreePageRunsFromTheTopToTheBottom() throws {
        let r = try render(angle: 180)
        print("[page-gradient] 180 top=\(r(0.02, 0.15)) bottom=\(r(0.02, 0.85)) left=\(r(0.1, 0.5)) right=\(r(0.9, 0.5))")
        XCTAssertGreaterThan(r(0.02, 0.15), 100, "the first stop (red) is at the top")
        XCTAssertLessThan(r(0.02, 0.85), -100, "the last stop (blue) is at the bottom")
        XCTAssertLessThan(abs(r(0.1, 0.5) - r(0.9, 0.5)), 40, "left and right of one row match")
    }

    /// Stop positions are percentages: red holds to 30%, blue from 30% on, so 20% is red and 45% is blue. Read as 0-1
    /// fractions (every position clamped to 1) or spread evenly, neither point is a plain colour.
    func testAMiddleStopSitsAtItsPercentage() throws {
        let r = try render(angle: 180, stops: ##"{"color":"#FF0000","position":0},{"color":"#FF0000","position":30},{"color":"#0000FF","position":30},{"color":"#0000FF","position":100}"##)
        print("[page-gradient] middle stop at20=\(r(0.02, 0.2)) at45=\(r(0.02, 0.45))")
        XCTAssertGreaterThan(r(0.02, 0.2), 240, "red up to 30%")
        XCTAssertLessThan(r(0.02, 0.45), -240, "blue from 30%")
    }

    /// The shared background (an onboarding step, a survey, a styled container) honours the same percentages. RED before:
    /// the colours were spread evenly, so 45% was a blend.
    func testASharedBackgroundsMiddleStopSitsAtItsPercentage() throws {
        let json = ##"{"type":"gradient","gradient":{"type":"linear","angle":180,"stops":[{"color":"#FF0000","position":0},{"color":"#FF0000","position":30},{"color":"#0000FF","position":30},{"color":"#0000FF","position":100}]}}"##
        let bg = try JSONDecoder().decode(BackgroundStyleConfig.self, from: Data(json.utf8))
        let r = try sample(StyleEngine.backgroundView(bg).ignoresSafeArea())
        print("[page-gradient] shared at20=\(r(0.02, 0.2)) at45=\(r(0.02, 0.45))")
        XCTAssertGreaterThan(r(0.02, 0.2), 240, "red up to 30%")
        XCTAssertLessThan(r(0.02, 0.45), -240, "blue from 30%")
    }

    /// The same through a real survey: its theme gradient is drawn by `StyleEngine.linearGradient(from:)`, another path than
    /// the shared background view. Sampled at the screen's edge, clear of the question. RED before: 45% was a blend.
    func testASurveysBackgroundMiddleStopSitsAtItsPercentage() throws {
        let json = ##"""
        { "id": "s", "name": "synthetic", "survey_type": "custom",
          "questions": [ { "id": "q1", "type": "free_text", "text": "What went well?", "required": false } ],
          "appearance": { "presentation": "fullscreen", "theme": { "text_color": "#FFFFFF", "gradient": { "type": "linear", "angle": 180,
            "stops": [ {"color":"#FF0000","position":0}, {"color":"#FF0000","position":30}, {"color":"#0000FF","position":30}, {"color":"#0000FF","position":100} ] } } } }
        """##
        let r = try sample(SurveyContainerView(config: JSONDecoder().decode(SurveyConfig.self, from: Data(json.utf8)), completion: { _ in }))
        print("[page-gradient] survey at20=\(r(0.01, 0.2)) at45=\(r(0.01, 0.45))")
        XCTAssertGreaterThan(r(0.01, 0.2), 240, "red up to 30%")
        XCTAssertLessThan(r(0.01, 0.45), -240, "blue from 30%")
    }

    /// A radial background's middle stop: red holds to 30% of the radius, blue from there on. Sampled 40pt and 155pt below the
    /// centre. RED before: 155pt was a blend of the two.
    func testARadialBackgroundsMiddleStopSitsAtItsPercentage() throws {
        let json = ##"{"type":"gradient","gradient":{"type":"radial","stops":[{"color":"#FF0000","position":0},{"color":"#FF0000","position":30},{"color":"#0000FF","position":30},{"color":"#0000FF","position":100}]}}"##
        let bg = try JSONDecoder().decode(BackgroundStyleConfig.self, from: Data(json.utf8))
        let r = try sample(StyleEngine.backgroundView(bg).ignoresSafeArea())
        let h = 852.0, near = r(0.5, (h / 2 + 40) / h), far = r(0.5, (h / 2 + 155) / h)
        print("[page-gradient] radial near=\(near) far=\(far)")
        XCTAssertGreaterThan(near, 240, "red inside 30% of the radius")
        XCTAssertLessThan(far, -240, "blue outside it")
    }

    func testTheStopsLocations() {
        func at(_ p: [Double?]) -> [Double] {
            StyleEngine.gradientLocations(p.map { GradientStopConfig(color: "#000000", position: $0) })
        }
        XCTAssertEqual(at([0, 62, 62, 100]), [0, 0.62, 0.62, 1])
        XCTAssertEqual(at([nil, nil, nil]), [0, 0.5, 1], "no positions: the even spread")
        XCTAssertEqual(at([0, 80, 40]), [0, 0.8, 0.8], "never below the stop before it")
        XCTAssertEqual(at([0, 1]), [0, 1], "a 0-1 list is fractions")
    }

    func testA90DegreePageRunsFromTheLeftToTheRight() throws {
        let r = try render(angle: 90)
        print("[page-gradient] 90 left=\(r(0.1, 0.5)) right=\(r(0.9, 0.5)) top=\(r(0.02, 0.15)) bottom=\(r(0.02, 0.85))")
        XCTAssertGreaterThan(r(0.1, 0.5), 100, "the first stop (red) is on the left")
        XCTAssertLessThan(r(0.9, 0.5), -100, "the last stop (blue) is on the right")
    }

    func testThePointsAreTheCSSOnes() {
        func round(_ p: UnitPoint) -> [Double] { [Double(p.x), Double(p.y)].map { (($0 * 1000).rounded()) / 1000.0 } }
        let a = PaywallRenderer.pageGradientPoints(angle: 180)
        XCTAssertEqual(round(a.start), [0.5, 0]); XCTAssertEqual(round(a.end), [0.5, 1])
        let b = PaywallRenderer.pageGradientPoints(angle: 90)
        XCTAssertEqual(round(b.start), [0, 0.5]); XCTAssertEqual(round(b.end), [1, 0.5])
    }
}
