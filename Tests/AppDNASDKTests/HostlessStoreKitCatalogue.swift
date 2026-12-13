import XCTest
import StoreKit

/**
 Does the `SKTestSession` this test just opened actually SERVE its catalogue in this process?

 🔴 FROM iOS 27 IT DOES NOT, IN THIS TARGET. The package's tests run hostless, inside
 `com.apple.dt.xctest.tool`, which has no application record. iOS 27's `storekitd` now reads the
 client's entitlements before it saves a session's configuration, and for that tool it cannot —
 measured on the iOS 27.2 simulator (24B8117), Xcode 27.2:

     storekitd  [Client] Cannot find application record for file:///…/Xcode/Agents/. Initializing with bundle.
     storekitd  saveConfigurationData(_:bundleID:completion:)
     storekitd  Unable to get entitlements for com.apple.dt.xctest.tool: … Code=-10814

 `SKTestSession(contentsOf:)` still returns without throwing and `Storefront.current` answers
 `USA`, but `Product.products(for:)` returns an EMPTY array in about 20 ms for every product in the
 file, on every retry, with the file's own version or a newer one. The same tests pass on the iOS 26.2
 runtime with the same Xcode, and on CI's iOS 18.5.

 So a test whose claim needs the catalogue calls `requireServed()` first. Where the catalogue is
 served it returns and the test runs as before. On iOS 27 or later, where it is not, the test SKIPS
 with this reason — the app-hosted target (`HostApp/AppDNAHostTests`) is where StoreKit runs on that
 release. Below iOS 27 an empty catalogue is NOT excused: it returns, and the test's own assertion
 fails, because there it would mean the harness broke rather than the platform moved.
 */
enum HostlessStoreKitCatalogue {
    /// Asked once per process: the answer is the platform's, not the test's.
    private static var served: Bool?

    static func requireServed(_ productId: String = "ai.appdna.test.monthly") throws {
        if served == nil {
            let done = DispatchSemaphore(value: 0)
            var count = 0
            Task.detached {
                count = (try? await Product.products(for: [productId]).count) ?? 0
                done.signal()
            }
            _ = done.wait(timeout: .now() + 10)
            served = count > 0
        }
        guard served == false, ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27 else { return }
        throw XCTSkip(
            "iOS 27's storekitd serves no SKTestSession catalogue to the hostless package test target "
            + "(it cannot read com.apple.dt.xctest.tool's entitlements). The same tests run inside the host app (HostApp, AppDNAHostTests)"
        )
    }
}
