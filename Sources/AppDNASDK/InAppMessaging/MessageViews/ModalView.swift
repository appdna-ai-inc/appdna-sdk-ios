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

    private var ink: Color { Color(hex: content.text_color ?? SurfaceChrome.fallbackText) }

    private var hasHero: Bool { MessageHeroMedia.of(content) != nil }

    /// The hero: a Lottie, then a Rive, then a video, then the image (MessageHeroMedia), edge to edge.
    @ViewBuilder
    private var hero: some View {
        switch MessageHeroMedia.of(content) {
        case .lottie(let lottieUrl):
            LottieBlockView(block: LottieBlock(
                lottie_url: lottieUrl,
                autoplay: true, loop: true, speed: 1.0,
                width: nil, height: 180, alignment: "center",
                play_on_scroll: nil, play_on_tap: nil
            ))
            .padding(.top, 24)
        case .rive(let riveUrl):
            RiveBlockView(block: RiveBlock(
                rive_url: riveUrl, artboard: nil,
                state_machine: content.rive_state_machine,
                autoplay: true, height: 180, alignment: "center",
                inputs: nil, trigger_on_step_complete: nil
            ))
            .padding(.top, 24)
        case .video(let videoUrl):
            // Muted and looping with no controls, as Android's modal and iOS's fullscreen draw it.
            VideoBlockView(block: VideoBlock(
                video_url: videoUrl,
                video_thumbnail_url: content.video_thumbnail_url ?? content.image_url,
                video_height: 180,
                video_corner_radius: 0,
                autoplay: true, loop: true, muted: true,
                controls: false, inline_playback: true
            ))
        case .image(let url):
            BundledAsyncPhaseImage(url: url) { phase in
                if case .success(let image) = phase {
                    image
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: 180)
                        .clipped()
                }
            }
            // No description can be authored for this image, so it is decorative: VoiceOver skips it (AuthoredImageAccessibility).
            .authoredImageAccessibility(nil)
        case .none:
            EmptyView()
        }
    }

    /// A non-default presentation (a sheet, or a card on an authored backdrop); nil keeps the classic modal.
    private var presented: ResolvedSurfacePresentation? {
        guard content.presentation?.style != nil else { return nil }
        let p = ResolvedSurfacePresentation.resolve(content.presentation, dismissible: dismissPolicy.allowed)
        return p.isFullscreen ? nil : p
    }

    /// The room a presenting sheet / card gives the card (nil for the classic modal, whose screen proposes it).
    @SwiftUI.Environment(\.messageRoomHeight) private var room

    /// The card itself: centred over the classic backdrop, or inside `PresentedSurface` as a sheet / card.
    @ViewBuilder
    private var card: some View {
        // The hero and copy scroll once taller than the room the buttons leave; the buttons stay pinned at the
        // card's foot (`MessageScrollingCopy`). A card that fits is laid out as before.
        MessageRoomProposal(room: room) {
        VStack(spacing: 0) {
            MessageScrollingCopy {
            VStack(spacing: 0) {
            hero

            VStack(spacing: 12) {
                // Title: apply text_color
                if let title = content.title {
                    InlineRichText.text(title)
                        .font(content.titleFont(default: .system(size: RenderDefaults.messageTitleFontSize, weight: .bold),
                                                defaultSize: RenderDefaults.messageTitleFontSize))
                        .foregroundColor(ink)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .balancedWrap(content.balancedTitle)
                        // Clear of the corner ✕ when there is no hero to carry it.
                        .padding(.horizontal, hasHero ? 0 : 20)
                }

                // Body: apply text_color
                if let body = content.body {
                    InlineRichText.text(body)
                        .font(content.bodyFont(default: .system(size: RenderDefaults.messageBodyFontSize),
                                               defaultSize: RenderDefaults.messageBodyFontSize))
                        .foregroundColor(content.text_color.map { Color(hex: $0).opacity(0.7) } ?? .secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                // Content blocks: feature rows, badges, images, side-by-side buttons, a legal line.
                if let blocks = content.content_blocks, !blocks.isEmpty {
                    MessageBlocksView(blocks: blocks, onCTATap: onCTATap, onDismiss: onDismiss)
                }
            }
            .padding(.horizontal, RenderDefaults.messageModalPadding)
            .padding(.top, RenderDefaults.messageModalPadding)
            .padding(.top, hasHero ? 0 : 8)
            }
            }

                // The buttons, pinned under the copy: 12pt spacing + 8pt above them, as when they shared its column.
                VStack(spacing: 4) {
                    // CTA button: ctaHeight tall, button_corner_radius (default 14), 17pt semibold.
                    if let ctaText = content.cta_text {
                        Button {
                            HapticEngine.triggerIfEnabled(content.haptic?.triggers?.on_button_tap, config: content.haptic)
                            onCTATap()
                        } label: {
                            MessageCTALabel(content: content, text: ctaText, iconSize: 16)
                        }
                        .buttonStyle(.plain)
                    }

                    // Secondary CTA (Gap #18): a quiet text link, not a second filled button.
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
                .padding(.top, 20)
                .padding(.horizontal, RenderDefaults.messageModalPadding)
                .padding(.bottom, RenderDefaults.messageModalPadding)
        }
        }
        .background(Color(hex: content.background_color ?? "#FFFFFF"))
        .clipShape(RoundedRectangle(cornerRadius: CGFloat(content.corner_radius ?? 16), style: .continuous))
        .overlay(alignment: content.closeButtonAlignment) {
            SurfaceCloseButton(tokens: content.chrome, ink: ink, overHero: hasHero,
                               plain: content.closeButtonIsPlain, action: onDismiss)
                .padding(6)
                .messageDismissControl(visible: dismissUnlocked)
        }
        .applyBlurBackdrop(content.blur_backdrop)
    }

    @ViewBuilder
    private var messageBody: some View {
        ZStack {
            if let presented {
                // A bottom sheet, or a centred card on the authored backdrop.
                PresentedSurface(presentation: presented, fill: Color(hex: content.background_color ?? "#FFFFFF"),
                                 onDismiss: { if dismissUnlocked { onDismiss() } }) {
                    card
                }
            } else {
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

            // Modal card: the hero edge-to-edge at the top under the card's own corner radius,
            // 24pt padding below it, and the ✕ overlaid on the card's top-right corner — over the hero when
            // there is one, so there is no empty band above the title.
            card
            // A card, not a stretched sheet, on a wide window (`SurfaceColumn`).
            .frame(maxWidth: SurfaceColumn.maxWidth)
            .padding(.horizontal, 24)
            // 24pt clear of the screen's top and bottom once the card is as tall as the room (a card that fits is
            // centred, so this moves nothing).
            .padding(.vertical, 24)
            // Off the crease of a half-open folding phone.
            .appdnaFoldAvoiding()
            }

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
