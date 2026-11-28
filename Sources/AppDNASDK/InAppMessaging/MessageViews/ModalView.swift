import SwiftUI

/// Centered modal message with overlay backdrop.
struct ModalView: View {
    let content: MessageContent
    let onCTATap: () -> Void
    let onDismiss: () -> Void

    @State private var showConfetti = false

    /// whether the user may dismiss right now. Starts from the policy and flips once
    /// `dismiss_delay` has passed; never flips when `dismiss_allowed` is false.
    @State private var dismissUnlocked: Bool
    private let dismissPolicy: MessageDismissPolicy

    init(content: MessageContent, onCTATap: @escaping () -> Void, onDismiss: @escaping () -> Void) {
        self.content = content
        self.onCTATap = onCTATap
        self.onDismiss = onDismiss
        let policy = MessageDismissPolicy(content: content)
        self.dismissPolicy = policy
        self._dismissUnlocked = State(initialValue: policy.dismissableAtOpen)
    }

    var body: some View {
        // An unstyled message is drawn on its own fill (white unless authored), whatever the phone's appearance.
        messageBody.resolvesAppearance(onFill: content.background_color ?? "#FFFFFF", darkAppearance: false)
    }

    @ViewBuilder
    private var messageBody: some View {
        ZStack {
            // Backdrop: blur backdrop support
            if let blurConfig = content.blur_backdrop {
                Color.black.opacity(0.3)
                    .ignoresSafeArea()
                    .background(.ultraThinMaterial)
                    .blur(radius: CGFloat(blurConfig.radius ?? 0) / 3)
                    .onTapGesture { if dismissUnlocked { onDismiss() } }
            } else {
                Color.black.opacity(0.4)
                    .ignoresSafeArea()
                    .onTapGesture { if dismissUnlocked { onDismiss() } }
            }

            // Modal card
            VStack(spacing: 16) {
                // Dismiss button
                HStack {
                    Spacer()
                    Button {
                        onDismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.secondary)
                            .frame(width: 32, height: 32)
                    }
                    .messageDismissControl(visible: dismissUnlocked)
                }
                .padding(.trailing, -4)

                // Hero: a Lottie, then a Rive, then a video, then the image (MessageHeroMedia).
                switch MessageHeroMedia.of(content) {
                case .lottie(let lottieUrl):
                    LottieBlockView(block: LottieBlock(
                        lottie_url: lottieUrl,
                        autoplay: true, loop: true, speed: 1.0,
                        width: nil, height: 160, alignment: "center",
                        play_on_scroll: nil, play_on_tap: nil
                    ))
                case .rive(let riveUrl):
                    RiveBlockView(block: RiveBlock(
                        rive_url: riveUrl, artboard: nil,
                        state_machine: content.rive_state_machine,
                        autoplay: true, height: 160, alignment: "center",
                        inputs: nil, trigger_on_step_complete: nil
                    ))
                case .video(let videoUrl):
                    // Muted and looping with no controls, as Android's modal and iOS's fullscreen draw it.
                    VideoBlockView(block: VideoBlock(
                        video_url: videoUrl,
                        video_thumbnail_url: content.video_thumbnail_url ?? content.image_url,
                        video_height: 160,
                        video_corner_radius: 8,
                        autoplay: true, loop: true, muted: true,
                        controls: false, inline_playback: true
                    ))
                case .image(let url):
                    BundledAsyncPhaseImage(url: url) { phase in
                        if case .success(let image) = phase {
                            image
                                .resizable()
                                .scaledToFit()
                                .frame(maxHeight: 160)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    // No description can be authored for this image, so it is decorative: VoiceOver skips it (AuthoredImageAccessibility).
                    .authoredImageAccessibility(nil)
                case .none:
                    EmptyView()
                }

                // Title: apply text_color
                if let title = content.title {
                    Text(title)
                        .font(content.titleFont(default: .title3.bold(), defaultSize: 20))
                        .foregroundColor(content.text_color.map { Color(hex: $0) } ?? .primary)
                        .multilineTextAlignment(.center)
                }

                // Body: apply text_color
                if let body = content.body {
                    Text(body)
                        .font(content.bodyFont(default: .body, defaultSize: 17))
                        .foregroundColor(content.text_color.map { Color(hex: $0).opacity(0.7) } ?? .secondary)
                        .multilineTextAlignment(.center)
                }

                // CTA button: apply button_color, corner_radius
                if let ctaText = content.cta_text {
                    Button {
                        HapticEngine.triggerIfEnabled(content.haptic?.triggers?.on_button_tap, config: content.haptic)
                        onCTATap()
                    } label: {
                        HStack(spacing: 6) {
                            // CTA icon
                            if let icon = content.cta_icon {
                                IconView(ref: icon, size: 16)
                            }
                            Text(ctaText)
                        }
                        .font(.headline)
                        .foregroundColor(Color(hex: content.button_text_color ?? "#FFFFFF"))
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(Color(hex: content.button_color ?? "#6366F1"))
                        .cornerRadius(CGFloat(content.button_corner_radius ?? 8))
                    }
                }

                // Secondary CTA (Gap #18)
                if let secondaryText = content.secondary_cta_text {
                    Button(action: { onDismiss() }) {
                        HStack(spacing: 4) {
                            if let icon = content.secondary_cta_icon {
                                IconView(ref: icon, size: 12)
                            }
                            Text(secondaryText)
                        }
                        .font(.caption)
                        .foregroundColor(content.text_color.map { Color(hex: $0).opacity(0.6) } ?? .secondary)
                    }
                }

                // Dismiss text
                if let dismissText = content.dismiss_text {
                    Button(dismissText, action: onDismiss)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .messageDismissControl(visible: dismissUnlocked)
                }
            }
            .padding(24)
            .background(
                RoundedRectangle(cornerRadius: CGFloat(content.corner_radius ?? 12))
                    .fill(Color(hex: content.background_color ?? "#FFFFFF"))
            )
            .applyBlurBackdrop(content.blur_backdrop)
            // A card, not a stretched sheet, on a wide window (`SurfaceColumn`).
            .frame(maxWidth: SurfaceColumn.maxWidth)
            .padding(.horizontal, 32)
            // Off the crease of a half-open folding phone (#1720).
            .appdnaFoldAvoiding()

            // Confetti overlay
            if showConfetti, let effect = content.particle_effect {
                ConfettiOverlay(effect: effect)
            }
        }
        .messageDismissUnlock(dismissPolicy, $dismissUnlocked)
        .onAppear {
            // Haptic on appear
            HapticEngine.triggerIfEnabled(content.haptic?.triggers?.on_button_tap, config: content.haptic)
            // Particle effect on appear
            if let effect = content.particle_effect, effect.trigger == "on_appear" {
                showConfetti = true
            }
        }
    }
}
