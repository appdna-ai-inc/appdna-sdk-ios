import SwiftUI

// MARK: - Three-Zone Step Layout
//
// Apple HIG pattern: ScrollView.safeAreaInset(edge: .bottom) for pinned CTA.
// Background uses .background() modifier, content stays in normal safe area.

struct ThreeZoneStepLayout: View {
    /// Whether the window allows a split (`SurfaceLayout`).
    @SwiftUI.Environment(\.appdnaSurfaceMode) private var surfaceMode
    /// Placement rules: under rules 2 a zone whose blocks all hug is centred like every other narrow block; rules 1 keeps the
    /// leading edge such a zone has always had.
    @SwiftUI.Environment(\.appdnaPlacementRules) private var placementRules
    let blocks: [ContentBlock]
    let onAction: (_ action: String, _ actionValue: String?) -> Void
    @Binding var toggleValues: [String: Bool]
    var loc: ((String, String) -> String)? = nil
    var responses: [String: Any] = [:]
    var hookData: [String: Any]? = nil
    @Binding var inputValues: [String: Any]
    /// The presented step's id, so a `visibility_condition` naming a field on THIS step
    /// evaluates against what the control holds right now (`VisibilityScope`). Empty = no merge.
    var stepId: String = ""
    var currentStepIndex: Int = 0
    var totalSteps: Int = 1
    /// Fired by an interactive block; carries (blockId, action, value) to the step scope.
    var onInteract: (String, String, String?) -> Void = { _, _, _ in }
    /// Per-block field_config overrides pushed by the host delegate, layered at render time.
    var fieldConfigOverrides: [String: [String: Any]] = [:]
    /// Per-block replacement options from a refresh interaction, threaded to the renderer.
    var fieldOptionsOverrides: [String: [InputOption]] = [:]
    /**
     WHAT A TAP ON CONTENT SHOULD DO, besides dismissing the keyboard.

     🔴 The tap-anywhere gesture lives on the renderer OUTSIDE this layout, and it only ever fired
     for a tap that MISSED the content — five device runs, three gesture shapes. The consumer was
     never the ScrollView: it is the `.contentShape(Rectangle()).onTapGesture` below, which exists
     to dismiss the keyboard and sits above everything the blocks carry.

     🔴 And the splash case — the one the issue is actually about, a screen that is only an image —
     takes the `onlyCenterContent` branch, which had NO tap handler of any kind. So the gesture
     could not have worked there however it was attached outside: there was nothing to attach to.

     Handing the step's action to the handler that already RECEIVES the tap is the fix, on both
     branches. The default is a no-op, so a step that does not ask for it behaves as before.
     */
    var onContentTap: () -> Void = {}
    /// Raw-resolved block ids and the step's ONE layered list (consent-CTA gate).
    var rawResolvedIds: Set<String> = []
    var gateBlocks: [ContentBlock]? = nil
    /// `bottom_zone_floats`: the bottom zone floats over the scrolling content. The zone is a `safeAreaInset`,
    /// so the scroll already runs under it and insets its content by the zone's height (the last block scrolls clear);
    /// floating draws the fade behind it. Nil fade = none.
    var bottomZoneFloats: Bool = false
    var bottomZoneFade: StepPresentation.Fade? = nil
    /// `center_zone_fill`: the centre zone is centred in the space between the top zone and the bottom zone.
    var centerZoneFill: Bool = false
    /// `bottom_zone_edge`: the zone's fill, the line along its top and the shade above it. Nil = none, and no gap.
    @SwiftUI.Environment(\.appdnaBottomZoneEdge) private var bottomZoneEdge

    /// Scroll offset tracked for collapse_on_scroll blocks (Sprint 7).
    @State private var scrollOffset: CGFloat = 0
    /// The keyboard's cover, given to the scroll content as bottom room so a covered block can be scrolled above it.
    @StateObject private var keyboard = KeyboardOverlap()
    /// Keeps a Location field holding a Google answer in view with its logo (see the coordinator).
    @State private var stepScroll = AppDNAStepScrollCoordinator()

