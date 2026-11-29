// GeneratedDesignRenderTests.swift
//
// RENDER A GENERATED ARTIFACT WITH THE REAL SDK RENDERERS, SCREEN BY SCREEN, SO ITS DESIGN CAN BE JUDGED ON-DEVICE.
//
// The console scores every generated onboarding flow and paywall against a design rubric from the console's own
// preview. The SDK is different code, so the same artifact must also be looked at as the SDK draws it. This harness
// is opt-in: it reads published configs (the JSON the console publishes) from `.design-render/in/` next to this
// package and writes one PNG per screen to `.design-render/out/`. With no input it skips and says so. `.design-render/`
// is git-ignored and never committed: the configs a tester drops there are theirs.
//
//   flow*.json     an OnboardingFlowConfig — every step is drawn on its own, through the real OnboardingFlowHost
//   paywall*.json  a PaywallConfig — drawn through the real PaywallRenderer
//
// Capture: `layer.render(in:)` of the hosted view in a real key window (the path SurfaceSnapshotTests found draws
// scroll content), with a CONTROL that the frame is not a single colour.
//
// © 2026 AppDNA AI, Inc.

import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK

@MainActor
final class GeneratedDesignRenderTests: XCTestCase {

    private typealias Host = TwoScreenLayoutRenderTests.Host

    private var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".design-render")
    }

    override func tearDown() {
        SessionDataStore.shared.clearAll()
        super.tearDown()
    }

    private func inputs(prefix: String) -> [URL] {
        let dir = root.appendingPathComponent("in")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return names.filter { $0.hasPrefix(prefix) && $0.hasSuffix(".json") }.sorted().map { dir.appendingPathComponent($0) }
    }

    private func write(_ host: Host, _ name: String) throws {
        let size = host.window.bounds.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in host.host.view.layer.render(in: ctx.cgContext) }
        let png = try XCTUnwrap(image.pngData(), "\(name): nothing rendered")
        XCTAssertFalse(isUniform(image), "\(name): the frame is a single colour — nothing was drawn")
        let out = root.appendingPathComponent("out")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        try png.write(to: out.appendingPathComponent("\(name).png"))
        print("[design-render] wrote \(out.path)/\(name).png")
    }

    private func isUniform(_ image: UIImage) -> Bool {
        guard let cg = image.cgImage, let data = cg.dataProvider?.data, let p = CFDataGetBytePtr(data) else { return true }
        let n = CFDataGetLength(data)
        let first = (p[0], p[1], p[2])
        var i = 0
        while i < n - 4 { if (p[i], p[i + 1], p[i + 2]) != first { return false }; i += 4 * 97 }
        return true
    }

    func testRenderEveryGeneratedFlowStep() throws {
        let files = inputs(prefix: "flow")
        if files.isEmpty { throw XCTSkip("[design-render] no flow*.json in \(root.path)/in — nothing to render") }
        for file in files {
            let raw = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any] ?? [:]
            let steps = raw["steps"] as? [[String: Any]] ?? []
            XCTAssertFalse(steps.isEmpty, "\(file.lastPathComponent): no steps")
            for (i, step) in steps.enumerated() {
                // One step at a time: the flow is the same document with this step first, so each screen is drawn
                // exactly as the host draws it on arrival — progress, background, pinned zone and all.
                var one = raw
                one["steps"] = [step] + steps.enumerated().filter { $0.offset != i }.map { $0.element }
                let flow = try JSONDecoder().decode(OnboardingFlowConfig.self, from: JSONSerialization.data(withJSONObject: one))
                let host = Host(AnyView(OnboardingFlowHost(
                    flow: flow, delegate: nil, eventTracker: nil,
                    onStepViewed: { _, _ in }, onStepCompleted: { _, _, _ in }, onStepSkipped: { _, _ in },
                    onFlowCompleted: { _ in }, onFlowDismissed: { _, _ in }
                )), TwoScreenLayoutRenderTests.phone)
                host.spin(1.2)
                host.settle()
                let id = (step["id"] as? String) ?? "step\(i + 1)"
                try write(host, "\(file.deletingPathExtension().lastPathComponent)-\(String(format: "%02d", i + 1))-\(id)")
                host.close()
            }
        }
    }

    func testRenderEveryGeneratedPaywall() throws {
        let files = inputs(prefix: "paywall")
        if files.isEmpty { throw XCTSkip("[design-render] no paywall*.json in \(root.path)/in — nothing to render") }
        for file in files {
            let config = try JSONDecoder().decode(PaywallConfig.self, from: Data(contentsOf: file))
            let host = Host(AnyView(PaywallRenderer(config: config, onPlanSelected: { _, _ in }, onRestore: {}, onDismiss: { _ in })),
                            TwoScreenLayoutRenderTests.phone)
            host.spin(1.5)
            host.settle()
            try write(host, file.deletingPathExtension().lastPathComponent)
            host.close()
        }
    }
}
