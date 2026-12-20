import SwiftUI
import CoreText

/// Top-level SwiftUI host that manages onboarding flow state and step navigation.
struct OnboardingFlowHost: View {
    let flow: OnboardingFlowConfig
    weak var delegate: AppDNAOnboardingDelegate?
    let eventTracker: EventTracker?
    /// The SERVED flow's content keys (`ContentStamp`), applied to every flow event this host emits.
    var contentStamp: [String: Any] = [:]
    /// Where the flow opens. Always 0 in production; a render harness passes N to draw step N inside the real
    /// host (progress bar, back chevron and chrome exactly as a user who walked to it would see them).
    var initialStepIndex: Int = 0
    let onStepViewed: (_ stepId: String, _ stepIndex: Int) -> Void
    let onStepCompleted: (_ stepId: String, _ stepIndex: Int, _ data: [String: Any]?) -> Void
    let onStepSkipped: (_ stepId: String, _ stepIndex: Int) -> Void
    let onFlowCompleted: (_ responses: [String: Any]) -> Void
    let onFlowDismissed: (_ lastStepId: String, _ lastStepIndex: Int) -> Void
    /// the flow ends from a `sign_in` press: `hostTookIt` = the app answered `onSignInRequested` with
    /// `true` (then `onOnboardingDismissed` is not called). Nil (a render harness): `onFlowDismissed` runs instead.
    var onSignInExit: ((_ lastStepId: String, _ lastStepIndex: Int, _ hostTookIt: Bool) -> Void)? = nil

    /// A transient error shown over the flow.
    ///
    /// The auth actions (`email_login`, `login`, `request_otp`, …) need the HOST to perform the side
    /// effect — the SDK cannot sign anyone in. With no delegate registered it stays on the step, and
    /// it used to do so in complete silence: "Continue with email" was a dead button — tap it,
    /// nothing happens, no error, ever. The log line is for the developer; this is for the person
    /// holding the phone.
    @State private var errorToastMessage: String?
    /// The appearance, for the chrome's ink on the current step (`UnstyledInk`).
    @SwiftUI.Environment(\.colorScheme) private var hostScheme

    @State private var currentIndex = 0
    @State private var navigationHistory: [Int] = [] // Stack of visited step indices for back navigation
    @State private var responses: [String: Any] = [:]

    // Hook state
    @State private var isProcessing = false
    /// a `sign_in` press is with the app; a second press is not asked again.
    @State private var signInPending = false
    /// A step submission whose completion event is waiting on the hook's verdict. See
    /// `PendingStepCompletion` and `applyOutcome`.
    @State private var pendingStepCompletion: PendingStepCompletion?
    /// One press leaves a step at most once; see `AdvanceGate`.
    @State private var advanceGate = AdvanceGate()
    @State private var loadingText: String = "Processing..."
    @State private var errorMessage: String?
    @State private var showError = false
    // .stay(message:) success-banner state — distinct from showError so the
    // toast can render in success styling (green/info) instead of error (red).
    @State private var successMessage: String?
    @State private var showSuccess = false
    @State private var configOverrides: [String: StepConfigOverride] = [:]
    /// The host-data pending state machine, and the current step PRESENTATION (one
    /// arrival on a step; back-then-forward is a new one). Bumped wherever `currentIndex` changes, in
    /// the same transaction, so the new step's first frame is already pending.
    @StateObject private var hostDataCoordinator = HostDataPendingCoordinator()
    /// The pending step-level auto-advance, cancelled when the step changes or the flow goes.
    @State private var autoAdvance = StepAutoAdvanceTimer()
    /// When the current step's auto-advance timer started, the clock its countdown draws from.
    @State private var autoAdvanceStartedAt = Date()
    @State private var presentationSerial = 0
    /// The step view last reported (`onboarding_step_viewed`, `onOnboardingStepChanged`, the host-data hook, a store
    /// review prompt). The container's `onAppear` fires again when a modal it presented (a paywall) is dismissed;
    /// the step under it was never left, so that is not a new view. Android reports on `currentIndex` changes only.
    @State private var lastViewedStepKey: String?
    /// The per-step interaction data layer, its stamps, the flow-level
    /// `callSeq`, the current presentation and one `InteractionCoordinator` per presentation. The SAME
    /// instance is handed to the step router (`@ObservedObject`), so a `dataContext`-only reply
    /// re-renders the step and is visible in the reply's own turn.
    @StateObject private var interactionStore = HostDataInteractionStore()

    /// True while the SDK is prefetching images for the NEXT step. During this
    /// time the current step remains visible (instead of showing an empty screen
    /// with unloaded image placeholders).
    @State private var isPreloadingNextStep = false

    /// True on the very first render until the first step's remote images are
    /// in the URL cache. Prevents the "one-frame flash with no background"
    /// effect when the onboarding is first presented.
    @State private var isInitialLoading = true
    // Dynamic color flash on step-advance (the progress fill briefly animates to flash_color).
    @State private var progressFlashing = false
    /// Where the chrome rows end, in global space: the header band is filled from the screen's top edge to here.
    @State private var headerBandBottom: CGFloat = 0
    /// the chrome rows' height: a `content_on_nav_row` step's content is pulled up by it, under the chrome.
    @State private var navChromeHeight: CGFloat = 0
    /**
     The flow's celebration, armed by the renderer because the renderer is the only thing
     that knows when a step appeared or completed.

     It is a SERIAL rather than a Bool: `ConfettiOverlay` starts itself in `onAppear`, so a second
     celebration on a view that is already mounted would draw nothing. Bumping the serial and
     keying the overlay on it remounts the overlay, which is what makes a per-step celebration
     actually fire on every step instead of only the first.
    */
    @State private var flowConfettiSerial = 0
    // The in-flight guard for element interactions now lives in the PER-PRESENTATION
    // `InteractionCoordinator`. The flow-level flag it replaced was held across
    // navigation, so a slow reply from a step the user had left blocked every interaction on the next.

    var body: some View {
        celebratedContent
            .environment(\.appdnaPlacementRules, PlacementRules.of(flow.settings.placement_rules))
            .environment(\.appdnaContentPadding, flow.settings.content_padding.map(Double.init))
            .environment(\.appdnaBlockSpacing, flow.settings.block_spacing.map(Double.init))
            .overlay(alignment: .bottom) {
            if let message = errorToastMessage {
                Text(message)
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(Color.black.opacity(0.8))
                    .cornerRadius(12)
                    .padding(.bottom, 100)
                    .transition(.opacity)
            }
        }
    }