    var body: some View {
        let visible = blocks.filter {
            evaluateVisibilityCondition($0.visibility_condition, responses: responses, hookData: hookData,
                                        stepId: stepId, stepInputs: inputValues)
                // `empty_state.mode == hidden` hides the block (raw-pass blocks only).
                && !OnboardingStepPipeline.isHiddenByEmptyState($0, rawResolved: rawResolvedIds.contains($0.id))
                // Rules 4: a container left with no child takes no zone slot.
                && !OnboardingStepPipeline.isEmptiedContainer($0, isRawResolved: { b in rawResolvedIds.contains(b.id) }, rules: placementRules,
                                                              visibility: NestedVisibility(responses: responses, hookData: hookData,
                                                                                           stepId: stepId, stepInputs: inputValues))
        }
        let (topAll, centerAll, bottomBlocks) = Self.partitionBlocks(visible)
        // Decided on the step as authored, so the scroll shape below does not change when a split
        // lifts the hero out (a change of branch would rebuild the scroll and lose its position).
        let onlyCenterContent = topAll.isEmpty && !centerAll.isEmpty
        // On a wide window the step's hero (its leading visuals) takes the leading
        // pane; the copy, the inputs and the pinned CTA keep the trailing one.
        let partition = SurfaceLayout.onboardingSplit(
            topTypes: topAll.map(\.type.rawValue), centerTypes: centerAll.map(\.type.rawValue)
        )
        let splits = surfaceMode == .split && partition.splits
        let heroFromTop = !topAll.isEmpty
        let hero = splits ? Array((heroFromTop ? topAll : centerAll).prefix(partition.hero)) : []
        let topBlocks = splits && heroFromTop ? Array(topAll.dropFirst(partition.hero)) : topAll
        let centerBlocks = splits && !heroFromTop ? Array(centerAll.dropFirst(partition.hero)) : centerAll

        SurfaceSplitStack(canSplit: splits) {
            VStack(spacing: 12) {
                Spacer(minLength: 0)
                zoneRenderer(blocks: hero)
                Spacer(minLength: 0)
            }
        } main: { _ in
        Group {
            if onlyCenterContent {
                // Only center content — vertically centre it WHEN IT FITS, and scroll from the top
                // when it does not.
                //
                // 🔴 This branch was a bare `VStack { Spacer(); content; Spacer() }` at
                // `maxHeight: .infinity`, with no ScrollView. It was written for the small case the
                // comment names (a loading spinner), and it is correct for that. But a step whose
                // blocks all sit in the CENTER zone takes this branch too — a cross-sell screen,
                // for instance — and once that content is taller than the viewport the Spacers push
                // its top off-screen with nothing to scroll: "half the screen's content offset
                // toward the bottom", on every path that reaches the screen.
                //
                // `minHeight: geo.size.height` inside a ScrollView is the standard SwiftUI shape
                // for this: short content still centres exactly as before (the VStack is stretched
                // to the viewport and the Spacers split the slack), and tall content grows past it
                // and scrolls from the top instead of being centred into the void.
                GeometryReader { geo in
                    ScrollViewReader { scrollProxy in
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            zoneRenderer(blocks: centerBlocks)
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity, minHeight: geo.size.height)
                        // A splash is only centre content, and this branch had no tap
                        // handler at all. The Spacers are part of the shape, so a tap above or
                        // below the image counts as a tap on the screen, which is what an author
                        // turning on "tap anywhere" means.
                        .contentShape(Rectangle())
                        .onTapGesture {
                            UIApplication.shared.sendAction(
                                #selector(UIResponder.resignFirstResponder),
                                to: nil, from: nil, for: nil
                            )
                            onContentTap()
                        }
                        .appdnaStepScrollContent(stepScroll)
                    }
                    .appdnaStepScroll(stepScroll, scrollProxy)
                    }
                }
            } else {
                if centerZoneFill && !centerBlocks.isEmpty {
                    // The space above the bottom zone (its `safeAreaInset` is already out of this height), read without the
                    // keyboard, which the scroll ignores too: opening it must not move the group.
                    GeometryReader { geo in
                        topAndCenterScroll(top: topBlocks, center: centerBlocks, fillHeight: geo.size.height)
                    }
                    .ignoresSafeArea(.keyboard, edges: .bottom)
                } else {
                    topAndCenterScroll(top: topBlocks, center: centerBlocks, fillHeight: nil)
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if !bottomBlocks.isEmpty {
                VStack(spacing: 8) {
                    zoneRenderer(blocks: bottomBlocks)
                }
                .padding(.bottom, 8)
                .modifier(BottomZoneEdgeLayer(edge: bottomZoneEdge, splits: splits))
                // the fade behind a floating zone: clear `height` above the zone's top to the colour at the
                // step's foot (under the home indicator too), full width, taking no taps. Android / console same.
                .background(alignment: .bottom) {
                    if bottomZoneFloats, let fade = bottomZoneFade {
                        LinearGradient(colors: [Color(hex: fade.color).opacity(0), Color(hex: fade.color)],
                                       startPoint: .top, endPoint: .bottom)
                            .padding(.top, -fade.height)
                            .padding(.horizontal, -200)
                            .ignoresSafeArea(edges: .bottom)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                            .accessibilityIdentifier("onboarding.bottom_zone_fade")
                    }
                }
            }
        }
        }
    }

