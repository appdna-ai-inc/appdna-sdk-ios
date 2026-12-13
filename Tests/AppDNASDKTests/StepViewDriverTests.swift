// StepViewDriverTests.swift
//
// Tests that OPERATE a real onboarding step view in a real key window: type into its UIKit text field,
// tap its rows and its Continue through the accessibility tree (automation enabled the way
// accessibility-snapshot tooling enables it), and read what the step hands on.
//
//   - advancing while a location resolve is in flight stores the TYPED text — through the form step's
//     Continue (`FormStepView`) and through a content-block step's button (`OnboardingStepRouter`);
//   - the step's Google credit is decided once per change of what the step draws, not once per body
//     pass (`GoogleCreditMemo`).
//
// Only the network is stubbed: a URLProtocol registered for the shared session answers the
// autocomplete with one synthetic row and holds every resolve open, so the tap's resolve is still in
// flight when Continue is tapped. All place data is synthetic.
//
// © 2026 AppDNA AI, Inc.

import XCTest
import SwiftUI
import UIKit
@testable import AppDNASDK


// MARK: - The geocoding stub

/// Answers the autocomplete with one synthetic Google row; holds every resolve OPEN (no reply), so a
/// tap's resolve stays in flight for as long as the test needs.
final class GeocodeStallingProxy: URLProtocol {
    static var autocompleteCalls = 0
    static var resolveCalls = 0
    static let row: [String: Any] = [
        "id": "ChIJ-synthetic-springfield", "provider": "google",
        "formatted_address": "Springfield, IL, USA", "city": "Springfield",
    ]

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.path.contains("/geocode/") == true
    }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return }
        if url.path.hasSuffix("/resolve") {
            Self.resolveCalls += 1
            return // held open
        }
        Self.autocompleteCalls += 1
        let body = try! JSONSerialization.data(withJSONObject: ["data": ["suggestions": [Self.row]]])
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

// MARK: - Advancing while a resolve is in flight

@MainActor
final class LocationAdvanceViewTests: XCTestCase {

    private var savedClient: APIClient?

    /// The field that registered with the step's settlement.
    private var registered: LocationSuggestionSearch?

    override func setUp() {
        super.setUp()
        registered = nil
        LocationAdvanceSettlement.registeredForTesting = { [weak self] _, holder in self?.registered = holder }
        GeocodeStallingProxy.autocompleteCalls = 0
        GeocodeStallingProxy.resolveCalls = 0
        URLProtocol.registerClass(GeocodeStallingProxy.self)
        savedClient = AppDNA.apiClientForTesting
        AppDNA.apiClientForTesting = APIClient(apiKey: "synthetic-key", environment: .production)
    }

    override func tearDown() {
        LocationAdvanceSettlement.registeredForTesting = nil
        AppDNA.apiClientForTesting = savedClient
        URLProtocol.unregisterClass(GeocodeStallingProxy.self)
        SessionDataStore.shared.clearAll()
        super.tearDown()
    }

    /// Types into the field, waits for the Google row the stubbed autocomplete lists, and taps it, so
    /// its resolve is held open; then taps Continue.
    ///
    /// The row is tapped through the accessibility tree where it is reachable (a field in the step's
    /// pinned zone). A field inside the step's scroll view is not published to the tree in a package
    /// test, so its row is tapped through the field's own holder — `select(at:)`, the call the row's
    /// button makes — reached through the step's settlement as the field registers. Continue is always
    /// a real tap.
    private func typeTapAndContinue(_ step: HostedStep, holder: () -> LocationSuggestionSearch?) {
        step.type("Springf")
        XCTAssertTrue(step.wait { GeocodeStallingProxy.autocompleteCalls == 1 && (holder()?.results.isEmpty == false) },
                      "the stubbed autocomplete listed the row")
        if step.labels().contains(where: { $0.contains("Springfield") }) {
            print("[advance] the row: a real tap")
            step.tap("the Google row") { $0.contains("Springfield") }
        } else {
            print("[advance] the row: the holder's select(at: 0)")
            holder()?.select(at: 0)
            step.spin(0.2)
        }
        XCTAssertTrue(step.wait { GeocodeStallingProxy.resolveCalls == 1 }, "the tap sent its resolve")
        XCTAssertEqual(holder()?.isResolving, true, "the resolve is in flight")
        step.tap("Continue") { $0 == "Continue" }
    }

    private func router(_ json: String, onNext: @escaping ([String: Any]?) -> Void) throws -> OnboardingStepRouter {
        let step = try JSONDecoder().decode(OnboardingStep.self, from: Data(json.utf8))
        return OnboardingStepRouter(step: step, onNext: onNext, onSkip: {})
    }

