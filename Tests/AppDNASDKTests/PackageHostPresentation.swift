import XCTest
import UIKit

/// The package test host has no app scene, so a UIKit modal presentation never completes there and a test that needs
/// one cannot pass or fail for the right reason. Such a test skips in the package host and names itself as
/// the host app runs it: AppDNAHostTests compiles the same file.
enum PackageHostPresentation {
    @MainActor
    static func skipWithoutAppScene(runsHostedAs hosted: String) throws {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if scenes.isEmpty {
            throw XCTSkip("no app scene in the package test host: a modal presentation cannot complete here. The host app runs the same test (AppDNAHostTests/\(hosted))")
        }
    }
}
