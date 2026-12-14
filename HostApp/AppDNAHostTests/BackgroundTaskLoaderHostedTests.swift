// BackgroundTaskLoaderHostedTests.swift
//
// The real `BGTaskScheduler`, inside a real app that lists the identifier: iOS raises an Objective-C exception for a
// second registration of the same identifier. The shipped loader catches it and answers with the reason. Without the
// catch the exception itself fails this test.
//
// © 2026 AppDNA AI, Inc.

import BackgroundTasks
import XCTest

final class BackgroundTaskLoaderHostedTests: XCTestCase {

    func testASecondRegistrationRaisesAndTheLoaderAnswersWithTheReason() throws {
        let loader = try XCTUnwrap(NSClassFromString("AppDNASDKLoader") as? NSObject.Type, "the loader is not linked")
        let selector = NSSelectorFromString("registerTask:handler:")
        XCTAssertTrue(loader.responds(to: selector))
        let handler: @convention(block) (BGTask) -> Void = { $0.setTaskCompleted(success: true) }
        func register() -> AnyObject? {
            loader.perform(selector, with: "ai.appdna.sdk.eventUpload", with: unsafeBitCast(handler, to: AnyObject.self))?.takeUnretainedValue()
        }
        let first = register(), second = register()
        print("[bg-loader] first: \(String(describing: first)) second: \(String(describing: second))")
        XCTAssertFalse((first as? NSNumber)?.boolValue == false, "iOS refused: the identifier is not in this app's Info.plist")
        let reason = try XCTUnwrap(second as? String, "iOS did not raise for a second registration, so nothing was caught here")
        XCTAssertFalse(reason.isEmpty)
    }
}