    /// Show a transient error. Auto-hides on the same 2.5 s timer the validation pill uses.
    private func showErrorToast(_ message: String) {
        withAnimation { errorToastMessage = message }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            withAnimation { errorToastMessage = nil }
        }
    }

    /// `content` with the flow's celebration over it. Over, not inside: the effect covers the whole
    /// flow including the progress bar, and it must never take a tap (`allowsHitTesting(false)` is
    /// in the overlay itself).
    private var celebratedContent: some View {
        content.overlay {
            /*
             🔴 THE OVERLAY'S OWN CONTAINER REFUSES TOUCHES, not just the effect inside it.
             `ConfettiOverlay` already sets `allowsHitTesting(false)` on its ZStack, and the
             container that holds it is still a layer over the whole flow. Nothing in a celebration
             is ever meant to take a touch — and `allowsHitTesting` on the RESULT of `.overlay`
             would disable the flow itself, which is the mistake this comment exists to prevent.
            */
            Group {
                if flowConfettiSerial > 0, let effect = flow.settings.particle_effect {
                    ConfettiOverlay(effect: effect)
                        .id(flowConfettiSerial)
                        .ignoresSafeArea()
                }
            }
            .allowsHitTesting(false)
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            // Progress bar (hidden per-step via hide_progress while still counting in total).
            // flows10 — `progress_placement` moves it into the nav row or under it; unset keeps it here.
            let chrome = currentNavChrome
            VStack(spacing: 0) {
            if showsProgressBar && chrome.placement == "top" {
                progressBar
            }

            // Navigation bar — only render when back button or dismiss button is visible, or (flows10) when it
            // carries an accessory, a logo or the bar itself.
            // Per-step `hide_back` suppresses the back affordance on this step (mirrors hide_progress).
            if (flow.settings.allow_back && !navigationHistory.isEmpty && !currentStepHidesBack) || (flow.settings.dismiss_allowed ?? true)
                || chrome.accessory != nil || chrome.logoURL != nil || chrome.title != nil || (chrome.backOnFirst && !currentStepHidesBack) || (showsProgressBar && chrome.placement == "nav_row") {
                navigationBar
            }

            if showsProgressBar && chrome.placement == "below_nav" {
                progressBar
            }
            }
            // A band from the screen's top edge (behind the status bar) to just below the chrome rows. The chrome rows
            // report where they end (in global space); the band itself is painted in the full-bleed background layer
            // (`HeaderBandFill`), because a background of the chrome rows did not reach behind the status bar: on a
            // phone-shaped host the band started at the status bar's foot and left a white strip above it.
            .padding(.bottom, currentPresentation.headerBand?.bottomPadding ?? 0)
            // a hairline across the full width at the chrome column's foot, in no height of its own (the content
            // does not move). Only where the column has height: a step with no chrome rows and no band draws none.
            .overlay(alignment: .bottom) {
                if let line = currentPresentation.navDivider, navChromeHeight > 0 {
                    Rectangle()
                        .fill(Color(hex: line.color))
                        .frame(maxWidth: .infinity)
                        .frame(height: line.thickness)
                        .accessibilityHidden(true)
                        .accessibilityIdentifier("onboarding.nav_divider")
                }
            }
            .background(
                GeometryReader { g in
                    Color.clear.preference(key: HeaderBandBottomKey.self, value: g.frame(in: .global).maxY)
                        .preference(key: NavChromeHeightKey.self, value: g.size.height)
                }
            )
            .onPreferenceChange(NavChromeHeightKey.self) { navChromeHeight = $0 }
            // drawn over the content on a `content_on_nav_row` step (the content is pulled up beneath it).
            .zIndex(1)

            // Step content — fills remaining space
            if currentIndex < flow.steps.count {
                let step = flow.steps[currentIndex]
                // "Applies" — the raw-JSON walk runs ONCE per host body, never per router read.
                let applies = hostDataApplies(step)

                ZStack {
                    OnboardingStepRouter(
                        step: step,
                        // The UN-merged step plus its override: the router applies
                        // `StepConfigOverrideMerger` itself, AFTER the raw host-data pass.
                        configOverride: configOverrides[step.id],
                        hostDataPending: hostDataPending(for: step, applies: applies),
                        // The SAME answer, read live for THIS router's serial (bound now, not
                        // the live one): a reply folded through an older router copy must prune and
                        // gate with the current pending. `applies` is captured, so a read is a
                        // dictionary lookup — no raw-JSON walk per `resolvedStep`.
                        pendingProvider: Self.pendingProvider(
                            coordinator: hostDataCoordinator, serial: presentationSerial, applies: applies,
                            cached: { hostDataCached(step) }
                        ),
                        onNext: { data in
                            handleStepCompleted(step: step, data: data)
                        },
                        onSkip: {
                            handleStepSkipped(step: step)
                        },
                        // The host's guarded advance, for the handler that actually
                        // receives a tap on content.
                        onContentTap: { tapAnywhereAdvance() },
                        flowId: flow.id,
                        currentStepIndex: currentIndex,
                        totalSteps: flow.steps.count,
                        savedResponses: responses[step.id] as? [String: Any],
                        // Parity — the WHOLE response map, so block-level templates,
                        // bindings and visibility conditions can see prior steps' answers. Android
                        // has passed this for a long time; iOS passed only `savedResponses` above.
                        accumulatedResponses: responses,
                        delegate: delegate,
                        eventTracker: eventTracker,
                        contentStamp: contentStamp,
                        // The router's presentation (its coordinator is looked up by
                        // this serial) and the flow-level interaction store.
                        presentation: presentationSerial,
                        interactionStore: interactionStore
                    )
                    // the bottom zone's line, shade and fill: the step's own, else the flow's.
                    .environment(\.appdnaBottomZoneEdge, StepPresentation.zoneEdge(settings: flow.settings, step: step))
                    // Chat steps use stable step.id so back-navigation preserves chat transcript;
                    // other steps use currentIndex to force view recreation for transition animations.
                    .id(step.type == .interactive_chat ? AnyHashable(step.id) : AnyHashable(currentIndex))
                    .transition(.asymmetric(
                        insertion: .move(edge: .trailing),
                        removal: .move(edge: .leading)
                    ))
                    /*
                     * A tap ANYWHERE advances the step.
                     *
                     * A splash that is nothing but an image has no button to hang a CTA on, and the
                     * only way past it was "Allow skip" — a ✕ in the corner, which says "leave"
                     * rather than "continue".
                     *
                     * 🔴 A SIMULTANEOUS gesture, not `.onTapGesture`: a plain tap modifier on the
                     * container would swallow taps meant for the content underneath, so a step with
                     * this on AND a button would stop the button working. `simultaneousGesture`
                     * lets both fire, which is what "anywhere" has to mean on a step that also has
                     * something to tap.
                     *
                     * It goes through `advanceOrComplete()`, the same entry the CTA uses, so the
                     * step's rules, its completion event and `canAdvance` all behave identically.
                     */
                    /*
                     * 🔴 A TAPPABLE LAYER BEHIND THE STEP, not a gesture on top of it — and the
                     * device had to say so three times.
                     *
                     * `.simultaneousGesture(TapGesture())` advanced on a tap in empty space and
                     * did nothing when the tap landed on the step's own text; a zero-distance
                     * `DragGesture` did nothing either. The step content lives inside a scroll
                     * view, which claims the touch sequence for its own gesture, and a gesture
                     * attached ABOVE the content competes with it.
                     *
                     * A `.background` layer does not compete: SwiftUI hit-tests front to back, a
                     * `Text` with no gesture of its own does not consume the tap, and a Button
                     * DOES — so a button on the step keeps working while a tap on anything else
                     * reaches this. That is precisely what "tap anywhere" has to mean.
                     */
                    /*
                     * 🔴 BOTH, because each catches what the other misses — measured, not
                     * belt-and-braces. `simultaneousGesture(TapGesture)` is the ONLY variant that
                     * has ever advanced this step on a device (a tap in empty space, run 1 of the
                     * QA walk), and the background layer below is the one that can see a tap the
                     * content would otherwise swallow. Neither alone was enough in five runs, and
                     * a tap that reaches both still advances once: `advanceOrComplete()` moves the
                     * index, and the guard re-reads the NEW step's flag.
                     */
                    .simultaneousGesture(TapGesture().onEnded { tapAnywhereAdvance() })
                    // a horizontal swipe pages a swipe step (`StepPresentation.swipeDecision`). Simultaneous,
                    // so the step's own scroll and buttons keep working; a mostly-vertical drag never counts.
                    .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { value in
                        swipeEnded(dx: value.translation.width, dy: value.translation.height)
                    })
                    .background(
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture { tapAnywhereAdvance() }
                    )
                    // The countdown the author turned on takes its own space at the top or the bottom,
                    // so it never prints over the step's first block or its pinned button: the content
                    // is inset by its height. It never takes a tap.
                    .safeAreaInset(edge: .top, spacing: 0) {
                        AutoAdvanceIndicatorOverlay(step: step, startedAt: autoAdvanceStartedAt, placement: "top")
                    }
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        AutoAdvanceIndicatorOverlay(step: step, startedAt: autoAdvanceStartedAt, placement: "bottom")
                    }

                    // Error banner
                    if showError, let msg = errorMessage {
                        VStack {
                            errorBanner(message: msg)
                            Spacer()
                        }
                    }

                    // .stay(message:) success banner — same layout as the error
                    // banner but rendered in success styling.
                    if showSuccess, let msg = successMessage {
                        VStack {
                            successBanner(message: msg)
                            Spacer()
                        }
                    }

                    // Loading overlay
                    if isProcessing {
                        loadingOverlay
                    }
                }
                .frame(maxHeight: .infinity)
                // `content_on_nav_row`: the content starts at the top of the chrome rows, which sit over it.
                .padding(.top, currentPresentation.contentOnNavRow ? -navChromeHeight : 0)
                .onAppear {
                    if initialStepIndex > 0, currentIndex == 0, initialStepIndex < flow.steps.count {
                        navigationHistory = Array(0..<initialStepIndex)
                        currentIndex = initialStepIndex
                        return
                    }
                    handleStepAppear(step: step)
                    // The container's `onAppear` fires once, for the first step — which is exactly
                    // what `on_appear` means for a FLOW.
                    celebrateIfAuthored(stepIndex: 0)
                }
                .onDisappear {
                    // The flow being dismissed must not advance a screen nobody is looking at.
                    autoAdvance.cancel()
                }
                // The step content view above is re-created per step via `.id(currentIndex)`, but this
                // container ZStack is NOT — its `.onAppear` fires only once (first step) and again only
                // when a modal (paywall) covers/uncovers the flow. Without this, `onBeforeStepRender`,
                // `onOnboardingStepChanged`, and the `onboarding_step_viewed` event never fire on steps
                // 2..N. `navigate(to:)` only mutates `currentIndex`, so observe it here and re-run the
                // step-appear side effects on every genuine transition (mirrors Android's
                // `LaunchedEffect(currentIndex)` in OnboardingActivity.kt:635).
                .onChange(of: currentIndex) { _ in
                    guard currentIndex < flow.steps.count else { return }
                    handleStepAppear(step: flow.steps[currentIndex])
                    // A genuine transition — the step the author just finished is complete.
                    celebrateIfAuthored(stepIndex: currentIndex)
                }
                // Hide step content on the very first render until the initial
                // image prefetch completes, so users never see an unstyled
                // frame before the background image arrives.
                .opacity(isInitialLoading ? 0 : 1)
            }
        }
        // The progress bar, nav bar and step content lay out in the surface column; on a wide
        // window they stop stretching edge to edge, while the background below still fills it.
        .appdnaSurfaceColumn()
        // Step background renders full-screen behind progress bar + nav bar + content
        // or, on a page-sheet step, on a rounded card over the backdrop (`PageSheetFrame`).
        .modifier(PageSheetFrame(
            sheet: StepPresentation.resolve(settings: flow.settings, step: flow.steps.indices.contains(currentIndex) ? flow.steps[currentIndex] : nil).pageSheet,
            background: ZStack(alignment: .top) {
                stepFullScreenBackground
                if let band = currentPresentation.headerBand {
                    HeaderBandFill(color: Color(hex: band.color), bottom: headerBandBottom)
                }
            }
        ))
        .onPreferenceChange(HeaderBandBottomKey.self) { headerBandBottom = $0 }
        // Universal tap-to-dismiss keyboard. Taps are bubble-up in SwiftUI:
        // buttons, text fields, and list rows consume their own taps, so this
        // root-level handler only fires for taps on empty areas (progress bar
        // gutter, space between blocks, pinned CTA gutter, nav bar empty
        // space). Prevents users from getting stuck with a keyboard open
        // after tapping somewhere that wasn't another input.
        .contentShape(Rectangle())
        .onTapGesture {
            UIApplication.shared.sendAction(
                #selector(UIResponder.resignFirstResponder),
                to: nil, from: nil, for: nil
            )
        }
        .task {
            guard isInitialLoading else { return }
            if currentIndex < flow.steps.count {
                let urls = collectImageURLs(from: flow.steps[currentIndex])
                if !urls.isEmpty {
                    await ImagePreloader.prefetch(urls: urls, timeout: 3.0)
                }
            }
            isInitialLoading = false
        }
    }

    // MARK: - Full-screen step background

    @ViewBuilder
    private var stepFullScreenBackground: some View {
        if currentIndex < flow.steps.count {
            let step = flow.steps[currentIndex]
            let cfg = applyOverrides(to: step.config, stepId: step.id)
            if let bg = cfg.background {
                // Step-level background (image, gradient, color)
                StyleEngine.backgroundView(bg)
            } else if let chatBg = cfg.chat_config?.style?.background_color {
                // Chat steps store background in chat style config
                Color(hex: chatBg)
            } else if step.type == .interactive_chat {
                // Chat step fallback default (dark)
                Color(hex: GoogleMapsAttribution.interactiveChatBackground)
            } else {
                Color(.systemBackground)
            }
        } else {
            Color(.systemBackground)
        }
    }

    // MARK: - Progress bar

    /// Where the top row's ends are: the flow's own rules, so an SDK update never moves a published flow.
    private var navRowEnds: Bool { PlacementRules.navRowEnds(PlacementRules.of(flow.settings.placement_rules)) }

    @ViewBuilder
    private var progressBar: some View {
        // the flow's dark pair in dark appearance, the light colours otherwise (and where it sets none).
        let schemeProgress = flow.settings.progressColors(dark: hostScheme == .dark)
        let trackColor: Color = {
            if let hex = schemeProgress.track { return Color(hex: hex) }
            return Color.gray.opacity(0.2)
        }()
        // Per-step progress color override: step.config.progress_color > element_style.background.color > flow.settings.progress_color
        let normalFill: Color = {
            if currentIndex < flow.steps.count {
                let step = flow.steps[currentIndex]
                if let stepColor = step.config.progress_color, !stepColor.isEmpty {
                    return Color(hex: stepColor)
                }
                if let stepColor = step.config.element_style?.background?.color {
                    return Color(hex: stepColor)
                }
            }
            if let hex = schemeProgress.fill { return Color(hex: hex) }
            return Color(hex: (AppDNA.brandAccentHex ?? "#6366F1"))
        }()
        // Flash overrides the fill while progressFlashing (animated via .animation below).
        let flashCol = flow.settings.progress_flash_color.map { Color(hex: $0) }
        let fillColor: Color = (progressFlashing && flashCol != nil) ? flashCol! : normalFill
        let style = flow.settings.progress_style ?? "continuous_bar"
        let inNavRow: Bool = flow.settings.progress_placement == "nav_row" && navRowEnds
        // With authored ends the bar is measured from the screen's edges: here above or below the top row, and by the layer over the
        // row when it is drawn in it.
        let ends = currentNavChrome.progressEnds
        let own: CGFloat = ProgressBarInset.inset(style, inNavRow: inNavRow)
        let drawnInRow: Bool = flow.settings.progress_placement == "nav_row"
        let sides: EdgeInsets = ends.map { drawnInRow ? EdgeInsets() : EdgeInsets(top: 0, leading: $0.left, bottom: 0, trailing: $0.right) }
            ?? EdgeInsets(top: 0, leading: own, bottom: 0, trailing: own)
        let total = flow.steps.count
        let current = currentIndex
        // Thin sizing (custom height) + multiple colors at once (gradient), flow-level progress.
        let barHeight = CGFloat(flow.settings.progress_height ?? 4)
        let gradCols = (flow.settings.progress_gradient_colors ?? []).map { Color(hex: $0) }
        let progressSkipLabel = flow.settings.progress_skip_label

        // Optional "Skip" link beside the progress: Group(progress).frame(maxWidth:.infinity) | Skip.
        HStack(spacing: 0) {
            Group {
            switch style {
        case "dots":
            HStack(spacing: 8) {
                ForEach(0..<total, id: \.self) { i in
                    Circle()
                        .fill(i <= current ? fillColor : trackColor)
                        .frame(width: 8, height: 8)
                        .animation(.easeInOut(duration: 0.2), value: currentIndex)
                }
            }
            .frame(height: 12)
            .padding(sides)

        case "segmented_bar":
            HStack(spacing: 4) {
                ForEach(0..<total, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(i <= current ? fillColor : trackColor)
                        .frame(height: barHeight)
                        .animation(.easeInOut(duration: 0.2), value: currentIndex)
                }
            }
            .frame(height: barHeight)
            .padding(sides)

        case "fraction":
            Text("\(current + 1)/\(total)")
                .font(.caption.monospacedDigit())
                .foregroundColor(fillColor)
                .frame(height: 16)

        case "none":
            EmptyView()

        default: // continuous_bar
            // Height-honoring custom bar (progress_height) + optional multi-color gradient
            // (progress_gradient_colors). Mirrors Android ContinuousProgressBar; snapshot-tested.
            ContinuousProgressBar(
                progress: progress,
                color: fillColor,
                trackColor: trackColor,
                height: barHeight,
                gradientColors: gradCols.count >= 2 ? gradCols : nil,
                highlight: NavChrome.resolveHighlight(flow.settings, barHeight: barHeight)
            )
            .animation(.easeInOut(duration: 0.3), value: currentIndex)
            .padding(sides)
        }
            }
            .frame(maxWidth: .infinity)
            if let skip = progressSkipLabel {
                Button { skipFromProgress() } label: {
                    Text(skip)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(fillColor)
                }
                .padding(.leading, 12)
                .padding(.trailing, 16)
            }
        }
        .onChange(of: currentIndex) { _ in
            guard flow.settings.progress_flash_color != nil else { return }
            progressFlashing = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { progressFlashing = false }
        }
        .animation(.easeInOut(duration: 0.35), value: progressFlashing)
    }

    private var progress: CGFloat {
        guard flow.steps.count > 0 else { return 0 }
        // a step's own `progress_override` (0–1) over the step count (`NavChrome.progressFraction`).
        if let own = currentNavChrome.progressFraction { return own }
        return CGFloat(currentIndex + 1) / CGFloat(flow.steps.count)
    }

    // MARK: - Navigation bar

    private var navigationBar: some View {
        let chrome = currentNavChrome
        let backStyle = flow.settings.back_button_style
        let backSize = backStyle?.icon_size ?? 16
        // The chrome sits on the current step's background: on a dark, gradient or image step an unstyled
        // back and close are drawn light (`UnstyledInk`).
        let chromeOnDark = flow.steps.indices.contains(currentIndex) && GoogleMapsAttribution.needsLightInk(
            on: GoogleMapsAttribution.backdrop(ofStep: flow.steps[currentIndex].config, type: flow.steps[currentIndex].type),
            darkAppearance: hostScheme == .dark
        )
        // The glyph's colour: a step's own `back_button_style.icon_color` over the flow's (`NavChrome`).
        let backColor: Color = chrome.backIconColor.flatMap { Color(hex: $0) } ?? (chromeOnDark ? UnstyledInk.darkChrome : Color(hex: "#6B7280"))
        let hasBack = flow.settings.allow_back && !navigationHistory.isEmpty && !currentStepHidesBack
        let dismissAllowed = flow.settings.dismiss_allowed ?? true
        // The ✕'s own style. Unset resolves to the values that shipped hardcoded.
        let dismissStyle = flow.settings.dismiss_button_style
        // back⇄X switch: show the dismiss in the leading slot on the first/no-history step.
        let leadingIsClose = !hasBack && dismissAllowed && (backStyle?.close_on_first == true)

        // Rules 3, no stack spacing: each part brings its own (the bar 8 on either side, an accessory 8 after it), as the console
        // and Android lay the row out. Before, the stack's default put another 8 between every two parts.
        let spacing: CGFloat? = navRowEnds ? 0 : nil
        return HStack(spacing: spacing) {
            let _ = Log.debug("[Onboarding] Nav bar: allow_back=\(flow.settings.allow_back), currentIndex=\(currentIndex), isProcessing=\(isProcessing)")
            if hasBack {
                Button {
                    goBack()
                } label: {
                    // Custom back glyph (any char) when set, else the SF chevron; flows10 adds an optional
                    // label beside it and a filled disc behind it (`NavBackFace`, 44×44 minimum as before).
                    NavBackFace(chrome: chrome, glyph: backStyle?.icon, color: backColor, size: backSize)
                        .contentShape(Rectangle())
                }
                .disabled(isProcessing)
            } else if leadingIsClose {
                // back⇄X switch: dismiss in the leading slot on the first step.
                Button {
                    let step = flow.steps[currentIndex]
                    // Same race as Back/Skip: dismissing during the 300 ms hook grace-window must
                    // discard a completion waiting on that hook, or the next `applyOutcome` records
                    // a phantom completion for the step the user dismissed away from.
                    pendingStepCompletion = nil
                    HapticEngine.triggerIfEnabled(flow.settings.haptic?.triggers?.on_button_tap, config: flow.settings.haptic)
                    // No late interaction reply may act on a dismissed flow.
                    interactionStore.setCurrentPresentation(-1)
                    advanceGate.finish()
                    onFlowDismissed(step.id, currentIndex)
                } label: {
                    // The same affordance in the other corner, so it takes the same authored
                    // style when one is set and the back control's look when it is not.
                    DismissGlyph(style: dismissStyle, fallbackSize: backSize, fallbackColor: backColor)
                }
                .disabled(isProcessing)
            } else if chrome.backOnFirst && !currentStepHidesBack && currentIndex < flow.steps.count {
                // `show_on_first`: the back control on a step with nothing behind it; it leaves the onboarding.
                Button {
                    let step = flow.steps[currentIndex]
                    pendingStepCompletion = nil
                    HapticEngine.triggerIfEnabled(flow.settings.haptic?.triggers?.on_button_tap, config: flow.settings.haptic)
                    interactionStore.setCurrentPresentation(-1)
                    advanceGate.finish()
                    onFlowDismissed(step.id, currentIndex)
                } label: {
                    NavBackFace(chrome: chrome, glyph: backStyle?.icon, color: backColor, size: backSize)
                        .contentShape(Rectangle())
                }
                .disabled(isProcessing)
            } else {
                Spacer().frame(width: 44)
            }

            // flows10 — the bar inside the nav row when `progress_placement: nav_row`, else the gap as before.
            if showsProgressBar && chrome.placement == "nav_row" && chrome.progressEnds == nil {
                progressBar.frame(maxWidth: .infinity)
            } else {
                Spacer()
            }

            // flows10 — the trailing accessory (step counter, link, pill, Skip), before the ✕.
            if let accessory = chrome.accessory {
                let face = NavAccessoryView(
                    accessory: accessory,
                    // Unstyled accessory text takes the back control's ink, so the two ends of the row match.
                    plainInk: backColor,
                    accent: navAccent
                )
                if accessory.action == "none" {
                    face.accessibilityAddTraits(.isStaticText)
                } else {
                    Button { navAccessoryTapped(accessory) } label: { face }
                        .disabled(isProcessing)
                }
            }

            // Dismiss button
            if dismissAllowed && !leadingIsClose {
                Button {
                    let step = flow.steps[currentIndex]
                    // See leading-close above: clear a hook-pending completion before dismissing.
                    pendingStepCompletion = nil
                    HapticEngine.triggerIfEnabled(flow.settings.haptic?.triggers?.on_button_tap, config: flow.settings.haptic)
                    // No late interaction reply may act on a dismissed flow.
                    interactionStore.setCurrentPresentation(-1)
                    advanceGate.finish()
                    onFlowDismissed(step.id, currentIndex)
                } label: {
                    DismissGlyph(style: dismissStyle, fallbackColor: chromeOnDark ? UnstyledInk.darkChrome : UnstyledInk.lightChrome)
                }
                .disabled(isProcessing)
            }
        }
        // A row that shows is at least a control's height (44, `NavBackFace`'s minimum) even when it carries no control:
        // a row with only a logo (or a title) was 0 tall, because its leading slot is a width-only Spacer and the logo
        // is an overlay, so the logo straddled the status bar's foot and the step's content started right under it.
        // Android's row and the console's are a control's height whatever they carry.
        .frame(minHeight: NavRowMetrics.minHeight)
        // "pushed as far as possible into the top-right corner, which makes it hard to
        // tap". 8 is what shipped; an author can now move it in.
        .padding(.horizontal, dismissStyle?.resolvedInset ?? 8)
        // Authored ends: the bar lies over the row, its ends measured from the screen's edges whatever stands in the row.
        .overlay {
            if let ends = chrome.progressEnds, showsProgressBar, chrome.placement == "nav_row" {
                progressBar.frame(maxWidth: .infinity).padding(.leading, ends.left).padding(.trailing, ends.right)
            }
        }
        // flows10 — a logo centred in the row, over it (it takes no taps).
        .overlay {
            // a centred title takes the logo's place when both are set.
            if let title = chrome.title {
                NavTitleView(title: title, fallbackColor: backColor)
            } else if let logo = chrome.logoURL {
                NavLogoView(url: logo, height: chrome.logoHeight)
            }
        }
    }


    /// The back step the nav row's back control takes, and a swipe towards the trailing edge on a swipe step.
    private func goBack() {
                    let previousIndex = navigationHistory.last ?? max(currentIndex - 1, 0)
                    Log.debug("[Onboarding] Back button tapped, going from \(currentIndex) to \(previousIndex)")
                    // 🔴 DISCARD A COMPLETION WAITING ON A HOOK. Tapping Log-in arms
                    // `pendingStepCompletion` and starts the hook (with a 300 ms grace before the spinner
                    // shows, during which Back is still tappable). Going back means the user did NOT
                    // complete this step — but the pending would otherwise be fired by the NEXT
                    // `applyOutcome`, recording a completion for the step they just abandoned. Clear it.
                    pendingStepCompletion = nil
                    HapticEngine.triggerIfEnabled(flow.settings.haptic?.triggers?.on_step_advance, config: flow.settings.haptic)
                    advanceGate.left()
                    isProcessing = false
                    navigationHistory.removeLast()
                    withAnimation(.easeInOut(duration: 0.25)) {
                        let nextSerial = OnboardingPresentation.serial(presentationSerial, from: currentIndex, to: previousIndex)
                        presentationSerial = nextSerial
                        // The store's current presentation moves in the SAME transaction.
                        interactionStore.setCurrentPresentation(nextSerial)
                        currentIndex = previousIndex
                    }
    }

    /// flows10 — the chrome for the step on screen (`NavChrome`; shared fixture `onboarding_nav_chrome`).
    var currentNavChrome: NavChrome {
        NavChrome.resolve(
            settings: flow.settings,
            step: flow.steps.indices.contains(currentIndex) ? flow.steps[currentIndex] : nil,
            stepIndex: currentIndex,
            totalSteps: flow.steps.count
        )
    }

    /// how the step on screen is presented (`StepPresentation`; fixture `onboarding_step_presentation`).
    private var currentPresentation: StepPresentation {
        StepPresentation.resolve(settings: flow.settings, step: flow.steps.indices.contains(currentIndex) ? flow.steps[currentIndex] : nil)
    }

    /// a finished drag on the step. A leading-edge swipe takes the same guarded advance a tap-anywhere step
    /// takes; a trailing-edge one goes back exactly as the back control does.
    private func swipeEnded(dx: CGFloat, dy: CGFloat) {
        guard currentIndex < flow.steps.count, !isProcessing else { return }
        let canGoBack = flow.settings.allow_back && !navigationHistory.isEmpty
        switch StepPresentation.swipeDecision(dx: dx, dy: dy, swipeAdvances: currentPresentation.swipeAdvances, canGoBack: canGoBack) {
        case "next":
            HapticEngine.triggerIfEnabled(flow.settings.haptic?.triggers?.on_step_advance, config: flow.settings.haptic)
            advanceOrComplete()
        case "back":
            goBack()
        default:
            break
        }
    }

    /// Whether this step shows the progress indicator at all (hidden per step via `hide_progress`).
    private var showsProgressBar: Bool {
        flow.settings.show_progress && !(currentIndex < flow.steps.count && flow.steps[currentIndex].hide_progress == true)
    }

    /// The colour an emphasised link run and Skip default to: the flow's progress colour, else the brand accent.
    private var navAccent: Color {
        Color(hex: flow.settings.progress_color ?? (AppDNA.brandAccentHex ?? "#6366F1"))
    }

    /// flows10 — what a tap on the nav row's accessory does. The same moves the chrome already makes: Skip is the
    /// progress Skip (honouring `skip_to_step`), Next advances, Go-to-step jumps like a `skip_to`, a link opens in
    /// the in-app browser and the step stays, Close is the ✕.
    private func navAccessoryTapped(_ accessory: NavChrome.Accessory) {
        guard currentIndex < flow.steps.count, !isProcessing else { return }
        switch accessory.action {
        case "next":
            pendingStepCompletion = nil
            advanceOrComplete()
        case "skip":
            pendingStepCompletion = nil
            skipFromProgress()
        case "go_to_step":
            guard let target = accessory.actionValue else { return }
            pendingStepCompletion = nil
            HapticEngine.triggerIfEnabled(flow.settings.haptic?.triggers?.on_step_advance, config: flow.settings.haptic)
            applyOutcome(OnboardingAdvance.skipTo(
                flow: flow,
                currentIndex: currentIndex,
                targetStepId: target,
                responses: responses,
                configOverrides: configOverrides,
                previousStepId: previousStepId
            ))
        case "link":
            if let value = accessory.actionValue, let url = URL(string: value) {
                DispatchQueue.main.async { InAppBrowser.present(url: url, source: "onboarding") }
            }
        case "dismiss":
            let step = flow.steps[currentIndex]
            pendingStepCompletion = nil
            HapticEngine.triggerIfEnabled(flow.settings.haptic?.triggers?.on_button_tap, config: flow.settings.haptic)
            interactionStore.setCurrentPresentation(-1)
            advanceGate.finish()
            onFlowDismissed(step.id, currentIndex)
        default:
            break
        }
    }

    // MARK: - Loading overlay

    private var loadingOverlay: some View {
        ZStack {
            Color.black.opacity(0.5)
                .ignoresSafeArea()

            VStack(spacing: 16) {
                ProgressView()
                    .scaleEffect(1.2)
                    .tint(.white)

                Text(loadingText)
                    .font(.subheadline)
                    .foregroundColor(.white)
            }
            .padding(32)
            .background(Color.black.opacity(0.7))
            .cornerRadius(16)
        }
    }

    // MARK: - Error banner

    private func errorBanner(message: String) -> some View {
        HStack {
            Text(message)
                .font(.subheadline)
                .foregroundColor(.white)
                .multilineTextAlignment(.leading)

            Spacer()

            Button {
                withAnimation { showError = false; errorMessage = nil }
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.bold())
                    .foregroundColor(.white.opacity(0.8))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color.red)
        .cornerRadius(8)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .transition(.move(edge: .top).combined(with: .opacity))
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
                withAnimation { showError = false; errorMessage = nil }
            }
        }
    }

    // MARK: - .stay(message:) success banner

    /// Non-error banner used by `StepAdvanceResult.stay(message:)`. Same layout
    /// shape as `errorBanner` but rendered in success styling (green) so users
    /// don't read it as a failure. Auto-dismisses after 4 seconds (slightly
    /// shorter than error since success messages are less critical to read).
    private func successBanner(message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.subheadline)
                .foregroundColor(.white)

            Text(message)
                .font(.subheadline)
                .foregroundColor(.white)
                .multilineTextAlignment(.leading)

            Spacer()

            Button {
                withAnimation { showSuccess = false; successMessage = nil }
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.bold())
                    .foregroundColor(.white.opacity(0.8))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(red: 0.18, green: 0.62, blue: 0.32)) // #2E9E51 success green
        .cornerRadius(8)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .transition(.move(edge: .top).combined(with: .opacity))
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
                withAnimation { showSuccess = false; successMessage = nil }
            }
        }
    }

    // MARK: - Config overrides

    private func applyOverrides(to config: StepConfig, stepId: String) -> StepConfig {
        StepConfigOverrideMerger.apply(configOverrides[stepId], to: config)
    }

    // MARK: - Element interaction

    // The round trip used to live here, as `performInteraction`, guarded by a FLOW-level
    // `interactionInFlight` with no timeout, and it told the host `flow.steps[currentIndex].id` — which
    // during the exit transition is the INCOMING step. It now lives in the step router, through that
    // presentation's `InteractionCoordinator` (the coordinator's own step id, a presentation-scoped
    // lock, generation tokens and the 8 s refresh deadline).

    // MARK: - Step lifecycle

    /// True when the current step's `hide_back` flag (authored in the step's `layout`) is set.
    /// Mirrors the per-step `hide_progress` treatment in `content`.
    private var currentStepHidesBack: Bool {
        currentIndex < flow.steps.count && flow.steps[currentIndex].hide_back == true
    }

    /// How long the host gets before the step renders without its override.
    ///
    /// Deliberately shorter than the server-hook default of 10s: a hook is a background call, this
    /// one is between the user and a visible screen.
    private static let overrideTimeout: TimeInterval = 3.0

    /// Is the CURRENT presentation of `step` waiting on host data? True from the first
    /// frame (before the call starts in `onAppear`) when a delegate is set, the step's raw blocks
    /// reference `hook_data`, and no override for it is cached yet.
    private func hostDataPending(for step: OnboardingStep, applies: Bool) -> Bool {
        hostDataCoordinator.isPending(
            presentation: presentationSerial,
            applies: applies,
            cached: hostDataCached(step)
        )
    }

    /// "Applies" — a delegate is set and the step's raw blocks reference `hook_data`.
    private func hostDataApplies(_ step: OnboardingStep) -> Bool {
        delegate != nil && OnboardingStepPipeline.referencesHookData(step)
    }

    /// Cached = a base, OR a layer VALUE under a key the step references (a page
    /// loaded with "Show more" is there on a revisit's first frame). The coordinator samples this ONCE
    /// per presentation and latches it.
    private func hostDataCached(_ step: OnboardingStep) -> Bool {
        interactionStore.isCached(step, hasBase: configOverrides[step.id] != nil)
    }

    /// The router's live pending read. `serial` and `applies` are bound at
    /// construction: the router's OWN presentation, never the flow host's live one. `cached` is only
    /// evaluated for a serial with no latch yet.
    /// Capturing `applies` is intentional: if the weak delegate deallocates mid-presentation, an older
    /// router copy stays pending until the reply or the deadline ends it, exactly as the pending rule defines.
    static func pendingProvider(coordinator: HostDataPendingCoordinator, serial: Int, applies: Bool,
                                cached: @escaping () -> Bool = { false }) -> () -> Bool {
        { coordinator.isPending(presentation: serial, applies: applies, cached: cached()) }
    }

    private func handleStepAppear(step: OnboardingStep) {
        /*
         A step that advances by itself, scheduled as it appears.

         Before the pending host-data call rather than after, so the timer a splash declares is not
         hostage to a delegate that never replies — the whole point of the field is a screen that
         leaves on its own. `schedule` replaces any previous item, so arriving at a second step
         cancels the first step's advance; `.onDisappear` cancels on dismissal.

         🔴 The fire guard is the step IDENTITY, not just the index. A rule can route back to an
         earlier step, so an index can repeat while the presentation moves on; advancing on a stale
         timer would skip the step the user is actually on.
         */
        autoAdvance.cancel()
        autoAdvanceStartedAt = Date()
        if let delay = StepAutoAdvance.delaySeconds(for: step) {
            let serialAtSchedule = presentationSerial
            autoAdvance.schedule(after: delay) {
                guard presentationSerial == serialAtSchedule,
                      currentIndex < flow.steps.count,
                      flow.steps[currentIndex].id == step.id else { return }
                advanceOrComplete()
            }
        }
        // A step that is still the one last viewed is not viewed again: the container re-appears when a paywall it
        // presented closes, and also when that paywall routed to a new step whose `onChange` already reported it.
        let viewKey = "\(presentationSerial):\(currentIndex):\(step.id)"
        if lastViewedStepKey == viewKey { return }
        lastViewedStepKey = viewKey
        // 🔴 BOUNDED. This `await` used to have no timeout at all, which was mostly harmless
        // while few hosts did real work in this hook — every host is now asked to FETCH
        // DATA here, so a customer awaiting their own backend on a bad connection, with no
        // timeout of their own, would hang the step indefinitely and it would look like our bug.
        // The SDK's own server hooks have always bounded themselves; this one now matches.
        //
        // The deadline is a timer INDEPENDENT of the host call (a host that never
        // resumes and ignores cancellation still ends pending at 3 s), only the latest call of this
        // presentation may end pending, and the end of pending is a re-resolve even when the host
        // returned nil (the coordinator publishes the change).
        let flowId = flow.id
        let stepIndex = currentIndex
        let stepType = step.type.rawValue
        let responsesSnapshot = responses
        let host = delegate
        let store = interactionStore
        hostDataCoordinator.start(
            presentation: presentationSerial,
            timeout: Self.overrideTimeout,
            // Every call (and every re-fire) draws the flow-level `callSeq` at START.
            seq: { store.nextCallSeq() },
            call: {
                await host?.onBeforeStepRender(
                    flowId: flowId,
                    stepId: step.id,
                    stepIndex: stepIndex,
                    stepType: stepType,
                    responses: responsesSnapshot
                )
            },
            // Fires once for every call that finished, EVEN IF the user already left the step
            // (a superseded generation). Riding on `onFinish` (latest generation only) dropped
            // `onboarding_step_viewed` / `onOnboardingStepChanged` for every step left before the
            // delegate replied, host data or not. The index is the one the step was viewed at.
            onSettled: {
                onStepViewed(step.id, stepIndex)
                /*
                 Ask StoreKit for a review as the step APPEARS, never from a tap.

                 Beside `onStepViewed` because that is the "this step was really seen" moment, and
                 it fires exactly once per view even when the user has already moved on. The
                 manager is itself rate-limited (3 a year, 90 days apart) on top of Apple's own
                 quota, and reports nothing about the outcome — Apple will not say.
                 */
                if step.request_store_review == true {
                    ReviewPromptManager.shared.triggerReview()
                }
            },
            onFinish: { override, seq in
                // Latest generation only. A reply is applied only if the user is STILL on this step.
                // Dropping it into a step they have left would rewrite a screen they are no longer
                // looking at.
                if let override, currentIndex < flow.steps.count, flow.steps[currentIndex].id == step.id {
                    configOverrides[step.id] = override
                    // The base's stamp is its call's `callSeq`; interaction entries for the
                    // keys it sets that started earlier are deleted. Same turn as the write above.
                    store.recordBase(stepId: step.id, override: override, stamp: seq)
                }
            }
        )
    }

    /// a `sign_in` press: ask the app, then close the flow, open the named step, or end as a dismiss
    /// (`SignInRequest.decide`). One press is asked once; a press whose step the flow has since left does nothing.
    private func handleSignInRequest(step: OnboardingStep, data: [String: Any]?) {
        OnboardingPressedButton.shared.clear()
        pendingStepCompletion = nil
        guard !signInPending, !isProcessing else { return }
        signInPending = true
        let index = currentIndex
        let actionValue = data?[SignInRequest.targetKey] as? String
        let blockId = data?[SignInRequest.blockKey] as? String
        let host = delegate
        let flowId = flow.id
        Task { @MainActor in
            let handled: Bool
            if let host { handled = await host.onSignInRequested(flowId: flowId, stepId: step.id) } else { handled = false }
            guard currentIndex == index, flow.steps.indices.contains(index), flow.steps[index].id == step.id else {
                signInPending = false
                return
            }
            let outcome = SignInRequest.decide(hostHandled: handled, hasDelegate: host != nil, actionValue: actionValue, flow: flow, currentIndex: index)
            eventTracker?.track(event: SignInRequest.eventName, properties: ContentStamp.stamped([
                "flow_id": flowId,
                "step_id": step.id,
                "block_id": blockId ?? "",
                "outcome": outcome.name,
            ], contentStamp))
            switch outcome {
            case .step(let target):
                signInPending = false
                navigate(to: target)
            case .host, .dismissed:
                // The guard stays up: the flow is closing, and a tap during its exit must not ask again.
                if outcome == .dismissed, host == nil {
                    Log.warning("[Onboarding] 'sign_in' pressed with no onboarding delegate set; the flow ends as a dismiss. Implement onSignInRequested to open your app's sign-in.")
                }
                HapticEngine.triggerIfEnabled(flow.settings.haptic?.triggers?.on_button_tap, config: flow.settings.haptic)
                interactionStore.setCurrentPresentation(-1)
                advanceGate.finish()
                if let onSignInExit {
                    onSignInExit(step.id, index, outcome == .host)
                } else {
                    onFlowDismissed(step.id, index)
                }
            }
        }
    }

    private func handleStepCompleted(step: OnboardingStep, data rawData: [String: Any]?) {
        // A completion for a step that is no longer on screen is dropped: one tap can reach both a
        // control and the step's tap-anywhere handler, and the step must move once.
        guard currentIndex < flow.steps.count, flow.steps[currentIndex].id == step.id else { return }
        // a `sign_in` press. Nothing is stored and no step event fires: the user did not answer this step.
        if SignInRequest.isRequest(rawData) {
            handleSignInRequest(step: step, data: rawData)
            return
        }
        // "Forgot password?" that opens a forgot-password step: navigate there and do nothing else.
        // No host call, no event, nothing stored: the user has not done anything on this step.
        if let target = ForgotPasswordStep.targetIndex(rawData, flow: flow, currentIndex: currentIndex) {
            OnboardingPressedButton.shared.clear()
            // A press still with the host did not complete this step.
            pendingStepCompletion = nil
            navigate(to: target)
            return
        }
        var data = rawData
        if let named = data?[ForgotPasswordStep.key] as? String {
            // A target that names no other step of this flow: the press is an in-place reset.
            Log.warning("[Onboarding] reset_password names step '\(named)', which is not another step of this flow; sending the reset from this step instead.")
            data?.removeValue(forKey: ForgotPasswordStep.key)
        }
        // Auth-style actions require a delegate to perform the side effect
        // (sign in, register, send OTP, etc.) before the user advances past
        // the credential-collection step. Without a delegate the SDK has
        // nowhere to route the credentials, so it stays on the step and
        // logs a warning rather than silently advancing.
        let actionString = (data?["action"] as? String) ?? ""
        let requiresDelegate = AuthActionPolicy.delegateRequiredActions.contains(actionString)

        // 🔴 THE BLOCKED PATH RUNS FIRST, AND RUNS NOTHING ELSE.
        //
        // This gate used to sit at the BOTTOM of the method, so a credential tap with no delegate
        // still (1) wrote the credentials into `responses`, (2) PERSISTED them to SessionDataStore,
        // and (3) fired `onStepCompleted` — whose closure emits `onboarding_step_completed`
        // (OnboardingFlowManager.swift:86). The step did not complete: it refused to advance. So
        // iOS's step-completion counts and onboarding funnel conversion were inflated by every
        // misconfigured auth tap, and the credentials the gate exists to contain were written to
        // disk anyway. Nothing is emitted or stored now — the user sees the toast, and that is all.
        // a step webhook no longer receives credentials (they go to the host's handler only), so a
        // server hook cannot stand in for the delegate on an auth action any more.
        // sign-in test mode (sandbox environment and a test key only): the host is not asked.
        let testMode = SignInTestMode.actions.contains(actionString) && SignInTestMode.isActive(flow)
        if testMode, SignInTestMode.ignores(action: actionString, provider: data?["provider"] as? String) { return }
        let hasServerHook = (step.hook?.enabled == true)
        let refused = AuthActionPolicy.refusedWithoutDelegate(action: actionString, provider: data?["provider"] as? String, stepHasWebhook: hasServerHook)
        if requiresDelegate && refused && delegate == nil && !testMode {
            Log.warning("[Onboarding] '\(actionString)' action received but no delegate is set. Implement AppDNAOnboardingDelegate to handle the action.")
            showErrorToast("Sign-in isn't available right now. Please try again later.")
            return
        }

        // 🔴 THE USER'S PASSWORD WAS BEING UPLOADED TO THE ANALYTICS BACKEND.
        //
        // Two sinks took the raw `data` map — which, on a `login` / `register` / `change_password`
        // step, is the field map the user just typed, PASSWORD INCLUDED:
        //
        //   1. `responses` → `SessionDataStore` (UserDefaults, plaintext, on disk, every attempt).
        //      And `TemplateEngine.buildContext()` folds that bucket into the `{{…}}` namespace — the
        //      same path that once rendered one user's name into another user's paywall copy. The
        //      password was one `{{onboarding.password}}` away from being DISPLAYED.
        //
        //   2. `onStepCompleted` → `onboarding_step_completed`, whose properties carry
        //      `"selection_data": data` verbatim (OnboardingFlowManager.swift:90). That event is
        //      enqueued, uploaded, and lands in `raw.sdk_events` — so every login attempt shipped the
        //      end-user's plaintext password into the warehouse, and kept it.
        //
        // Both sinks now get the REDACTED map. The host still receives the credentials in full:
        // `executeClientHook` hands the delegate the raw `data` as `stepData` below, which is how it
        // actually signs the user in. Nobody else needs them, so nobody else gets them.
        // A double tap whose first tap is still with the host is not sent again, and a step the flow has already
        // left (it stays on screen while the next one's images load) sends nothing.
        // a test-mode press is answered here, in place of the host, and takes a ticket like a host press does,
        // so a double tap is not answered twice.
        var ticket: AdvanceGate.Ticket?
        if delegate != nil || hasServerHook || testMode {
            guard !isPreloadingNextStep, let begun = advanceGate.begin(stepId: step.id, stepIndex: currentIndex, data: data) else { return }
            ticket = begun
        }

        let safeData = AuthSecretRedactor.redact(data, in: step)
        if let safeData {
            responses[step.id] = safeData
            // A flag CTA's key is ALSO collected flat under `responses["flags"]`, so a host routing
            // after `onOnboardingCompleted` reads one bucket instead of walking every step of the
            // flow looking for it. The step's own copy above is untouched — `next_step_rules` and
            // `{{responses.*}}` still find the flag exactly where they find every other answer.
            //
            // Which keys count as flags comes from the step's own CTA CONFIG, not from the data map.
            // Reading the map would let a form field named `flags` — or a field whose id happened to
            // match a flag key — write into the bucket the host makes routing decisions on. Same
            // structural discipline as `AuthSecretRedactor` one block up, and for the same reason.
            responses = OnboardingCTAFlag.applyTo(responses: responses, step: step, stepData: safeData)
        }
        // Persist responses incrementally so TemplateEngine has fresh data for next step.
        // The persist stays here even for a hook step: the hook is HANDED `responses`, and if it blocks
        // we stay on the step and the user's typed values must survive the re-render.
        SessionDataStore.shared.setOnboardingResponses(responses)

        if testMode {
            Log.warning("[Onboarding] \(SignInTestMode.message) ('\(actionString)'). Nobody was signed in.")
            guard let ticket else { return }
            let completion = PendingStepCompletion(stepId: step.id, index: currentIndex, data: safeData)
            pendingStepCompletion = completion
            handleHookResult(SignInTestMode.answer(step: step, pressedButtonId: OnboardingPressedButton.shared.peek(), action: actionString), step: step, ticket: ticket, completion: completion)
            successMessage = SignInTestMode.message
            withAnimation { showSuccess = true }
            return
        }

        // Determine hook type — client delegate takes priority over server hook
        if delegate != nil, let ticket {
            // 🔴 `onboarding_step_completed` USED TO FIRE HERE — BEFORE THE HOOK HAD DECIDED ANYTHING.
            //
            // On a hook step the hook is what decides whether the step completes. A `login` step whose
            // delegate answers `.block("Wrong password")` does NOT complete: the user stays exactly
            // where they were. But the event had already gone out. Mistype your password three times
            // and the funnel records FOUR completions of a step you never completed — and the next
            // one, on success, makes five.
            //
            // The metric this corrupts is the one the product is sold on: onboarding step-completion
            // and funnel conversion. It over-counts worst precisely where the funnel matters most —
            // the credential step, the step users actually fail at — so the flows that convert badly
            // are the ones that look healthiest.
            //
            // The emit now happens in `applyOutcome`, the single place where the pure machine's
            // decision becomes navigation, and only when the flow ACTUALLY LEAVES the step. Same for
            // the server-hook path below; both converge on `handleHookResult`.
            let completion = PendingStepCompletion(stepId: step.id, index: currentIndex, data: safeData)
            pendingStepCompletion = completion
            executeClientHook(step: step, data: data, ticket: ticket, completion: completion)
        } else if let hook = step.hook, hook.enabled == true, let ticket {
            let completion = PendingStepCompletion(stepId: step.id, index: currentIndex, data: safeData)
            pendingStepCompletion = completion
            // the WEBHOOK gets the redacted map: no password / OTP, and no email / phone on an auth
            // step. Credentials go to the host's `onBeforeStepAdvance` and nowhere else.
            executeServerHook(step: step, data: safeData, hookConfig: hook, ticket: ticket, completion: completion)
        } else {
            // No hook — nothing can veto, so the step completes the moment it is submitted. (The
            // auth-action-without-delegate case cannot reach here: it returned at the top, before
            // anything was emitted or stored.)
            onStepCompleted(step.id, currentIndex, safeData)
            advanceOrComplete()
        }
    }

    /// A step submission whose completion event is waiting on the hook's verdict.
    ///
    /// Nil unless a hook is in flight. `applyOutcome` fires it if — and only if — the outcome actually
    /// navigates away from the step, and clears it otherwise so a blocked attempt cannot leak into the
    /// next one. `@State` because a `View` is a value type: a plain stored property cannot be mutated
    /// from the view's own methods.
    struct PendingStepCompletion {
        let stepId: String
        let index: Int
        let data: [String: Any]?
    }

    // MARK: - Client-side hook execution

    private func executeClientHook(step: OnboardingStep, data: [String: Any]?, ticket: AdvanceGate.Ticket, completion: PendingStepCompletion) {
        loadingText = step.hook?.loading_text ?? "Processing..."

        let startTime = Date()
        trackHookEvent("onboarding_hook_started", step: step, extra: ["hook_type": "client"])

        // Only show loading after a delay — avoids flash for instant responses
        let showLoadingTimer = DispatchWorkItem { [self] in
            guard advanceGate.isLive(ticket, currentIndex: currentIndex), advanceGate.isAwaited(ticket) else { return }
            isProcessing = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: showLoadingTimer)

        Task {
            // a host that never implemented the hook (or whose delegate is gone) has not signed anyone in.
            let decision = await delegate?.onBeforeStepAdvance(
                flowId: flow.id,
                fromStepId: step.id,
                stepIndex: currentIndex,
                stepType: step.type.rawValue,
                responses: responses,
                stepData: data
            ) ?? AuthAdvanceGuard.unhandled
            let result = AuthAdvanceGuard.resolve(decision, action: data?["action"] as? String)

            let durationMs = Int(Date().timeIntervalSince(startTime) * 1000)

            await MainActor.run {
                showLoadingTimer.cancel()
                trackHookEvent("onboarding_hook_completed", step: step, extra: [
                    "hook_type": "client",
                    "result": resultName(result),
                    "duration_ms": durationMs,
                ])
                handleHookResult(result, step: step, ticket: ticket, completion: completion)
            }
        }
    }

    // MARK: - Server-side hook execution (P1)

    private func executeServerHook(step: OnboardingStep, data: [String: Any]?, hookConfig: StepHookConfig, ticket: AdvanceGate.Ticket, completion: PendingStepCompletion) {
        loadingText = hookConfig.loading_text ?? "Processing..."
        isProcessing = true

        trackHookEvent("onboarding_hook_started", step: step, extra: [
            "hook_type": "server",
            "webhook_url": hookConfig.webhook_url,
        ])

        let startTime = Date()

        Task {
            let result = await executeWebhook(
                step: step,
                data: data,
                hookConfig: hookConfig,
                attempt: 0
            )

            let durationMs = Int(Date().timeIntervalSince(startTime) * 1000)

            await MainActor.run {
                trackHookEvent("onboarding_hook_completed", step: step, extra: [
                    "hook_type": "server",
                    "result": resultName(result),
                    "duration_ms": durationMs,
                ])
                handleHookResult(result, step: step, ticket: ticket, completion: completion)
            }
        }
    }

    private func executeWebhook(
        step: OnboardingStep,
        data: [String: Any]?,
        hookConfig: StepHookConfig,
        attempt: Int
    ) async -> StepAdvanceResult {
        guard let webhookUrl = hookConfig.webhook_url, let url = URL(string: webhookUrl) else {
            return .block(message: hookConfig.error_text ?? "Invalid webhook URL.")
        }

        // Build request body
        let body: [String: Any] = [
            "flow_id": flow.id,
            "step_id": step.id,
            "step_index": currentIndex,
            "step_type": step.type.rawValue,
            // redacted HERE too, whatever the caller passed: a webhook never receives a password,
            // an OTP, or (on an auth step) an email / phone.
            "step_data": AuthSecretRedactor.redact(data, in: step) ?? [:],
            "responses": responses,
            "user_id": AppDNA.currentUserId ?? "",
            "app_id": AppDNA.currentAppId ?? "",
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = TimeInterval(hookConfig.timeout_ms ?? 10000) / 1000.0

        // Apply custom headers with variable interpolation
        if let headers = hookConfig.headers {
            for (key, value) in headers {
                let resolved = interpolateVariables(value)
                request.setValue(resolved, forHTTPHeaderField: key)
            }
        }

        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)

            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = TimeInterval(hookConfig.timeout_ms ?? 10000) / 1000.0
            let session = URLSession(configuration: config)

            let (responseData, response) = try await session.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse,
                  (200..<300).contains(httpResponse.statusCode) else {
                throw APIError.httpError(
                    statusCode: (response as? HTTPURLResponse)?.statusCode ?? 0,
                    data: nil
                )
            }

            return parseWebhookResponse(responseData, hookConfig: hookConfig)

        } catch let error as URLError where error.code == .timedOut {
            // Timeout — retry or block
            let maxRetries = min(hookConfig.retry_count ?? 0, 3)
            if attempt < maxRetries {
                trackHookEvent("onboarding_hook_retry", step: step, extra: [
                    "attempt_number": attempt + 1,
                ])
                let delay = pow(2.0, Double(attempt)) // 1s, 2s, 4s
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                return await executeWebhook(step: step, data: data, hookConfig: hookConfig, attempt: attempt + 1)
            }
            trackHookEvent("onboarding_hook_error", step: step, extra: [
                "hook_type": "server",
                "error_type": "timeout",
                "error_message": "Request timed out",
            ])
            return .block(message: hookConfig.error_text ?? "Request timed out. Please try again.")

        } catch {
            // Network error — retry or block
            let maxRetries = min(hookConfig.retry_count ?? 0, 3)
            if attempt < maxRetries {
                trackHookEvent("onboarding_hook_retry", step: step, extra: [
                    "attempt_number": attempt + 1,
                ])
                let delay = pow(2.0, Double(attempt))
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                return await executeWebhook(step: step, data: data, hookConfig: hookConfig, attempt: attempt + 1)
            }
            trackHookEvent("onboarding_hook_error", step: step, extra: [
                "hook_type": "server",
                "error_type": "network",
                "error_message": error.localizedDescription,
            ])
            return .block(message: hookConfig.error_text ?? "Network error. Please check your connection.")
        }
    }

    private func parseWebhookResponse(_ data: Data, hookConfig: StepHookConfig) -> StepAdvanceResult {
        WebhookResponseParser.parse(data, errorText: hookConfig.error_text)
    }

    // MARK: - Variable interpolation (delegates to shared TemplateEngine)

    private func interpolateVariables(_ value: String) -> String {
        // The hook's headers go to the customer's server, not to this screen, so nothing here can
        // carry the step's Google credit: a Google answer is its typed text, as on every surface
        // other than an onboarding step's own text.
        var ctx = TemplateEngine.shared.buildContext(surface: .other)
        ctx.selected = [:] // Nor a picked option's label: the customer's server keeps the id it can join on.
        return TemplateEngine.shared.interpolate(value, context: ctx)
    }

    // MARK: - Hook result handling

    /// Folds a hook result through the pure `OnboardingAdvance` state machine and executes the
    /// resulting outcome. The decision logic itself is no longer in the view — see
    /// `Onboarding/OnboardingAdvance.swift` (mirrors Android `OnboardingAdvance.kt`).
    private func handleHookResult(_ answer: StepAdvanceResult, step: OnboardingStep, ticket: AdvanceGate.Ticket, completion: PendingStepCompletion) {
        let live = advanceGate.isLive(ticket, currentIndex: currentIndex)
        let decided = advanceGate.answered(ticket, answer, currentIndex: currentIndex)
        // A dead ticket leaves the spinner to whichever press is in flight on the step now on screen.
        if live { isProcessing = advanceGate.isWaiting && isProcessing }
        guard let result = decided else { return }
        pendingStepCompletion = completion
        applyOutcome(OnboardingAdvance.apply(
            result: result,
            flow: flow,
            currentIndex: currentIndex,
            responses: responses,
            configOverrides: configOverrides,
            previousStepId: previousStepId,
            pressedButtonId: OnboardingPressedButton.shared.take(),
            authAction: pendingStepCompletion?.data?["action"] as? String
        ))
    }

    /// Execute an `OnboardingAdvance.Outcome`: the ONLY place the pure machine's decisions become
    /// side effects (state write-back, SessionDataStore, analytics, banner, navigation).
    private func applyOutcome(_ outcome: OnboardingAdvance.Outcome) {
        // 🔴 THE STEP COMPLETES WHEN THE FLOW LEAVES IT — NOT WHEN THE USER TAPS THE BUTTON.
        //
        // A hook step's completion is the hook's to decide. `.stay` means the hook said no (a wrong
        // password, a failed sign-in, a validation error), the user is still looking at the same step,
        // and nothing completed. Emitting here — and only on a navigating outcome — is what makes
        // `onboarding_step_completed` mean what its name says.
        //
        // The pending value is cleared either way: a blocked attempt must not leak into the next one,
        // and a user who fixes their password and succeeds emits exactly ONE completion.
        if let pending = pendingStepCompletion {
            pendingStepCompletion = nil
            if outcome.navigation.completesStep {
                onStepCompleted(pending.stepId, pending.index, pending.data)
            }
        }

        if outcome.navigation.completesStep {
            advanceGate.left()
            isProcessing = false
        }
        if outcome.responsesChanged {
            responses = outcome.responses
        }
        // Persist computed data for cross-module access.
        if let computed = outcome.computedData {
            SessionDataStore.shared.mergeComputedData(computed)
        }
        for event in outcome.events {
            eventTracker?.track(event: event.name, properties: ContentStamp.stamped(event.props, contentStamp))
        }
        if let banner = outcome.banner {
            switch banner {
            case .error(let message):
                errorMessage = message
                withAnimation { showError = true }
            case .success(let message):
                successMessage = message
                withAnimation { showSuccess = true }
            }
        }
        switch outcome.navigation {
        case .stay:
            break
        case .goToIndex(let index):
            navigate(to: index)
        case .completeFlow(let finalResponses):
            interactionStore.setCurrentPresentation(-1)
            advanceGate.finish()
            // `complete` / `completeWithDeepLink`: recorded BEFORE completion, so the one completion
            // opener (`OnboardingCompletion`) opens it after `onOnboardingCompleted`.
            if let link = outcome.completionLink { PendingCompletionRoute.shared.record(link) }
            onFlowCompleted(finalResponses)
        case .presentPaywallTrigger(let nodeId):
            presentPaywallTrigger(nodeId)
        }
    }

    // MARK: - Hook event tracking

    private func trackHookEvent(_ event: String, step: OnboardingStep, extra: [String: Any] = [:]) {
        var props: [String: Any] = [
            "flow_id": flow.id,
            "step_id": step.id,
        ]
        props.merge(extra) { _, new in new }
        eventTracker?.track(event: event, properties: ContentStamp.stamped(props, contentStamp))
    }

    private func resultName(_ result: StepAdvanceResult) -> String {
        StepAdvanceResultNaming.name(result)
    }

    // MARK: - Navigation helpers

    private func handleStepSkipped(step: OnboardingStep) {
        // Skipping is not completing: discard any completion waiting on an in-flight hook, or the
        // `advanceOrComplete()` below would fire it and record this step as completed AND skipped.
        pendingStepCompletion = nil
        onStepSkipped(step.id, currentIndex)
        advanceOrComplete()
    }

    /// Evaluate next-step rules and route. All decision logic lives in the pure
    /// `OnboardingAdvance` state machine; this is the execute half.
    /// Celebrate if the flow's authored effect asks for the moment THIS step index represents.
    /// The decision is `OnboardingCelebration`, shared with the Kotlin, so the two platforms cannot
    /// disagree about when an effect fires — which is what both previous particle defects were.
    private func celebrateIfAuthored(stepIndex: Int) {
        guard let effect = flow.settings.particle_effect else { return }
        guard OnboardingCelebration.celebratedMoment(trigger: effect.trigger, stepIndex: stepIndex) != nil
        else { return }
        flowConfettiSerial += 1
    }

    /**
     THE STEP'S TAP-ANYWHERE ADVANCE, in one place.

     🔴 It had three call sites and three copies of the guard, and a fourth was needed the moment
     the real consumer was found: the keyboard-dismiss handler inside `ThreeZoneStepLayout`, which
     sits above everything the blocks carry and is what a tap ON CONTENT reaches. Before that,
     only a tap that MISSED the content ever advanced the step — useless for the case the feature
     exists for, because a splash is a full-bleed image and every tap lands on content.

     🔴 And a splash takes that layout's `onlyCenterContent` branch, which had no tap handler of
     any kind. So no gesture attached outside could have worked there, however it was shaped —
     five device runs across three shapes, all of them looking for the bug in the wrong view.

     A tap that reaches more than one call site still advances ONCE: `advanceOrComplete()` moves
     the index, and the guard re-reads the NEW step's flag.
     */
    private func tapAnywhereAdvance() {
        guard currentIndex < flow.steps.count,
              StepAutoAdvance.tapAnywhereAdvances(flow.steps[currentIndex]) else { return }
        guard !isProcessing else { return }
        /*
         🔴 DEFERRED, AND DROPPED IF THE TAP WAS A CONTROL'S. The simultaneous tap gesture also
         completes when the tap lands on a BUTTON, so the button's own action and this both advanced:
         one tap, two steps, the next screen skipped. A tap a control handled moves the step (or
         starts its processing) within the same event; checking a moment later whether the step is
         still the one that was tapped lets that tap belong to the control alone.
         */
        let tappedStepId = flow.steps[currentIndex].id
        let tappedSerial = presentationSerial
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            guard presentationSerial == tappedSerial,
                  currentIndex < flow.steps.count,
                  flow.steps[currentIndex].id == tappedStepId,
                  !isProcessing else { return }
            HapticEngine.triggerIfEnabled(
                flow.settings.haptic?.triggers?.on_step_advance,
                config: flow.settings.haptic,
            )
            advanceOrComplete()
        }
    }

    /**
     What the progress bar's "Skip" link does.

     🔴 `settings.skip_to_step` WAS DECODED BY BOTH PLATFORMS AND READ BY NEITHER. It sits one field
     away from `progress_skip_label` in `OnboardingSettings`, and this link was the only thing it
     could have meant: Skip advanced ONE step, which is indistinguishable from pressing the CTA, so
     a flow that offered "Skip" walked the user through the rest of it anyway.

     With a target set, Skip jumps there through `OnboardingAdvance.skipTo` — the same path a
     `skip_to` button action takes, so the jump emits `step_skipped` with its `from`/`to` and the
     funnel can tell a step that was jumped over from one the user never reached. An unknown target
     falls through to an ordinary advance inside `skipTo`, so a stale step id degrades to today's
     behaviour rather than trapping the user.
     */
    private func skipFromProgress() {
        guard let target = ProgressSkipTarget.resolve(
            flow.settings.skip_to_step,
            stepIds: flow.steps.map { $0.id }
        ) else {
            advanceOrComplete()
            return
        }
        HapticEngine.triggerIfEnabled(flow.settings.haptic?.triggers?.on_step_advance, config: flow.settings.haptic)
        applyOutcome(OnboardingAdvance.skipTo(
            flow: flow,
            currentIndex: currentIndex,
            targetStepId: target,
            responses: responses,
            configOverrides: configOverrides,
            previousStepId: previousStepId
        ))
    }

    private func advanceOrComplete() {
        // Console-configured step-advance haptic (mirrors Android's on_step_advance). iOS onboarding
        // fired no haptics at all before `settings.haptic` was wired.
        HapticEngine.triggerIfEnabled(flow.settings.haptic?.triggers?.on_step_advance, config: flow.settings.haptic)
        applyOutcome(OnboardingAdvance.advance(
            flow: flow,
            currentIndex: currentIndex,
            responses: responses,
            configOverrides: configOverrides,
            previousStepId: previousStepId,
            pressedButtonId: OnboardingPressedButton.shared.take()
        ))
    }

    // MARK: - Navigation with image preload

    /// Advance to the given step index, prefetching any remote images referenced
    /// in the target step's content blocks BEFORE updating currentIndex. This
    /// prevents the new screen from flashing with empty image placeholders while
    /// the network downloads the assets.
    private func navigate(to targetIndex: Int, appendHistory: Bool = true) {
        guard targetIndex >= 0 && targetIndex < flow.steps.count else { return }
        let targetStep = flow.steps[targetIndex]
        let urls = collectImageURLs(from: targetStep)

        let performNavigation: () -> Void = {
            if appendHistory { navigationHistory.append(currentIndex) }
            withAnimation {
                // A self-route (target == current) is NOT a new presentation: `.onChange(of:
                // currentIndex)` would not fire, `handleStepAppear` would never start the new
                // presentation's call, and the step would sit on "Loading…" forever.
                let nextSerial = OnboardingPresentation.serial(presentationSerial, from: currentIndex, to: targetIndex)
                presentationSerial = nextSerial
                // The store's current presentation moves in the SAME transaction.
                interactionStore.setCurrentPresentation(nextSerial)
                currentIndex = targetIndex
            }
        }

        if urls.isEmpty {
            performNavigation()
            return
        }

        isPreloadingNextStep = true
        ImagePreloader.prefetch(urls: urls, timeout: 3.0) {
            isPreloadingNextStep = false
            performNavigation()
        }
    }

    /// Walk a step's content to collect every remote image URL that will be
    /// rendered when the step displays. Static so the flow manager can call
    /// it to kick off prefetching before the host view is even created.
    static func collectImageURLs(from step: OnboardingStep) -> [URL] {
        var urls: [URL] = []

        // Step-level image (welcome/value_prop/custom layouts)
        if let s = step.config.image_url, let u = URL(string: s) {
            urls.append(u)
        }

        // Step background image
        if let bg = step.config.background?.image_url, let u = URL(string: bg) {
            urls.append(u)
        }

        // Recurse content blocks
        if let blocks = step.config.content_blocks {
            for block in blocks {
                urls.append(contentsOf: collectImageURLs(from: block))
            }
        }

        return urls
    }

    private func collectImageURLs(from step: OnboardingStep) -> [URL] {
        Self.collectImageURLs(from: step)
    }

    /// Recursive helper to walk nested content blocks (stack/row containers) and
    /// collect their image URLs.
    static func collectImageURLs(from block: ContentBlock) -> [URL] {
        var urls: [URL] = []
        if let s = block.image_url, let u = URL(string: s) {
            urls.append(u)
        }
        if let s = block.placeholder_image_url, let u = URL(string: s) {
            urls.append(u)
        }
        if let options = block.field_options {
            for opt in options {
                if let s = opt.image_url, let u = URL(string: s) {
                    urls.append(u)
                }
            }
        }
        // Container children (stack / row / card)
        let kids = (block.children ?? []) + (block.stack_children ?? [])
        for child in kids {
            urls.append(contentsOf: collectImageURLs(from: child))
        }
        return urls
    }

    // MARK: - Condition evaluation inputs

    /// The step ID the user navigated FROM to reach the current step, or nil
    /// if there is no previous step (i.e. this is the first step).
    private var previousStepId: String? {
        guard let lastIdx = navigationHistory.last,
              lastIdx >= 0, lastIdx < flow.steps.count else { return nil }
        return flow.steps[lastIdx].id
    }

    /// Look up a graph node's `type` from `graph_nodes` (the lightweight
    /// extract synced for runtime). Lets the renderer route by type
    /// instead of by ID prefix — necessary because the editor switched
    /// from `paywall_trigger_<timestamp>` IDs to short `paywall<N>` IDs
    /// and the prefix check would silently fall through. Returns nil
    /// when the ID is unknown (legacy flows or actual step IDs).
    private func graphNodeType(for nodeId: String) -> String? {
        return OnboardingAdvance.graphNodeType(for: nodeId, flow: flow)
    }

    /// Resolve paywall ID from a paywall_trigger graph node.
    private func resolvePaywallFromTrigger(_ triggerNodeId: String) -> String? {
        return resolvePaywallTriggerData(triggerNodeId)?["paywall_id"] as? String
            ?? resolvePaywallTriggerData(triggerNodeId)?["paywallId"] as? String
    }

    /// Returns the data dict for a paywall_trigger node.
    /// Checks graph_nodes first (lightweight, always synced), then falls back to graph_layout.
    private func resolvePaywallTriggerData(_ triggerNodeId: String) -> [String: Any]? {
        // Prefer graph_nodes (lightweight dict keyed by node ID)
        if let graphNodes = flow.graph_nodes?.value as? [String: Any],
           let node = graphNodes[triggerNodeId] as? [String: Any] {
            return node
        }
        // Fallback to full graph_layout for backward compatibility
        if let graphLayout = flow.graph_layout?.value as? [String: Any],
           let nodes = graphLayout["nodes"] as? [[String: Any]],
           let node = nodes.first(where: { ($0["id"] as? String) == triggerNodeId }) {
            return node["data"] as? [String: Any]
        }
        return nil
    }

    /// Route to any target — step id, paywall_trigger node, end node, or
    /// analytics_event. Resolves graph nodes by `type` (looked up in the
    /// `graph_nodes` lightweight extract) AND by legacy ID prefix, so
    /// both modern (`paywall1`, `end1`) and legacy
    /// (`paywall_trigger_<timestamp>`, `end_<timestamp>`) IDs route
    /// correctly. Centralizes what used to be duplicated across
    /// advanceOrComplete and post-paywall outcome closures. Previously
    /// `skipToStep` (called from an outcome like on_dismiss_target)
    /// couldn't present a paywall, so dismiss → winback chains silently
    /// fell through to `advanceOrComplete` on the step underneath,
    /// looping the user back to paywall #1.
    private func navigateToTarget(_ target: String) {
        let nodeType = graphNodeType(for: target)

        if target.hasPrefix("end_") || nodeType == "end" {
            interactionStore.setCurrentPresentation(-1)
            advanceGate.finish()
            onFlowCompleted(responses)
            return
        }
        if target.hasPrefix("paywall_trigger_") || nodeType == "paywall_trigger" {
            presentPaywallTrigger(target)
            return
        }
        if let targetIndex = flow.steps.firstIndex(where: { $0.id == target }) {
            navigate(to: targetIndex)
            return
        }
        // Unknown target: fall back to the step-level advance logic so
        // we at least follow next_step_rules instead of silently stalling.
        advanceOrComplete()
    }

    /// Present a paywall_trigger node with full per-outcome routing
    /// (on_success_target / on_fail_target / on_dismiss_target). Safe to
    /// call both from `advanceOrComplete`'s rule loop (initial entry) and
    /// from a prior paywall's outcome closure (winback chain). Every
    /// outcome routes through `navigateToTarget(_)`, so targets that
    /// point at yet another paywall_trigger node keep the chain alive
    /// instead of collapsing to `skipToStep` (which couldn't resolve
    /// them and looped back).
    private func presentPaywallTrigger(_ target: String) {
        guard let paywallId = resolvePaywallFromTrigger(target) else {
            interactionStore.setCurrentPresentation(-1)
            advanceGate.finish()
            onFlowCompleted(responses)
            return
        }
        let triggerData = resolvePaywallTriggerData(target)
        let onSuccessTarget = PaywallTriggerSkipResolver.nonEmpty(triggerData?["on_success_target"])
        let onFailTarget = PaywallTriggerSkipResolver.nonEmpty(triggerData?["on_fail_target"])
        let onDismissTarget = PaywallTriggerSkipResolver.nonEmpty(triggerData?["on_dismiss_target"])
        // The skip-when-subscribed decision (gate + target chain). Resolved OUTSIDE the
        // Task below so the raw `triggerData` dictionary is never captured by the concurrent closure.
        let skipIfSubscribed = PaywallTriggerSkipResolver.skipIfSubscribed(triggerData: triggerData)
        let subscribedSkip = PaywallTriggerSkipResolver.decision(
            triggerData: triggerData,
            hasActiveSubscription: true
        )
        // Legacy fallback: on_dismiss enum + next_target edge.
        let legacyDismiss = triggerData?["on_dismiss"] as? String ?? "continue"
        let edgeTarget = triggerData?["next_target"] as? String
        // The paywall-then-complete path: the presentation ends exactly when completion fires.
        let completeFlow = onFlowCompleted
        let storeForCompletion = interactionStore
        let gateForCompletion = advanceGate
        let flowCompleted: ([String: Any]) -> Void = { r in
            storeForCompletion.setCurrentPresentation(-1)
            gateForCompletion.finish()
            completeFlow(r)
        }
        let currentResponses = responses
        let tracker = eventTracker
        let flowId = flow.id
        let stamp = contentStamp
        let renderer = self

        let routeOutcome: (String?, String, String) -> Void = { configured, defaultBehavior, reason in
            let chosen = configured ?? defaultBehavior
            switch chosen {
            case "stay":
                tracker?.track(event: "onboarding_paywall_stay", properties: ContentStamp.stamped([
                    "flow_id": flowId, "paywall_id": paywallId, "reason": reason,
                ], stamp))
            case "complete_flow", "":
                tracker?.track(event: "onboarding_completed", properties: ContentStamp.stamped([
                    "flow_id": flowId, "paywall_id": paywallId, "completed_via": reason,
                ], stamp))
                flowCompleted(currentResponses)
            case "continue":
                if let edge = edgeTarget, !edge.isEmpty {
                    renderer.navigateToTarget(edge)
                } else {
                    tracker?.track(event: "onboarding_completed", properties: ContentStamp.stamped([
                        "flow_id": flowId, "paywall_id": paywallId, "completed_via": reason,
                    ], stamp))
                    flowCompleted(currentResponses)
                }
            default:
                renderer.navigateToTarget(chosen)
            }
        }

        let legacyDismissDefault = PaywallTriggerSkipResolver.legacyDismissDefault(legacyDismiss)

        // Runtime lock skip. When the backend has signalled the
        // SDK is in locked mode (per-key suspended at day 20+ or org
        // cancelled), every paywall_trigger auto-skips
        // resolver chain. Reuses the same routing so existing flow targets
        // (`on_subscribed_skip_target` → `on_success_target` → "continue")
        // keep working. Tracker fires with reason='sdk_runtime_locked' so
        // analytics can distinguish this from organic subscribed-skips.
        if AppDNA.runtimeLock != nil {
            tracker?.track(event: "onboarding_paywall_skip", properties: ContentStamp.stamped([
                "flow_id": flowId,
                "paywall_id": paywallId,
                "reason": "sdk_runtime_locked",
            ], stamp))
            routeOutcome(subscribedSkip.skipTarget, "continue", "sdk_runtime_locked")
            return
        }

        // Entitlement-aware skip gate.
        // Default `true` matches the new SDK contract: paywalls auto-skip
        // for already-subscribed users unless the author explicitly opts
        // out (upsell paywalls). Older flows that never authored the field
        // resolve to nil → defaults to true here. The check is wrapped in
        // a Task because BillingModule.hasActiveSubscription is async; if
        // the cache isn't loaded yet, falls through false → paywall
        // presents normally (acceptable defensive fallback per spec edge
        // cases).
        Task { @MainActor in
            // Pull the entitlement state into a `let` first — `&&` is an
            // autoclosure and Swift forbids `await` inside it. Short-
            // circuit at the call site preserves the same semantics
            // (skip the network/cache read when the gate is disabled).
            let isSubscribed: Bool = skipIfSubscribed
                ? await AppDNA.billing.hasActiveSubscription()
                : false
            if skipIfSubscribed && isSubscribed {
                let reason = subscribedSkip.reason ?? "user_already_subscribed"
                tracker?.track(event: "onboarding_paywall_skip", properties: ContentStamp.stamped([
                    "flow_id": flowId,
                    "paywall_id": paywallId,
                    "reason": reason,
                ], stamp))
                // Resolver chain: on_subscribed_skip_target wins,
                // falls back to on_success_target (back-compat with
                // the 1.0.61 workaround flows), then to "continue" (legacy edge).
                routeOutcome(subscribedSkip.skipTarget, "continue", reason)
                return
            }
            // 0.1s present delay preserved — matches the earlier timing
            // so existing visual cadence (host fade-out + paywall appear)
            // is unchanged for non-subscribed users.
            try? await Task.sleep(nanoseconds: 100_000_000)
            // Present on top of the onboarding host so the renderer stays
            // mounted; post-dismiss routing needs a live view to transition
            // to. Dismissing the host first used to strand the user in the
            // app after a paywall closed.
            guard let presenter = AppDNA.topViewController() else {
                flowCompleted(currentResponses)
                return
            }
            let bridge = OnboardingPaywallBridge(
                onPurchased: {
                    routeOutcome(onSuccessTarget, "continue", "paywall_purchased")
                },
                onFailed: {
                    routeOutcome(onFailTarget, "stay", "paywall_payment_failed")
                },
                onDismissedWithoutPurchase: {
                    routeOutcome(onDismissTarget, legacyDismissDefault, "paywall_dismissed")
                },
                // Back returns the user to the step that opened the paywall. That step never left the
                // screen (the paywall is presented OVER the onboarding host, and presenting it pushed no
                // history on iOS), so there is nothing to navigate: the dismiss route is simply not taken.
                onBack: {}
            )
            AppDNA.presentPaywall(id: paywallId, from: presenter, delegate: bridge)
        }
    }
}

