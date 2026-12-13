// BackgroundUploadRegistrationTests.swift
//
// The background upload is submitted only after iOS accepted its registration. Submitting without one raises an
// Objective-C exception, which Swift's `do/catch` does not catch: an app that lists the task identifier in
// Info.plist and never called `registerBackgroundTasks()` ended as soon as it went to the background with queued
// events. iOS can also refuse a registration (no identifier in Info.plist) or raise (a second one, or too late).
//
// Most tests put the system calls behind seams. The real scheduler is covered by the shipped-loader test here, its
// hosted twin, and by running a real app to the background.
//
// NEGATIVE CONTROLS: without the `isRegistered` guard, every test that expects no submit goes red; counting a refused
// or a raised registration as accepted turns its own test red.
//
// © 2026 AppDNA AI, Inc.

import XCTest
@testable import AppDNASDK

final class BackgroundUploadRegistrationTests: XCTestCase {

    private var submits = 0
    private var registers = 0
    private var savedShared: BackgroundUploader?

    override func setUp() {
        super.setUp()
        submits = 0; registers = 0
        savedShared = BackgroundUploader.shared
        BackgroundUploader.resetRegistrationForTesting()
        UploadPauseGate.setForTesting(false)
        BackgroundUploader.submitForTesting = { [weak self] in self?.submits += 1 }
    }

    override func tearDown() {
        BackgroundUploader.resetRegistrationForTesting()
        BackgroundUploader.shared = savedShared
        NotificationProxyBootstrap.loaderClassName = "AppDNASDKLoader"
        UploadPauseGate.setForTesting(false)
        APIBaseURL.infoPlistReaderForTesting = nil
        APIBaseURL.gateForTesting = nil
        super.tearDown()
    }

    private func registration(_ answer: BackgroundUploader.Registration) {
        BackgroundUploader.registerForTesting = { [weak self] in self?.registers += 1; return answer }
    }

    private func event(_ name: String) -> SDKEvent {
        EventEnvelopeBuilder.build(event: name, properties: nil,
                                   identity: DeviceIdentity(anonId: "bg-reg-anon", userId: nil, traits: nil),
                                   sessionId: "bg-reg-session", analyticsConsent: true)
    }

    private func storeWithOneEvent() -> EventStore {
        let store = EventStore(fileName: "bg-reg-\(UUID().uuidString).json")
        store.save(events: [event("bg_reg")])
        return store
    }

    private func uploader(_ store: EventStore) -> BackgroundUploader {
        BackgroundUploader(apiClient: APIClient(apiKey: "adn_test_placeholder", environment: .sandbox), eventStore: store)
    }

    func testNothingIsSubmittedWithoutARegistration() {
        let store = storeWithOneEvent(); defer { store.clearAll() }
        uploader(store).scheduleUploadIfNeeded()
        XCTAssertEqual(submits, 0, "a request was submitted with no launch handler registered")
        XCTAssertEqual(store.pendingCount, 1, "the event stays queued")
    }

    func testAnAcceptedRegistrationSubmitsOnce() {
        registration(.accepted)
        AppDNA.registerBackgroundTasks()
        AppDNA.registerBackgroundTasks()
        XCTAssertEqual(registers, 1, "a second call registered again")
        XCTAssertTrue(BackgroundUploader.isRegistered)
        let store = storeWithOneEvent(); defer { store.clearAll() }
        uploader(store).scheduleUploadIfNeeded()
        XCTAssertEqual(submits, 1)
    }

    func testARefusedRegistrationSubmitsNothing() {
        registration(.refused)
        AppDNA.registerBackgroundTasks()
        XCTAssertEqual(registers, 1)
        XCTAssertFalse(BackgroundUploader.isRegistered, "iOS answered no, so nothing is registered")
        let store = storeWithOneEvent(); defer { store.clearAll() }
        uploader(store).scheduleUploadIfNeeded()
        XCTAssertEqual(submits, 0)
        XCTAssertEqual(store.pendingCount, 1)
    }

    func testARaisedRegistrationSubmitsNothingAndIsNotRepeated() {
        registration(.raised("too late"))
        AppDNA.registerBackgroundTasks()
        AppDNA.registerBackgroundTasks()
        XCTAssertEqual(registers, 1, "iOS raised once: it is not asked again")
        XCTAssertFalse(BackgroundUploader.isRegistered)
        let store = storeWithOneEvent(); defer { store.clearAll() }
        uploader(store).scheduleUploadIfNeeded()
        XCTAssertEqual(submits, 0)
        XCTAssertEqual(store.pendingCount, 1)
    }

