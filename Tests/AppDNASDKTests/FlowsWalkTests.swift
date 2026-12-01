import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

/*
 Full-flow rebuild walk (opt-in): every `<KEY>.json` in `.walk-cov/flows10/` (next to this package) is `{ surface, device }`,
 where `device` is the DEVICE copy the console's sync writes for a hand-authored onboarding flow or paywall. It is decoded
 as the SDK decodes the synced entry and drawn by the production renderer in a 393x852 key window. An onboarding flow is
 drawn once per step, inside the real `OnboardingFlowHost` opened at that step (progress, back chevron and chrome as a
 user who walked there sees them): `.walk-cov/flows10/ios/<KEY>-<NN>.png`. A paywall is `.walk-cov/flows10/ios/<KEY>.png`.
 Skips when the directory is absent. Synthetic content only.
*/
@MainActor
final class FlowsWalkTests: XCTestCase {
    private var dir: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".walk-cov/flows10")
    }

    private func shoot(_ view: AnyView, to url: URL) throws -> [String] {
        let hosted = HostedStep(view.environment(\.colorScheme, .light))
        // 1.0 s + at most 0.3 s to settle: past entry animations, inside the shortest auto_advance (1.5 s) of a rebuilt
        // flow, so an auto-advancing step is captured as itself rather than as the step after it.
        hosted.spin(1.0)
        let image = SettledRender.image(of: hosted.host.view, size: CGSize(width: 393, height: 852), minimum: 0.2, timeout: 0.3)
        try image.pngData()?.write(to: url)
        let labels = Array(hosted.labels().prefix(20))
        hosted.close()
        return labels
    }

    func testRenderEveryFlowStep() throws {
        guard FileManager.default.fileExists(atPath: dir.path) else { throw XCTSkip("[flows10] no \(dir.path)") }
        let out = dir.appendingPathComponent("ios")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasSuffix(".json") }.sorted()
        for file in files {
            let key = String(file.dropLast(5))
            let raw = try Data(contentsOf: dir.appendingPathComponent(file))
            guard let obj = try JSONSerialization.jsonObject(with: raw) as? [String: Any],
                  let surface = obj["surface"] as? String, let device = obj["device"] else { continue }
            let data = try JSONSerialization.data(withJSONObject: device)
            switch surface {
            case "paywall":
                let config = try JSONDecoder().decode(PaywallConfig.self, from: data)
                let presentation = ResolvedSurfacePresentation.resolve(config.layout?.presentation, dismissible: config.dismiss?.allowed ?? true)
                let labels = try shoot(AnyView(PresentedSurface(presentation: presentation, greedy: true, fill: .white, onDismiss: {}) {
                    PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })
                }), to: out.appendingPathComponent("\(key).png"))
                print("[flows10] \(key) paywall labels=\(labels)")
            case "onboarding":
                let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: data)
                for index in 0..<flow.steps.count {
                    let view = AnyView(OnboardingFlowHost(flow: flow, delegate: nil, eventTracker: nil, initialStepIndex: index,
                                                          onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in }, onStepSkipped: { _, _ in },
                                                          onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in }))
                    let labels = try shoot(view, to: out.appendingPathComponent(String(format: "%@-%02d.png", key, index + 1)))
                    print("[flows10] \(key) step \(index + 1)/\(flow.steps.count) labels=\(labels)")
                }
            default:
                continue
            }
        }
    }
}