// MARK: - Template interpolation helper

/// Interpolates `{{variable}}` patterns in onboarding text fields via shared TemplateEngine.
extension String {
    /// `key`: the field this text is, for the typed-text rule (`HostDataResolver.typedTextRule`); nil
    /// for drawn text, where only a markdown link's target takes a Google answer's typed text.
    func interpolated(key: String? = nil) -> String {
        guard self.contains("{{") else { return self }
        // An onboarding step's own text: the step's container draws the Google credit (`GoogleCredit`).
        return interpolated(key: key, context: TemplateEngine.shared.buildContext(surface: .onboarding))
    }

    /// `interpolated(key:)` against `context` — the SDK state it reads, as one value.
    func interpolated(key: String? = nil, context: TemplateContext) -> String {
        guard self.contains("{{") else { return self }
        return TemplateEngine.shared.interpolate(self, context: context, key: key)
    }
}

// MARK: - Step router

/// Step presentations. A presentation is one ARRIVAL on a step, and the only thing that
/// starts one is `currentIndex` changing (the `.onChange(of: currentIndex)` that runs
/// `handleStepAppear`). So the serial moves only when the index does.
enum OnboardingPresentation {
    static func serial(_ serial: Int, from currentIndex: Int, to targetIndex: Int) -> Int {
        targetIndex == currentIndex ? serial : serial + 1
    }

}

