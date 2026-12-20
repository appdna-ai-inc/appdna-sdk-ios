import SwiftUI

/// Routes to the appropriate message view based on message_type.
/// Interpolates all text fields via TemplateEngine before rendering.
/// Resolves dark-mode overrides based on system color scheme
/// before handing content to sub-views.
struct MessageRenderer: View {
    let messageId: String
    let config: MessageConfig
    let onCTATap: () -> Void
    let onDismiss: () -> Void

    @SwiftUI.Environment(\.colorScheme) private var colorScheme

    /// Interpolated content with template variables resolved.
    /// Preserves the `dark` override object so `resolved(for:)` can use
    /// it downstream.
    private var interpolatedContent: MessageContent {
        // Unwrap `config.content` ONCE. In a Debug (-Onone) build every `config.content?.x` (and `c?.x` on an optional
        // local) made its own full copy of the content in this frame: ~160 KB for this getter, on the device's 1 MB
        // main-thread stack. No content: every field is nil, as each `?.` gave before.
        guard let c = config.content else {
            return MessageContent(
                title: nil,
                body: nil,
                image_url: nil,
                cta_text: nil,
                cta_action: nil,
                dismiss_text: nil,
                background_color: nil,
                banner_position: nil,
                auto_dismiss_seconds: nil,
                text_color: nil,
                button_color: nil,
                button_text_color: nil,
                button_corner_radius: nil,
                corner_radius: nil,
                secondary_cta_text: nil,
                font_family: nil,
                title_font_size: nil,
                body_font_size: nil,
                lottie_url: nil,
                rive_url: nil,
                rive_state_machine: nil,
                video_url: nil,
                video_thumbnail_url: nil,
                cta_icon: nil,
                secondary_cta_icon: nil,
                haptic: nil,
                particle_effect: nil,
                blur_backdrop: nil,
                dismiss_allowed: nil,
                dismiss_delay: nil,
                dark: nil,
                cta_height: nil,
                close_button_style: nil,
                close_button_position: nil,
                presentation: nil,
                content_blocks: nil,
                content_blocks_dark: nil,
                text_wrap: nil
            )
        }
        let ctx = TemplateEngine.shared.buildContext(surface: .other)
        let e = TemplateEngine.shared
        return MessageContent(
            title: c.title.map { e.interpolate($0, context: ctx) },
            body: c.body.map { e.interpolate($0, context: ctx) },
            image_url: c.image_url,
            cta_text: c.cta_text.map { e.interpolate($0, context: ctx) },
            cta_action: c.cta_action,
            dismiss_text: c.dismiss_text.map { e.interpolate($0, context: ctx) },
            background_color: c.background_color,
            banner_position: c.banner_position,
            auto_dismiss_seconds: c.auto_dismiss_seconds,
            text_color: c.text_color,
            button_color: c.button_color,
            button_text_color: c.button_text_color,
            button_corner_radius: c.button_corner_radius,
            corner_radius: c.corner_radius,
            secondary_cta_text: c.secondary_cta_text.map { e.interpolate($0, context: ctx) },
            font_family: c.font_family,
            title_font_size: c.title_font_size,
            body_font_size: c.body_font_size,
            lottie_url: c.lottie_url,
            rive_url: c.rive_url,
            rive_state_machine: c.rive_state_machine,
            video_url: c.video_url,
            video_thumbnail_url: c.video_thumbnail_url,
            cta_icon: c.cta_icon,
            secondary_cta_icon: c.secondary_cta_icon,
            haptic: c.haptic,
            particle_effect: c.particle_effect,
            blur_backdrop: c.blur_backdrop,
            // a field not copied here never reaches a view (the typography above was lost the same way).
            dismiss_allowed: c.dismiss_allowed,
            dismiss_delay: c.dismiss_delay,
            dark: c.dark,
            cta_height: c.cta_height,
            close_button_style: c.close_button_style,
            close_button_position: c.close_button_position,
            presentation: c.presentation,
            content_blocks: c.content_blocks,
            content_blocks_dark: c.content_blocks_dark,
            text_wrap: c.text_wrap
        )
    }

    var body: some View {
        // Apply dark overrides before rendering so sub-views
        // see the final resolved colors/images for the current scheme.
        messageView(interpolatedContent.resolved(for: colorScheme))
    }

