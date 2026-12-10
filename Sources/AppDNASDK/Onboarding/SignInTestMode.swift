import Foundation

/// #2909 — `settings.sign_in_test_mode`: a tester can walk past a sign-in step without an account. Honoured ONLY when the
/// SDK was configured with the sandbox environment AND an `adn_test_` key; anywhere else the setting is ignored. Nobody
/// is signed in: no identify, no token, and the host's handler is not called. Android `SignInTestMode.kt`; pinned by the
/// shared fixture `action_dispatch/sign_in_test_mode_only_in_sandbox`.
enum SignInTestMode {
    static let message = "Test mode: sign-in skipped"

    /// The presses it answers. The account actions (reset, logout, delete, …) still need the host.
    static let actions: Set<String> = [
        "login", "register", "social_login", "email_login", "magic_link", "request_otp", "verify_otp", "verify_email",
    ]

    static func isActive(setting: Bool?, environment: Environment, apiKey: String?) -> Bool {
        setting == true && environment == .sandbox && apiKey?.hasPrefix("adn_test_") == true
    }

    static func isActive(_ flow: OnboardingFlowConfig) -> Bool {
        guard flow.settings.sign_in_test_mode == true else { return false }
        let c = AppDNA.signInTestModeConfiguration
        return isActive(setting: true, environment: c.environment, apiKey: c.apiKey)
    }

    /// The email provider's legacy `social_login` is dropped: its `email_login` counts.
    static func ignores(action: String, provider: String?) -> Bool { action == "social_login" && provider == "email" }

    /// A press that counts as a success: the authored "After sign-in, open" link ends the flow, else the step advances.
    static func answer(step: OnboardingStep?, pressedButtonId: String?, action: String) -> StepAdvanceResult {
        AuthSuccessLink.resolve(step: step, pressedButtonId: pressedButtonId, action: action) != nil ? .complete : .proceed
    }
}