/// Routes to the appropriate step view based on step type.
struct OnboardingStepRouter: View {
    let step: OnboardingStep
    /// The appearance, for the Skip link's ink on this step (`UnstyledInk`).
    @SwiftUI.Environment(\.colorScheme) private var routerScheme
    /// `configOverrides[step.id]`, UN-merged. The router applies
    /// `StepConfigOverrideMerger` itself, after the raw pass (never twice, never before resolve).
    var configOverride: StepConfigOverride? = nil
    /// This presentation is still waiting on `onBeforeStepRender`.
    var hostDataPending: Bool = false
    /// The flow host's advance. Called only through `onNext(_:)`, which settles the step's location
    /// fields first.
    private let forwardNext: ([String: Any]?) -> Void
    let onSkip: () -> Void
    /**
     WHAT A TAP ON THIS STEP'S CONTENT SHOULD DO.

     🔴 The flow host owns the tap-anywhere flag and the advance; the step's content lives in
     here. The host's own gesture only ever saw taps that MISSED the content, because the
     keyboard-dismiss handler inside `ThreeZoneStepLayout` sits above everything the blocks carry
     — and a splash, the case the feature exists for, is a full-bleed image where every tap lands
     on content. So the action travels DOWN to the handler that receives the tap, rather than the
     gesture being reshaped for a fifth time outside it.
     */
    var onContentTap: () -> Void = {}
    /// Flow ID for chat webhook context
    var flowId: String = ""
    /// Current step index (0-based) for auto-binding page_indicator / progress_bar.
    var currentStepIndex: Int = 0
    /// Total steps in the flow for auto-binding page_indicator / progress_bar.
    var totalSteps: Int = 1
    /// Previously saved responses for this step (for input retention on back navigation).
    var savedResponses: [String: Any]? = nil
    /// 🔴 Accumulated responses across ALL prior steps — NOT the same thing as `savedResponses`,
    /// which is only this step's own values for input retention.
    ///
    /// Without this, every block-level `{{responses.x}}`, every `bindings` entry pointing at
    /// `responses.…`, and every block `visibility_condition` testing a PRIOR step's answer resolved
    /// against an empty map, because `ThreeZoneStepLayout.responses` took its `[:]` default. Android
    /// has passed the real map since an earlier fix (`accumulatedResponses = responses.toMap()`); iOS
    /// never got the same wiring, so this was a silent one-platform divergence.
    ///
    /// Step TITLES were unaffected and still interpolated, which is why it went unnoticed: they go
    /// through `loc()` → `TemplateEngine` → `SessionDataStore`, a different resolver with different
    /// roots than the block-level one.
    var accumulatedResponses: [String: Any] = [:]
    /// Host data for this step, addressable as `{{hook_data.…}}` and as a `bindings`
    /// target. Nil until a host returns one.
    ///
    /// The EFFECTIVE map: the `onBeforeStepRender` base with the interaction data
    /// layer applied, read from the store's LIVE values (never this router's copied `configOverride`,
    /// which only refreshes on the flow host's next body pass). Every reader uses this one map.
    var hostDataContext: [String: Any]? {
        interactionStore.effectiveHookData(stepId: step.id, fallbackBase: configOverride?.dataContext)
    }
    /// `configOverrides[step.id]` read LIVE from the store (the flow host records it
    /// there in the same turn it writes it), so a reply folded through an older router copy — a `fire`
    /// closure the environment kept — still resolves, prunes and gates against the current base.
    private var liveConfigOverride: StepConfigOverride? {
        Self.liveOverride(store: interactionStore, stepId: step.id, copied: configOverride)
    }
    /// The live base, else this copy's own `configOverride` (a router built without the flow host).
    static func liveOverride(store: HostDataInteractionStore, stepId: String, copied: StepConfigOverride?) -> StepConfigOverride? {
        store.baseOverride(stepId: stepId) ?? copied
    }
    /// The flow host's pending answer for THIS router's serial, read live. Nil for a
    /// router built without the flow host, which then uses its copied `hostDataPending`.
    var pendingProvider: (() -> Bool)? = nil
    private var livePending: Bool { Self.livePending(provider: pendingProvider, copied: hostDataPending) }
    static func livePending(provider: (() -> Bool)?, copied: Bool) -> Bool { provider?() ?? copied }
    /// Flow host delegate + analytics tracker, needed for the permission pipeline
    /// (pre-hook, `onPermissionResult`, and the five `permission_*` analytics literals).
    weak var delegate: AppDNAOnboardingDelegate?
    var eventTracker: EventTracker?
    /// The served flow's content keys (`ContentStamp`), applied to every event this step emits.
    var contentStamp: [String: Any] = [:]
    /// This router's presentation serial (the flow host's `presentationSerial`).
    let presentation: Int
    /// The flow-level owner of the interaction layer, stamps and `callSeq`.
    @ObservedObject private var interactionStore: HostDataInteractionStore
    /// THIS presentation's coordinator, looked up once in `init` (a reused router
    /// whose presentation changed is re-initialised by its parent's body and picks up the new one).
    /// `body` and every method use only this property, never `coordinator(for:)`.
    @ObservedObject private var coordinator: InteractionCoordinator

    @State private var toggleValues: [String: Bool] = [:]
    /// Async per-type OS permission requester (retained across re-renders so a
    /// pending location/notification prompt's continuation isn't dropped).
    @State private var permissionManager = PermissionManager()
    /// Drives the optional "Open Settings" affordance when a permission is denied and
    /// the step authored `show_settings_fallback_on_denied`.
    @State private var permissionSettingsAlert: PermissionSettingsAlert?
    @State private var inputValues: [String: Any]
    @State private var showValidationToast = false
    /// The step's location fields register here. Every advance goes through `onNext(_:)`, after the
    /// step's own required gate, so settling there stores the typed text of a field whose resolve is
    /// still in flight before the answers leave the step. The fields' own `onDisappear` runs too late
    /// for that.
    @State private var locationSettlement = LocationAdvanceSettlement()

    /// Every advance of this step: settles its location fields, adding the typed text of any whose
    /// resolve is still in flight to the payload, then hands the payload to the flow host.
    private func onNext(_ data: [String: Any]?) {
        forwardNext(locationSettlement.settleInto(data))
    }
    /// Per-block `field_config` overrides pushed back by the host delegate
    /// (`ElementInteractionResult.fieldConfigPatches`). Keyed by blockId → (key → value). Layered at
    /// render time on top of the resolved block; empty = zero change.
    ///
    /// Keyed by PRESENTATION first, and read / written only under this router's
    /// `presentation`: a router reused for a new presentation (a 0→1→0 inside the exit animation
    /// keeps `.id(currentIndex)`) reads an empty entry on its very first frame.
    @State private var fieldConfigOverridesByPresentation: [Int: [String: [String: Any]]] = [:]
    /// Per-block replacement options pushed back by a refresh interaction. Layered at read
    /// time like `fieldConfigOverrides`, because `ContentBlock` is immutable. Keyed by presentation.
    @State private var fieldOptionsOverridesByPresentation: [Int: [String: [InputOption]]] = [:]

    private var fieldConfigOverrides: [String: [String: Any]] { fieldConfigOverridesByPresentation[presentation] ?? [:] }
    private var fieldOptionsOverrides: [String: [InputOption]] { fieldOptionsOverridesByPresentation[presentation] ?? [:] }
    /// Memo of the step pipeline (raw pass → decode → override merge → layering).
    @State private var pipelineMemo = OnboardingStepPipelineMemo()
    /// Memo of the step's Google credit (`GoogleCreditMemo`).
    @State private var googleCreditMemo = GoogleCreditMemo()
    /// The step's `add_widget` attempts (`WidgetAddAttempt`): the how-to sheet, the detection reads and
    /// the one advance per attempt.
    @StateObject private var widgetAttempt = WidgetAddAttempt()
    /// the step's sheets: which is open, and the action its Continue refused (`StepSheetController`).
    @State private var sheetController: StepSheetController
    @State private var shownSheet: StepSheet?
    /// The CTA press the gate refused when it opened a sheet; the sheet's `next` re-runs it as that press.
    @State private var refusedPress: String?
    /// The step's live validation of text inputs through the host.
    @StateObject private var remoteValidation: RemoteValidationCoordinator
    /// The connectivity observer that re-checks a field that ended offline.
    @State private var regainedObserver: UUID?
    /// The message the validation toast shows instead of the required-field one (a field the host refused).
    @State private var validationToastMessage: String?

    init(step: OnboardingStep, configOverride: StepConfigOverride? = nil, hostDataPending: Bool = false, pendingProvider: (() -> Bool)? = nil, onNext: @escaping ([String: Any]?) -> Void, onSkip: @escaping () -> Void, onContentTap: @escaping () -> Void = {}, flowId: String = "", currentStepIndex: Int = 0, totalSteps: Int = 1, savedResponses: [String: Any]? = nil, accumulatedResponses: [String: Any] = [:], delegate: AppDNAOnboardingDelegate? = nil, eventTracker: EventTracker? = nil, contentStamp: [String: Any] = [:], presentation: Int = 0, interactionStore: HostDataInteractionStore? = nil) {
        self.step = step
        self.configOverride = configOverride
        self.hostDataPending = hostDataPending
        self.pendingProvider = pendingProvider
        self.forwardNext = onNext
        self.onSkip = onSkip
        self.onContentTap = onContentTap
        self.flowId = flowId
        self.currentStepIndex = currentStepIndex
        self.totalSteps = totalSteps
        self.savedResponses = savedResponses
        self.accumulatedResponses = accumulatedResponses
        self.delegate = delegate
        self.eventTracker = eventTracker
        self.contentStamp = contentStamp
        self.presentation = presentation
        let store = interactionStore ?? HostDataInteractionStore()
        self._interactionStore = ObservedObject(wrappedValue: store)
        // The get-or-create runs HERE, during the flow host's body; its dictionary write
        // is plain, so nothing is published during a view update.
        self._coordinator = ObservedObject(wrappedValue: store.coordinator(for: presentation, stepId: step.id))
        // Pre-populate inputValues from saved responses so child views see data immediately.
        // and seed the sheets' agreement defaults, as an on-step agreement seeds itself when drawn:
        // a sheet's answers are the step's from the moment the step appears.
        var seeded = savedResponses ?? [:]
        StepSheets.seedDefaults(step.config.sheets, into: &seeded)
        _inputValues = State(initialValue: seeded)
        _sheetController = State(initialValue: StepSheetController(
            sheets: step.config.sheets ?? [], flowId: flowId, stepId: step.id,
            effects: .init(track: { _, _ in }, present: { _ in }, rerun: { _, _ in }, skip: {})
        ))
        _remoteValidation = StateObject(wrappedValue: Self.makeRemoteValidation(
            delegate: delegate, flowId: flowId, stepId: step.id, tracker: eventTracker, contentStamp: contentStamp))
    }

