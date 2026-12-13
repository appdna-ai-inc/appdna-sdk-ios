import UIKit

/// A window for a test that needs UIKit's real present and dismiss. Inside an app (`HostApp/AppDNAHostTests`, which
/// compiles some of these files too) it joins the app's scene, without which UIKit never completes a present. The package's
/// own test target has no scene: there it is a plain window and the tests that need more skip.
enum SceneWindow {
    @MainActor
    static func make(width: CGFloat = 390, height: CGFloat = 844) -> UIWindow {
        let frame = CGRect(x: 0, y: 0, width: width, height: height)
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else {
            return UIWindow(frame: frame)
        }
        let window = UIWindow(windowScene: scene)
        window.frame = frame
        return window
    }
}
