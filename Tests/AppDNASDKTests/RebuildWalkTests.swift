import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 coverage-3 "rebuild real screens" walk (opt-in): every `<KEY>.json` in `.walk-cov/rebuild/` (next to this package) is
 `{ surface, device }`, where `device` is the DEVICE copy the console's sync writes for a hand-authored artifact. It is
 decoded as the SDK decodes the synced entry, drawn by the production renderer in a 393x852 key window, and written to
 `.walk-cov/rebuild/ios/<KEY>.png`. Skips when the directory is absent. Synthetic content only (Rule 11).
*/
@MainActor
final class RebuildWalkTests: XCTestCase {
    private var dir: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".walk-cov/rebuild")
    }

    func testRenderEveryRebuiltScreen() throws {
        guard FileManager.default.fileExists(atPath: dir.path) else { throw XCTSkip("[rebuild] no \(dir.path)") }
        let out = dir.appendingPathComponent("ios")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasSuffix(".json") }.sorted()
        for file in files {
            let key = String(file.dropLast(5))
            let raw = try Data(contentsOf: dir.appendingPathComponent(file))
            guard let obj = try JSONSerialization.jsonObject(with: raw) as? [String: Any],
                  let surface = obj["surface"] as? String, let device = obj["device"] else { continue }
            let data = try JSONSerialization.data(withJSONObject: device)
            let view: AnyView
            switch surface {
            case "paywall":
                let config = try JSONDecoder().decode(PaywallConfig.self, from: data)
                let presentation = ResolvedSurfacePresentation.resolve(config.layout?.presentation, dismissible: config.dismiss?.allowed ?? true)
                view = AnyView(PresentedSurface(presentation: presentation, greedy: true, fill: .white, onDismiss: {}) {
                    PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
                })
            case "message":
                let config = try JSONDecoder().decode(MessageConfig.self, from: data)
                view = AnyView(MessageRenderer(messageId: key, config: config, onCTATap: {}, onDismiss: {}))
            case "survey":
                let config = try JSONDecoder().decode(SurveyConfig.self, from: data)
                view = AnyView(SurveyContainerView(config: config, completion: { _ in }))
            case "onboarding":
                let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: data)
                view = AnyView(OnboardingFlowHost(flow: flow, delegate: nil, eventTracker: nil,
                                                  onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in }, onStepSkipped: { _, _ in },
                                                  onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in }))
            default:
                continue
            }
            let hosted = HostedStep(view.environment(\.colorScheme, .light))
            hosted.spin(1.5)
            let image = SettledRender.image(of: hosted.host.view, size: CGSize(width: 393, height: 852), minimum: 0.4, timeout: 6)
            try image.pngData()?.write(to: out.appendingPathComponent("\(key).png"))
            print("[rebuild] \(key) (\(surface)) labels=\(hosted.labels().prefix(30))")
            hosted.close()
        }
    }
}