    /// The call reaches the Objective-C loader with the identifier and a real block (a boxed Swift value would crash iOS
    /// when the task fires), and each of the loader's answers is read.
    func testTheLoaderGetsABlockAndItsAnswersAreRead() {
        NotificationProxyBootstrap.loaderClassName = "AppDNATestBackgroundLoader"
        for (answer, registered) in [(NSNumber(value: true) as NSObject, true), (NSNumber(value: false), false), ("raised" as NSString, false)] {
            BackgroundUploader.resetRegistrationForTesting()
            BackgroundUploader.submitForTesting = { [weak self] in self?.submits += 1 }
            TestBackgroundLoader.answer = answer; TestBackgroundLoader.identifier = nil; TestBackgroundLoader.handlerClass = ""
            AppDNA.registerBackgroundTasks()
            XCTAssertEqual(TestBackgroundLoader.identifier, "ai.appdna.sdk.eventUpload")
            XCTAssertTrue(TestBackgroundLoader.handlerClass.contains("Block"), "not a block: \(TestBackgroundLoader.handlerClass)")
            XCTAssertEqual(BackgroundUploader.isRegistered, registered, "answer \(answer)")
        }
    }

    /// The shipped loader itself, with the real scheduler, asked twice. iOS takes the first registration in this host and
    /// raises for the second; the loader catches that, so the second ask ends unregistered. Without the catch the exception itself
    /// fails this test. `BackgroundTaskLoaderHostedTests` reads the reason inside a real app.
    func testTheShippedLoaderSurvivesASecondRegistration() throws {
        let loader = try XCTUnwrap(NSClassFromString("AppDNASDKLoader") as? NSObject.Type, "the loader is not linked")
        XCTAssertTrue(loader.responds(to: NSSelectorFromString("registerTask:handler:")))
        AppDNA.registerBackgroundTasks()
        BackgroundUploader.resetRegistrationForTesting()
        AppDNA.registerBackgroundTasks()
        XCTAssertFalse(BackgroundUploader.isRegistered, "a second registration of the same identifier counted as accepted")
    }

    /// No background task, so nothing is lost: the event outlives the process on disk, and the next launch's queue
    /// sends it. `up` is the server: refusing in the first run, accepting in the second.
    func testAnEventQueuedInTheBackgroundIsSentByTheNextLaunch() throws {
        final class Up: @unchecked Sendable { let lock = NSLock(); var on = false
            var value: Bool { get { lock.lock(); defer { lock.unlock() }; return on } set { lock.lock(); on = newValue; lock.unlock() } } }
        let up = Up()
        let server = try XCTUnwrap(LoopbackHTTPServer { _ in .init(status: up.value ? 200 : 503, headers: [:], body: "{}") },
                                   "could not open a local socket")
        defer { server.stop() }
        APIBaseURL.infoPlistReaderForTesting = { $0 == APIBaseURL.infoPlistKey ? server.baseURL : nil }
        APIBaseURL.gateForTesting = { true }
        let file = "bg-reg-restart-\(UUID().uuidString).json"
        let queued = event("bg_reg_restart")

        func launch(_ body: (EventQueue, EventStore) throws -> Void) rethrows {
            let store = EventStore(fileName: file)
            let client = APIClient(apiKey: "adn_test_placeholder", environment: .sandbox)
            let tracker = EventTracker(identityManager: IdentityManager(
                keychainStore: KeychainStore(service: "ai.appdna.sdk.test.bgreg.\(UUID().uuidString)")))
            let queue = EventQueue(apiClient: client, eventStore: store, eventTracker: tracker,
                                   batchSizeCap: nil, flushInterval: 3600)
            BackgroundUploader.shared = BackgroundUploader(apiClient: client, eventStore: store)
            try body(queue, store)
            withExtendedLifetime((client, tracker, queue)) {}
        }
        func wait(_ seconds: TimeInterval = 10, until done: () -> Bool) {
            let deadline = Date().addingTimeInterval(seconds)
            while Date() < deadline && !done() { RunLoop.current.run(until: Date().addingTimeInterval(0.05)) }
        }
        func sent() -> Int { server.requests.filter { $0.contains("/ingest/events") }.count }

        launch { queue, store in
            queue.enqueue(queued)
            queue.enterBackground(holdBackgroundTask: false)
            wait { sent() > 0 }
            wait(1) { submits > 0 }
            XCTAssertGreaterThan(sent(), 0, "control: the first run did try to send it")
            XCTAssertEqual(submits, 0, "an unregistered app submitted a background task")
            XCTAssertEqual(store.loadPending().map(\.event_id), [queued.event_id], "the refused event is still on disk")
        }
        up.value = true
        launch { queue, store in
            queue.flushClearingPause()
            wait { store.pendingCount == 0 }
            XCTAssertEqual(store.pendingCount, 0, "the next launch did not send the kept event")
        }
        EventStore(fileName: file).clearAll()
    }
}

/// Stands in for `AppDNASDKLoader`: records what it was handed and answers what the test says.
@objc(AppDNATestBackgroundLoader)
final class TestBackgroundLoader: NSObject {
    static var answer: NSObject = NSNumber(value: true)
    static var identifier: String?
    static var handlerClass = ""

    @objc(registerTask:handler:)
    static func register(task: String, handler: AnyObject) -> AnyObject {
        identifier = task
        handlerClass = NSStringFromClass(object_getClass(handler)!)
        return answer
    }
}
