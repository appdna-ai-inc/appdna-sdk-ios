import XCTest
@testable import AppDNASDK

/// A CTA tap on a journey-delivered (pending) message tells the host's `onMessageAction`, exactly as a message
/// shown by its trigger does (`MessageManager`): the action type and `{"url": ...}`. Synthetic values only.
final class PendingMessageCtaHostNotifyTests: XCTestCase {
    private final class Recorder: AppDNAInAppMessageDelegate {
        var calls: [(String, String, [String: Any]?)] = []
        var onCall: (() -> Void)?
        func onMessageAction(messageId: String, action: String, data: [String: Any]?) {
            calls.append((messageId, action, data)); onCall?()
        }
    }

    override func tearDown() { AppDNA.inAppMessages.setDelegate(nil); super.tearDown() }

    private func decode(_ json: String) -> CTAAction { try! JSONDecoder().decode(CTAAction.self, from: Data(json.utf8)) }

    func testADeepLinkCtaOnAPendingMessageReachesOnMessageActionWithItsURL() {
        let host = Recorder(); AppDNA.inAppMessages.setDelegate(host)
        let done = expectation(description: "onMessageAction"); host.onCall = { done.fulfill() }
        PendingMessageListener.notifyHostOfCTA(messageId: "d1", action: decode(#"{"type":"deep_link","url":"exampleapp://offer"}"#))
        wait(for: [done], timeout: 2)
        XCTAssertEqual(host.calls.count, 1)
        XCTAssertEqual(host.calls.first?.0, "d1")
        XCTAssertEqual(host.calls.first?.1, "deep_link")
        XCTAssertEqual(host.calls.first?.2?["url"] as? String, "exampleapp://offer")
    }

    func testACtaWithNoActionIsReportedAsDismissWithNoData() {
        let host = Recorder(); AppDNA.inAppMessages.setDelegate(host)
        let done = expectation(description: "onMessageAction"); host.onCall = { done.fulfill() }
        PendingMessageListener.notifyHostOfCTA(messageId: "d2", action: nil)
        wait(for: [done], timeout: 2)
        XCTAssertEqual(host.calls.first?.1, "dismiss")
        XCTAssertNil(host.calls.first?.2)
    }

    /// The CTA of the view a delivery is really drawn with is TAPPED: the host's `onMessageAction` fires, the host's
    /// deep-link delegate gets the link, and the message closes. The two tests above call the notifier directly, so
    /// on their own they stay green with its call removed from the tap.
    @MainActor
    func testTappingTheDeliveredMessagesCtaReachesTheHost() throws {
        final class Links: AppDNADeepLinkDelegate {
            var got: [(String, String?)] = []
            var actionsBeforeLink = -1
            var actions: () -> Int = { 0 }
            func onDeepLinkReceived(url: URL, params: [String: String]) {
                actionsBeforeLink = actions()
                got.append((url.absoluteString, params["appdna_source"]))
            }
        }
        let host = Recorder(); AppDNA.inAppMessages.setDelegate(host)
        let links = Links(); AppDNA.deepLinks.setDelegate(links)
        links.actions = { host.calls.count }
        defer { AppDNA.deepLinks.setDelegate(nil) }
        let config = try JSONDecoder().decode(MessageConfig.self, from: Data(#"""
        { "name": "synthetic", "message_type": "modal", "trigger_rules": { "event": "e" },
          "content": { "title": "A synthetic title", "cta_text": "Open the offer", "dismiss_text": "Not now",
                       "cta_action": { "type": "deep_link", "url": "exampleapp://offer" } } }
        """#.utf8))
        var closed = 0
        var gone: (() -> Void)?
        let hosted = HostedStep(PendingMessageListener.makeRenderer(tracker: nil, messageId: "d3", config: config) { then in closed += 1; gone = then })
        hosted.spin(0.6)
        XCTAssertTrue(hosted.has(label: "Open the offer"), "control, labels: \(hosted.labels())")
        XCTAssertTrue(host.calls.isEmpty, "nothing before the tap")
        hosted.tap("CTA") { $0 == "Open the offer" }
        hosted.tap("CTA again, while it closes") { $0 == "Open the offer" }
        XCTAssertTrue(hosted.wait(3) { closed == 1 }, "control: the tap asks the message to close")
        hosted.spin(0.5)
        // As for a message shown by its trigger: a host may present a screen from either callback, so both wait.
        XCTAssertTrue(host.calls.isEmpty, "onMessageAction waits until the message is gone: \(host.calls.count)")
        XCTAssertTrue(links.got.isEmpty, "the link waits until the message is gone: \(links.got)")
        gone?()
        XCTAssertTrue(hosted.wait(3) { links.got.count == 1 }, "links \(links.got)")
        XCTAssertEqual(host.calls.count, 1, "one action for two taps")
        XCTAssertEqual(links.actionsBeforeLink, 1, "the host hears the action before its link")
        XCTAssertEqual(host.calls.first?.0, "d3")
        XCTAssertEqual(host.calls.first?.1, "deep_link")
        XCTAssertEqual(host.calls.first?.2?["url"] as? String, "exampleapp://offer")
        XCTAssertEqual(links.got.first?.0, "exampleapp://offer")
        XCTAssertEqual(links.got.first?.1, "in_app_message")
        XCTAssertEqual(closed, 1)
        hosted.close()
    }
}