    /// the controller with effects bound to THIS view value (its @State storage is shared).
    private var sheets: StepSheetController {
        let tracker = eventTracker
        let stamp = contentStamp
        sheetController.effects = .init(
            track: { name, props in tracker?.track(event: name, properties: ContentStamp.stamped(props, stamp)) },
            present: { sheet in withAnimation(.easeOut(duration: 0.26)) { shownSheet = sheet } },
            rerun: { action, value in
                // The re-run is the refused CTA's press, not the sheet button's that triggered it.
                if let id = refusedPress { OnboardingPressedButton.shared.record(id, action: "next") }
                refusedPress = nil
                handleBlockAction(action, value)
            },
            skip: { onSkip() }
        )
        return sheetController
    }

    /// what the required-field gate reads: the step's blocks and every sheet's.
    private func withSheets(_ blocks: [ContentBlock]) -> [ContentBlock] {
        StepSheets.gateBlocks(blocks, step.config.sheets)
    }

    /// the gate refused `action`: open the sheet that holds what is missing (no toast) when it opens
    /// on the gate; otherwise the toast. Returns true when a sheet opened.
    private func refusalOpensSheet(_ action: String, _ value: String?) -> Bool {
        let r = resolvedStep
        let refused = OnboardingPressedButton.shared.peek()
        let outcome = sheets.onGateRefused(action: action, value: value, stepBlocks: r.blocks) { list in
            RequiredFieldGate.evaluate(blocks: list, inputValues: inputValues, rawResolvedIds: r.rawResolvedIds).canAdvance
        }
        guard outcome == .openedSheet else { return false }
        refusedPress = refused
        return true
    }

    /// The step's live-validation coordinator, wired to the host's `onValidateInput`, the connectivity monitor and the
    /// tracker. The host is held weakly, like the router holds it.
    static func makeRemoteValidation(delegate: AppDNAOnboardingDelegate?, flowId: String, stepId: String, tracker: EventTracker?, contentStamp: [String: Any] = [:]) -> RemoteValidationCoordinator {
        weak var weakHost = delegate
        return RemoteValidationCoordinator(
            hasHost: {
                guard let host = weakHost else { return false }
                return RemoteValidationProbe.known(host) != false
            },
            startCall: { fieldId, value, timeout, complete in
                guard let host = weakHost else { complete(.notImplemented); return {} }
                let box = RemoteValidationProbe.Box()
                let task = Task { @MainActor in
                    let reply = await RemoteValidationProbe.$box.withValue(box) {
                        await RemoteValidationProbe.$timeout.withValue(timeout) {
                            await host.onValidateInput(flowId: flowId, stepId: stepId, fieldId: fieldId, value: value)
                        }
                    }
                    RemoteValidationProbe.learn(host, implements: !box.notImplemented)
                    complete(box.notImplemented ? .notImplemented : .answered(reply))
                }
                return { task.cancel() }
            },
            isOnline: { NetworkMonitor.shared.isConnected },
            track: { props in
                var p = props
                p["flow_id"] = flowId
                p["step_id"] = stepId
                tracker?.track(event: "input_validation_result", properties: ContentStamp.stamped(p, contentStamp))
            }
        ).configuredHostKnowledge {
            guard let host = weakHost else { return false }
            return RemoteValidationProbe.known(host) == true
        }
    }

    /// The step's fields under live validation, with their current values, in step order.
    private var remoteValidationEntries: [RemoteValidationCoordinator.Entry] {
        withSheets(resolvedStep.blocks).compactMap { b in
            guard let config = RemoteValidationConfig.of(b, loc: { loc($0, $1) }) else { return nil }
            let id = b.field_id ?? b.id
            return .init(id: id, value: inputValues[id] as? String ?? "", config: config)
        }
    }

    private func showToast(_ message: String? = nil) {
        validationToastMessage = message
        withAnimation { showValidationToast = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            withAnimation { showValidationToast = false }
        }
    }

    /// The live-validation half of every advancing CTA, run after the required-field gate: an invalid value blocks
    /// with its message; a check in progress makes the tap wait; no answer continues unless the field blocks.
    private func afterRemoteValidation(_ proceed: @escaping () -> Void) {
        guard !remoteValidationEntries.isEmpty else { proceed(); return }
        remoteValidation.tap(fields: { remoteValidationEntries }) { decision in
            if case .block(let message) = decision {
                OnboardingPressedButton.shared.clear()
                showToast(message)
                return
            }
            proceed()
        }
    }

    // MARK: - step pipeline

    /// The presented step after the ONE pipeline: raw host-data pass → typed decode (per-key revert)
    /// → `StepConfigOverrideMerger` → interaction layering. Every reader below — rendering, the
    /// required gate, the toast, the OTP resolver, the consent-CTA gate — reads THIS.
    private var resolvedStep: ResolvedOnboardingStep {
        pipelineMemo.resolve(OnboardingStepPipeline.Input(
            step: step,
            override: liveConfigOverride,
            pending: livePending,
            inputValues: inputValues,
            responses: accumulatedResponses,
            templateContext: TemplateEngine.shared.buildContext(surface: .onboarding),
            selected: SelectedOptionStore.shared.snapshot,
            fieldConfigOverrides: fieldConfigOverrides,
            fieldOptionsOverrides: fieldOptionsOverrides,
            // The effective map (base + interaction layer), from the store's live values.
            hookDataSource: .effective(hostDataContext)
        ))
    }

    /// The effective config every reader uses (was handed in pre-merged by the flow host).
    private var effectiveConfig: StepConfig { resolvedStep.config }

    // Localization helper for step text
    // Also interpolates {{variables}} after localization
    // …except for a raw-resolved block, where it is LOOKUP-ONLY (no re-scan).
    private func loc(_ key: String, _ fallback: String) -> String {
        OnboardingStepPipeline.loc(key, fallback, resolved: resolvedStep, context: { TemplateEngine.shared.buildContext(surface: .onboarding) })
    }

    /// Drop selections a host-data-scoped Select no longer renders.
    private func clearVanishedSelections() {
        let r = resolvedStep
        let out = OnboardingStepPipeline.clearVanishedSelections(blocks: r.blocks, rawResolvedIds: r.rawResolvedIds, inputValues: inputValues)
        guard !out.changes.isEmpty else { return }
        inputValues = out.inputValues
        OnboardingStepPipeline.applySelectionChanges(out.changes)
    }

    /// Changes whenever the rendered options of a scoped Select change.
    private var scopedSelectionSignature: String {
        let r = resolvedStep
        return OnboardingStepPipeline.allStepBlocks(r.blocks).compactMap { b -> String? in
            guard let st = OnboardingStepPipeline.resolveState(b, rawResolvedIds: r.rawResolvedIds) else { return nil }
            return "\(b.id)|\(st)|" + (b.field_options ?? []).map(\.resolvedValue).joined(separator: ",")
        }.joined(separator: ";")
    }

    // MARK: - Google credit

    /// The answers each template root reads on this step (`GoogleCredit.Answers`).
    private var googleCreditAnswers: GoogleCredit.Answers {
        GoogleCredit.Answers(
            accumulated: accumulatedResponses,
            stepInputs: inputValues,
            sessionStore: SessionDataStore.shared.onboardingResponses,
            selected: SelectedOptionStore.shared.snapshot
        )
    }

    /// Whether this step's text templates a Google answer: computed here, from the step's own source
    /// and the answers, before anything renders — so there is no child-to-parent report and no stale
    /// first frame. Memoised (`GoogleCreditMemo`): a body pass runs on every keystroke.
    private var showsGoogleCredit: Bool {
        googleCreditMemo.shows(
            step: step, override: liveConfigOverride,
            fieldConfigOverrides: fieldConfigOverrides, fieldOptionsOverrides: fieldOptionsOverrides,
            answers: googleCreditAnswers
        )
    }

    /// What the option sheets on this step need to decide their own credit. The index is built from
    /// the memo's sources when a sheet first asks, and kept until what the step draws changes.
    private var googleCreditSheetContext: GoogleCreditSheetContext {
        let memo = googleCreditMemo, step = step, override = liveConfigOverride
        let fieldConfigOverrides = fieldConfigOverrides, fieldOptionsOverrides = fieldOptionsOverrides
        // The picks are read when a sheet decides, so a pick made since the step last drew counts.
        return GoogleCreditSheetContext.live(
            index: {
                memo.sheetIndex(
                    step: step, override: override,
                    fieldConfigOverrides: fieldConfigOverrides, fieldOptionsOverrides: fieldOptionsOverrides
                )
            },
            answers: googleCreditAnswers
        )
    }

    /// Where the step's Google attribution sits: the colour the flow host actually draws behind it.
    private var googleAttributionBackdrop: GoogleMapsAttribution.Backdrop {
        GoogleMapsAttribution.backdrop(ofStep: effectiveConfig, type: step.type)
    }