    /// The legacy FORM step: an optional Location field, a Google row tapped, and Continue tapped while
    /// its resolve is still in flight. The step hands on the typed text.
    /// RED CONTROL: `FormStepView.handleSubmit` without `locationSettlement.settleInto` hands on no
    /// answer for the field.
    func testTheFormStepsContinueMidResolveStoresTheTypedText() throws {
        var payloads: [[String: Any]?] = []
        let view = try router(
            #"{"id":"where","type":"form","config":{"title":"Where?","fields":[{"id":"home","type":"location","label":"Home","required":false}]}}"#,
            onNext: { payloads.append($0) }
        )
        let step = HostedStep(view)
        defer { step.close() }
        typeTapAndContinue(step, holder: { registered })
        XCTAssertTrue(step.wait { !payloads.isEmpty }, "Continue advanced the step")
        XCTAssertEqual(payloads.first??["home"] as? String, "Springf", "the typed text is the answer")
        XCTAssertEqual(GeocodeStallingProxy.resolveCalls, 1, "control: the resolve was in flight, never answered")
    }

    /// A content-block step: an optional `input_location` and a Continue button, both in the step's
    /// pinned bottom zone, so the row and Continue are both real taps. The same.
    /// RED CONTROL: `OnboardingStepRouter.onNext` without `locationSettlement.settleInto` hands on no
    /// answer for the field.
    func testABlockStepsContinueMidResolveStoresTheTypedText() throws {
        var payloads: [[String: Any]?] = []
        let view = try router(
            #"{"id":"where","type":"custom","config":{"content_blocks":[{"id":"loc","type":"input_location","field_id":"home","zone":"bottom"},{"id":"go","type":"button","text":"Continue","action":"next","zone":"bottom"}]}}"#,
            onNext: { payloads.append($0) }
        )
        let step = HostedStep(view)
        defer { step.close() }
        typeTapAndContinue(step, holder: { registered })
        XCTAssertTrue(step.wait { !payloads.isEmpty }, "Continue advanced the step")
        XCTAssertEqual(payloads.first??["home"] as? String, "Springf", "the typed text is the answer")
        XCTAssertEqual(GeocodeStallingProxy.resolveCalls, 1, "control: the resolve was in flight, never answered")
    }
}

// MARK: - The credit is decided once per change of what the step draws

@MainActor
final class GoogleCreditMemoViewTests: XCTestCase {

    override func tearDown() {
        SessionDataStore.shared.clearAll()
        super.tearDown()
    }

    /// The router re-renders on every published change of its interaction store (and on every
    /// keystroke). With a Google answer held, each of those body passes used to encode the whole
    /// step; now the step is encoded once, and the credit is still drawn.
    /// RED CONTROL: the router calling `GoogleCredit.shows(step:…)` directly encodes once per pass.
    func testBodyPassesDoNotReEncodeTheStep() throws {
        let home = GoogleAttributionData.google
        SessionDataStore.shared.setOnboardingResponses(["places": ["home": home]])
        let step = try JSONDecoder().decode(OnboardingStep.self, from: Data(
            #"{"id":"c","type":"custom","config":{"content_blocks":[{"id":"t","type":"text","text":"Welcome from {{responses.places.home.city}}"}]}}"#.utf8
        ))
        let store = HostDataInteractionStore()
        let view = OnboardingStepRouter(step: step, onNext: { _ in }, onSkip: {},
                                        accumulatedResponses: ["places": ["home": home]], interactionStore: store)
        let hosted = HostedStep(view)
        defer { hosted.close() }
        XCTAssertTrue(hosted.wait { hosted.has(label: GoogleMapsAttribution.label) }, "the credit is drawn")
        let before = GoogleCredit.sourcesBuilt
        for _ in 0..<5 {
            store.objectWillChange.send()
            hosted.spin(0.1)
        }
        XCTAssertEqual(GoogleCredit.sourcesBuilt - before, 0, "five body passes, no new encode of the step")
        XCTAssertTrue(hosted.has(label: GoogleMapsAttribution.label), "the credit is still drawn")
    }