    /// Top content scrollable, the centre zone below it: 32 under it, or with `fillHeight` in the middle of what it leaves.
    @ViewBuilder
    private func topAndCenterScroll(top: [ContentBlock], center: [ContentBlock], fillHeight: CGFloat?) -> some View {
        // Normal: top content scrollable, center below it
        // The reader publishes "bring this into view" to the blocks (a Location field holding a
        // Google answer uses it to keep its logo on screen above the pinned zone).
        ScrollViewReader { scrollProxy in
        ScrollView(showsIndicators: false) {
            VStack(spacing: fillHeight == nil ? 12 : 0) {
                if !top.isEmpty {
                    zoneRenderer(blocks: top, scrollOffset: scrollOffset)
                        .padding(.top, 16)
                }
                if !center.isEmpty {
                    if fillHeight != nil {
                        // Two spacers share the slack equally; the upper one never goes under the gap drawn unset.
                        Spacer(minLength: top.isEmpty ? 20 : 32)
                        zoneRenderer(blocks: center, scrollOffset: scrollOffset)
                        Spacer(minLength: 0)
                    } else {
                        zoneRenderer(blocks: center, scrollOffset: scrollOffset)
                            .padding(.top, 20)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: fillHeight, alignment: PlacementRules.centres(placementRules) ? .top : .topLeading)
            .contentShape(Rectangle())
            .onTapGesture {
                UIApplication.shared.sendAction(
                    #selector(UIResponder.resignFirstResponder),
                    to: nil, from: nil, for: nil
                )
                // This handler is what a tap ON CONTENT reaches; the renderer's
                // own gesture only ever saw the taps that missed it.
                onContentTap()
            }
            .appdnaStepScrollContent(stepScroll)
            // Room under the content while the keyboard is up: the scroll view ignores the keyboard (so a
            // focused field never moves the form), so without it a Continue under the keyboard could not be
            // scrolled into view and the user was stuck on the step.
            .padding(.bottom, keyboard.height)
        }
        .appdnaStepScroll(stepScroll, scrollProxy)
        }
        .coordinateSpace(name: "stepScroll")
        // Scroll offset tracker as overlay — doesn't participate in
        // VStack layout, so it can't push content or interfere with
        // keyboard avoidance scroll positioning.
        .overlay(alignment: .top) {
            GeometryReader { geo in
                Color.clear.preference(
                    key: ScrollOffsetPrefKey.self,
                    value: -geo.frame(in: .named("stepScroll")).minY
                )
            }
            .frame(height: 0)
        }
        .onPreferenceChange(ScrollOffsetPrefKey.self) { value in
            scrollOffset = value
        }
        .scrollDismissesKeyboardCompat()
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }

    @ViewBuilder
    private func zoneRenderer(blocks: [ContentBlock], scrollOffset: CGFloat = 0) -> some View {
        ContentBlockRendererView(
            blocks: blocks,
            onAction: onAction,
            toggleValues: $toggleValues,
            loc: loc,
            responses: responses,
            hookData: hookData,
            inputValues: $inputValues,
            stepId: stepId,
            currentStepIndex: currentStepIndex,
            totalSteps: totalSteps,
            isZoneManaged: true,
            scrollOffset: scrollOffset,
            onInteract: onInteract,
            fieldConfigOverrides: fieldConfigOverrides,
            fieldOptionsOverrides: fieldOptionsOverrides,
            rawResolvedIds: rawResolvedIds,
            gateBlocks: gateBlocks ?? blocks
        )
        // Use ~8% of screen width for responsive margins across all devices
        // The ONE definition of the step's horizontal inset, shared with the full-bleed modifier
        // that has to cancel it. A constant there and a formula here is how a background
        // "reaching the screen edges" stopped eleven points short.
        // Read from the pane the renderer is in (`StepHorizontalInset`), not from this view's own
        // environment: in a split the two differ.
        .modifier(StepHorizontalInset())
    }

    static func partitionBlocks(_ blocks: [ContentBlock]) -> (top: [ContentBlock], center: [ContentBlock], bottom: [ContentBlock]) {
        var top: [ContentBlock] = []
        var center: [ContentBlock] = []
        var bottom: [ContentBlock] = []
        for block in blocks {
            let effectiveZone = block.zone ?? block.vertical_align ?? "top"
            switch effectiveZone {
            case "center": center.append(block)
            case "bottom": bottom.append(block)
            default: top.append(block)
            }
        }
        return (top, center, bottom)
    }
}

// MARK: - Scroll offset tracking

private struct ScrollOffsetPrefKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

/// The step's side inset, a fraction of the width of the column or pane the content is in.
struct StepHorizontalInset: ViewModifier {
    @SwiftUI.Environment(\.appdnaSurfaceSize) private var surfaceSize
    @SwiftUI.Environment(\.appdnaContentPadding) private var contentPadding
    func body(content: Content) -> some View {
        content.padding(.horizontal, CGFloat(BlockFullBleed.stepHorizontalInset(screenWidth: Double(SurfaceMetrics.width(surfaceSize)), contentPadding: contentPadding)))
    }
}

/// the flow's `settings.content_padding` / `settings.block_spacing`, published by the onboarding renderer. Nil
/// (every other surface, and a flow that sets neither) = the inset and the 12pt gap this always drew.
private struct AppDNAContentPaddingKey: EnvironmentKey { static let defaultValue: Double? = nil }
private struct AppDNABlockSpacingKey: EnvironmentKey { static let defaultValue: Double? = nil }
/// the bottom zone's top edge of the step on screen, published by the flow host.
private struct AppDNABottomZoneEdgeKey: EnvironmentKey { static let defaultValue: StepPresentation.ZoneEdge? = nil }

extension EnvironmentValues {
    var appdnaContentPadding: Double? {
        get { self[AppDNAContentPaddingKey.self] }
        set { self[AppDNAContentPaddingKey.self] = newValue }
    }
    var appdnaBottomZoneEdge: StepPresentation.ZoneEdge? {
        get { self[AppDNABottomZoneEdgeKey.self] }
        set { self[AppDNABottomZoneEdgeKey.self] = newValue }
    }
    var appdnaBlockSpacing: Double? {
        get { self[AppDNABlockSpacingKey.self] }
        set { self[AppDNABlockSpacingKey.self] = newValue }
    }
}

/// The bottom zone's top edge: a fill from the edge to the screen's bottom (under the home indicator), a line along the edge
/// and a shade above it, each across the screen's width (in a split, the pane's). Behind the zone's blocks and over the
/// scrolling content, taking no height and no taps; the first block sits `topPadding` below. Android / console same.
struct BottomZoneEdgeLayer: ViewModifier {
    let edge: StepPresentation.ZoneEdge?
    let splits: Bool
    /// The zone's own width: what the glow's ellipse is measured against.
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        if let edge {
            content
                .padding(.top, edge.topPadding)
                .frame(maxWidth: .infinity)
                .background(GeometryReader { g in
                    Color.clear.onAppear { width = g.size.width }.onChange(of: g.size.width) { width = $0 }
                })
                .background(alignment: .top) { layers(edge) }
        } else {
            content
        }
    }

    /// The column is at most 560 points wide on a wide window: reach past it to the screen's edges.
    private var bleed: CGFloat { splits ? 0 : -600 }

    private func layers(_ edge: StepPresentation.ZoneEdge) -> some View {
        ZStack(alignment: .top) {
            if let fill = edge.fill {
                Color(hex: fill)
                    .ignoresSafeArea(edges: .bottom)
                    .accessibilityIdentifier("onboarding.bottom_zone_fill")
            }
            if let shade = edge.shade {
                ZoneGlow(color: Color(hex: shade.color), height: shade.height, width: width)
                    .accessibilityIdentifier("onboarding.bottom_zone_shade")
            }
            if let line = edge.line {
                Rectangle()
                    .fill(Color(hex: line.color))
                    .frame(height: line.thickness)
                    .accessibilityIdentifier("onboarding.bottom_zone_line")
            }
        }
        .padding(.horizontal, bleed)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/**
 The shade on the pinned area's edge: a soft glow, not a band. Half an ellipse centred on the middle of the edge, 1.2 screen widths to
 each side and the authored height up, strongest in the middle and eased out to nothing; under the edge it runs out within `below`, so
 the content and the pinned area meet without a step. Android `ZoneGlow`, console `zoneGlow` same. Laid out 0 high at the edge.
 */
struct ZoneGlow: View {
    let color: Color
    let height: CGFloat
    let width: CGFloat

    static let reach: CGFloat = 1.2
    /// (1 - r) ^ 1.5 at even steps out from the middle: how much of the colour is left.
    static let stops: [(CGFloat, Double)] = [(0, 1), (0.2, 0.72), (0.4, 0.465), (0.6, 0.253), (0.8, 0.089), (1, 0)]
    static func below(_ height: CGFloat) -> CGFloat { min(height / 4, 24) }

    var body: some View {
        let under: CGFloat = Self.below(height)
        ZStack {
            half(height).frame(height: height, alignment: .top).clipped().offset(y: -height / 2)
            half(under).frame(height: under, alignment: .bottom).clipped().offset(y: under / 2)
        }
        .frame(height: 0)
    }

    /// A circle of the half's own height, stretched sideways about its middle.
    private func half(_ h: CGFloat) -> some View {
        let stretch: CGFloat = max(width * Self.reach / h, 1)
        let gradient = Gradient(stops: Self.stops.map { Gradient.Stop(color: color.opacity($0.1), location: $0.0) })
        return RadialGradient(gradient: gradient, center: .center, startRadius: 0, endRadius: h)
            .frame(width: h * 2, height: h * 2)
            .scaleEffect(x: stretch, y: 1)
            .frame(maxWidth: .infinity)
    }
}