    var body: some View {
        // ONE container for both branches, always present, so the credit appearing never changes the
        // content's identity (a field's state would be rebuilt if it did).
        VStack(spacing: 0) {
            Group {
                if let blocks = effectiveConfig.content_blocks, !blocks.isEmpty {
                    blockBasedStepView(blocks: blocks)
                        // The step's interaction channel for `refresh_step` buttons at
                        // any depth (three zones, lifted maps, containers, carousel pages). Rebuilt on
                        // every change of the coordinator's published state.
                        .environment(\.appdnaStepInteraction, StepInteraction.make(
                            presentation: presentation, coordinator: coordinator,
                            pending: livePending, fire: handleInteract
                        ))
                        .environment(\.locationAdvanceSettlement, locationSettlement)
                        // The step's `add_widget` channel, for buttons at any depth. Nil
                        // everywhere else (Screens, every sheet), where the button simply advances.
                        .environment(\.appdnaWidgetAction, WidgetActionChannel { block in tapAddWidget(block) })
                        .environment(\.appdnaRemoteValidation, RemoteValidationEnv(
                            coordinator: remoteValidation, fields: remoteValidation.fields,
                            ctaWaiting: remoteValidation.ctaWaiting, drawsProgress: remoteValidation.hostKnownToAnswer()
                        ))
                } else {
                    legacyStepView
                }
            }
            // Google's attribution, in the step's own container, when its text shows a Google
            // answer's content.
            if showsGoogleCredit {
                GoogleMapsTextAttribution(backdrop: googleAttributionBackdrop)
                    .padding(.top, 4)
                    .padding(.bottom, 8)
            }
        }
        .environment(\.googleAttributionBackdrop, googleAttributionBackdrop)
        // Legacy step views use `.primary` / `.secondary` and system controls: they resolve against the step's surface.
        .environment(\.colorScheme, GoogleMapsAttribution.surfaceScheme(on: googleAttributionBackdrop, darkAppearance: routerScheme == .dark))
        .environment(\.appdnaDeviceColorScheme, routerScheme)
        .environment(\.googleCreditSheetContext, googleCreditSheetContext)
        // The step's container credits Google, so its blocks draw a Google answer's content.
        .environment(\.appdnaTemplateSurface, .onboarding)
        // Background is rendered at the OnboardingFlowHost level (full-screen behind nav bar)
        // Keyboard dismiss handled by ScrollView .scrollDismissesKeyboard in ThreeZoneStepLayout
        // Intercept links to open in-app instead of Safari
        .environment(\.openURL, OpenURLAction { url in
            InAppBrowser.present(url: url, source: "onboarding")
            return .handled
        })
        // inputValues pre-populated from savedResponses in init()
        // the open sheet, in the step's own hierarchy (the step stays drawn under its scrim).
        .overlay {
            if let sheet = shownSheet {
                StepSheetOverlayView(
                    sheet: sheet,
                    stepBackgroundHex: effectiveConfig.background?.type == "color" ? effectiveConfig.background?.color : nil,
                    gateBlocks: withSheets(resolvedStep.blocks),
                    toggleValues: $toggleValues,
                    inputValues: $inputValues,
                    loc: { loc($0, $1) },
                    responses: accumulatedResponses,
                    hookData: hostDataContext,
                    stepId: step.id,
                    onAction: { action, value in
                        if sheets.onSheetAction(action, value: value) == .passToStep { handleBlockAction(action, value) }
                    },
                    onDismiss: { via in sheets.onDismissGesture(via: via) }
                )
                .id(sheet.id)
                // The sheet sits outside the step's own `openURL` (this overlay wraps it), so a link in the sheet
                // opens in-app as one on the step does, not in Safari.
                .environment(\.openURL, OpenURLAction { url in
                    InAppBrowser.present(url: url, source: "onboarding")
                    return .handled
                })
            }
        }
        // Validation toast overlay
        .overlay(alignment: .bottom) {
            if showValidationToast {
                let r = resolvedStep
                let blocks = withSheets(r.blocks)
                let verdict = RequiredFieldGate.evaluate(blocks: blocks, inputValues: inputValues, rawResolvedIds: r.rawResolvedIds)
                let missingBlock = blocks.first(where: { b in
                    guard b.field_required == true else { return false }
                    if OnboardingStepPipeline.resolveState(b, rawResolvedIds: r.rawResolvedIds) == "empty_in_scope" { return false }
                    let fieldId = b.field_id ?? b.id
                    let v = inputValues[fieldId]
                    return v == nil || (v as? String)?.isEmpty == true
                })
                // While host data is pending the answer is "Loading…", not "fill this in". A field the host refused
                // says why instead.
                Text(validationToastMessage ?? (verdict.blockedByPending ? "Loading…" : "Please fill in \(missingBlock?.field_label ?? "required fields")"))
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(Color.black.opacity(0.8))
                    .cornerRadius(12)
                    .padding(.bottom, 100)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        // The `add_widget` how-to, over the step. Done ends the attempt (and advances); Close and a
        // swipe return to the step. While Done's detection read is in flight the swipe is off.
        .sheet(item: $widgetAttempt.sheet, onDismiss: { widgetAttempt.sheetDidDismiss() }) { howto in
            BlockSheetView(
                blocks: howto.blocks,
                loc: { loc($0, $1) },
                onDone: { widgetAttempt.doneTapped() },
                onClose: { widgetAttempt.closeTapped() },
                showsGoogleCredit: { _ in howtoShowsGoogleCredit(howto.blocks) }
            )
            .interactiveDismissDisabled(widgetAttempt.phase == .checking)
        }
        // Back from the Home Screen with the how-to open: look for the new widget.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            widgetAttempt.appDidBecomeActive()
        }
        // The step went away mid-attempt: no status, no event.
        .onDisappear {
            widgetAttempt.discard()
            remoteValidation.presentationEnded()
            if let id = regainedObserver { NetworkMonitor.shared.removeRegainedObserver(id); regainedObserver = nil }
        }
        .onAppear {
            remoteValidation.presentationBegan()
            // A field that ended offline checks again, once, when the connection returns.
            guard regainedObserver == nil else { return }
            regainedObserver = remoteValidation.watchConnectivity(NetworkMonitor.shared)
        }
        .entryAnimation(effectiveConfig.animation?.entry_animation, durationMs: effectiveConfig.animation?.entry_duration_ms)
        // A scoped Select whose rendered options no longer contain the selection
        // drops it (inputValues, the view's state, SelectedOptionStore).
        .onAppear { clearVanishedSelections() }
        .onChange(of: scopedSelectionSignature) { _ in clearVanishedSelections() }
        // Settings fallback for a denied permission (opt-in via `show_settings_fallback_on_denied`).
        .alert(
            "Permission needed",
            isPresented: Binding(
                get: { permissionSettingsAlert != nil },
                set: { if !$0 { permissionSettingsAlert = nil } }
            ),
            presenting: permissionSettingsAlert
        ) { alert in
            Button(alert.label) {
                permissionManager.openSettings()
                permissionSettingsAlert = nil
                advancePermissionStep(type: alert.type)
            }
            Button("Continue", role: .cancel) {
                permissionSettingsAlert = nil
                advancePermissionStep(type: alert.type)
            }
        } message: { _ in
            Text("You can enable this in Settings.")
        }
    }

    // MARK: - Block-based step view

    @ViewBuilder
    private func blockBasedStepView(blocks: [ContentBlock]) -> some View {
        let variant = effectiveConfig.layout_variant ?? "no_image"

        /*
         The two map placements that are NOT blocks in the column.

         A `fullscreen` map is the step's BACKGROUND, and a `top`/`bottom` anchored map is pinned to
         a step edge with the content flowing past it. Neither can be rendered from inside the
         three-zone layout, which lays its children out in a scrolling stack — so they are lifted out
         here and the zones render what is left.

         🔴 Lifted, not COPIED. The filter below removes them, or a fullscreen map would be drawn
         twice: once behind the content and once as an 844pt block inside it.

         Only the FIRST of each is honoured. Two backgrounds is not a thing an author can mean, and
         silently stacking them is how you get a map nobody can explain. Mirrors the Android hoist in
         `BlockBasedStepView`.
         */
        let backdropMap = blocks.first { $0.type == .map && mapPlacementOf($0) == .backdrop }
        let topMap = blocks.first { $0.type == .map && mapPlacementOf($0) == .anchorTop }
        let bottomMap = blocks.first { $0.type == .map && mapPlacementOf($0) == .anchorBottom }
        let hoisted = [backdropMap?.id, topMap?.id, bottomMap?.id].compactMap { $0 }
        let blocks = hoisted.isEmpty ? blocks : blocks.filter { !hoisted.contains($0.id) }

        stepMapFrame(backdrop: backdropMap, top: topMap, bottom: bottomMap) {
            switch variant {
            case "image_fullscreen":
                // image_fullscreen: background image is rendered in parent ZStack via step.background.
                // The layout_variant image_url is a legacy field — skip it here to avoid double-rendering.
                // Just use the three-zone layout which fills the parent ZStack.
                threeZoneLayout(blocks: blocks)

            case "image_split":
                // 40/60 image-to-content split
                GeometryReader { geometry in
                    HStack(spacing: 0) {
                        if let url = effectiveConfig.image_url {
                            BundledAsyncPhaseImage(url: URL(string: url)) { phase in
                                if case .success(let image) = phase {
                                    image.resizable().aspectRatio(contentMode: .fill)
                                }
                            }
                            .frame(width: geometry.size.width * 0.4)
                            .clipped()
                        }
                        threeZoneLayout(blocks: blocks)
                            .frame(width: geometry.size.width * 0.6)
                    }
                }

            case "image_bottom", "image_top":
                // image_top/image_bottom: background images rendered by parent ZStack.
                // layout_variant image_url is legacy — background.image_url is the source of truth.
                threeZoneLayout(blocks: blocks)

            default: // no_image
                threeZoneLayout(blocks: blocks)
            }
        }
    }

    // MARK: - Three-zone layout helper

    /**
     The step, with its map placements around it.

     🔴 THE CONTENT SLOT IS `maxHeight: .infinity`, AND THAT IS THE WHOLE POINT.

     Says a fullscreen or anchored map must not break scrolling. A map that ate the
     available height and left the content unbounded would do exactly that — and an earlier map defect
     only LOOKED like it had broken scrolling, so the real version is not a subtle bug to ship on top
     of it. The content keeps the whole remaining height; the anchored strips take their own.

     With no placements at all this is the identity function — no ZStack, no VStack, no layout change
     on the overwhelming majority of steps that have no map.
     */
    @ViewBuilder
    private func stepMapFrame<Content: View>(
        backdrop: ContentBlock?,
        top: ContentBlock?,
        bottom: ContentBlock?,
        @ViewBuilder content: () -> Content
    ) -> some View {
        if backdrop == nil, top == nil, bottom == nil {
            content()
        } else {
            ZStack {
                if let backdrop {
                    mapPlacementView(backdrop, .backdrop)
                }
                VStack(spacing: 0) {
                    if let top {
                        mapPlacementView(top, .anchorTop)
                    }
                    content()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if let bottom {
                        mapPlacementView(bottom, .anchorBottom)
                    }
                }
            }
        }
    }

    /// One map block, rendered through the SAME renderer the column uses — placement is the only
    /// difference. A second copy of the map's 70 lines is exactly the drift the parity gates exist
    /// to catch, so there isn't one.
    private func mapPlacementView(_ block: ContentBlock, _ placement: MapPlacement) -> some View {
        let r = resolvedStep
        return ContentBlockRendererView(
            blocks: [block],
            onAction: handleBlockAction,
            toggleValues: $toggleValues,
            loc: loc,
            responses: accumulatedResponses,
            hookData: hostDataContext,
            inputValues: $inputValues,
            stepId: step.id,
            currentStepIndex: currentStepIndex,
            totalSteps: totalSteps,
            onInteract: handleInteract,
            // Interaction options / patches are already layered into the ONE list.
            mapPlacement: placement,
            rawResolvedIds: r.rawResolvedIds,
            gateBlocks: withSheets(r.blocks)
        )
    }

    @ViewBuilder
    private func threeZoneLayout(blocks: [ContentBlock]) -> some View {
        let r = resolvedStep
        ThreeZoneStepLayout(
            // each input's `field_style.dark` for the device appearance (the same array when none has one).
            blocks: FormFieldBlockStyle.resolvedForAppearance(blocks, dark: routerScheme == .dark),
            onAction: handleBlockAction,
            toggleValues: $toggleValues,
            loc: loc,
            // Both of these defaulted to empty/nil here, which made every `{{responses.x}}` and
            // every `{{hook_data.x}}` below this point resolve to nothing.
            responses: accumulatedResponses,
            hookData: hostDataContext,
            inputValues: $inputValues,
            // So a condition naming a field on THIS step reacts while the step is open.
            stepId: step.id,
            currentStepIndex: currentStepIndex,
            totalSteps: totalSteps,
            onInteract: handleInteract,
            // The step's tap-anywhere advance, handed to the handler that actually
            // RECEIVES a tap on content. Same guard as the renderer's own gesture, so a tap that
            // reaches both still advances once: `advanceOrComplete()` moves the index and the
            // guard re-reads the NEW step's flag.
            onContentTap: onContentTap,
            // Interaction options / patches are already layered into the ONE list
            // (`resolvedStep`), so nothing is layered again at draw time.
            rawResolvedIds: r.rawResolvedIds,
            gateBlocks: withSheets(r.blocks),
            // a floating bottom zone and its fade (`StepPresentation.bottomZone`).
            bottomZoneFloats: StepPresentation.bottomZone(step: step).floats,
            bottomZoneFade: StepPresentation.bottomZone(step: step).fade,
            centerZoneFill: step.center_zone_fill == true
        )
    }

    // MARK: - Legacy step view (backward compat)

    @ViewBuilder
    private var legacyStepView: some View {
        VStack {
            legacyStepContent()

            if step.config.skip_enabled == true {
                Button("Skip") { onSkip() }
                    .font(.subheadline)
                    .foregroundColor(GoogleMapsAttribution.needsLightInk(on: googleAttributionBackdrop, darkAppearance: routerScheme == .dark)
                        ? UnstyledInk.darkChrome : UnstyledInk.lightChrome)
                    .padding(.bottom, 16)
            }
        }
    }

    /// The legacy step body, each type built in its own frame (`erasedInOwnFrame`): as one `@ViewBuilder` switch holding
    /// every arm's view and its copy of `effectiveConfig` its Debug (-Onone) frame was ~72 KB. A step's type is fixed, so
    /// `AnyView` gives it the same identity the branch did.
    private func legacyStepContent() -> AnyView {
        switch step.type {
        case .welcome:
            return erasedInOwnFrame { WelcomeStepView(config: effectiveConfig, onNext: { onNext(nil) }) }
        case .question:
            return erasedInOwnFrame { QuestionStepView(config: effectiveConfig, onNext: onNext, savedResponses: savedResponses) }
        case .value_prop:
            return erasedInOwnFrame { ValuePropStepView(config: effectiveConfig, onNext: { onNext(nil) }) }
        case .custom, .splash:
            // The LEGACY path, taken only by a step with no `content_blocks` at all.
            // A splash always carries content (that is what it is), so this branch is reached
            // only by a malformed one — and a bare "continue" view is the right answer for it,
            // exactly as it is for a custom step.
            return erasedInOwnFrame { CustomStepView(config: effectiveConfig, onNext: { onNext(nil) }) }
        case .form:
            return erasedInOwnFrame { FormStepView(config: effectiveConfig, onNext: onNext, apiClient: AppDNA.geocodeClient, savedValues: savedResponses) }
        case .interactive_chat:
            return erasedInOwnFrame { ChatStepView(step: step, flowId: flowId, contentStamp: contentStamp, onNext: { data in onNext(data) }, onSkip: onSkip, savedTranscript: savedResponses) }
        }
    }

    // MARK: - Block action handler

    /// Check if all required input blocks have values.
    /// Delegates to the pure `RequiredFieldGate` so the walk is unit-testable and the
    /// interaction-driven advance path can't bypass required-field validation.
    private var canAdvance: Bool {
        let r = resolvedStep
        return RequiredFieldGate.evaluate(blocks: withSheets(r.blocks), inputValues: inputValues, rawResolvedIds: r.rawResolvedIds).canAdvance
    }

    // MARK: - Add widget

    /// An `add_widget` button on this step was tapped. The attempt is handed this presentation and
    /// the step's own gate, toast, tracker and advance, then decides (`WidgetAddAttempt`).
    private func tapAddWidget(_ block: ContentBlock) {
        let tracker = eventTracker
        let stamp = contentStamp
        widgetAttempt.configure(presentation: presentation, hooks: WidgetAddAttempt.StepHooks(
            flowId: flowId,
            stepId: step.id,
            // The SAME gate the advance runs, after the same prune — so a refused tap starts nothing.
            // Live validation too: the attempt cannot wait, so a check in progress refuses the tap with
            // "Checking…" (the check is started at once) and the user taps again on its answer.
            gate: {
                clearVanishedSelections()
                guard canAdvance else { validationToastMessage = nil; return false }
                switch remoteValidation.decideNow(remoteValidationEntries) {
                case .allow: return true
                case .wait: validationToastMessage = "Checking…"; return false
                case .block(let message): validationToastMessage = message; return false
                }
            },
            onGateRefused: {
                OnboardingPressedButton.shared.clear()
                withAnimation { showValidationToast = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                    withAnimation { showValidationToast = false }
                }
            },
            track: { name, props in tracker?.track(event: name, properties: ContentStamp.stamped(props, stamp)) },
            // One advance per attempt, through the ordinary advance: `widget_status` is merged last,
            // so `next_step_rules` branch on it like any other answer.
            advance: { status in advanceCollectingStepData(extra: [WidgetStatus.answerKey: status.rawValue]) }
        ))
        widgetAttempt.tap(block)
    }

    /// Whether the how-to's own text shows a Google answer's content (the sheet then credits Google).
    private func howtoShowsGoogleCredit(_ blocks: [ContentBlock]) -> Bool {
        guard let encoded = GoogleCredit.encodeToJSON(blocks) else { return false }
        return GoogleCredit.shows(sources: [encoded], answers: googleCreditAnswers)
    }

    // MARK: - Element interaction

    /// Closure threaded down the block tree; an interactive element calls this with its
    /// `(blockId, action, value)`. The call goes through THIS presentation's
    /// `InteractionCoordinator` (presentation check at start and at arrival, a presentation-scoped
    /// in-flight lock, generation tokens, the 8 s refresh deadline), and the host is told the
    /// coordinator's OWN step id. Any `advance` funnels through `handleBlockAction("next")` (the ONLY
    /// entry that runs `canAdvance`).
    private func handleInteract(_ blockId: String, _ action: String, _ value: String?) {
        let host = delegate
        let flowId = flowId
        let stepId = coordinator.stepId
        // The TAP-TIME snapshot is only what the host is SENT. It is never written back (C4.1).
        let snapshot = inputValues
        coordinator.start(
            blockId: blockId,
            action: action,
            value: value,
            pending: livePending,
            hasDelegate: host != nil,
            call: {
                await host?.onElementInteraction(
                    flowId: flowId, stepId: stepId, blockId: blockId,
                    action: action, value: value, inputValues: snapshot
                )
            },
            onReply: { result, seq in
                applyInteractionReply(result, seq: seq, snapshot: snapshot)
            }
        )
    }

    /// The four outputs of one reply touch disjoint state and are written TOGETHER,
    /// in this one main-thread turn; then exactly one re-resolve (`resolvedStep` reads the state just
    /// written, the layer included), the prune, and — if asked — the gated advance.
    private func applyInteractionReply(_ result: ElementInteractionResult, seq: Int, snapshot: [String: Any]) {
        InteractionReplyFold.apply(
            result, seq: seq, snapshot: snapshot, stepId: step.id, presentation: presentation,
            store: interactionStore,
            current: .init(inputValues: inputValues,
                           fieldConfigOverridesByPresentation: fieldConfigOverridesByPresentation,
                           fieldOptionsOverridesByPresentation: fieldOptionsOverridesByPresentation),
            commit: { w in
                inputValues = w.inputValues
                fieldConfigOverridesByPresentation = w.fieldConfigOverridesByPresentation
                fieldOptionsOverridesByPresentation = w.fieldOptionsOverridesByPresentation
            },
            // `resolvedStep` re-resolves synchronously from the state just written (live store base
            // and layer included); the prune must run before the gate judges a vanished value —
            // `.onChange(of: scopedSelectionSignature)` only fires after the next body pass.
            resolveAndPrune: { clearVanishedSelections() },
            advance: { handleBlockAction("next", nil) }
        )
    }

    /// The advance every CTA shares: gate on required fields, collect the step's answers, hand them
    /// up. `extra` is merged last so a flag CTA cannot be silently overwritten by a form field.
    ///
    /// Extracted so `next` and `flag` cannot drift. They did drift in an earlier draft of this: the
    /// flag path skipped `canAdvance`, which let a CTA advance past an unanswered required field
    /// purely because it also set a flag.
    private func advanceCollectingStepData(extra: [String: Any] = [:], gated: (action: String, value: String?)? = ("next", nil)) {
        // Every CTA gates on the pruned selection, not one the step no longer renders.
        // Idempotent, and never touches a pending / Option-Set / out-of-scope block.
        clearVanishedSelections()
        guard canAdvance else {
            // what is missing is in a sheet that opens on the gate: open it instead of the toast, and
            // its `next` re-runs this action. Never while host data is pending (the toast says "Loading…").
            let pendingVerdict = RequiredFieldGate.evaluate(blocks: withSheets(resolvedStep.blocks), inputValues: inputValues, rawResolvedIds: resolvedStep.rawResolvedIds)
            if let gated, !pendingVerdict.blockedByPending, refusalOpensSheet(gated.action, gated.value) {
                OnboardingPressedButton.shared.clear()
                return
            }
            // The press did not advance, so a later advance must not route on it.
            OnboardingPressedButton.shared.clear()
            showToast()
            return
        }
        afterRemoteValidation {
            // A tap that waited for a check re-runs the required gate: the answers may have changed meanwhile.
            clearVanishedSelections()
            guard canAdvance else {
                OnboardingPressedButton.shared.clear()
                showToast()
                return
            }
            // The assembly itself lives in `StepAdvancePayload` so a unit test can reach the
            // SAME code the device runs. The fixture runner used to keep its own copy, which is why the
            // iOS suite passed 1542/0 with this merge deleted.
            onNext(StepAdvancePayload.build(inputValues: inputValues, toggleValues: toggleValues, extra: extra))
        }
    }

    private func handleBlockAction(_ action: String, _ actionValue: String?) {
        switch action {
        // a sheet inside the step: `open_sheet` opens one (no gate, no advance); `close_sheet` closes it.
        case StepSheets.openAction:
            sheets.open(actionValue, via: "button")
        case StepSheets.closeAction:
            _ = sheets.onSheetAction(action, value: actionValue)
        case "next":
            // A permission step whose ONLY CTA is authored as plain `action:"next"` still runs the
            // permission pipeline rather than silently advancing. When the step also offers an
            // explicit `permission` CTA, `next` is its decline ("Maybe later") and advances without
            // prompting. The rule is the pure `permissionTypeForNext` seam, which the shared
            // fixtures drive; non-permission steps return nil and fall through unchanged.
            if let nextPermissionType = permissionTypeForNext(
                configType: effectiveConfig.permission_type,
                layoutType: effectiveConfig.layout?["permission_type"]?.value as? String,
                blocks: effectiveConfig.content_blocks
            ) {
                runPermissionPipeline(nextPermissionType)
                return
            }
            advanceCollectingStepData()
        case OnboardingCTAFlag.actionName:
            // A CTA that RECORDS A CHOICE and continues.
            //
            // The case it exists for: a summary step offers an upsell ("book a workshop", "go
            // premium"). Routing to that destination DURING onboarding tears the user out of a flow
            // they are halfway through, and every host that tried it ended up rebuilding the flow
            // state by hand on the way back. So the CTA writes one key and advances exactly like
            // `next` — same required-field gate, same step data, same next-step rules. Where the
            // user goes is the host's decision, made once, at `onOnboardingCompleted`.
            //
            // Deliberately NOT a branch: a flag must not change which step comes next. An author who
            // wants the flow itself to fork already has `next_step_rules`, which can read the very
            // key this writes.
            guard let flag = OnboardingCTAFlag.parse(actionValue) else {
                // An author selected "Flag & continue" and left the key blank. Advancing without
                // recording anything is the honest behaviour — silently doing nothing at all would
                // look like a dead button.
                //
                // A LOG, not `reportInitDegraded`: this fires on every tap, and the degraded-init
                // delegate is for "a subsystem will not work", not for an authoring slip. Android
                // logs the same line at the same point.
                Log.warning(
                    "A CTA is configured to set a flag but has no flag key; " +
                    "it will advance without recording one."
                )
                advanceCollectingStepData(gated: (action, actionValue))
                return
            }
            advanceCollectingStepData(extra: [flag.key: flag.value], gated: (action, actionValue))
        case "skip":
            onSkip()
        case SignInRequest.actionName:
            // "I already have an account". Handed up at once, ungated, nothing collected: the flow host
            // asks the app (`onSignInRequested`) and closes the flow, opens the named in-flow sign-in step, or
            // ends the flow as a dismiss.
            onNext(SignInRequest.submission(actionValue: actionValue, blockId: OnboardingPressedButton.shared.peek()))
        case "link":
            if let urlString = actionValue, let url = URL(string: urlString) {
                DispatchQueue.main.async {
                    InAppBrowser.present(url: url, source: "onboarding")
                }
            }
            // Don't advance — user will return from in-app browser
        case "rate_app":
            /*
             A button that takes the user to the App Store to leave a review.

             🔴 It opens the REVIEW PAGE; it does not ask StoreKit for the in-place sheet. Apple's
             rule is explicit — don't call the review prompt in response to a user action — and a
             tap is exactly that. The sheet is asked for when a step APPEARS
             (`step.request_store_review`), which is a moment in a flow rather than a request.

             `action_value` carries the numeric App Store ID, which the SDK cannot derive from the
             bundle. No auto-advance, for the same reason `link` does not: the user leaves the app.
             */
            ReviewPromptManager.shared.openStoreListing(appStoreId: actionValue)
        case ShareAction.actionName:
            // `share` is presented at the tap site (`ContentBlockRendererView.buttonBlock`),
            // which has the block's `share_text` / `share_url`; a button tap never forwards it here.
            // This arm exists so that anything else emitting "share" can never reach `default`,
            // which ADVANCES. A share never advances, calls no host hook and tracks no event.
            break
        case PendingCompletionRoute.actionName:
            // Record the destination and advance exactly like `next` — same required-field gate,
            // same step data, same next-step rules. `OnboardingCompletion` opens it once the flow
            // is finished.
            //
            // Advancing is the whole point: this exists for a cross-sell the user meets BEFORE the
            // end ("book a workshop"), and opening it on tap would abandon the rest of the flow.
            // `link` already covers "open it now" for a terms or privacy URL.
            if actionValue?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true {
                // An author chose "Open link after onboarding" and left the URL blank. Advancing is
                // the honest behaviour — a button that does nothing at all reads as broken. A LOG,
                // not `reportInitDegraded`: this is an authoring slip, not a dead subsystem, and it
                // fires on every tap. Android logs the same line at the same point.
                Log.warning(
                    "A CTA is configured to open a link after onboarding but has no URL; " +
                    "it will advance without recording a destination."
                )
            } else {
                PendingCompletionRoute.shared.record(actionValue)
            }
            advanceCollectingStepData(gated: (action, actionValue))
        case "social_login":
            // Social login: pass provider info via onNext but mark as social_login.
            // The flow host's handleStepCompleted will fire onBeforeStepAdvance hook.
            // The delegate handles auth and returns:
            //   - .proceedWithData to advance with auth data
            //   - .block("Signing in...") to stay on step while auth happens
            //   - .proceed to advance immediately
            // The data includes "action": "social_login" so the flow host knows not to
            // auto-advance if no delegate is set.
            // The email provider is not a redirect: it sends the typed values, so its legacy `social_login` is held
            // exactly as the `email_login` of the same press is (which shows the toast).
            if actionValue == "email", !authGatePasses("email_login") { return }
            onNext(SocialLoginStepData.build(provider: actionValue, inputValues: inputValues))
        case permissionActionName:
            // Resolve the type (config → layout → the BUTTON'S OWN value, which
            // this used to ignore), tell the host the permission CTA was acted on (every other CTA
            // does; this one never did), and only then decide.
            //   • supported type  → the real OS pipeline owns the advance (it must wait for the OS).
            //   • unsupported/blank → `emitPermissionAction` has already emitted, and that emission IS
            //     the advance, so a typo'd permission can never dead-end the flow on an inert button.
            let permissionDecision = emitPermissionAction(
                configType: effectiveConfig.permission_type,
                layoutType: effectiveConfig.layout?["permission_type"]?.value as? String,
                actionValue: actionValue,
                toggleValues: toggleValues,
                inputValues: inputValues,
                onNext: { onNext($0) }
            )
            if case .runPipeline(let permissionType) = permissionDecision {
                runPermissionPipeline(permissionType)
            }

        // MARK: Auth actions (entry)
        case "login", "register", "reset_password", "magic_link",
             "verify_email", "resend_verification", "enable_biometric",
             "email_login":
            emitAuthAction(action, actionValue: actionValue)
        case "request_otp", "verify_otp":
            emitAuthAction(action, actionValue: actionValue, includeChannel: true)

        // MARK: Account lifecycle
        case "logout", "change_password", "set_new_password",
             "delete_account", "update_profile":
            emitAuthAction(action, actionValue: actionValue)

        /*
         `continue` is an authored SYNONYM of `next`, and it used to fall to the default
         below and throw the step's answers away. A location-picker flow authored its CTA exactly this
         way, and a selected location was lost every time.
         */
        case "continue":
            advanceCollectingStepData()

        default:
            /*
             🔴 COLLECT, DO NOT DISCARD. This was `onNext(nil)`, which advanced the step and threw
             away everything the user had entered on it — because the SDK did not recognise the
             BUTTON's action name. The answers belong to the step, not to the button: there is no
             action for which losing them is the right behaviour, and advancing with the data is
             otherwise identical.

             This is the larger half of the fix. A new action the console ships
             before an SDK release supports it, an action one platform has and the other does not,
             or a plain typo all took this branch, and the cost was the user's answers — silently.
             A silent loss is the worst kind, so it says so now.
             */
            Log.warning("Onboarding: unrecognised block action \"\(action)\" — advancing and "
                + "keeping the step's answers")
            advanceCollectingStepData()
        }
    }

    /// Strict-typed auth/account action emitter. Validates required fields,
    /// then emits `{action, [channel?], [recipient?], ...inputValues}` so the
    /// host can route via `onBeforeStepAdvance`. Stays on the step (no auto-
    /// advance) so the host can show a "Signing in..." spinner via `.block(...)`.
    ///
    /// Merge order: inputValues are placed first so the SDK-controlled keys
    /// (`action`, `channel`, `recipient`) always win. A field id collision
    /// (e.g. customer named an input "action") cannot mask the button identity.
    /// `channel` is omitted entirely when nil rather than wrapped as `Any`,
    /// since wrapping `Optional.none` breaks JSONSerialization downstream.
    private func emitAuthAction(_ action: String, actionValue: String?, includeChannel: Bool = false) {
        // "Forgot password?" that opens a forgot-password step: handed up at once, ungated (the flow
        // host checks the step exists, else treats it as an in-place reset).
        if action == "reset_password", let target = ForgotPasswordStep.target(actionValue: actionValue) {
            onNext(["action": action, ForgotPasswordStep.key: target])
            return
        }
        // Required-field validation runs first — same gate as `next` — then live validation: a sign-up button
        // cannot send a value the host refused. A reset ignores the step's secret fields: resetting
        // a password must not require typing one.
        guard authGatePasses(action) else {
            // as for `next`: a missing answer in a sheet that opens on the gate opens it.
            if refusalOpensSheet(action, actionValue) { return }
            OnboardingPressedButton.shared.clear()
            showToast()
            return
        }
        afterRemoteValidation { emitAuthActionValidated(action, actionValue: actionValue, includeChannel: includeChannel) }
    }

    private func authGatePasses(_ action: String) -> Bool {
        guard action == "reset_password" else { return canAdvance }
        let r = resolvedStep
        return RequiredFieldGate.evaluate(
            blocks: AuthSecretRedactor.withoutSecretBlocks(withSheets(r.blocks)),
            inputValues: inputValues, rawResolvedIds: r.rawResolvedIds
        ).canAdvance
    }

    private func emitAuthActionValidated(_ action: String, actionValue: String?, includeChannel: Bool) {
        guard authGatePasses(action) else { OnboardingPressedButton.shared.clear(); showToast(); return }
        var data: [String: Any] = [:]
        for (key, value) in inputValues {
            data[key] = value
        }
        data["action"] = action
        if includeChannel {
            let resolved = resolveOtpChannel(actionValue: actionValue)
            if let channel = resolved.channel {
                data["channel"] = channel
            }
            if let recipient = resolved.recipient {
                data["recipient"] = recipient
            }
        }
        onNext(data)
    }

    /// Resolve the OTP delivery channel for `request_otp` / `verify_otp`.
    /// Thin wrapper around the pure `OtpChannelResolver.resolve` so the view
    /// can pass its own state in and the resolver stays unit-testable.
    private func resolveOtpChannel(actionValue: String?) -> (channel: String?, recipient: String?) {
        OtpChannelResolver.resolve(
            actionValue: actionValue,
            blocks: effectiveConfig.content_blocks ?? [],
            inputValues: inputValues,
        )
    }

    // MARK: - Permission pipeline

    /// Analytics props attached to every `permission_*` literal.
    private func permissionProps(_ type: String) -> [String: Any] {
        ContentStamp.stamped(["permission_type": type, "flow_id": flowId, "step_id": step.id], contentStamp)
    }

    /// Store the resolved value under `permission_{type}` (routable by `next_step_rules`) and
    /// fire the observe-only delegate callback. Does NOT advance — callers advance explicitly.
    private func storePermissionResult(_ type: String, granted: Bool) {
        inputValues["permission_" + type] = granted ? "granted" : "denied"
        delegate?.onPermissionResult(flowId: flowId, stepId: step.id, permissionType: type, granted: granted)
    }

    /// Advance via the same collect-and-`onNext` path the step's primary CTA uses, so the freshly
    /// stored `permission_{type}` value rides along in the step response.
    ///
    /// Build the payload via `permissionActionPayload` so it carries `action` +
    /// `action_value` (the button identity), matching Android's runPipeline path AND iOS's own
    /// safeFallbackAdvance path (and the contract in PermissionAction.swift). Previously this path
    /// omitted those keys, so a permission step that actually prompted advanced with a different
    /// `selection_data` shape than Android and than the same step's fallback path.
    private func advancePermissionStep(type: String) {
        let data = permissionActionPayload(type: type, toggleValues: toggleValues, inputValues: inputValues)
        onNext(data.isEmpty ? nil : data)
    }

    private func presentSettingsFallback(type: String, label: String) {
        permissionSettingsAlert = PermissionSettingsAlert(type: type, label: label)
    }

    /// The full async permission pipeline for a `permission` CTA. Reads `layout.permission_type`,
    /// runs the optional host pre-hook, status check, native OS request, analytics + delegate
    /// callbacks, stores the result, and advances. Never crashes on a missing usage-description key
    /// (`PermissionManager.status` returns `.unavailable` → we emit + advance without calling the OS).
    private func runPermissionPipeline(_ type: String) {
        let mgr = permissionManager
        Task {
            // 1. Optional host pre-hook — host may resolve without prompting.
            if let handling = await delegate?.onPermissionRequest(type) {
                switch handling {
                case .handledByHost(let granted):
                    await MainActor.run {
                        if granted {
                            eventTracker?.track(event: "permission_granted", properties: permissionProps(type))
                        } else {
                            eventTracker?.track(event: "permission_denied", properties: permissionProps(type))
                        }
                        storePermissionResult(type, granted: granted)
                        advancePermissionStep(type: type)
                    }
                    return
                case .proceed:
                    break
                }
            }

            // 2. Status check (async where the OS requires it).
            let status = await mgr.status(type)
            switch status {
            case .granted:
                await MainActor.run {
                    eventTracker?.track(event: "permission_already_granted", properties: permissionProps(type))
                    storePermissionResult(type, granted: true)
                    advancePermissionStep(type: type)
                }

            case .denied:
                let showFallback = (effectiveConfig.show_settings_fallback_on_denied ?? (effectiveConfig.layout?["show_settings_fallback_on_denied"]?.value as? Bool)) == true
                let label = effectiveConfig.settings_fallback_label ?? (effectiveConfig.layout?["settings_fallback_label"]?.value as? String) ?? "Open Settings"
                await MainActor.run {
                    eventTracker?.track(event: "permission_denied", properties: permissionProps(type))
                    storePermissionResult(type, granted: false)
                    if showFallback {
                        // Offer an "Open Settings" affordance; advance on the user's choice.
                        presentSettingsFallback(type: type, label: label)
                    } else {
                        advancePermissionStep(type: type)
                    }
                }

            case .unavailable:
                await MainActor.run {
                    eventTracker?.track(event: "permission_unavailable", properties: permissionProps(type))
                    Log.warning("[Permission] '\(type)' unavailable (missing Info.plist usage description or unsupported type) — advancing without prompting.")
                    advancePermissionStep(type: type)
                }

            case .undetermined:
                await MainActor.run {
                    eventTracker?.track(event: "permission_prompted", properties: permissionProps(type))
                }
                let granted = await mgr.request(type)
                await MainActor.run {
                    if granted {
                        eventTracker?.track(event: "permission_granted", properties: permissionProps(type))
                    } else {
                        eventTracker?.track(event: "permission_denied", properties: permissionProps(type))
                    }
                    storePermissionResult(type, granted: granted)
                    advancePermissionStep(type: type)
                }
            }
        }
    }
}

/// Identifies a pending "Open Settings" affordance for a denied permission.
struct PermissionSettingsAlert: Identifiable {
    let id = UUID()
    let type: String
    let label: String
}

// MARK: - Required-field gate

/// Pure required-field validation used by `handleBlockAction("next")`. Extracted so the advance gate is
/// unit-testable without a live host, proving an interaction-driven advance can't bypass validation.
enum RequiredFieldGate {
    /// The gate's verdict, plus WHY it is blocked: `blockedByPending` means a required /
    /// minimum-selection field is still waiting on host data (the toast says "Loading…").
    struct Verdict {
        let canAdvance: Bool
        let firstMissing: String?
        let blockedByPending: Bool
    }

    static func evaluate(blocks: [ContentBlock], inputValues: [String: Any]) -> (canAdvance: Bool, firstMissing: String?) {
        let v = evaluate(blocks: blocks, inputValues: inputValues, rawResolvedIds: [])
        return (v.canAdvance, v.firstMissing)
    }

