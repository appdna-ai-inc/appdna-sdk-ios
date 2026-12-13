import SwiftUI

/// Full-screen takeover message.
struct FullscreenView: View {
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

    /// The message's hero media, if it has one: lottie, then rive, then video, then image.
    private var hasHero: Bool {
        MessageHeroMedia.of(content) != nil
    }

    /// Whether there is anything to put beside a hero.
    private var hasCopy: Bool {
        content.title != nil || content.body != nil || content.cta_text != nil
    }

    @ViewBuilder
    private var hero: some View {
        // A Lottie, then a Rive, then a video, then the image (MessageHeroMedia); a blank URL is no hero.
        switch MessageHeroMedia.of(content) {
        case .lottie(let lottieUrl):
            LottieBlockView(block: LottieBlock(
                lottie_url: lottieUrl,
                autoplay: true, loop: true, speed: 1.0,
                width: nil, height: 240, alignment: "center",
                play_on_scroll: nil, play_on_tap: nil
            ))
        case .rive(let riveUrl):
            RiveBlockView(block: RiveBlock(
                rive_url: riveUrl, artboard: nil,
                state_machine: content.rive_state_machine,
                autoplay: true, height: 240, alignment: "center",
                inputs: nil, trigger_on_step_complete: nil
            ))
        case .video(let videoUrl):
            VideoBlockView(block: VideoBlock(
                video_url: videoUrl,
                video_thumbnail_url: content.video_thumbnail_url ?? content.image_url,
                video_height: 240,
                video_corner_radius: 12,
                autoplay: true, loop: true, muted: true,
                controls: false, inline_playback: true
            ))
            .padding(.horizontal, 24)
        case .image(let url):
            BundledAsyncPhaseImage(url: url) { phase in
                if case .success(let image) = phase {
                    image
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 300, maxHeight: 300)
                }
            }
            // No description can be authored for this image, so it is decorative: VoiceOver skips it (AuthoredImageAccessibility).
            .authoredImageAccessibility(nil)
        case .none:
            EmptyView()
        }
    }

    /// The hero (unless a split draws it in the leading pane), title, body and content blocks.
    @ViewBuilder
    private func copy(splits: Bool) -> some View {
        if !splits {
            hero
        }

        // Title: apply text_color
        if let title = content.title {
            InlineRichText.text(title)
                .font(content.titleFont(default: .system(size: RenderDefaults.messageTitleFontSize, weight: .bold),
                                        defaultSize: RenderDefaults.messageTitleFontSize))
                .foregroundColor(content.text_color.map { Color(hex: $0) } ?? .primary)
                .multilineTextAlignment(.center)
                .balancedWrap(content.balancedTitle)
                .padding(.horizontal, 32)
        }

        // Body: apply text_color
        if let body = content.body {
            InlineRichText.text(body)
                .font(content.bodyFont(default: .system(size: RenderDefaults.messageBodyFontSize),
                                       defaultSize: RenderDefaults.messageBodyFontSize))
                .foregroundColor(content.text_color.map { Color(hex: $0).opacity(0.7) } ?? .secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }

        // Content blocks: feature rows, badges, images, side-by-side buttons, a legal line.
        if let blocks = content.content_blocks, !blocks.isEmpty {
            MessageBlocksView(blocks: blocks, onCTATap: onCTATap, onDismiss: onDismiss)
                .padding(.horizontal, 24)
        }
    }

    @ViewBuilder
    private var messageBody: some View {
        ZStack(alignment: content.closeButtonAlignment) {
            Color(hex: content.background_color ?? "#FFFFFF")
                .ignoresSafeArea()

            // On a wide window the hero takes the leading pane; the title, body and
            // CTAs keep the trailing one, the same view in both modes.
            SurfaceSplitStack(canSplit: SurfaceLayout.messageSplits(type: "fullscreen", hasHero: hasHero, hasCopy: hasCopy)) {
                VStack {
                    Spacer()
                    hero
                    Spacer()
                }
            } main: { splits in
            VStack(spacing: 24) {
                // The copy scrolls once taller than the room above the CTA, and the CTA stays anchored at the foot.
                // It used to sit between two Spacers, so a message taller than the screen (a long body, or content
                // blocks) pushed the CTA off the bottom with nothing to scroll. A copy that fits is laid out exactly
                // as before, centred between the Spacers (the survey's layout, `SurveyRenderer.surveyBody`).
                ViewThatFits(in: .vertical) {
                    VStack(spacing: 24) {
                        Spacer()
                        copy(splits: splits)
                        Spacer()
                    }
                    ScrollView(.vertical, showsIndicators: true) {
                        VStack(spacing: 24) {
                            copy(splits: splits)
                        }
                        .padding(.vertical, 24)
                    }
                    .accessibilityIdentifier("message.copy_area")
                }

                // CTA, anchored to the bottom safe area: ctaHeight tall, button_corner_radius
                // (default 14), 17pt semibold; the secondary / dismiss text a quiet link under it.
                VStack(spacing: 4) {
                    if let ctaText = content.cta_text {
                        Button {
                            HapticEngine.triggerIfEnabled(content.haptic?.triggers?.on_button_tap, config: content.haptic)
                            onCTATap()
                        } label: {
                            MessageCTALabel(content: content, text: ctaText, iconSize: 18)
                        }
                        .buttonStyle(.plain)
                    }

                    // Secondary CTA (Gap #18)
                    if let secondaryText = content.secondary_cta_text {
                        Button(action: { onDismiss() }) {
                            MessageQuietLink(content: content, text: secondaryText, icon: content.secondary_cta_icon)
                        }
                        .buttonStyle(.plain)
                    }

                    // Dismiss text
                    if let dismissText = content.dismiss_text {
                        Button(action: onDismiss) {
                            MessageQuietLink(content: content, text: dismissText, icon: nil)
                        }
                        .buttonStyle(.plain)
                        .messageDismissControl(visible: dismissUnlocked)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 8)
            }
            }
            // The hero, copy and CTA lay out in the surface column; the fill behind still covers
            // the whole screen.
            .appdnaSurfaceColumn()

            // Close button: a 44pt target with a 30pt disc.
            SurfaceCloseButton(tokens: content.chrome, ink: Color(hex: content.text_color ?? SurfaceChrome.fallbackText),
                               plain: content.closeButtonIsPlain, action: onDismiss)
                .padding(8)
                .messageDismissControl(visible: dismissUnlocked)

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
