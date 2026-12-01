import XCTest
import SwiftUI
@testable import AppDNASDK

/*
 Opt-in: renders every paywall DEVICE copy in a directory OUTSIDE the repo with the production renderer, in a 393x852
 key window, to `<dir>/ios/<name>.png`. Each `<name>.json` is either `{ "surface": "paywall", "device": { … } }` or
 the device copy itself. The directory is `$APPDNA_PAYWALL_WALK_DIR` (with xcodebuild, pass
 `TEST_RUNNER_APPDNA_PAYWALL_WALK_DIR`), else `/tmp/appdna-paywall-walk`. Skips when it does not exist. Keep real
 configs out of the repo: this file ships in a public package and reads nothing inside it.
*/
@MainActor
final class PaywallDeviceCopyWalkTests: XCTestCase {
    private var dir: URL {
        URL(fileURLWithPath: ProcessInfo.processInfo.environment["APPDNA_PAYWALL_WALK_DIR"] ?? "/tmp/appdna-paywall-walk")
    }

    func testRenderEveryPaywallDeviceCopy() throws {
        guard FileManager.default.fileExists(atPath: dir.path) else { throw XCTSkip("no \(dir.path)") }
        let out = dir.appendingPathComponent("ios")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasSuffix(".json") }.sorted()
        XCTAssertFalse(files.isEmpty, "no .json in \(dir.path)")
        for file in files {
            let name = String(file.dropLast(5))
            let raw = try Data(contentsOf: dir.appendingPathComponent(file))
            let obj = try JSONSerialization.jsonObject(with: raw)
            let device = (obj as? [String: Any]).flatMap { $0["surface"] as? String == "paywall" ? $0["device"] : nil } ?? obj
            let config = try JSONDecoder().decode(PaywallConfig.self, from: JSONSerialization.data(withJSONObject: device))
            let presentation = ResolvedSurfacePresentation.resolve(config.layout?.presentation, dismissible: config.dismiss?.allowed ?? true)
            let h = HostedStep(PresentedSurface(presentation: presentation, greedy: true, fill: .white, onDismiss: {}) {
                PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
            }.environment(\.colorScheme, .light))
            h.spin(1.0)
            let image = SettledRender.image(of: h.host.view, size: CGSize(width: 393, height: 852), minimum: 0.2, timeout: 3)
            try image.pngData()?.write(to: out.appendingPathComponent("\(name).png"))
            print("[paywall-walk] \(name) -> ios/\(name).png")
            h.close()
        }
    }
}