    /// "Required gate input" — the raw pass's `field_config.resolve_state` markers,
    /// honoured ONLY on blocks the raw pass produced (`rawResolvedIds`):
    ///   - `pending`        → unanswered for BOTH loops (required and `min_selections`), even with a
    ///                        saved value; the toast is the loading one.
    ///   - `empty_in_scope` → satisfied for both loops (a Select with nothing to pick never traps).
    ///   - `scoped`         → the effective minimum is `min(min_selections, rendered option count)`.
    static func evaluate(blocks: [ContentBlock], inputValues: [String: Any], rawResolvedIds: Set<String>) -> Verdict {
        func marker(_ b: ContentBlock) -> String? { OnboardingStepPipeline.resolveState(b, rawResolvedIds: rawResolvedIds) }
        // Pending first: while host data is in flight the answer is "loading", not "fill this in".
        for block in blocks where marker(block) == "pending" {
            let minimum = cfgDouble(block.field_config?["min_selections"]).map { Int($0) } ?? 0
            if block.field_required == true || minimum > 0 {
                return Verdict(canAdvance: false, firstMissing: block.field_id ?? block.id, blockedByPending: true)
            }
        }
        let legacy = evaluateAuthored(blocks: blocks, inputValues: inputValues, marker: marker)
        return Verdict(canAdvance: legacy.canAdvance, firstMissing: legacy.firstMissing, blockedByPending: false)
    }

    private static func evaluateAuthored(
        blocks: [ContentBlock], inputValues: [String: Any], marker: (ContentBlock) -> String?
    ) -> (canAdvance: Bool, firstMissing: String?) {
        // Each rule is its own function, in the same order: as one function holding every loop's block copies its
        // Debug (-Onone) frame was ~70 KB, called from the step's body on the device's 1 MB main-thread stack.
        if let missing = firstMissingSummaryStat(blocks: blocks, inputValues: inputValues, marker: marker) { return (false, missing) }
        if let missing = firstMissingMinimumSelection(blocks: blocks, inputValues: inputValues, marker: marker) { return (false, missing) }
        if let missing = firstMissingConsent(blocks: blocks, inputValues: inputValues, marker: marker) { return (false, missing) }
        if let missing = firstMissingRequiredField(blocks: blocks, inputValues: inputValues, marker: marker) { return (false, missing) }
        return (true, nil)
    }

    private static func firstMissingSummaryStat(blocks: [ContentBlock], inputValues: [String: Any], marker: (ContentBlock) -> String?) -> String? {
        // A Summary Screen can host inputs INSIDE its stats, so one block may carry
        // several field ids. This loop reads exactly one key per block (`field_id ?? id`), so
        // without this pass it sees none of them — and if an author set block-level
        // `field_required` on such a block it would read a key nothing ever writes and the CTA
        // could never enable: an unadvanceable step, the class this gate's own history records
        // fixing twice. Required-ness is therefore PER STAT, and block-level `field_required` on a
        // summary_screen is ignored rather than honoured.
        for block in blocks where block.type == .summary_screen {
            let stats = (block.field_config?["summary_stats"]?.value as? [Any]) ?? []
            for (statIndex, entry) in stats.enumerated() {
                guard let stat = entry as? [String: Any],
                      let input = stat["input"] as? String, input != "none",
                      String(describing: stat["required"] ?? "") == "true"
                else { continue }
                // A stat with no authored `field_id` used to be skipped here, so `required`
                // was silently dropped. It now falls back to the same derived key the renderer's
                // control writes; deriving it anywhere but `summaryStatFieldId` would gate on a key
                // nothing writes.
                let fieldId = summaryStatFieldId(blockId: block.id, index: statIndex, stat: stat)
                // An authored `default` SATISFIES the requirement, and is checked here rather than
                // relying on the control having seeded it. The control seeds on appear, so a summary
                // block below the fold in a scrolling step has not run that code yet — the value
                // would be missing, the CTA would stay disabled, and the user would have to scroll
                // to a control they never needed to touch before Continue lit up. The gate must not
                // depend on view lifecycle to agree with what the screen will show.
                if stat["default"] != nil { continue }
                let value = inputValues[fieldId]
                if value == nil { return fieldId }
                if let s = value as? String, s.isEmpty { return fieldId }
            }
        }
        return nil
    }

    private static func firstMissingMinimumSelection(blocks: [ContentBlock], inputValues: [String: Any], marker: (ContentBlock) -> String?) -> String? {
        // A MINIMUM selection count gates the CTA.
        //
        // 🔴 `min_selections` has been in the Zod schema since an earlier fix, with a console control on
        // form fields, and NOTHING on any platform ever read it. An author could set "Min
        // selections: 3", publish, and the CTA advanced on zero — a control that lied. This branch
        // is what makes it true.
        //
        // Deliberately INDEPENDENT of `field_required`: setting a minimum IS the requirement, and
        // making an author tick a separate box to arm it is the same trap one layer up. A missing
        // or non-array value counts as zero selections rather than passing, so a step whose control
        // has not been touched yet blocks rather than advances.
        //
        // `min_selections <= 0` is not a gate — the console writes 0 for "no minimum", and treating
        // that as "at least zero, always satisfied" is both correct and what an author means.
        for block in blocks {
            guard let raw = block.field_config?["min_selections"]?.value else { continue }
            var minimum = (raw as? Int) ?? (raw as? Double).map { Int($0) } ?? 0
            // A host-data-scoped Select: nothing to pick is satisfied; fewer rendered options
            // than the minimum lowers the minimum to what can actually be picked.
            switch marker(block) {
            case "empty_in_scope": continue
            case "scoped": minimum = min(minimum, block.field_options?.count ?? 0)
            default: break
            }
            guard minimum > 0 else { continue }
            let fieldId = block.field_id ?? block.id
            let count = (inputValues[fieldId] as? [Any])?.count ?? 0
            if count < minimum { return fieldId }
        }
        return nil
    }

    private static func firstMissingConsent(blocks: [ContentBlock], inputValues: [String: Any], marker: (ContentBlock) -> String?) -> String? {
        // An Agreement holding several consents: each REQUIRED consent must be checked, under its own flat key
        // (`<field_id>.<consent_id>`). Its block-level `field_required` belongs to the single-consent shape, so
        // the loop below skips such a block — nothing is ever stored under the bare field id.
        for block in blocks where block.type == .agreement {
            let consents = AgreementConsents.parse(block.field_config?["consents"]?.value)
            guard !consents.isEmpty else { continue }
            if let missing = AgreementConsents.firstMissing(fieldId: block.field_id ?? block.id, consents: consents, values: inputValues) {
                return missing
            }
        }
        return nil
    }

    private static func firstMissingRequiredField(blocks: [ContentBlock], inputValues: [String: Any], marker: (ContentBlock) -> String?) -> String? {
        for block in blocks where block.field_required == true {
            if block.type == .summary_screen { continue } // see above — per-stat, never block-level
            if block.type == .agreement, !AgreementConsents.parse(block.field_config?["consents"]?.value).isEmpty { continue }
            // A required host-data-scoped Select that renders 0 options is satisfied.
            if marker(block) == "empty_in_scope" { continue }
            let fieldId = block.field_id ?? block.id
            let value = inputValues[fieldId]
            if value == nil { return fieldId }
            if let str = value as? String, str.isEmpty { return fieldId }
            if let dict = value as? [String: Any], dict.isEmpty { return fieldId }
            // Multi-select / chips write `[selectedValues]`; select-then-deselect-all leaves `[]`, which
            // must NOT satisfy a required field. Android's ContentBlockRenderer already blocks empty lists;
            // iOS lacked this branch and advanced past a required question with zero selections.
            if let arr = value as? [Any], arr.isEmpty { return fieldId }
            // Device QA (2026-08-04, s1) — a required `agreement`/consent checkbox is satisfied
            // ONLY when checked; an unchecked box reports a non-nil `false` that would otherwise slip
            // past the gate. Scoped to `.agreement` so pre-existing required `input_toggle`/`toggle`
            // fields keep their behavior. Parity with Android's `is Boolean` branch.
            if block.type == .agreement, let b = value as? Bool, b == false { return fieldId }
        }
        return nil
    }
}

// MARK: - Element-interaction fold

/// Key-level merge of new per-block `field_config` patches over existing overrides (override wins).
/// Never blind-replaces a block's override bag — merges key by key.
func mergeFieldConfigOverrides(_ current: [String: [String: Any]], with patches: [String: [String: Any]]) -> [String: [String: Any]] {
    var out = current
    for (id, patch) in patches {
        out[id, default: [:]].merge(patch) { _, new in new }
    }
    return out
}

/// Pure composition of the flow-host + step-scope interaction fold: awaits the delegate, applies the
/// `ElementInteractionResult` to `inputValues`, key-level-merges field_config overrides, and reports whether
/// an advance was requested. The production path is `OnboardingStepRouter.handleInteract` →
/// `InteractionCoordinator` → `applyInteractionReply`; this mirror exists so the composed
/// fold is unit-testable without a live SwiftUI host.
func fireElementInteraction(
    delegate: AppDNAOnboardingDelegate?,
    flowId: String,
    stepId: String,
    blockId: String,
    action: String,
    value: String?,
    inputValues: [String: Any],
    overrides: [String: [String: Any]]
) async -> (inputValues: [String: Any], overrides: [String: [String: Any]], advanceRequested: Bool) {
    guard let result = await delegate?.onElementInteraction(
        flowId: flowId,
        stepId: stepId,
        blockId: blockId,
        action: action,
        value: value,
        inputValues: inputValues
    ) else {
        return (inputValues, overrides, false)
    }
    let applied = applyInteractionResult(result, inputValues: inputValues)
    // The raw patches onto the values handed in, exactly as the step scope applies
    // them to its CURRENT values; never `applied.inputValues` (the tap-time snapshot merge).
    var current = inputValues
    for (k, v) in applied.inputValuePatches ?? [:] { current[k] = v }
    let mergedOverrides = mergeFieldConfigOverrides(overrides, with: applied.fieldConfigOverrides)
    return (current, mergedOverrides, applied.advance)
}

// MARK: - Social login step data

/// The step data a `social_login` tap hands to `onNext`: the step's input values, then the SDK's own
/// `provider` and `action` keys LAST, so an input field whose id happens to be `action` or `provider`
/// cannot override them. It used to be the other way round — an input named `action` replaced
/// `"social_login"`, which also took the tap out of the sign-in gate (`AuthActionPolicy`) and the
/// bridges' 120 s sign-in floor. Android builds the map in the same order.
enum SocialLoginStepData {
    static func build(provider: String?, inputValues: [String: Any]) -> [String: Any] {
        var data = inputValues
        data["provider"] = provider ?? "unknown"
        data["action"] = "social_login"
        return data
    }
}

// MARK: - Auth Action Policy

/// Single source of truth for which button actions REQUIRE an
/// `AppDNAOnboardingDelegate` to be set before the SDK will advance the user
/// past a credential-collection step. If a host fires one of these actions
/// without a delegate, `handleStepCompleted` logs a warning and stays on the
/// step — credentials never silently flow into `responses` without a side
/// effect (sign in, register, send OTP, etc.) actually being performed.
/// a sign-in press waits for the host's answer. The default `onBeforeStepAdvance` answers `unhandled`: nobody
/// looked at the press. On an auth action that is not a success, so the step stays; on any other press it is the plain
/// advance it always was. An explicit `.proceed` from the host is still the host's decision. Android `AuthAdvanceGuard`.
enum AuthAdvanceGuard {
    private static let key = "__appdna_unhandled"
    static let message = "Sign-in isn't available right now. Please try again later."
    static var unhandled: StepAdvanceResult { .proceedWithData([key: true]) }

    static func resolve(_ result: StepAdvanceResult, action: String?) -> StepAdvanceResult {
        guard case .proceedWithData(let data) = result, data[key] as? Bool == true else { return result }
        guard let action, AuthActionPolicy.bridgeFloorActions.contains(action) else { return .proceed }
        Log.warning("[Onboarding] '\(action)' was pressed but the onboarding delegate does not implement onBeforeStepAdvance, so nobody signed the user in. The step stays.")
        return .block(message: message)
    }
}

enum AuthActionPolicy {
    static let delegateRequiredActions: Set<String> = [
        // existing
        "social_login",
        // entry
        "login", "register", "reset_password", "magic_link",
        "request_otp", "verify_otp", "verify_email", "resend_verification",
        "enable_biometric",
        "email_login",
        // lifecycle
        "logout", "change_password", "set_new_password",
        "delete_account", "update_profile",
    ]

    /// The actions a wrapper bridge must wait at least
    /// `StepAdvanceResult.authBridgeTimeout` for. On iOS this is exactly the delegate-required set
    /// (which already includes `social_login`); `check:auth-action-parity` pins this definition.
    static let bridgeFloorActions = delegateRequiredActions

    /// The email provider of a Social Login block (`email_login`, and its legacy `social_login` with provider `email`)
    /// carries no credential: it only opens the app's own form. A step webhook may answer it when the app has no
    /// delegate (it receives the redacted map, as every webhook does). Every credential-carrying action still needs the
    /// host's `onBeforeStepAdvance`. Android `AuthActionPolicy.webhookMayDrive`.
    static func webhookMayDrive(action: String, provider: String?) -> Bool {
        action == "email_login" || (action == "social_login" && provider == "email")
    }

    /// With NO delegate, is this press refused ("Sign-in isn't available")? A sign-in or account action is, unless it
    /// is the email provider on a step whose webhook may answer it. The flow host's gate, and the shared fixture
    /// `action_dispatch/webhook_answers_only_the_email_provider`.
    static func refusedWithoutDelegate(action: String, provider: String?, stepHasWebhook: Bool) -> Bool {
        delegateRequiredActions.contains(action) && !(stepHasWebhook && webhookMayDrive(action: action, provider: provider))
    }
}

// MARK: - Secret redaction

/// 🔴 THE USER'S PASSWORD WAS WRITTEN TO PLAINTEXT `UserDefaults` — ON EVERY LOGIN ATTEMPT.
///
/// `handleStepCompleted` did `responses[step.id] = data` and then persisted the whole map to
/// `SessionDataStore` (backed by `UserDefaults`). For a `login` / `register` / `change_password` step,
/// `data` is the field map the user just typed — **including the password**. It landed on disk before
/// the delegate had even been asked to authenticate, and it stayed there.
///
/// Worse than the storage: `TemplateEngine.buildContext()` feeds the onboarding-responses bucket into
/// the `{{…}}` namespace. That is the same path that rendered one user's name into another user's
/// paywall copy — so a password was one `{{onboarding.password}}` away from being *displayed*.
///
/// The delegate still receives the credentials in full: `onBeforeStepAdvance` is handed the raw
/// `stepData`, which is how a host signs the user in. What it does NOT get is a copy on disk.
///
/// The discriminator is STRUCTURAL, from the console's own schema (`flow.schema.ts`): a content block
/// of type `input_password`, or a form field of type `password`. It is deliberately NOT a name match on
/// the field id — `field_id.contains("password")` would miss `pwd` and would happily redact a field
/// called `password_hint`, and a substring oracle is exactly the kind of guess this codebase has been
/// bitten by before.
enum AuthSecretRedactor {

    /// Block/field types whose VALUE is a secret and must never be persisted or templated.
    /// Both are typed enums, so a new secret-bearing type cannot be added as a bare string.
    ///
    /// 🔴 `otp_input` WAS MISSING. A `verify_otp` step captures the one-time code in an `otp_input`
    /// block, which writes it into the SAME `inputValues` map — so the code (and, via the auth-action
    /// payload, the recipient phone/email) shipped to `selection_data` → `raw.sdk_events`, unredacted.
    /// A one-time code is a credential; it belongs here beside `input_password`.
    static let secretBlockTypes: Set<ContentBlockType> = [.input_password, .otp_input]
    static let secretFieldTypes: Set<FormFieldType> = [.password]

    /// The field ids on this step whose values are secrets — INCLUDING nested blocks.
    ///
    /// 🔴 THE ORIGINAL SCAN WAS TOP-LEVEL ONLY, so a password inside a `row` / `stack` (its
    /// `children` / `stack_children`) sailed past it. The renderers recurse into nested blocks and write
    /// every input into the SAME shared `inputValues` map regardless of depth, and `flow.schema.ts`
    /// validates content blocks as `z.array(z.unknown())` — nothing rejects a nested `input_password`
    /// from the AI generator, an import, a template, or a direct API POST. So "structural for flat
    /// layouts only" was not structural. This walks the whole tree.
    static func secretFieldIds(in step: OnboardingStep) -> Set<String> {
        var ids: Set<String> = []
        collectSecretBlockIds(allBlocks(step), into: &ids)
        for field in step.config.fields ?? [] where secretFieldTypes.contains(field.type) {
            ids.insert(field.id)
        }
        return ids
    }

    /// ("Redact on auth steps"): contact fields whose VALUE is redacted on an auth step, and only there.
    static let contactBlockTypes: Set<ContentBlockType> = [.input_email, .input_phone]
    static let contactFieldTypes: Set<FormFieldType> = [.email, .phone]

    /// is this a sign-in / sign-up / account step? True when any button, child button or
    /// `social_login` on it (at any depth, sheets included) carries an action from
    /// `AuthActionPolicy.delegateRequiredActions`, or the step has a `social_login` block. Structural, like
    /// the secret scan: decided from the authored config, never from a field id.
    static func isAuthStep(_ step: OnboardingStep) -> Bool {
        func walk(_ blocks: [ContentBlock]) -> Bool {
            for block in blocks {
                if block.type == .social_login { return true }
                if let action = block.action, AuthActionPolicy.delegateRequiredActions.contains(action) { return true }
                if walk(block.children ?? []) || walk(block.stack_children ?? []) { return true }
            }
            return false
        }
        return walk(allBlocks(step))
    }

    /// Every field id whose value must not leave the device except to the host's `onBeforeStepAdvance`:
    /// the secrets on any step, plus email / phone on an auth step.
    static func redactedFieldIds(in step: OnboardingStep) -> Set<String> {
        var ids = secretFieldIds(in: step)
        guard isAuthStep(step) else { return ids }
        func walk(_ blocks: [ContentBlock]) {
            for block in blocks {
                if contactBlockTypes.contains(block.type) { ids.insert(block.field_id ?? block.id) }
                walk(block.children ?? [])
                walk(block.stack_children ?? [])
            }
        }
        walk(allBlocks(step))
        for field in step.config.fields ?? [] where contactFieldTypes.contains(field.type) {
            ids.insert(field.id)
        }
        return ids
    }

    /// The step's top-level blocks plus its sheets' blocks (a sheet writes into the same `inputValues`).
    private static func allBlocks(_ step: OnboardingStep) -> [ContentBlock] {
        (step.config.content_blocks ?? []) + (step.config.sheets ?? []).flatMap { $0.content_blocks }
    }

    /// `blocks` with every secret-typed block removed, at any depth. For the gate a `reset_password` press runs:
    /// resetting a password must not require typing one.
    static func withoutSecretBlocks(_ blocks: [ContentBlock]) -> [ContentBlock] {
        blocks.compactMap { (block: ContentBlock) -> ContentBlock? in
            if secretBlockTypes.contains(block.type) { return nil }
            var copy = block
            if let c = copy.children { copy.children = withoutSecretBlocks(c) }
            if let c = copy.stack_children { copy.stack_children = withoutSecretBlocks(c) }
            return copy
        }
    }

    private static func collectSecretBlockIds(_ blocks: [ContentBlock], into ids: inout Set<String>) {
        for block in blocks {
            if secretBlockTypes.contains(block.type) {
                ids.insert(block.field_id ?? block.id)
            }
            if let children = block.children { collectSecretBlockIds(children, into: &ids) }
            if let stackChildren = block.stack_children { collectSecretBlockIds(stackChildren, into: &ids) }
        }
    }

    /// `data` with every redacted value removed: secrets on every step, and email / phone on an auth step.
    /// The keys are dropped entirely rather than masked: a `"password": "••••"` in the template
    /// namespace is still a lie a host could render.
    static func redact(_ data: [String: Any]?, in step: OnboardingStep) -> [String: Any]? {
        guard let data else { return nil }
        let redacted = redactedFieldIds(in: step)
        guard !redacted.isEmpty else { return data }
        return data.filter { !redacted.contains($0.key) }
    }
}

// MARK: - Forgot-password step

/// A `reset_password` button whose `action_value` names a step opens that step at once: no host call, no gate,
/// nothing collected (the user has not done anything on this step yet). The renderer, which does not know the
/// flow, hands the target up under ``key``; the flow host resolves it.
enum ForgotPasswordStep {
    static let key = "__appdna_open_step"

    /// The target the button names, or nil for an in-place reset (blank `action_value`).
    static func target(actionValue: String?) -> String? {
        guard let raw = actionValue?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        return raw
    }

    /// The index of the step the submission asks to open, or nil when it asks for none, or names no step of
    /// this flow (then the press is an in-place reset), or names the current step.
    static func targetIndex(_ data: [String: Any]?, flow: OnboardingFlowConfig, currentIndex: Int) -> Int? {
        guard let id = data?[key] as? String,
              let index = flow.steps.firstIndex(where: { $0.id == id }),
              index != currentIndex else { return nil }
        return index
    }
}

// MARK: - The link opened after a sign-in completes the flow

enum AuthSuccessLink {
    /// The authored `auth_success_link` for this press: the pressed block's own link; else, for a
    /// `social_login` press, the step's `social_login` block's link; else the single block on the step with
    /// this auth action that carries one. Nil when nothing was authored.
    static func resolve(step: OnboardingStep?, pressedButtonId: String?, action: String?) -> String? {
        guard let step else { return nil }
        var all: [ContentBlock] = []
        func flatten(_ blocks: [ContentBlock]) {
            for b in blocks { all.append(b); flatten(b.children ?? []); flatten(b.stack_children ?? []) }
        }
        flatten((step.config.content_blocks ?? []) + (step.config.sheets ?? []).flatMap { $0.content_blocks })
        func link(_ block: ContentBlock) -> String? {
            guard let raw = block.auth_success_link?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
            return raw
        }
        if let id = pressedButtonId, let pressed = all.first(where: { $0.id == id }), let l = link(pressed) { return l }
        guard let action else { return nil }
        if action == "social_login", let l = all.first(where: { $0.type == .social_login }).flatMap(link) { return l }
        let candidates = all.filter { $0.action == action }.compactMap(link)
        return candidates.count == 1 ? candidates[0] : nil
    }
}

// MARK: - OTP Channel Resolver

/// Pure resolver for the OTP delivery channel used by `request_otp` /
/// `verify_otp` buttons. Extracted from the view so unit tests can verify
/// the explicit-channel + auto-detect logic without instantiating SwiftUI.
enum OtpChannelResolver {
    /// Resolution order:
    ///   1) Explicit `actionValue` from the button config
    ///      (`"sms" | "email" | "whatsapp" | "voice"`, case-insensitive)
    ///   2) Auto-detect: step has exactly one phone-typed input → `"sms"`;
    ///      exactly one email-typed input → `"email"`
    ///   3) `nil` — ambiguous (both or neither). Host must fail explicitly
    ///      rather than guess.
    /// Recipient is derived from the matching `inputValues` field when present.
    static func resolve(
        actionValue: String?,
        blocks: [ContentBlock],
        inputValues: [String: Any],
    ) -> (channel: String?, recipient: String?) {
        let supported: Set<String> = ["sms", "email", "whatsapp", "voice"]
        let phoneBlocks = blocks.filter { $0.type == .input_phone }
        let emailBlocks = blocks.filter { $0.type == .input_email }

        if let raw = actionValue?.lowercased(), supported.contains(raw) {
            let recipient: String?
            switch raw {
            case "sms", "whatsapp", "voice":
                if let id = phoneBlocks.first?.field_id ?? phoneBlocks.first?.id {
                    recipient = inputValues[id] as? String
                } else {
                    recipient = nil
                }
            case "email":
                if let id = emailBlocks.first?.field_id ?? emailBlocks.first?.id {
                    recipient = inputValues[id] as? String
                } else {
                    recipient = nil
                }
            default:
                recipient = nil
            }
            return (raw, recipient)
        }

        if phoneBlocks.count == 1 && emailBlocks.isEmpty {
            let id = phoneBlocks[0].field_id ?? phoneBlocks[0].id
            return ("sms", inputValues[id] as? String)
        }
        if emailBlocks.count == 1 && phoneBlocks.isEmpty {
            let id = emailBlocks[0].field_id ?? emailBlocks[0].id
            return ("email", inputValues[id] as? String)
        }
        return (nil, nil)
    }
}

// MARK: - Paywall Bridge for Onboarding Flow Continuation

/// Bridges three distinct paywall outcomes back
/// into the onboarding flow:
///   - purchase completed (→ `onPurchased`, routed via on_success_target)
///   - purchase attempted but failed / declined (→ `onFailed`, routed
///     via on_fail_target; default = do nothing, paywall stays visible)
///   - user tapped X without a purchase attempt (→ `onDismissed`,
///     routed via on_dismiss_target / legacy on_dismiss enum)
///
/// Paywall SDK already emits `onPaywallPurchaseFailed` — previous
/// onboarding bridge simply didn't wire it. Onboarding used to collapse
/// all three into "complete flow" which swallowed real user intent.
/// 12-method forwarding bridge.
///
/// Forwards every `AppDNAPaywallDelegate` callback to the host's
/// registered global delegate at `AppDNA.paywall.delegate` BEFORE
/// running the onboarding chain routing. The host delegate is read
/// fresh on every callback (never captured at init) so a host that
/// registers `AppDNA.paywall.setDelegate(...)` AFTER the onboarding
/// flow is presented still receives forwards.
///
/// Routing side-effects (`didPurchase`, `didFail`, `onPurchased()`,
/// `onFailed()`, `onDismissedWithoutPurchase()`) preserve the existing
/// `on_success_target` / `on_fail_target` / `on_dismiss_target`
/// chaining exactly. Onboarding routing must NOT depend on host
/// delegate availability.
///
/// Each instance handles exactly one paywall presentation; flags
/// initialize to false on every fresh init so no manual reset is
/// needed between paywall opens.
final class OnboardingPaywallBridge: AppDNAPaywallDelegate {
    private let onPurchased: () -> Void
    private let onFailed: () -> Void
    private let onDismissedWithoutPurchase: () -> Void
    private let onBack: () -> Void
    // Per-instance state (one bridge per paywall presentation).
    private var didPurchase = false
    private var didFail = false
    // The paywall's Back button was tapped: the dismissal that follows returns to the step.
    private var didGoBack = false

