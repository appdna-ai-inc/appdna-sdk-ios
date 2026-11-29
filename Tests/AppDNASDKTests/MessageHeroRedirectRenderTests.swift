import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 DOES A GENERATED IN-APP HERO DRAW THROUGH ITS STABLE, REDIRECTING URL?

 A generated hero is published as a stable console URL that answers 302 to a freshly signed storage URL: the signed
 URL itself expires after 7 days, while a config cached on a device lives longer. The modal draws
 `content.image_url` through `BundledAsyncPhaseImage` → `AsyncImage` — so the hero draws only if that load follows
 the redirect.

 A real HTTP server on the loopback interface plays both hops: the stable URL → 302 → the signed URL → a real PNG.
 Live renders through the REAL `MessageRenderer`, counting pixels of the served image's colour (red; nothing else on
 the modal is red):
   - THE CONTROL: the same stable URL answering 404 (an object no asset wrote) draws none, so the harness can tell a
     drawn hero from an empty one;
   - the redirecting URL draws the hero.

 🔴 A SERVER, NOT A `URLProtocol` STUB. The first version registered a `URLProtocol` class, which `AsyncImage` consulted
 up to iOS 26. On iOS 27 it does not: measured on the 27.2 simulator, the stub saw no request at all (`requested: []`)
 and both loads went to the real resolver ("A server with the specified hostname could not be found") — so the test
 failed while the SDK did nothing wrong. A socket is what every loader on every release has to use, so the instrument
 no longer depends on how `AsyncImage` builds its session.
*/
/// The two hops a published hero takes, served by `LoopbackHTTPServer` (`SDKHTTPCacheAndShutdownFlushTests.swift`).
final class HeroRedirectServer: @unchecked Sendable {
    enum Mode { case redirect, missing }

    static let png: Data = {
        let r = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40))
        return r.pngData { ctx in UIColor.systemRed.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 40, height: 40)) }
    }()

    private let lock = NSLock()
    private var _mode: Mode = .redirect
    private var _since = 0
    private var http: LoopbackHTTPServer!

    var mode: Mode {
        get { lock.lock(); defer { lock.unlock() }; return _mode }
        set { let n = http.requests.count; lock.lock(); _mode = newValue; _since = n; lock.unlock() }
    }
    /// The paths requested since `mode` was last set.
    var requested: [String] {
        let since: Int = { lock.lock(); defer { lock.unlock() }; return _since }()
        return http.requests.dropFirst(since).map { String($0.split(separator: " ").dropFirst().first ?? "") }
    }
    var port: UInt16 { http.port }

    init() throws {
        http = try XCTUnwrap(LoopbackHTTPServer { [unowned self] label in
            let path = label.split(separator: " ").dropFirst().first.map(String.init) ?? ""
            if path.hasPrefix("/api/v1/public/message-hero/") {
                guard self.mode == .redirect else { return .init(status: 404, headers: [:], body: "") }
                return .init(status: 302, headers: ["Location": self.url("/signed/bucket/hero.png?X-Goog-Signature=fresh"),
                                                    "Cache-Control": "no-store"], body: "")
            }
            if path.hasPrefix("/signed/") {
                return .init(status: 200, headers: ["Content-Type": "image/png", "Cache-Control": "no-store"], body: "", bodyData: Self.png)
            }
            return .init(status: 404, headers: [:], body: "")
        }, "the loopback server did not start")
    }

    func stop() { http.stop() }
    func url(_ path: String) -> String { "http://127.0.0.1:\(port)\(path)" }
}

@MainActor
final class MessageHeroRedirectRenderTests: XCTestCase {

    private let size = CGSize(width: 393, height: 852)

    private var server: HeroRedirectServer!

    override func setUpWithError() throws {
        try super.setUpWithError()
        server = try HeroRedirectServer()
        XCTAssertNotEqual(server.port, 0, "the loopback server did not start")
    }
    override func tearDown() {
        server?.stop()
        super.tearDown()
    }

    private func frame(imageURL: String?) throws -> [UInt8] {
        let hero = imageURL.map { #", "image_url": "\#($0)""# } ?? ""
        let json = """
        { "name": "synthetic", "message_type": "modal",
          "content": { "title": "A synthetic title", "body": "Body copy", "cta_text": "Primary action",
                       "background_color": "#FFFFFF", "text_color": "#111111"\(hero) },
          "trigger_rules": { "event": "e" } }
        """
        let config = try JSONDecoder().decode(MessageConfig.self, from: Data(json.utf8))
        let host = UIHostingController(rootView: AnyView(
            MessageRenderer(messageId: "m", config: config, onCTATap: {}, onDismiss: {})
                .frame(width: size.width, height: size.height)
                .environment(\.colorScheme, .light)
        ))
        host.view.bounds = CGRect(origin: .zero, size: size)
        host.view.backgroundColor = .white
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(3.0))
        defer { window.isHidden = true }
        let image = UIGraphicsImageRenderer(size: size).image { ctx in host.view.layer.render(in: ctx.cgContext) }
        let cg = try XCTUnwrap(image.cgImage)
        var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        _ = bytes.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8,
                      bytesPerRow: cg.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                .draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        return bytes
    }

    /// Pixels of the stub hero's colour (systemRed): only a drawn hero puts any on this white, grey-text modal.
    private func redPixels(_ f: [UInt8]) -> Int {
        var n = 0
        var i = 0
        while i + 3 < f.count {
            if f[i] > 200 && f[i + 1] < 90 && f[i + 2] < 90 { n += 1 }
            i += 4
        }
        return n
    }

    func testAGeneratedHeroDrawsThroughItsRedirectingStableURL() throws {
        server.mode = .missing
        let missing = try frame(imageURL: server.url("/api/v1/public/message-hero/bucket/missing-\(UUID().uuidString).png"))
        XCTAssertFalse(server.requested.isEmpty, "control: the hero load reached the server")
        XCTAssertEqual(redPixels(missing), 0, "THE CONTROL: a stable URL that answers 404 must draw no hero pixels")

        server.mode = .redirect
        let drawn = try frame(imageURL: server.url("/api/v1/public/message-hero/bucket/pending/t/message_hero/2026-10/\(UUID().uuidString).png"))
        XCTAssertTrue(server.requested.contains { $0.hasPrefix("/signed/") },
                      "the load never followed the redirect: \(server.requested)")
        XCTAssertGreaterThan(redPixels(drawn), 1000, "the redirecting stable URL drew no hero pixels")
    }
}