    /// Each message type is built in its own frame (`erasedInOwnFrame`): as one `@ViewBuilder` switch holding a copy
    /// of the content per arm, `body`'s Debug (-Onone) frame was ~67 KB. A message's type is fixed, so `AnyView` gives
    /// it the same identity the branch did.
    private func messageView(_ content: MessageContent) -> AnyView {
        switch config.message_type {
        case .banner:
            return erasedInOwnFrame { BannerView(content: content, onCTATap: onCTATap, onDismiss: onDismiss) }
        case .modal:
            return erasedInOwnFrame { ModalView(content: content, onCTATap: onCTATap, onDismiss: onDismiss) }
        case .fullscreen:
            return erasedInOwnFrame { FullscreenView(content: content, onCTATap: onCTATap, onDismiss: onDismiss) }
        case .tooltip:
            return erasedInOwnFrame { TooltipView(content: content, onCTATap: onCTATap, onDismiss: onDismiss) }
        case .unknown, .none:
            return AnyView(EmptyView())
        }
    }
}

// MARK: - Dismiss gating, shared by the four message views

extension View {
    /// A close control (the ✕, `dismiss_text`) that is drawn and tappable only while the user may
    /// dismiss. Hidden by opacity rather than removed so a control that appears after
    /// `dismiss_delay` does not shift the message's layout when it does.
    func messageDismissControl(visible: Bool) -> some View {
        self
            .opacity(visible ? 1 : 0)
            .allowsHitTesting(visible)
            .accessibilityHidden(!visible)
    }

    /// Flips `unlocked` to true once the policy's delay has passed (no-op when the message is never
    /// dismissable, or is dismissable already).
    func messageDismissUnlock(_ policy: MessageDismissPolicy, _ unlocked: Binding<Bool>) -> some View {
        onAppear {
            guard let after = policy.unlockAfterSeconds else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + after) {
                withAnimation(.easeIn(duration: 0.2)) { unlocked.wrappedValue = true }
            }
        }
    }
}

// MARK: - The controller a message is presented in

/// ONE construction, used by both hosts (`MessageManager`, `PendingMessageListener`), so how a message
/// may leave the screen cannot differ between a triggered message and a per-user delivery.
enum MessageHosting {
    static func makeHost<V: View>(rootView: V, config: MessageConfig) -> UIHostingController<V> {
        let host = UIHostingController(rootView: rootView)
        host.modalPresentationStyle = config.message_type == .fullscreen ? .fullScreen : .overCurrentContext
        host.modalTransitionStyle = .crossDissolve
        host.view.backgroundColor = .clear
        // A message that may not be dismissed refuses any system dismissal of its controller too (the
        // views already hide the close control and ignore a backdrop tap). Neither style used here is
        // swipeable today; this keeps it true if one ever is.
        host.isModalInPresentation = !MessageDismissPolicy(content: config.content).allowed
        return host
    }
}

// MARK: - CTA and quiet link, shared by the message views

/// The primary CTA label: `ctaHeight` tall (default 52, clamped 44…72), `button_corner_radius`
/// (default 14), a 17pt semibold label.
struct MessageCTALabel: View {
    let content: MessageContent
    let text: String
    var iconSize: CGFloat = 16

    var body: some View {
        let radius = content.ctaCornerRadius
        HStack(spacing: 6) {
            if let icon = content.cta_icon {
                IconView(ref: icon, size: iconSize)
            }
            Text(text)
        }
        .font(.system(size: RenderDefaults.surfaceCtaFontSize, weight: .semibold))
        .foregroundColor(Color(hex: content.button_text_color ?? "#FFFFFF"))
        .frame(maxWidth: .infinity)
        .frame(height: CGFloat(content.chrome.ctaHeight))
        .background(Color(hex: content.button_color ?? "#6366F1"))
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// `secondary_cta_text` / `dismiss_text`: a quiet text link in the message's INK-2, no fill, a 44pt target.
struct MessageQuietLink: View {
    let content: MessageContent
    let text: String
    let icon: IconReference?

    var body: some View {
        HStack(spacing: 4) {
            if let icon {
                IconView(ref: icon, size: 13)
            }
            Text(text)
        }
        .font(.system(size: 15, weight: .medium))
        .foregroundColor(content.chrome.ink2Color)
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(Rectangle())
    }
}