    init(
        onPurchased: @escaping () -> Void,
        onFailed: @escaping () -> Void,
        onDismissedWithoutPurchase: @escaping () -> Void,
        onBack: @escaping () -> Void = {}
    ) {
        self.onPurchased = onPurchased
        self.onFailed = onFailed
        self.onDismissedWithoutPurchase = onDismissedWithoutPurchase
        self.onBack = onBack
    }

    // MARK: - AppDNAPaywallDelegate (forward then route)

    func onPaywallPresented(paywallId: String) {
        forwardOnMain { $0.onPaywallPresented(paywallId: paywallId) }
    }

    func onPaywallAction(paywallId: String, action: PaywallAction) {
        forwardOnMain { $0.onPaywallAction(paywallId: paywallId, action: action) }
    }

    func onPaywallPurchaseStarted(paywallId: String, productId: String) {
        forwardOnMain { $0.onPaywallPurchaseStarted(paywallId: paywallId, productId: productId) }
    }

    func onPaywallPurchaseCompleted(paywallId: String, productId: String, transaction: TransactionInfo) {
        forwardOnMain { $0.onPaywallPurchaseCompleted(paywallId: paywallId, productId: productId, transaction: transaction) }
        didPurchase = true
    }

    func onPaywallPurchaseFailed(paywallId: String, error: Error) {
        // Legacy entry point (direct callers). Derives the discriminator so the host always receives
        // the typed callback, whichever entry point fired.
        onPaywallPurchaseFailed(
            paywallId: paywallId,
            error: error,
            errorType: billingErrorType(error),
            productId: nil
        )
    }

    func onPaywallPurchaseFailed(paywallId: String, error: Error, errorType: String) {
        onPaywallPurchaseFailed(paywallId: paywallId, error: error, errorType: errorType, productId: nil)
    }

    /// The full variant the SDK actually calls. The bridge MUST override this one: the protocol's
    /// default would forward down to the three-argument method and drop `productId` on the floor
    /// before it ever reached the host — the exact bug this parameter exists to fix.
    func onPaywallPurchaseFailed(paywallId: String, error: Error, errorType: String, productId: String?) {
        forwardOnMain {
            $0.onPaywallPurchaseFailed(
                paywallId: paywallId,
                error: error,
                errorType: errorType,
                productId: productId
            )
        }
        // Paywall stays on screen (iOS convention — error toast, retry
        // allowed). Mark the intent; the onboarding router decides what
        // to do if `on_fail_target` requests navigating away.
        didFail = true
        onFailed()
    }

    /// The paywall reports Back BEFORE its dismissal, so the dismissal below knows not to take the
    /// dismiss route.
    func onPaywallBack(paywallId: String) {
        forwardOnMain { $0.onPaywallBack(paywallId: paywallId) }
        didGoBack = true
    }

    func onPaywallDismissed(paywallId: String) {
        forwardOnMain { $0.onPaywallDismissed(paywallId: paywallId) }
        if didPurchase {
            onPurchased()
        } else if didGoBack {
            // Back is not the close: the user returns to the step that opened the paywall, whatever
            // `on_dismiss_target` says.
            onBack()
        } else {
            // A failed purchase is NOT the same as a dismiss. If the
            // paywall stays visible after a failure and the user later
            // taps X, they've now dismissed — route the dismiss branch.
            onDismissedWithoutPurchase()
        }
    }

    func onPromoCodeSubmit(paywallId: String, code: String, completion: @escaping (Bool) -> Void) {
        // Synchronous forward — the SDK depends on the completion
        // handler being called. If the host hasn't registered a
        // delegate, fall through to the protocol's default behavior
        // (completion(false)) so standalone and onboarding-embedded
        // paywalls behave identically.
        if let host = AppDNA.paywall.delegate {
            host.onPromoCodeSubmit(paywallId: paywallId, code: code, completion: completion)
        } else {
            completion(false)
        }
    }

    func onPostPurchaseDeepLink(paywallId: String, url: String) {
        // The HOST's paywall delegate decides, not this bridge — with none, the link goes to the router.
        let deliver = { PostPurchaseLink.deliver(paywallId: paywallId, url: url, to: AppDNA.paywall.delegate) }
        if Thread.isMainThread { deliver() } else { DispatchQueue.main.async(execute: deliver) }
    }

    func onPostPurchaseNextStep(paywallId: String) {
        forwardOnMain { $0.onPostPurchaseNextStep(paywallId: paywallId) }
    }

    func onPaywallRestoreStarted(paywallId: String) {
        forwardOnMain { $0.onPaywallRestoreStarted(paywallId: paywallId) }
    }

    func onPaywallRestoreCompleted(paywallId: String, productIds: [String]) {
        forwardOnMain { $0.onPaywallRestoreCompleted(paywallId: paywallId, productIds: productIds) }
        // Treat a non-empty restore as equivalent to a
        // successful purchase so the subsequent dismiss routes via
        // on_success instead of on_dismiss. Mirrors the existing
        // onPaywallPurchaseCompleted pattern at line 1741: just flip the
        // flag here, let the dismiss path call onPurchased() once.
        // Do NOT call onPurchased() directly here
        // PaywallManager auto-dismiss will fire
        // onPaywallDismissed which reads didPurchase and routes once.
        // Calling onPurchased() here too would route twice. Empty
        // productIds means "restore call succeeded but found no
        // entitlements" — leave didPurchase=false.
        if !productIds.isEmpty {
            didPurchase = true
        }
    }

    func onPaywallRestoreFailed(paywallId: String, error: Error) {
        forwardOnMain { $0.onPaywallRestoreFailed(paywallId: paywallId, error: error) }
    }

    /// Read `AppDNA.paywall.delegate` fresh on every call (no init-time
    /// capture). Reading the slot is performed on the main thread for
    /// both branches to avoid a data race against `setDelegate(...)`
    /// (which is `internal var`, mutable, non-atomic).
    private func forwardOnMain(_ block: @escaping (AppDNAPaywallDelegate) -> Void) {
        if Thread.isMainThread {
            if let host = AppDNA.paywall.delegate { block(host) }
        } else {
            DispatchQueue.main.async {
                if let host = AppDNA.paywall.delegate { block(host) }
            }
        }
    }
}

// Flow-level continuous progress bar. A custom bar (replaces the fixed 4pt rectangle) so
// progress_height honours any thickness, plus an optional multi-color gradient fill
// (progress_gradient_colors). Mirrors Android ContinuousProgressBar; rendered standalone so the
// Visual-snapshot harness can capture it.
struct ContinuousProgressBar: View {
    let progress: CGFloat
    let color: Color
    let trackColor: Color
    let height: CGFloat
    var gradientColors: [Color]? = nil
    /// a lighter strip along the fill's top, between its rounded ends (`progress_highlight_color`).
    var highlight: NavChrome.Highlight? = nil

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: height / 2)
                    .fill(trackColor)
                    .frame(height: height)
                RoundedRectangle(cornerRadius: height / 2)
                    .fill(fillStyle)
                    .frame(width: geo.size.width * min(max(progress, 0), 1), height: height)
                    .overlay(alignment: .top) { strip }
            }
        }
        .frame(height: height)
    }

    @ViewBuilder
    private var strip: some View {
        if let h = highlight {
            // A fill shorter than the two rounded ends leaves no room: the flexible capsule is then zero wide.
            Capsule()
                .fill(Color(hex: h.color))
                .frame(maxWidth: .infinity)
                .frame(height: h.height)
                .padding(.horizontal, h.side)
                .padding(.top, h.top)
                .accessibilityHidden(true)
        }
    }

    private var fillStyle: AnyShapeStyle {
        if let g = gradientColors, g.count >= 2 {
            return AnyShapeStyle(LinearGradient(colors: g, startPoint: .leading, endPoint: .trailing))
        }
        return AnyShapeStyle(color)
    }
}

// Nav-bar glyph (custom back arrow / close ✕) as a single Text. Mirrors Android NavGlyph;
// rendered standalone so the custom-glyph + back⇄X switch render is snapshot-testable.
struct NavGlyph: View {
    let glyph: String
    let color: Color
    let size: CGFloat
    var stroke: CGFloat? = nil
    var width: CGFloat? = nil
    @SwiftUI.Environment(\.appdnaPlacementRules) private var placementRules

    var body: some View {
        let kind = NavBackGlyph.resolve(glyph, stroke: stroke, width: width)
        if kind == "arrow" {
            NavBackArrow(size: size, color: color, stroke: stroke, width: width)
        } else if kind == "chevron" {
            NavBackChevron(size: size, color: color, stroke: stroke, width: width)
        } else {
            Text(glyph)
                .font(.system(size: size, weight: .semibold))
                .foregroundColor(color)
                .offset(PlacementRules.backGlyphCentred(placementRules) ? InkCentre.offset(glyph, size: size) : .zero)
        }
    }
}

/// How far a one-line system-font semibold text moves so that its INK sits in the middle of its box: a font puts a chevron low in its
/// line, so in a disc it hung under the middle. Size and weight stay. Android `Modifier.inkCentred`.
enum InkCentre {
    static func offset(_ text: String, size: CGFloat) -> CGSize {
        let font = UIFont.systemFont(ofSize: size, weight: .semibold)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
        let ink: CGRect = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        guard !ink.isNull, ink.width > 0, ink.height > 0 else { return .zero }
        let advance: CGFloat = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        // The text's box is the font's line; its baseline sits `ascender` under the top, and the ink's y runs up from the baseline.
        let middle: CGFloat = (font.ascender - font.descender) / 2
        let inkMiddle: CGFloat = font.ascender - ink.midY
        return CGSize(width: advance / 2 - ink.midX, height: middle - inkMiddle)
    }
}

/**
 flows10 v10 — how the back control draws an authored `back_button_style.icon`. A leftwards arrow (`←`, `⟵`) is drawn
 as a vector arrow `icon_size` wide (`NavBackArrow`), not as text: the system font's arrow has the font's own width
 (19 pt at 26 pt semibold on iOS 26) and shape, so it matched neither Android nor the console. Any other glyph stays text; blank = `default` (the
 chevron). Console `resolveNavBackGlyph`, Android `NavBackGlyph`; shared fixture `dto_parsing/nav_back_glyph`.
 */
enum NavBackGlyph {
    static func resolve(_ icon: String?, stroke raw: CGFloat? = nil, width rawWidth: CGFloat? = nil) -> String {
        let g = (icon ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if g.isEmpty { return "default" }
        if g == "\u{2190}" || g == "\u{27F5}" { return "arrow" }
        let drawn: Bool = stroke(raw) != nil || width(rawWidth) != nil
        return (g == "\u{2039}" || g == "<") && drawn ? "chevron" : "text"
    }

    /// `icon_stroke_width` in points, 0.5 to 6; anything else is unset.
    static func stroke(_ raw: CGFloat?) -> CGFloat? {
        guard let raw, raw.isFinite, raw >= 0.5, raw <= 6 else { return nil }
        return raw
    }

    /// `icon_width`, 8 to 40 in the measure of `icon_size`; anything else is unset.
    static func width(_ raw: CGFloat?) -> CGFloat? {
        guard let raw, raw.isFinite, raw >= 8, raw <= 40 else { return nil }
        return raw
    }

    /// The line thickness of a drawn chevron whose author set only a width, on the 24 grid of `icon_size`.
    static let defaultChevronStroke: CGFloat = 2.5
}

/// The lucide `arrow-left` geometry, stroke 2 on 24 with round caps and joins, in a `width` x `size` box: the same arrow the
/// console draws. The head is drawn off the height, so a wider arrow has a longer shaft and the same head. Nil width = square.
struct NavBackArrow: View {
    let size: CGFloat
    let color: Color
    var stroke: CGFloat? = nil
    var width: CGFloat? = nil

    var body: some View {
        let k: CGFloat = size / 24
        let w: CGFloat = width ?? size
        let tip: CGFloat = w * 5 / 24
        let end: CGFloat = w * 19 / 24
        let head: CGFloat = min(7 * k, end - tip)
        Path { p in
            p.move(to: CGPoint(x: end, y: 12 * k)); p.addLine(to: CGPoint(x: tip, y: 12 * k))
            p.move(to: CGPoint(x: tip + head, y: 19 * k)); p.addLine(to: CGPoint(x: tip, y: 12 * k))
            p.addLine(to: CGPoint(x: tip + head, y: 5 * k))
        }
        .stroke(color, style: StrokeStyle(lineWidth: stroke ?? 2 * k, lineCap: .round, lineJoin: .round))
        .frame(width: w, height: size)
        .accessibilityIdentifier("onboarding.nav.back_arrow")
    }
}

/// A chevron with an authored line thickness or width: two arms in a `width` x `size` box, exactly `size` high with its round
/// caps and half the box wide (45 degrees when `width` is nil: square).
struct NavBackChevron: View {
    let size: CGFloat
    let color: Color
    var stroke: CGFloat? = nil
    var width: CGFloat? = nil

    var body: some View {
        let line: CGFloat = stroke ?? size * NavBackGlyph.defaultChevronStroke / 24
        let w: CGFloat = width ?? size
        let arm: CGFloat = (w - line) / 2
        let tip: CGFloat = (w - arm) / 2
        Path { p in
            p.move(to: CGPoint(x: tip + arm, y: line / 2))
            p.addLine(to: CGPoint(x: tip, y: size / 2))
            p.addLine(to: CGPoint(x: tip + arm, y: size - line / 2))
        }
        .stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round))
        .frame(width: w, height: size)
        .accessibilityIdentifier("onboarding.nav.back_chevron")
    }
}

// MARK: - Webhook response parsing

/// Pure translation of a step webhook's JSON body into a `StepAdvanceResult`. Extracted from
/// `OnboardingFlowHost.parseWebhookResponse` so the contract (which server `action` produces which
/// advance result, and which error text wins) is testable without a live SwiftUI host + URLSession.
enum WebhookResponseParser {
    static func parse(_ data: Data, errorText: String?) -> StepAdvanceResult {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let action = json["action"] as? String else {
            return .block(message: errorText ?? "Invalid server response.")
        }

        let responseData = json["data"] as? [String: Any]
        let message = json["message"] as? String
        let targetStepId = json["target_step_id"] as? String

        switch action {
        case "proceed":
            if let responseData {
                return .proceedWithData(responseData)
            }
            return .proceed

        case "proceed_with_data":
            return .proceedWithData(responseData ?? [:])

        case "block":
            return .block(message: message ?? errorText ?? "Request blocked by server.")

        case "stay":
            // Server can return action: "stay" to keep the user on the step.
            // Optional `message` field renders in success styling. Empty/nil message
            // is silent (server-side handler did its work; SDK shows nothing).
            return .stay(message: message)

        case "skip_to":
            guard let targetStepId else {
                return .proceed
            }
            if let responseData {
                return .skipToWithData(stepId: targetStepId, data: responseData)
            }
            return .skipTo(stepId: targetStepId)

        case "complete":
            // the server finished the flow (e.g. it signed the user in). An optional `deep_link`
            // is opened after completion; blank is a plain `complete`.
            if let link = (json["deep_link"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !link.isEmpty {
                return .completeWithDeepLink(url: link)
            }
            return .complete

        default:
            return .proceed
        }
    }
}

// MARK: - Step advance result naming

/// The analytics name of a `StepAdvanceResult`. Extracted so the wire names emitted on
/// `onboarding_hook_*` events are pinned by a test — they are consumed by BigQuery and cannot drift.
enum StepAdvanceResultNaming {
    static func name(_ result: StepAdvanceResult) -> String {
        switch result {
        case .proceed: return "proceed"
        case .proceedWithData: return "proceed_with_data"
        case .block: return "block"
        case .stay: return "stay"
        case .skipTo: return "skip_to"
        case .skipToWithData: return "skip_to"
        case .complete: return "complete"
        case .completeWithDeepLink: return "complete_with_deep_link"
        }
    }
}

// MARK: - Step config override merge

/// Field-by-field merge of a host-supplied `StepConfigOverride` onto a step's authored `StepConfig`.
/// Extracted from the view so the "which fields an override may replace" contract is testable — an
/// override that silently stops applying is otherwise only visible on a device.
// `withOverrideTimeout` moved to HostData/HostDataPendingCoordinator.swift (rewrite).

enum StepConfigOverrideMerger {
    /// 🔴 NON-DESTRUCTIVE: copy the authored config, then assign only the fields the override NAMES.
    ///
    /// This used to REBUILD a `StepConfig` through its 26-parameter memberwise init, forwarding every
    /// field by hand — and it forgot `chat_config`. Forgetting a field in a rebuild does not fail to
    /// compile and does not log; it DELETES the field. So any host with an override on an
    /// `interactive_chat` step lost the authored chat background and the renderer fell back to a
    /// hardcoded `#0F172A`.
    ///
    /// And on the React Native path there was no such thing as "a host with no override": the wrapper's
    /// veto decoder turned the `__appdna_unhandled` sentinel — the reply meaning "this host registered
    /// no `onBeforeStepRender`" — into a real, all-nil `StepConfigOverride`. Every step of every flow
    /// therefore ran through this merger, and every `interactive_chat` step lost its background, in the
    /// DEFAULT integration.
    ///
    /// A merger that lists fields can only ever be as correct as the last person to add one remembered
    /// to be. This one cannot forget: `StepConfig`'s fields are `var`, and anything not assigned below
    /// is carried over by the copy.
    static func apply(_ override: StepConfigOverride?, to config: StepConfig) -> StepConfig {
        guard let override else { return config }
        var merged = config
        if let title = override.title { merged.title = title }
        if let subtitle = override.subtitle { merged.subtitle = subtitle }
        if let ctaText = override.ctaText { merged.cta_text = ctaText }
        // Only replaced when the override actually carries defaults. The rebuild assigned this
        // unconditionally, so an override that set ONLY a title also wiped a previous override's
        // field defaults.
        if let fieldDefaults = override.fieldDefaults {
            merged.field_defaults = fieldDefaults.mapValues { AnyCodable($0) }
        }
        // Host-supplied options.
        //
        // ⚠️ This is NOT another assignment like the four above. Those replace flat scalars on the
        // step; options live at `content_blocks[i].field_options`, one level down inside an array.
        // So it locates each named block by id and rebuilds THAT block's option list, leaving every
        // sibling block untouched. A merge that rebuilt the array from only the named blocks would
        // silently delete the rest of the step — invisible until an author noticed a missing block,
        // which is exactly why the fixture asserts the untouched siblings survive.
        //
        // Adds a second block-level override in the same pass. They compose: a step may
        // legitimately have host-supplied options on one block and a host-supplied route on
        // another, so this applies both rather than choosing between them.
        let hasBlockOverrides = !(override.fieldOptions?.isEmpty ?? true) || !(override.mapRoutes?.isEmpty ?? true)
        if hasBlockOverrides, let blocks = merged.content_blocks {
            merged.content_blocks = blocks.map { block in
                var copy = block
                if let replacement = override.fieldOptions?[block.id] {
                    copy.field_options = replacement
                }
                // The host's route is written into `field_config` under the SAME keys
                // the console authors, so the renderer has exactly one code path and a delegate
                // route cannot render differently from an authored one.
                if let route = override.mapRoutes?[block.id] {
                    var cfg = copy.field_config ?? [:]
                    if let polyline = route.polyline {
                        cfg["map_route_polyline"] = AnyCodable(polyline)
                        // A host that answered with a route outranks a `{{token}}` the author wired
                        // as the fallback. Clearing it here is what makes that ordering true —
                        // leaving it would let a stale variable win over a live answer.
                        cfg["map_route_variable"] = AnyCodable("")
                    }
                    if !route.stops.isEmpty {
                        cfg["map_stops"] = AnyCodable(route.stops.map { s -> [String: Any] in
                            var m: [String: Any] = ["lat": s.lat, "lng": s.lng]
                            if let t = s.title { m["title"] = t }
                            return m
                        })
                    }
                    copy.field_config = cfg
                }
                return copy
            }
        }
        return merged
    }
}

// MARK: - Paywall trigger skip resolver

/// Decides whether a `paywall_trigger` node presents its paywall or auto-skips, and where an
/// auto-skip routes. Extracted from `presentPaywallTrigger`'s Task closure — the closure is
/// unreachable from a test, which is why the chain was previously covered by a test that
/// re-implemented the ternaries instead of calling them.
enum PaywallTriggerSkipResolver {
    /// A trigger field is "set" only when it is a non-empty string; the console writes "" for cleared
    /// dropdowns, and "" must fall through the chain rather than route to a nonexistent node.
    static func nonEmpty(_ raw: Any?) -> String? {
        guard let s = raw as? String, !s.isEmpty else { return nil }
        return s
    }

    /// Default `true` matches the SDK contract: paywalls auto-skip for already-subscribed users
    /// unless the author explicitly opts out (upsell paywalls). Older flows that never authored the
    /// field resolve to nil → true.
    static func skipIfSubscribed(triggerData: [String: Any]?) -> Bool {
        triggerData?["skip_if_subscribed"] as? Bool ?? true
    }

    /// `skipTarget` is the resolver chain (on_subscribed_skip_target → on_success_target →
    /// nil, i.e. follow the legacy "continue" edge). It is resolved regardless of `present` because
    /// the runtime-lock skip routes through the same chain without consulting the
    /// subscription state.
    static func decision(
        triggerData: [String: Any]?,
        hasActiveSubscription: Bool
    ) -> (present: Bool, skipTarget: String?, reason: String?) {
        let target = nonEmpty(triggerData?["on_subscribed_skip_target"])
            ?? nonEmpty(triggerData?["on_success_target"])
        if skipIfSubscribed(triggerData: triggerData) && hasActiveSubscription {
            return (false, target, "user_already_subscribed")
        }
        return (true, target, nil)
    }

    /// Legacy `on_dismiss` enum → routeOutcome default behavior.
    static func legacyDismissDefault(_ legacyDismiss: String?) -> String {
        switch legacyDismiss {
        case "block": return "complete_flow"
        case "skip_to_end": return "complete_flow"
        case "continue": return "continue"
        default: return "continue"
        }
    }
}

/// The onboarding nav row's geometry, shared with its render test.
enum NavRowMetrics {
    /// The height of a row that shows: a control's (44), whatever the row carries.
    static let minHeight: CGFloat = 44
}