    /// The memo: a keystroke into a field holding no Google answer reuses the sources and the answer;
    /// a Google answer that moves re-walks; a changed patch re-encodes.
    func testTheMemoRebuildsOnlyWhatChanged() throws {
        let step = try JSONDecoder().decode(OnboardingStep.self, from: Data(
            #"{"id":"c","type":"custom","config":{"content_blocks":[{"id":"t","type":"text","text":"Hi {{responses.places.home.city}}"},{"id":"sel","type":"input_select","field_id":"pick","field_options":[{"id":"a","label":"A"}]}]}}"#.utf8
        ))
        let memo = GoogleCreditMemo()
        func shows(inputs: [String: Any], accumulated: [String: Any], patches: [String: [String: Any]] = [:]) -> Bool {
            memo.shows(step: step, override: nil, fieldConfigOverrides: patches, fieldOptionsOverrides: [:],
                       answers: GoogleCredit.Answers(accumulated: accumulated, stepInputs: inputs, sessionStore: [:]))
        }
        let google = ["places": ["home": GoogleAttributionData.google]]
        let start = GoogleCredit.sourcesBuilt
        XCTAssertTrue(shows(inputs: ["nick": "A"], accumulated: google))
        XCTAssertTrue(shows(inputs: ["nick": "Ab"], accumulated: google))
        XCTAssertEqual(GoogleCredit.sourcesBuilt - start, 1, "a keystroke reuses the sources")
        XCTAssertFalse(shows(inputs: [:], accumulated: ["places": ["work": GoogleAttributionData.google]]),
                       "the Google answer moved where no token reads it: re-walked, no credit")
        XCTAssertFalse(shows(inputs: [:], accumulated: [:]), "no Google answer: no credit")
        XCTAssertTrue(shows(inputs: [:], accumulated: google, patches: ["sel": ["search_placeholder": "x"]]))
        XCTAssertEqual(GoogleCredit.sourcesBuilt - start, 2, "a new patch re-encodes")
    }
}

// MARK: - The colour behind the step credit

final class GoogleAttributionStepBackdropTests: XCTestCase {

    /// The step credit is drawn on what the flow host draws: a chat step is dark whatever the
    /// appearance, so its credit is white. RED CONTROL: deciding from the step's `background` alone
    /// (nil on a chat step) gives the system background, which is light in a light appearance.
    func testAChatStepsCreditIsDecidedByTheChatFill() throws {
        typealias A = GoogleMapsAttribution
        let chat = try JSONDecoder().decode(OnboardingStep.self, from: Data(#"{"id":"chat","type":"interactive_chat","config":{}}"#.utf8))
        XCTAssertEqual(A.backdrop(ofStep: chat.config, type: chat.type), .plain(hex: "#0F172A"))
        XCTAssertEqual(A.variant(on: A.backdrop(ofStep: chat.config, type: chat.type), darkAppearance: false), .white)
        let styled = try JSONDecoder().decode(OnboardingStep.self, from: Data(
            ##"{"id":"chat2","type":"interactive_chat","config":{"chat_config":{"style":{"background_color":"#FAFAFA"}}}}"##.utf8
        ))
        XCTAssertEqual(A.variant(on: A.backdrop(ofStep: styled.config, type: styled.type), darkAppearance: true), .gray)
        let plain = try JSONDecoder().decode(OnboardingStep.self, from: Data(#"{"id":"w","type":"welcome","config":{"title":"Hi"}}"#.utf8))
        XCTAssertEqual(A.backdrop(ofStep: plain.config, type: plain.type), .plain(hex: nil), "the system background follows the appearance")
        let coloured = try JSONDecoder().decode(OnboardingStep.self, from: Data(
            ##"{"id":"w2","type":"welcome","config":{"title":"Hi","background":{"type":"color","color":"#101828"}}}"##.utf8
        ))
        XCTAssertEqual(A.variant(on: A.backdrop(ofStep: coloured.config, type: coloured.type), darkAppearance: false), .white)
    }

    /// A Screen's field logo is drawn on the screen's own fill, or its section's: an authored dark
    /// screen is dark in a light appearance. RED CONTROL: a Screen decided from the system background
    /// (`backdrop(ofScreen:)` answering `.plain(hex: nil)`, the default every Screen had) gives the
    /// gray logo on a dark screen.
    func testAScreensLogoIsDecidedByTheScreenAndSectionFill() throws {
        typealias A = GoogleMapsAttribution
        func screen(_ json: String) throws -> BackgroundConfig {
            try JSONDecoder().decode(BackgroundConfig.self, from: Data(json.utf8))
        }
        func section(_ json: String) throws -> SectionStyle {
            try JSONDecoder().decode(SectionStyle.self, from: Data(json.utf8))
        }
        let dark = A.backdrop(ofScreen: try screen(##"{"type":"solid","color":"#101828"}"##))
        XCTAssertEqual(A.variant(on: dark, darkAppearance: false), .white)
        XCTAssertEqual(A.backdrop(ofScreen: try screen(##"{"type":"gradient","gradient":{"start":"#000000","end":"#FFFFFF"}}"##)), .busy)
        XCTAssertEqual(A.backdrop(ofScreen: try screen(##"{"type":"solid","color":"#FFFFFF","opacity":0.5}"##)), .busy)
        XCTAssertEqual(A.backdrop(ofScreen: nil), .plain(hex: nil))
        let light = A.backdrop(ofSection: try section(##"{"background_color":"#FFFFFF"}"##), behind: dark)
        XCTAssertEqual(A.variant(on: light, darkAppearance: true), .gray, "the section's own fill decides")
        XCTAssertEqual(A.backdrop(ofSection: try section("{}"), behind: dark), dark, "no fill: what is behind")
    }
}
