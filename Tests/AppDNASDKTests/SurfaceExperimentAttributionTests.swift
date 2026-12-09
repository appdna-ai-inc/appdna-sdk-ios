import XCTest
@testable import AppDNASDK

/// A paywall presented under a running experiment records WHICH experiment governed it, in either bucket, so a
/// purchase from it is sent to `/billing/verify` with `experiment_id` (the subscription row's attribution). Mirrors
/// Android `SurfaceExperimentAttributionTest`.
///
/// Before this, only a treatment-bucket presentation was attributed, so every control-bucket purchase reached the
/// server without its experiment and an experiment's revenue counted one arm only. The controls: a paywall no
/// experiment targets records none, another entity is not attributed, and a later presentation that no experiment
/// governs any more clears the previous attribution. Synthetic experiment; bucketing is forced by weights 1.0 / 0.0.
final class SurfaceExperimentAttributionTests: XCTestCase {

    private func makeManagers() -> (ExperimentManager, RemoteConfigManager) {
        let cache = ConfigCache(ttl: 3600, suiteName: "ai.appdna.sdk.test.\(UUID().uuidString)")
        let rcm = RemoteConfigManager(firestorePath: "orgs/o/apps/a", configCache: cache, configTTL: 3600)
        let keychain = KeychainStore(service: "ai.appdna.sdk.test.\(UUID().uuidString)")
        let identity = IdentityManager(keychainStore: keychain)
        let tracker = EventTracker(identityManager: identity)
        let em = ExperimentManager(remoteConfigManager: rcm, identityManager: identity, eventTracker: tracker)
        return (em, rcm)
    }

    private func experiment(controlWeight: Double) -> [String: ExperimentConfig] {
        let control = ExperimentVariant(id: "control", weight: controlWeight, payload: nil, config_ref: "pw-live", is_control: true)
        let treatment = ExperimentVariant(id: "b", weight: 1.0 - controlWeight,
                                          payload: ["id": AnyCodable("pw-b")], config_ref: "pw-b", is_control: false)
        return ["exp-pw": ExperimentConfig(id: "exp-pw", name: "Paywall test", status: "running", type: "paywall",
                                           salt: "salt-pw", platforms: ["ios"], variants: [control, treatment])]
    }

    func testAControlBucketPaywallIsAttributedToItsExperiment() {
        let (em, rcm) = makeManagers()
        rcm._injectExperimentsForTesting(experiment(controlWeight: 1.0))
        guard case .renderActive = em.resolveSurfacePresentation(surfaceType: "paywall", entityId: "pw-live") else {
            return XCTFail("control bucket renders the live paywall")
        }
        XCTAssertEqual(em.surfaceExperimentId(surfaceType: "paywall", entityId: "pw-live"), "exp-pw")
    }

    func testATreatmentBucketPaywallIsAttributedToItsExperiment() {
        let (em, rcm) = makeManagers()
        rcm._injectExperimentsForTesting(experiment(controlWeight: 0.0))
        guard case .renderTreatment = em.resolveSurfacePresentation(surfaceType: "paywall", entityId: "pw-live") else {
            return XCTFail("treatment bucket renders the variant")
        }
        XCTAssertEqual(em.surfaceExperimentId(surfaceType: "paywall", entityId: "pw-live"), "exp-pw")
    }

    func testControlNoExperimentNoAttributionAndAStaleOneIsCleared() {
        let (em, rcm) = makeManagers()
        _ = em.resolveSurfacePresentation(surfaceType: "paywall", entityId: "pw-live")
        XCTAssertNil(em.surfaceExperimentId(surfaceType: "paywall", entityId: "pw-live"), "no experiment, no attribution")

        rcm._injectExperimentsForTesting(experiment(controlWeight: 1.0))
        _ = em.resolveSurfacePresentation(surfaceType: "paywall", entityId: "pw-live")
        XCTAssertNil(em.surfaceExperimentId(surfaceType: "paywall", entityId: "pw-other"), "another entity is not attributed")

        rcm._injectExperimentsForTesting([:])
        _ = em.resolveSurfacePresentation(surfaceType: "paywall", entityId: "pw-live")
        XCTAssertNil(em.surfaceExperimentId(surfaceType: "paywall", entityId: "pw-live"), "an experiment that ended is forgotten")
    }
}
