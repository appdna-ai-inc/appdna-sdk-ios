import SwiftUI
import MapKit
import PhotosUI

/// How a Multi-buttons group splits its children into rows.
///
/// Pure so the layout rule is asserted by a test and a shared fixture rather than by eye: the bugs
/// this element exists to fix were all layout rules only a screenshot could check.
/// Returns the number of buttons on each row, in order. Mirrors Android `multiButtonRowPlan`.
func multiButtonRowPlan(childCount: Int, perRow: Int) -> [Int] {
    if childCount <= 0 { return [] }
    let n = min(3, max(1, perRow))
    let full = childCount / n
    let rest = childCount % n
    return Array(repeating: n, count: full) + (rest > 0 ? [rest] : [])
}

/// Whether a button should stretch to the width it is offered.
///
/// A button hardcoded `.frame(maxWidth: .infinity)` on iOS, `fillMaxWidth()` on Android and
/// `w-full` in the console preview, so `element_width: "auto"` — the one value that means "be as
/// wide as your label" — was ignored on all three. The author could size a button OR centre it,
/// never both: at a fixed width the block was constrained, and at `auto` it silently filled the row.
/// A "show more" button authored `auto` + `center` rendered edge-to-edge.
///
/// `auto` is the ONLY value that stops the fill. Unset keeps filling (every published CTA relies on
/// it), `fill`/`100%` obviously fill, and a px/% width has already constrained the parent, so
/// filling THAT is what makes the button exactly as wide as authored. Mirrors Android
/// `buttonFillsWidth`.
func buttonFillsWidth(_ elementWidth: String?) -> Bool { elementWidth != "auto" }

/// Whether a `list` fills its row: any authored width except `auto`. Unset keeps the list hugging its rows, as
/// it always has; a width means the author sized the list, and its card has to cover that size.
func listFillsWidth(_ elementWidth: String?) -> Bool {
    guard let size = SizeValue.parse(elementWidth) else { return false }
    if case .auto_ = size { return false }
    return true
}

/// The width of a button's AUTHORED border, in points.
///
/// Pure because the bug was a hardcoded constant nobody could see: all three surfaces stroked a
/// fixed 1.5 of the BACKGROUND colour, and only for `outline`. A filled button with border width 40
/// and a yellow border therefore drew nothing, and the two controls looked broken because they were
/// never read. Returning 0 means "no ring", which is what an unauthored non-outline button gets —
/// so no already-published flow changes. Mirrors Android `authoredButtonBorderWidth`.
func authoredButtonBorderWidth(_ authored: Double?, variant: String?, hasColour: Bool = false) -> Double {
    if let authored { return max(0, authored) }
    /*
     * 🔴 AN AUTHORED COLOUR IMPLIES A VISIBLE BORDER.
     *
     * "Border color" and "Border width" are two separate controls, and the width's input is empty
     * by default. So an author who picked a border colour and did not then find and fill the
     * second box got NOTHING drawn — on the device and in the console mock alike — and reported
     * the colour as a dead control. It was not dead; it was waiting on a number nobody mentioned.
     *
     * 1.5 is the same hairline an `outline` button rings itself with, so a filled button with a
     * colour now looks like the outline variant's border rather than inventing a new weight.
     */
    if hasColour { return 1.5 }
    return variant == "outline" ? 1.5 : 0
}

/// The hex of a button's authored border colour, or nil to fall back to its own colour.
///
/// Blank counts as unset: the console's ColorPicker writes an empty string for "transparent", and
/// treating that as a real colour would stroke a ring in nothing and hide the fill's own outline.
/// Mirrors Android `authoredButtonBorderColorHex`.
func authoredButtonBorderColorHex(_ authored: String?) -> String? {
    guard let authored, !authored.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
    return authored
}

/// How much EMPTY column a short last row puts on each side of itself.
///
/// A short row cannot be centred by spacers alone while its children are free to grow: a button
/// takes the width it is offered, so a lone child in an `HStack` with `Spacer()`s still spans the
/// whole row and "center" renders identically to "stretch". Android's Roborazzi golden caught
/// exactly that — two settings, one image — so both platforms now pin the child to ONE COLUMN and
/// let the spacers centre it, which also lines the short row up UNDER the buttons above it.
///
/// Returns the weight for ONE side (half the missing columns), or 0 when the row is full or the
/// author asked for stretch. Mirrors Android `multiButtonFillerWeight`.
func multiButtonFillerWeight(rowSize: Int, perRow: Int, stretchLastRow: Bool) -> CGFloat {
    let n = min(3, max(1, perRow))
    if stretchLastRow || rowSize >= n || rowSize <= 0 { return 0 }
    return CGFloat(n - rowSize) / 2
}

/// Placeholder shown where a summary stat's value could not be resolved.
let unresolvedStatPlaceholder = "\u{2014}"

/// One summary stat, made safe to render.
///
/// Returns nil only when the card would say nothing at all. Mirrors Android
/// `sanitizeSummaryStat` in ContentBlockRenderer.kt — the two must agree, because a stat that
/// renders on one platform and vanishes on the other is exactly the class of bug this came from.
func sanitizeSummaryStat(_ stat: [String: Any]) -> [String: Any]? {
    let valueUnresolved = (stat["value"] as? String)?.contains("{{") == true
    let labelUnresolved = (stat["label"] as? String)?.contains("{{") == true
    let hasLabel = !((stat["label"] as? String) ?? "").trimmingCharacters(in: .whitespaces).isEmpty
    if valueUnresolved && (labelUnresolved || !hasLabel) { return nil }
    if !valueUnresolved && !labelUnresolved { return stat }
    var next = stat
    if valueUnresolved { next["value"] = unresolvedStatPlaceholder }
    if labelUnresolved { next.removeValue(forKey: "label") }
    return next
}

/// The rows of a Multi-buttons group.
///
/// Its own view because it needs ONE piece of state: the group's width. A short last row is centred
/// by pinning its children to a single column and letting the spacers take the rest, and a column
/// is `(width - gap * (perRow - 1)) / perRow` — which nothing can know until the group is laid out.
/// Free-growing children with spacers do NOT centre: the button takes the whole row and "center"
/// becomes pixel-identical to "stretch", which is the bug Android's golden caught.
///
/// Before the first measurement every child falls back to `maxWidth: .infinity`, so the group is
/// never narrower than it should be for a frame — it just is not column-aligned for that one pass.
struct MultiButtonsRows<Cell: View>: View {
    let rows: [[ContentBlock]]
    let perRow: Int
    let gap: CGFloat
    let stretchLastRow: Bool
    @ViewBuilder let cell: (ContentBlock) -> Cell

    @State private var groupWidth: CGFloat = 0

    private var columnWidth: CGFloat {
        guard groupWidth > 0, perRow > 0 else { return 0 }
        return max(0, (groupWidth - gap * CGFloat(perRow - 1)) / CGFloat(perRow))
    }

    var body: some View {
        VStack(spacing: gap) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, rowChildren in
                let pinToColumn = multiButtonFillerWeight(
                    rowSize: rowChildren.count, perRow: perRow, stretchLastRow: stretchLastRow
                ) > 0 && columnWidth > 0
                HStack(spacing: gap) {
                    if pinToColumn { Spacer(minLength: 0) }
                    ForEach(rowChildren) { child in
                        if pinToColumn {
                            cell(child).frame(width: columnWidth)
                        } else {
                            cell(child).frame(maxWidth: .infinity)
                        }
                    }
                    if pinToColumn { Spacer(minLength: 0) }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .background(
            GeometryReader { geo in
                Color.clear.preference(key: MultiButtonsWidthKey.self, value: geo.size.width)
            }
        )
        .onPreferenceChange(MultiButtonsWidthKey.self) { groupWidth = $0 }
    }
}

private struct MultiButtonsWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// Publishes the width a row's percentage children resolve against (`rowPercentContainer`): the row
/// takes the width it is offered, measures it, and hands its children that width, shrunk so the
/// percentages, the fixed children and the gaps fit. Used only for a horizontal row holding a percentage.
struct RowPercentScope: ViewModifier {
    let budget: (reserved: CGFloat, fractionSum: CGFloat)?
    let alignment: Alignment
    @State private var inner: CGFloat = 0
    @ViewBuilder func body(content: Content) -> some View {
        if let budget {
            content
                .environment(\.appdnaContainerWidth, rowPercentContainer(inner: inner, reserved: budget.reserved, fractionSum: budget.fractionSum))
                .frame(maxWidth: .infinity, alignment: alignment)
                // Read the width straight off the geometry. Inside the real step (OnboardingFlowHost), a preference
                // carrying it reached `onPreferenceChange` once, as 0, and never again (measured), so `inner` stayed 0, the
                // percentage fell back to a fraction of the whole column and the row pushed the step about 27 pt wider.
                .background(GeometryReader { geo in
                    Color.clear
                        .onAppear { inner = geo.size.width }
                        .onChange(of: geo.size.width) { inner = $0 }
                })
        } else {
            content
        }
    }
}

/// Carries the measured container width up from the renderer's own layout.
private struct ContainerWidthPrefKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// The outer full-width box a width-constrained block aligns inside.
///
/// Applied OUTSIDE the sizing frame, which is the whole point: `BlockPositionModifier` runs inside
/// it, where a block already constrained to 300pt has no room left to move. Only wraps when the
/// block is both width-constrained and names an alignment, so nothing else changes shape.
struct OuterAlignmentBoxModifier: ViewModifier {
    let elementWidth: String?
    let horizontalAlign: String?

    func body(content: Content) -> some View {
        if needsOuterAlignmentBox(elementWidth: elementWidth, horizontalAlign: horizontalAlign) {
            content.frame(maxWidth: .infinity, alignment: outerAlignment(horizontalAlign))
        } else {
            content
        }
    }

    private func outerAlignment(_ align: String?) -> Alignment {
        Alignment(horizontal: RatingAlignLook.horizontal(align), vertical: .center)
    }
}

// MARK: - Content Block Renderer

/**
 Where in the step this map is being drawn.

 The same block renders in three places and two of them are NOT inside the step's padded column, so
 two of its decisions move with the placement rather than being read off the block:

 - **full-bleed** cancels the step's horizontal padding. In an anchored strip or behind the content
   there is no padding to cancel, so applying it would push the map 20pt OFF each edge — the same
   negative-inset shape that once crashed the whole step on Android.
 - **corner radius** defaults to 12 for a card in a column and to 0 for a map meant to meet the
   screen edges. An author who set a radius still gets it; only the default moves.

 Mirrors `MapPlacement` in ContentBlockRenderer.kt case for case.
 */
enum MapPlacement: String {
    case inline
    case backdrop
    case anchorTop = "anchor_top"
    case anchorBottom = "anchor_bottom"
}

/**
 Where in the step this map sits, from the block alone.

 `fullscreen` WINS over `map_anchor` rather than combining with it — a map cannot be both the
 background and a strip at one edge, and picking one is better than drawing two. Mirrored by
 `mapPlacement()` (Kotlin) and `mapPlacementOf` (TypeScript), and pinned by the shared fixtures so
 the three cannot drift.
 */
internal func mapPlacementOf(_ block: ContentBlock) -> MapPlacement {
    if (mapCfg(block, "map_height_mode") as? String) == "fullscreen" { return .backdrop }
    switch mapCfg(block, "map_anchor") as? String {
    case "top": return .anchorTop
    case "bottom": return .anchorBottom
    default: return .inline
    }
}

/**
 The map's drawn height, from whichever sizing mode the author chose.

 At file scope and `internal` so the shared-fixture runner drives THIS function rather than a copy
 of the switch: a runner-local copy would agree with the fixture forever while the renderer drifted
 underneath it, which is precisely the failure the fixtures exist to catch.

 `aspect` resolves against a 390pt reference width rather than the live container width, which is
 not known here without a `GeometryReader` that would change how the block lays out inside the step.
 390 is the width the console previews at and the width Android uses, so all three agree.

 Mirrored by `mapHeightPx` (Kotlin) and `resolveMapHeight` (TypeScript).
 */
internal func mapResolvedHeight(_ block: ContentBlock) -> CGFloat {
    switch (mapCfg(block, "map_height_mode") as? String) ?? "fixed" {
    case "aspect":
        let ratio = (mapCfg(block, "map_aspect") as? String) ?? "16:9"
        let parts = ratio.split(separator: ":").compactMap { Double($0) }
        guard parts.count == 2, parts[0] > 0 else { return 220 }
        return CGFloat(390.0 * parts[1] / parts[0])
    case "fill":
        // "Fill the step" is a tall block, not an unbounded one: a greedy `maxHeight: .infinity`
        // inside the step's scrolling stack collapses every sibling to nothing.
        return 520
    case "fullscreen":
        // The height the BACKDROP static image is requested at, not the height it
        // is laid out at (the layout fills the step). 844 is the logical height of the reference
        // device the console previews at, so all three implementations ask for the same picture.
        return 844
    default:
        return CGFloat(mapDouble(block, "map_height") ?? 220)
    }
}

/// The ink of unstyled text: a `text` or `heading` block with no `style.color`, a form field's label with
/// no `field_style.label_color`, the typed text, placeholder and cursor of an unstyled text input, and the
/// onboarding step's chrome (back, close, Skip). Picked from what is behind the block, by the light-or-dark call the
/// Google logo makes (`GoogleMapsAttribution.needsLightInk`): on a light surface, dark (black text, and
/// `#374151` for a label); on a dark, gradient or image surface, white, and `#E5E7EB` for a label.
/// Authored colours always win. The Kotlin twin is `UnstyledInk` in `ContentBlockRenderer.kt`.
enum UnstyledInk {
    static let lightLabelHex = "#374151"
    static let darkLabelHex = "#E5E7EB"

    static func text(behind: GoogleMapsAttribution.Backdrop, darkAppearance: Bool) -> Color {
        GoogleMapsAttribution.needsLightInk(on: behind, darkAppearance: darkAppearance) ? .white : .black
    }

    static func label(behind: GoogleMapsAttribution.Backdrop, darkAppearance: Bool) -> Color {
        Color(hex: GoogleMapsAttribution.needsLightInk(on: behind, darkAppearance: darkAppearance) ? darkLabelHex : lightLabelHex)
    }

    /// An unstyled text input's typed text and placeholder: the light-appearance system colours on a light
    /// surface (what a light appearance always drew), white on a dark one. Shared with the password field.
    static func input(behind: GoogleMapsAttribution.Backdrop, darkAppearance: Bool) -> UnstyledPasswordField.Palette {
        UnstyledPasswordField.palette(behind: behind, darkAppearance: darkAppearance)
    }

    /// An unstyled text input's cursor: white on a dark surface, the system tint on a light one.
    static func cursor(behind: GoogleMapsAttribution.Backdrop, darkAppearance: Bool) -> UIColor? {
        GoogleMapsAttribution.needsLightInk(on: behind, darkAppearance: darkAppearance) ? .white : nil
    }

    /// The step chrome (back, close, Skip) on a dark, gradient or image step.
    static let darkChrome = Color.white.opacity(0.7)

    /// The step chrome on a light step, in any system appearance: a fixed colour, the one `.secondary` resolves to in a
    /// light appearance. `.secondary` itself follows the device, so in dark mode it drew a pale grey on an authored white.
    static let lightChrome = Color(red: 60.0 / 255, green: 60.0 / 255, blue: 67.0 / 255).opacity(0.6)

    /// The ink for an element's own authored fill: light on a dark fill, dark on a light one. Nil when the element has
    /// no opaque fill of its own, so the caller takes the surface behind it.
    static func onFill(_ hex: String?) -> Color? {
        let bg = hex?.trimmingCharacters(in: .whitespaces) ?? ""
        guard !bg.isEmpty, !["transparent", "clear"].contains(bg.lowercased()) else { return nil }
        return GoogleMapsAttribution.needsLightInk(on: .plain(hex: bg), darkAppearance: false) ? .white : .black
    }
}

struct ContentBlockRendererView: View {
    /// The surface column's size (`SurfaceColumn`): the step inset, a full bleed and a section's
    /// height extent resolve against it rather than the screen.
    @SwiftUI.Environment(\.appdnaSurfaceSize) var surfaceSize
    /// The width this renderer is laid out in, measured once and handed to every child.
    @State private var measuredContainerWidth: CGFloat = 0
    /// Per block id: how far the block's slot sits from the top and bottom of the window, for a
    /// background authored to reach the screen edge vertically (`background_bleed_top/_bottom: "edge"`).
    @State private var bleedEdges: [String: BleedEdgeDistances] = [:]

    let blocks: [ContentBlock]
    let onAction: (_ action: String, _ actionValue: String?) -> Void
    @Binding var toggleValues: [String: Bool]
    var loc: ((String, String) -> String)? = nil
    /// Step responses collected so far (for visibility conditions & bindings).
    var responses: [String: Any] = [:]
    /// Hook data from `onBeforeStepRender` (for visibility conditions & bindings).
    var hookData: [String: Any]? = nil
    /// Input values for form input blocks. Key = field_id, Value = field value.
    @Binding var inputValues: [String: Any]
    /// The presented step's id, so a `visibility_condition` naming a field on THIS step
    /// evaluates against what the control holds right now (`VisibilityScope`). Empty = no merge,
    /// which is what Screens, SDUI and option sheets get.
    var stepId: String = ""
    /// Current step index in the onboarding flow (0-based). Used for auto-binding page_indicator and progress_bar.
    var currentStepIndex: Int = 0
    /// Total number of steps in the onboarding flow. Used for auto-binding progress_bar.
    var totalSteps: Int = 1
    /// When true, vertical_align is handled by the parent ThreeZoneStepLayout (zone partitioning),
    /// so BlockPositionModifier should not map vertical_align to frame alignment.
    var isZoneManaged: Bool = false
    /// the flow's `settings.content_padding` (the inset a full bleed cancels) and `settings.block_spacing` (the
    /// gap between a ZONE's top-level blocks; a nested container keeps 12).
    @SwiftUI.Environment(\.appdnaContentPadding) private var contentPadding
    @SwiftUI.Environment(\.appdnaBlockSpacing) private var blockSpacing
    /// Scroll offset from parent ScrollView — used for collapse_on_scroll blocks (Sprint 7).
    var scrollOffset: CGFloat = 0
    /// Fired by an interactive block; carries (blockId, action, value) to the step scope.
    var onInteract: (String, String, String?) -> Void = { _, _, _ in }
    /// Per-block field_config overrides (from `ElementInteractionResult.fieldConfigPatches`),
    /// folded onto the resolved block at render time.
    var fieldConfigOverrides: [String: [String: Any]] = [:]
    /// Per-block replacement options from a refresh interaction, layered at read time.
    var fieldOptionsOverrides: [String: [InputOption]] = [:]
    /// Where in the step a Map block is being drawn. See `MapPlacement`.
    var mapPlacement: MapPlacement = .inline
    /// Ids of blocks (any depth) the onboarding raw host-data pass produced. Those are
    /// drawn AS RESOLVED: no view-level template pass, lookup-only `loc()` (the router's), markers
    /// honoured. Screens/SDUI pass nothing and keep today's view-level whitelist pass.
    var rawResolvedIds: Set<String> = []
    /// The step's ONE layered block list, for the consent-CTA colour gate (a zone
    /// renderer only holds its own zone's blocks). Nil → this renderer's `blocks`.
    var gateBlocks: [ContentBlock]? = nil
    /// True when the caller has already decided which of `blocks` are drawn (a carousel hands each page the result of
    /// `OnboardingStepPipeline.visibleChildren`), so this renderer does not judge their own `visibility_condition` a second
    /// time. Below placement rules 4 a carousel page is drawn whatever its condition (every child is, in every container);
    /// judging it here, against answers the page is not handed, drew a blank page.
    var ownConditionsJudged: Bool = false
    /// Set by a parent renderer on a raw-resolved block, so NESTED renderers (carousel
    /// pages, option sheets) never re-scan resolved strings either.
    @SwiftUI.Environment(\.appdnaRawResolved) private var envRawResolved: Bool
    /// Placement rules of the flow being drawn: under rules 2 a stack child's authored width is honoured.
    @SwiftUI.Environment(\.appdnaPlacementRules) private var placementRules: Int
    /// Where these blocks are drawn: `.onboarding` under a step router, `.other` on a Screen.
    @SwiftUI.Environment(\.appdnaTemplateSurface) private var templateSurface: TemplateSurface
    /// The onboarding step's interaction channel (nil on Screens / SDUI and inside
    /// option sheets). Authoritative for `refresh_step` buttons when set.
    @SwiftUI.Environment(\.appdnaStepInteraction) private var stepInteraction: StepInteraction?
    /// The step's live validation: a field it refuses draws the CTA disabled; a tap waiting on a check spins it.
    @SwiftUI.Environment(\.appdnaRemoteValidation) private var remoteValidation: RemoteValidationEnv?
    /// The onboarding step's `add_widget` channel (nil on Screens / SDUI and inside every sheet). When
    /// set, an `add_widget` button hands it the decoded block; when nil, the button takes the ordinary
    /// action path, which advances and keeps the step's answers.
    @SwiftUI.Environment(\.appdnaWidgetAction) private var widgetAction: WidgetActionChannel?
    /// What is drawn behind these blocks, and the appearance: the ink of unstyled text (`UnstyledInk`).
    @SwiftUI.Environment(\.googleAttributionBackdrop) private var inkBackdrop
    @SwiftUI.Environment(\.colorScheme) private var inkScheme


    /// Was this block produced by the raw pass (directly, or inside a raw-resolved parent)?
    private func isRawResolved(_ block: ContentBlock) -> Bool {
        envRawResolved || rawResolvedIds.contains(block.id)
    }

    /// A container's children (row / stack / section background) minus any child whose
    /// `empty_state.mode == hidden`. The top-level list filters in `body`; containers render
    /// their children with `renderBlock(child)` directly, which skipped the filter, so a nested
    /// `hide_when_empty` Select still drew.
    ///
    /// under placement rules 4 a child's `visibility_condition` applies too, against the same answers as the step's
    /// own blocks (`nestedVisibility`). Below 4 every child is drawn, as before.
    private func containerChildren(_ block: ContentBlock) -> [ContentBlock] {
        OnboardingStepPipeline.visibleChildren(of: block, isRawResolved: isRawResolved,
                                               rules: placementRules, visibility: nestedVisibility)
    }

    /// the answers a nested condition is judged by: the ones `body` judges this renderer's own blocks by.
    private var nestedVisibility: NestedVisibility {
        NestedVisibility(responses: responses, hookData: hookData, stepId: stepId, stepInputs: inputValues)
    }

    var body: some View {
        let visibleBlocks = blocks.filter { block in
            (ownConditionsJudged || evaluateVisibilityCondition(
                block.visibility_condition,
                responses: responses,
                hookData: hookData,
                stepId: stepId,
                stepInputs: inputValues
            ))
            // `empty_state.mode == hidden` hides the whole block (raw-pass blocks only).
            && !OnboardingStepPipeline.isHiddenByEmptyState(block, rawResolved: isRawResolved(block))
            // Rules 4: a row / stack / carousel / multi-buttons group left with no child takes no space or gap.
            && !OnboardingStepPipeline.isEmptiedContainer(block, isRawResolved: isRawResolved,
                                                          rules: placementRules, visibility: nestedVisibility)
        }
        // Entrance animation cap: max 10 animated blocks per step
        let animatedBlockIds: Set<String> = {
            var ids = Set<String>()
            for block in visibleBlocks {
                if ids.count >= 10 { break }
                if let anim = block.entrance_animation, anim.type != "none" {
                    ids.insert(block.id)
                }
            }
            return ids
        }()

        // The gap above each block is `StepBlockGap`: 12, except that a spacer or a divider takes none (as the console
        // draws them), so their own height or margin is the whole gap. An authored `settings.block_spacing` (zone-managed
        // steps) is every gap after the first block, spacers and dividers included (Android same).
        VStack(spacing: 0) {
            ForEach(Array(visibleBlocks.enumerated()), id: \.element.id) { blockIndex, block in
                let shouldAnimate = animatedBlockIds.contains(block.id)
                // Fold any host-pushed field_config overrides onto the resolved block
                // UNCONDITIONALLY (resolveBlockBindings early-returns raw blocks with no bindings/templates —
                // which is every element — so the merge cannot live inside it). Empty overrides = no-op.
                let isRaw = isRawResolved(block)
                let resolvedBlock = isRaw
                    // Already resolved (and layered) by the step pipeline; only a sheet's
                    // deferred `sheet_step_paths` remain, against this renderer's own inputs.
                    ? OnboardingStepPipeline.applySheetStepPaths(block, stepInputs: inputValues)
                    : resolvedFieldOptions(
                        resolvedFieldConfig(
                            resolveBlockBindings(block, hookData: hookData, responses: responses),
                            fieldConfigOverrides
                        ),
                        fieldOptionsOverrides
                    )
                // One shared rule with the Kotlin, which decoded both keys and acted on
                // neither. `collapse_threshold` is how many points of scroll it takes; 50 is what
                // shipped here, and a zero or negative one would divide by zero.
                let shouldCollapse = resolvedBlock.collapse_on_scroll == true
                let collapseProgress = CGFloat(BlockCollapseOnScroll.progress(
                    enabled: shouldCollapse,
                    scrollOffset: Double(scrollOffset),
                    threshold: cfgDouble(resolvedBlock.field_config?["collapse_threshold"]),
                ))

                // Input blocks: skip element_height at the wrapper level — it's
                // applied INSIDE each input view (to the field container directly).
                // Otherwise the field stays tiny inside a tall empty wrapper.
                let isInputBlock = resolvedBlock.type.rawValue.hasPrefix("input_")
                let effectiveHeight = isInputBlock ? nil : resolvedBlock.element_height
                // A ROW's element_height is a minimum too (as on Android and in the console preview). A fixed height
                // under the row's own container style clipped a generated plan-summary row (72, 16 padding) to its first line.
                let isExpandableBlock = resolvedBlock.type == .input_select || resolvedBlock.type == .row

                // A nested block gets its container style where its container draws it
                // (`renderBlock(child).applyBlockContainerStyle(child)`), as on Android, where every block,
                // nested or not, goes through the one wrapper. A top-level block gets it here.
                // A block sized in points keeps its vertical margin OUTSIDE that size, as the console's box model draws it.
                let marginOutside = resolvedBlock.type != .warning_banner
                    && BlockMarginPlacement.outsideSize(width: resolvedBlock.element_width, height: resolvedBlock.element_height,
                                                        style: resolvedBlock.block_style)
                let outsideMargin = marginOutside
                    ? BlockMarginPlacement.outside(height: resolvedBlock.element_height, style: resolvedBlock.block_style)
                    : (top: CGFloat(0), bottom: CGFloat(0))
                // A ratio-box image (`ImageRatioBox`) sizes itself: its element_width is a cap inside the column, so the
                // generic fixed-width frame would let a width wider than the column overflow it.
                let ratioImage = resolvedBlock.type == .image
                    && ImageRatioBox.ratio(resolvedBlock.field_config?["aspect_ratio"]?.value as? String) != nil
                    && ImageRatioBox.applies(elementWidth: resolvedBlock.element_width, imageFrame: resolvedBlock.image_frame)
                // A block sized in points draws its block_style as a border box of that size (not for inputs, which size
                // their field inside, or rows / selects, whose height is a minimum).
                let borderBox = (isInputBlock || isExpandableBlock || resolvedBlock.type == .image || resolvedBlock.type == .warning_banner)
                    ? nil
                    : BlockBorderBox.resolve(width: resolvedBlock.element_width, height: effectiveHeight,
                                             style: resolvedBlock.block_style, marginOutside: marginOutside)
                renderBlock(resolvedBlock, animate: shouldAnimate, marginOutsideSize: marginOutside, borderBox: borderBox)
                    .environment(\.appdnaRawResolved, isRaw)
                    .applyRelativeSizing(width: ratioImage ? nil : resolvedBlock.element_width, height: effectiveHeight, useMinHeight: isExpandableBlock)
                    .applyBlockContainerStyle(resolvedBlock)
                    .padding(.top, outsideMargin.top)
                    .padding(.bottom, outsideMargin.bottom)
                    // A width-constrained block needs a full-width box OUTSIDE its
                    // sizing frame to align within; the inner `BlockPositionModifier` is resolving
                    // inside the constrained width and has nowhere to move. Same fix, same shape as
                    // Android's `BlockSizingBox`.
                    .modifier(OuterAlignmentBoxModifier(
                        elementWidth: resolvedBlock.element_width,
                        horizontalAlign: resolvedBlock.horizontal_align
                    ))
                    // Placement rules: an unaligned badge is centred by this column like every other narrow block (owner,
                    // "Centre everywhere"); a leading-edge modifier for the badge was removed before it shipped.
                    // Sprint 7: Scroll-collapse — ONLY applied to blocks with collapse_on_scroll.
                    // .clipped() and .frame(maxHeight:) must NOT touch non-collapsible blocks
                    // because they clip dropdowns, overlays, and overflow content.
                    .if(shouldCollapse) { view in
                        view
                            .opacity(Double(1 - collapseProgress))
                            .frame(maxHeight: collapseProgress >= 1 ? 0 : .infinity)
                            .clipped()
                            .animation(.easeInOut(duration: 0.15), value: collapseProgress >= 1)
                    }
                    .padding(.top, StepBlockGap.above(index: blockIndex, type: block.type.rawValue, blockSpacing: isZoneManaged ? blockSpacing : nil))
            }
        }
        // A percentage is a fraction of the width OFFERED to the blocks, so a stack holding one fills
        // what it is offered and the measurement below reads that. 🔴 It used to read the stack's own
        // width, and a stack is as wide as its widest block: with every block a percentage (a 60%
        // button alone in the pinned zone) the block was 60% of itself, each pass measured it
        // narrower, and it shrank to nothing: the button was not drawn at all. A stack with no
        // percentage block keeps its own width, so nothing else moves.
        .if(Self.holdsAPercentageWidth(visibleBlocks)) { $0.frame(maxWidth: .infinity) }
        // Publish the width blocks are actually being laid out in, so a percentage
        // `element_width` is a fraction of THIS, not of the device screen. Android has always used
        // the real container (`fillMaxWidth(fraction)`) and so has the console preview; measuring
        // here is what makes the third surface agree with the other two.
        .background(
            GeometryReader { geo in
                Color.clear.preference(key: ContainerWidthPrefKey.self, value: geo.size.width)
            }
        )
        .onPreferenceChange(ContainerWidthPrefKey.self) { measuredContainerWidth = $0 }
        .environment(\.appdnaContainerWidth, measuredContainerWidth)
        // A Lucide icon in a block draws its outline, as the console does, unless the console fills that name.
        .environment(\.lucideOutline, true)
    }

    /// What a horizontal row holding a percentage child reserves for everything else (its fixed-width
    /// children, its leading icon, its gaps) and the sum of its fractions; nil when no child is a percentage.
    static func rowPercentBudget(_ children: [ContentBlock], gap: CGFloat, leadingIcon: CGFloat?) -> (reserved: CGFloat, fractionSum: CGFloat)? {
        var fractions: CGFloat = 0, fixed: CGFloat = 0
        for c in children {
            switch SizeValue.parse(c.element_width) {
            case .percent(let f)? where f < 1: fractions += f
            case .px(let v)?: fixed += v
            default: break
            }
        }
        guard fractions > 0 else { return nil }
        let items = children.count + (leadingIcon == nil ? 0 : 1)
        return (fixed + (leadingIcon ?? 0) + gap * CGFloat(max(0, items - 1)), fractions)
    }

    /// Whether any of these blocks is a fraction of its container (`element_width` under 100%).
    static func holdsAPercentageWidth(_ blocks: [ContentBlock]) -> Bool {
        blocks.contains { block in
            if case .percent(let fraction)? = SizeValue.parse(block.element_width) { return fraction < 1 }
            return false
        }
    }

    @ViewBuilder
    private func renderBlock(_ block: ContentBlock, animate: Bool = false, marginOutsideSize: Bool = false,
                             borderBox: (width: CGFloat?, height: CGFloat?)? = nil) -> some View {
        let content = renderBlockContent(block)
            // What the block draws behind its own content, for a Google logo inside it.
            .modifier(GoogleAttributionBlockBackdrop(block: block))
            // A sized block's vertical margins are drawn OUTSIDE its size by the step column (`BlockMarginPlacement`);
            // its own style keeps only the side margins.
            .applyBlockStyle(block.type == .warning_banner ? WarningBannerChrome.resolve(block: block).wrapper
                             : marginOutsideSize ? BlockMarginPlacement.withoutVerticalMargin(block.block_style) : block.block_style,
                             borderBox: block.type == .warning_banner ? nil : borderBox)
            // AFTER the background, so the background is what widens. Negative padding is
            // SwiftUI's "extend outward"; Compose has to measure for it instead
            // (`Modifier.fullBleed`), which is why the resolver lives in one shared place
            // (`BlockFullBleed.resolve`). The content gets the same amount back as padding
            // (`multiButtonsBlock`), so only the background moves.
            .padding(bleedInsets(block).negatedEdgeInsets)
            // Measured on the SLOT — after the negative padding has given the box its laid-out
            // size back — so the measurement cannot feed on its own result.
            .background(bleedEdgeReader(block))
            // `field_config.rotation` turns the block about its centre; its layout space does not change.
            // Only a turned block takes the rotation: the effect layer re-rasterised every unrotated block (antialiasing,
            // hairlines, glyph edges moved), where "unset keeps today's look" and Android / the console skip it at 0.
            .modifier(BlockRotation(degrees: BlockTransform.resolve(block.field_config?.mapValues { $0.value }).rotation))
            .applyBlockPosition(
                verticalAlign: block.vertical_align,
                horizontalAlign: block.horizontal_align,
                verticalOffset: block.vertical_offset,
                horizontalOffset: block.horizontal_offset,
                isZoneManaged: isZoneManaged
            )

        if animate, let anim = block.entrance_animation {
            EntranceAnimationWrapper(animation: anim) {
                AnyView(content)
            }
        } else {
            content
        }
    }

    /// How far this block's background reaches past it on each side (`BlockFullBleed.resolve`).
    private func bleedInsets(_ block: ContentBlock) -> BlockFullBleed.Insets {
        // An image's `bleed_sides` is its own two-sided bleed (`ImageBleed`): the image fills the wider box.
        let fc = ImageBleed.blockBleedConfig(type: block.type.rawValue, block.field_config?.mapValues { $0.value })
        let edges = bleedEdges[block.id] ?? BleedEdgeDistances(top: 0, bottom: 0)
        return BlockFullBleed.resolve(
            fieldConfig: fc,
            stepInset: BlockFullBleed.stepHorizontalInset(screenWidth: Double(SurfaceMetrics.width(surfaceSize)), contentPadding: contentPadding),
            edgeTop: edges.top,
            edgeBottom: edges.bottom
        )
    }

    /// Measures the block's slot against the window, only for a block whose background reaches a
    /// vertical edge — nothing else pays for a GeometryReader.
    @ViewBuilder
    private func bleedEdgeReader(_ block: ContentBlock) -> some View {
        if BlockFullBleed.needsMeasuredEdge(block.field_config?.mapValues { $0.value }) {
            GeometryReader { geo in
                let frame = geo.frame(in: .global)
                Color.clear
                    .onAppear { recordBleedEdges(block.id, frame) }
                    .onChange(of: frame) { recordBleedEdges(block.id, $0) }
            }
        }
    }

    private func recordBleedEdges(_ id: String, _ frame: CGRect) {
        let window = SurfaceMetrics.windowBounds.height
        let next = BleedEdgeDistances(top: Double(max(0, frame.minY)), bottom: Double(max(0, window - frame.maxY)))
        if let current = bleedEdges[id], abs(current.top - next.top) < 0.5, abs(current.bottom - next.bottom) < 0.5 { return }
        bleedEdges[id] = next
    }

    /// Resolves dynamic bindings and template strings on a block.
    /// Returns a new block with resolved text fields and binding overrides.
    private func resolveBlockBindings(_ block: ContentBlock, hookData: [String: Any]?, responses: [String: Any]) -> ContentBlock {
        // `inputValues` is the live map of what the user has typed on THIS step — see the note on
        // `resolveBlockTemplates`' stepInputs parameter for why passing it matters.
        resolveBlockTemplates(block, hookData: hookData, responses: responses, stepInputs: inputValues, surface: templateSurface)
    }

    /// Check if a block contains `{{...}}` template patterns in its text fields.
    private func containsTemplates(_ block: ContentBlock) -> Bool { blockContainsTemplates(block) }

    /// Whether a spacer's `block_style` draws anything of its own: a fill, a gradient or a border.
    static func styledSpacerPaints(_ style: BlockStyle?) -> Bool {
        guard let s = style else { return false }
        return s.background_color != nil || s.background_gradient != nil || (s.border_width ?? 0) > 0
    }

    /// Uses AnyView type erasure to avoid exponential Swift type-checking
    /// on the 45-case switch statement (was causing 30+ min compile times).
    /// Each arm is built in its own frame (`erasedInOwnFrame`): with all ~80 arms' views in this one function its
    /// Debug frame was ~376 KB, paid again at every container level (a stack inside a row inside a stack).
    private func renderBlockContent(_ block: ContentBlock) -> AnyView {
        switch block.type {
        case .heading: return erasedInOwnFrame { headingBlock(block) }
        case .text: return erasedInOwnFrame { textBlock(block) }
        case .image: return erasedInOwnFrame { imageBlock(block) }
        case .media_gallery: return erasedInOwnFrame { mediaGalleryBlock(block) }
        case .animated_image: return erasedInOwnFrame { AnimatedImageBlockView(block: block) }
        case .social_proof: return erasedInOwnFrame { socialProofBlock(block) }
        case .chart: return erasedInOwnFrame { ChartBlockView(block: block) }
        case .section_background: return erasedInOwnFrame { sectionBackgroundBlock(block) }
        case .carousel: return erasedInOwnFrame { CarouselBlockView(block: block, onAction: onAction, toggleValues: $toggleValues, inputValues: $inputValues,
                                                         // Onboarding passes the step's layered list; Screens pass nil, so a page
                                                         // keeps gating on itself as before (Screens unchanged in P1).
                                                         gateBlocks: gateBlocks, rawResolvedIds: rawResolvedIds,
                                                         // Rules 4: a page follows its condition against the step's answers.
                                                         responses: responses, hookData: hookData, stepId: stepId) }
        case .otp_input: return erasedInOwnFrame { OTPInputBlockView(block: block, inputValues: $inputValues, onInteract: onInteract) }
        case .warning_banner: return erasedInOwnFrame { warningBannerBlock(block) }
        case .comparison_table:
            // the paywall's comparison table, from the same keys under `field_config` (`table_columns`, `rows`,
            // `check_color`, …), drawn by the shared `ComparisonTableView` against the step's page colour.
            return erasedInOwnFrame { ComparisonTableView(data: ComparisonTableBlock.data(block), pageBackgroundHex: ComparisonTableBlock.pageHex(inkBackdrop, dark: inkScheme == .dark))
                .accessibilityIdentifier("block.comparison_table.\(block.id)") }
        case .password_strength: return erasedInOwnFrame { passwordStrengthBlock(block) }
        case .speech_bubble: return erasedInOwnFrame { speechBubbleBlock(block) }
        case .feedback_panel: return erasedInOwnFrame { feedbackPanelBlock(block) }
        case .summary_screen: return erasedInOwnFrame { summaryScreenBlock(block) }
        case .press_hold_confirm: return erasedInOwnFrame { PressHoldConfirmBlockView(block: block, inputValues: $inputValues, onInteract: onInteract) }
        case .health_connect: return erasedInOwnFrame { healthConnectBlock(block) }
        case .settings_footer: return erasedInOwnFrame { settingsFooterBlock(block) }
        case .memory_match: return erasedInOwnFrame { MemoryMatchBlockView(block: block, onInteract: onInteract) }
        case .calendar_month: return erasedInOwnFrame { CalendarMonthBlockView(block: block, inputValues: $inputValues, onInteract: onInteract) }
        case .button: return erasedInOwnFrame { buttonBlock(block) }
        // Device QA (s20/s22) — CTA-style button that plays `audio_url` on tap.
        case .sound_button: return erasedInOwnFrame { soundButtonBlock(block) }
        case .spacer:
            // Unset default 24 to match editor+preview (was 16)
            let spacerHeight = CGFloat(block.spacer_height ?? 24)
            // A `Spacer` in a column has no width, so a `block_style` fill or border on it had no box to draw. One that
            // paints is as wide as its slot, as Android's is; a plain spacer is unchanged.
            if Self.styledSpacerPaints(block.block_style) {
                return erasedInOwnFrame { Color.clear.frame(maxWidth: .infinity).frame(height: spacerHeight).accessibilityHidden(true) }
            }
            return erasedInOwnFrame { Spacer().frame(height: spacerHeight) }
        case .list: return erasedInOwnFrame { listBlock(block) }
        case .divider: return erasedInOwnFrame { dividerBlock(block) }
        case .badge: return erasedInOwnFrame { badgeBlock(block) }
        case .icon: return erasedInOwnFrame { iconBlock(block) }
        case .toggle: return erasedInOwnFrame { toggleBlock(block) }
        case .video: return erasedInOwnFrame { videoBlock(block) }
        case .lottie: return erasedInOwnFrame { lottieBlock(block) }
        case .rive: return erasedInOwnFrame { riveBlock(block) }
        case .page_indicator: return erasedInOwnFrame { pageIndicatorBlock(block) }
        case .wheel_picker: return erasedInOwnFrame { WheelPickerBlockView(block: block, inputValues: $inputValues, onInteract: onInteract) }
        case .pulsing_avatar: return erasedInOwnFrame { PulsingAvatarBlockView(block: block) }
        case .social_login: return erasedInOwnFrame { socialLoginBlock(block) }
        case .timeline: return erasedInOwnFrame { timelineBlock(block) }
        case .animated_loading: return erasedInOwnFrame { AnimatedLoadingBlockView(block: block, onAction: onAction) }
        case .star_background: return erasedInOwnFrame { StarBackgroundBlockView(block: block) }
        case .countdown_timer: return erasedInOwnFrame { CountdownTimerBlockView(block: block, onAction: onAction) }
        case .rating: return erasedInOwnFrame { RatingBlockView(block: block, onAction: onAction, inputValues: $inputValues) }
        case .rich_text: return erasedInOwnFrame { richTextBlock(block) }
        case .progress_bar: return erasedInOwnFrame { progressBarBlock(block) }
        case .stack: return erasedInOwnFrame { stackBlock(block) }
        case .custom_view: return erasedInOwnFrame { customViewBlock(block) }
        case .map: return erasedInOwnFrame { mapBlock(block) }
        case .date_wheel_picker: return erasedInOwnFrame { DateWheelPickerBlockView(block: block, inputValues: $inputValues) }
        case .circular_gauge: return erasedInOwnFrame { CircularGaugeBlockView(block: block) }
        case .row: return erasedInOwnFrame { rowBlock(block) }
        case .multi_buttons: return erasedInOwnFrame { multiButtonsBlock(block) }
        case .pricing_card: return erasedInOwnFrame { PricingCardBlockView(block: block, onAction: onAction, inputValues: $inputValues) }
        case .input_text: return erasedInOwnFrame { FormInputTextBlock(block: block, inputValues: $inputValues, keyboardType: .default, loc: loc, onAction: onAction) }
        case .input_textarea: return erasedInOwnFrame { FormInputTextAreaBlock(block: block, inputValues: $inputValues) }
        case .input_number: return erasedInOwnFrame { FormInputNumberBlock(block: block, inputValues: $inputValues, loc: loc) }
        case .input_email: return erasedInOwnFrame { FormInputTextBlock(block: block, inputValues: $inputValues, keyboardType: .emailAddress, loc: loc) }
        case .input_phone: return erasedInOwnFrame { FormInputTextBlock(block: block, inputValues: $inputValues, keyboardType: .phonePad, loc: loc) }
        case .input_url: return erasedInOwnFrame { FormInputTextBlock(block: block, inputValues: $inputValues, keyboardType: .URL, loc: loc) }
        case .input_password: return erasedInOwnFrame { FormInputPasswordBlock(block: block, inputValues: $inputValues) }
        case .input_date: return erasedInOwnFrame { FormInputDateBlock(block: block, inputValues: $inputValues, components: .date) }
        case .input_time: return erasedInOwnFrame { FormInputDateBlock(block: block, inputValues: $inputValues, components: .hourAndMinute) }
        case .input_datetime: return erasedInOwnFrame { FormInputDateBlock(block: block, inputValues: $inputValues, components: [.date, .hourAndMinute]) }
        case .input_select: return erasedInOwnFrame { FormInputSelectBlock(block: block, inputValues: $inputValues, onAdvance: { onAction("next", nil) }) }
        case .input_slider: return erasedInOwnFrame { FormInputSliderBlock(block: block, inputValues: $inputValues) }
        case .input_toggle: return erasedInOwnFrame { FormInputToggleBlock(block: block, inputValues: $inputValues) }
        case .input_stepper: return erasedInOwnFrame { FormInputStepperBlock(block: block, inputValues: $inputValues) }
        case .input_segmented: return erasedInOwnFrame { FormInputSegmentedBlock(block: block, inputValues: $inputValues) }
        case .input_rating: return erasedInOwnFrame { FormInputRatingBlock(block: block, inputValues: $inputValues) }
        case .input_range_slider: return erasedInOwnFrame { FormInputRangeSliderBlock(block: block, inputValues: $inputValues) }
        case .input_chips: return erasedInOwnFrame { FormInputChipsBlock(block: block, inputValues: $inputValues) }
        case .input_location: return erasedInOwnFrame { FormInputLocationPlaceholderBlock(block: block, inputValues: $inputValues) }
        case .input_image_picker: return erasedInOwnFrame { FormInputImagePickerPlaceholderBlock(block: block, inputValues: $inputValues) }
        case .input_color: return erasedInOwnFrame { FormInputColorBlock(block: block, inputValues: $inputValues) }
        case .input_signature: return erasedInOwnFrame { FormInputSignatureBlock(block: block, inputValues: $inputValues) }
        // Device QA (2026-08-04, s1) — standalone consent/agreement (checkbox + rich links → Bool).
        case .agreement: return erasedInOwnFrame { AgreementBlock(block: block, inputValues: $inputValues) }
        // A block type this SDK version does not know. It still renders as nothing in RELEASE — a
        // customer must never see SDK diagnostics on their onboarding — but a DEBUG build draws a
        // marker, because "the console preview shows a card stack and the device shows a gap" is
        // otherwise indistinguishable from a layout bug. The type itself is named on the console
        // side of the log line: `AppDNAInitError.unsupportedBlockType`, reported at decode.
        case .unknown:
            #if DEBUG
            return erasedInOwnFrame { UnsupportedBlockPlaceholder(blockId: block.id) }
            #else
            return erasedInOwnFrame { EmptyView() }
            #endif
        }
    }

    // MARK: - Stub Placeholder

    /// Placeholder view for new block types whose full renderers are not yet implemented.
    /// Renders a subtle label in DEBUG builds; EmptyView in release builds.
    @ViewBuilder
    private func stubBlockPlaceholder(_ typeName: String) -> some View {
        #if DEBUG
        Text("[\(typeName)]")
            .font(.caption2)
            .foregroundColor(.secondary.opacity(0.5))
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, 4)
        #else
        EmptyView()
        #endif
    }

    // MARK: - Heading

    private func headingBlock(_ block: ContentBlock) -> some View {
        let fallbackSize: CGFloat = {
            switch block.level ?? 1 {
            case 1: return 28
            case 2: return 22
            case 3: return 18
            default: return 28
            }
        }()

        let text = block.text ?? ""
        // Parity fix — honor style.alignment (what the console sets + Android reads via effectiveStyle)
        // first, then fall back to the top-level horizontal_align. Was: read horizontal_align only → a heading
        // authored with style.alignment:center rendered CENTER on Android but LEFT on iOS.
        let alignSource = block.style?.alignment ?? block.horizontal_align
        let textAlignment: TextAlignment = {
            switch alignSource {
            case "center": return .center
            case "right", "trailing": return .trailing
            default: return .leading
            }
        }()
        let frameAlignment: Alignment = {
            switch alignSource {
            case "center": return .center
            case "right", "trailing": return .trailing
            default: return .leading
            }
        }()
        // IMPORTANT: apply the resolved font DIRECTLY on `Text(...)` so SwiftUI
        // treats it as the Text-specific .font() overload (which wins over any
        // ambient .font() env modifier from parent containers and over the
        // env .font() applied later by `.applyTextStyle`). Previously we
        // chained `.font(.system(...)).applyTextStyle(block.style)` — but
        // applyTextStyle is `extension View` so its inner `.font(font)` uses
        // the View env-modifier overload, which does NOT override the direct
        // `.font()` already baked into the Text. Result: author-set font_size
        // and font_weight were silently ignored in nested rows (q4.png).
        let styleFont = FontResolver.font(
            family: block.style?.font_family,
            size: block.style?.font_size ?? Double(fallbackSize),
            weight: block.style?.font_weight ?? 700
        )
        // An authored colour, else the ink `UnstyledInkReader` reads from
        // what is behind the block WHERE IT IS DRAWN (inside a section background, its zones).
        let authoredColor: Color? = (block.style?.color).map { Color(hex: $0) }
        let shown = loc?("block.\(block.id).text", text) ?? text
        /*
         PART OF A HEADING IN ITS OWN COLOUR: `[word](color:HEX)`, the run syntax rich text already
         draws. Only a heading that CONTAINS a colour run goes through the markdown parser, so
         every existing heading — whatever `*`, `_` or brackets it holds — draws exactly as before.
         */
        let colorRuns = HeadingColorRuns.has(shown)
        let linkCol = Color(hex: block.link_color ?? (AppDNA.brandAccentHex ?? "#6366F1"))
        return UnstyledInkReader { ink in
        if JustifiedText.isJustify(alignSource) {
            // Justify: SwiftUI's Text cannot, so the same string is drawn through UIKit.
            let uiFont = FontResolver.uiFont(family: block.style?.font_family,
                                            size: block.style?.font_size ?? Double(fallbackSize),
                                            weight: block.style?.font_weight ?? 700)
            JustifiedText(
                text: AuthoredTextDecoration.decorate(colorRuns
                    ? JustifiedText.nsAttributed(MarkdownText.attributed(shown, linkColor: linkCol, textColor: nil, underlineMarkers: false, linkUnderline: LinkUnderline.resolve(block: block)), base: uiFont)
                    : NSAttributedString(string: shown), block.style?.text_decoration),
                font: uiFont,
                color: UIColor(authoredColor ?? ink),
                lineLimit: block.max_lines
            )
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
        Group {
            if colorRuns {
                Text(MarkdownText.attributed(shown, linkColor: linkCol, textColor: nil, underlineMarkers: false, linkUnderline: LinkUnderline.resolve(block: block)))
            } else {
                Text(shown)
            }
        }
            .font(styleFont)
            // flows10 — `style.text_gradient` fills the heading with a gradient over its own bounds; else the flat colour.
            .modifier(TextGradientFill(gradient: TextGradient.resolve(block.style?.text_gradient?.value), fallback: authoredColor ?? ink))
            .applyTextStyleDecorations(block.style)
            .multilineTextAlignment(textAlignment)
            // SPEC — honor max_lines on heading/text (only rich_text did before);
            // nil → no limit (unchanged). Parity with Android maxLines.
            .lineLimit(block.max_lines)
            .fixedSize(horizontal: false, vertical: true)
            // `text_wrap: "balance"`: the lines come out close to equal (no word alone on the last). Before the frame,
            // so the narrower box is placed by the heading's own alignment. Unset: the greedy wrap, as shipped.
            .balancedWrap(TextWrap.isBalanced(block.textWrap))
            .frame(maxWidth: .infinity, alignment: frameAlignment)
        }
        }
    }

    // MARK: - Text

    // Device QA — trailing animated ellipsis ("", ".", "..", "...") for loading-style text
    // (text block with field_config.show_trailing_dots). Parity with Android AnimatedTrailingDots
    // + console preview's pulsing-dots span.
    private struct AnimatedTrailingDots: View {
        let font: Font
        let color: Color
        var body: some View {
            TimelineView(.animation(minimumInterval: 0.4, paused: false)) { timeline in
                let n = Int(timeline.date.timeIntervalSinceReferenceDate / 0.4) % 4
                // Reserve the full "..." width so the baseline text does not shift as dots cycle.
                Text(String(repeating: ".", count: n))
                    .font(font)
                    .foregroundColor(color)
                    .frame(minWidth: 14, alignment: .leading)
            }
        }
    }

    @ViewBuilder
    private func textBlock(_ block: ContentBlock) -> some View {
        let text = block.text ?? ""
        // Parity fix — honor style.alignment (what the console sets + Android reads via effectiveStyle)
        // first, then fall back to the top-level horizontal_align. Was: read horizontal_align only → a heading
        // authored with style.alignment:center rendered CENTER on Android but LEFT on iOS.
        let alignSource = block.style?.alignment ?? block.horizontal_align
        let textAlignment: TextAlignment = {
            switch alignSource {
            case "center": return .center
            case "right", "trailing": return .trailing
            default: return .leading
            }
        }()
        let frameAlignment: Alignment = {
            switch alignSource {
            case "center": return .center
            case "right", "trailing": return .trailing
            default: return .leading
            }
        }()
        // See headingBlock for the SwiftUI font-precedence rationale — we
        // resolve the font here and apply it directly on Text(...).
        let styleFont = FontResolver.font(
            family: block.style?.font_family,
            size: block.style?.font_size ?? 16,
            weight: block.style?.font_weight ?? 400
        )
        let authoredColor: Color? = (block.style?.color).map { Color(hex: $0) }
        let showTrailingDots = (block.field_config?["show_trailing_dots"]?.value as? Bool) ?? false
        UnstyledInkReader { ink in
        let base = Text(loc?("block.\(block.id).text", text) ?? text)
            .font(styleFont)
            // flows10 — `style.text_gradient` fills the text with a gradient over its own bounds; else the flat colour.
            .modifier(TextGradientFill(gradient: TextGradient.resolve(block.style?.text_gradient?.value), fallback: authoredColor ?? ink))
            .applyTextStyleDecorations(block.style)
            .multilineTextAlignment(textAlignment)
            // SPEC — honor max_lines on heading/text (only rich_text did before);
            // nil → no limit (unchanged). Parity with Android maxLines.
            .lineLimit(block.max_lines)
            .fixedSize(horizontal: false, vertical: true)
        if showTrailingDots {
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                base
                AnimatedTrailingDots(font: styleFont, color: authoredColor ?? ink)
            }
            .modifier(TextBlockWidth(alignment: frameAlignment))
        } else {
            base
                .modifier(TextBlockWidth(alignment: frameAlignment))
        }
        }
    }

    // MARK: - Social proof

    /// Award laurels, big-number stats or a press-logo row. Unset colours follow the backdrop ink, as text does.
    @ViewBuilder
    private func socialProofBlock(_ block: ContentBlock) -> some View {
        let fc = block.field_config?.mapValues { $0.value }
        if let resolved = SocialProofVariants.resolve(subType: fc?["sub_type"], proofItems: fc?["proof_items"]) {
            UnstyledInkReader { ink in
                SocialProofVariantView(
                    resolved: resolved,
                    caption: block.text.map { loc?("block.\(block.id).text", $0) ?? $0 },
                    ink: ink,
                    accentHex: fc?["accent_color"] as? String,
                    textHex: fc?["text_color"] as? String,
                    avatarSizeValue: fc?["avatar_size"],
                    laurelSizeValue: fc?["laurel_size"],
                    ringHex: fc?["ring_color"] as? String
                )
            }
        }
    }

    // MARK: - Image

    // EPIC-4b — section_background: vertical proportional color zones painted behind overlaid content.
    // Zones + arrangement come through field_config (parity with Android, which is at the JVM arg limit).
    @ViewBuilder
    private func sectionBackgroundBlock(_ block: ContentBlock) -> some View {
        let zonesRaw = (block.field_config?["background_zones"]?.value as? [Any]) ?? []
        let zones: [(CGFloat, Color)] = zonesRaw.compactMap { item in
            guard let m = item as? [String: Any] else { return nil }
            let w = max((m["weight"] as? Double) ?? Double((m["weight"] as? Int) ?? 1), 0.01) // clamp ≥0.01 — a 0-weight zone renders a hairline sliver like Android (coerceAtLeast 0.01) + preview (Compose weight() can't be 0)
            return (CGFloat(w), Color(hex: (m["color"] as? String) ?? "#000000"))
        }
        let totalW = max(zones.reduce(0) { $0 + $1.0 }, 0.0001)
        let children = containerChildren(block)
        let arrangement = (block.field_config?["content_arrangement"]?.value as? String) ?? "space_between"
        // EPIC-4b v2 — background_extent (% of screen height, 1–100) lets the section fill the screen
        // or reach a configured % from the top. When absent, fall back to the fixed height (parity with
        // Android SectionBackgroundBlock + the console preview). Screen-relative height mirrors the
        // surface-height fraction pattern used in ContentBlockTypes.swift (`SurfaceMetrics`).
        let extentPct: Double? = (block.field_config?["background_extent"]?.value as? Double)
            ?? (block.field_config?["background_extent"]?.value as? Int).map(Double.init)
        let height: CGFloat = {
            if let pct = extentPct { return SurfaceMetrics.height(surfaceSize) * CGFloat(min(max(pct, 1), 100)) / 100 }
            return CGFloat(block.height ?? 480)
        }()
        ZStack {
            // Background: vertical weighted color zones.
            GeometryReader { geo in
                VStack(spacing: 0) {
                    ForEach(Array(zones.enumerated()), id: \.offset) { _, zone in
                        zone.1.frame(maxWidth: .infinity).frame(height: geo.size.height * zone.0 / totalW)
                    }
                }
            }
            // Foreground: content overlaid on the zones.
            VStack(spacing: 12) {
                if arrangement == "center" || arrangement == "bottom" { Spacer() }
                ForEach(Array(children.enumerated()), id: \.offset) { idx, child in
                    if arrangement == "space_between" && idx > 0 { Spacer() }
                    renderBlock(child).applyBlockContainerStyle(child)
                }
                if arrangement == "center" || arrangement == "top" { Spacer() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(20)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
    }

    // media_gallery: horizontal scrollable row of image tiles (rounded, fixed size, placeholder bg).
    // Media-gallery v2 (Device QA): gallery_fill = full-width edge-to-edge cover tiles; gallery_autoscroll =
    // seamless marquee loop (gallery_autoscroll_speed = seconds per full cycle, default 20). Both default
    // off → identical to the existing static tile row (no timer/animation cost when off — non-breaking).
    @ViewBuilder
    private func mediaGalleryBlock(_ block: ContentBlock) -> some View {
        let images = block.gallery_images ?? []
        let itemW = CGFloat(block.gallery_item_width ?? 140)
        let itemH = CGFloat(block.gallery_item_height ?? 180)
        let cr = CGFloat(block.gallery_corner_radius ?? 12)
        let spacing = CGFloat(block.gallery_spacing ?? 10)
        let fill = block.gallery_fill ?? false
        let autoscroll = block.gallery_autoscroll ?? false
        let cycle = block.gallery_autoscroll_speed ?? 20
        // Device QA (2026-08-04) — selectable gallery: gallery_preview_on_select opens a full-screen
        // enlarged overlay of the tapped image. Default off → the existing static/marquee row (non-breaking).
        // Image preview only — video/gif/sound preview playback is net-new host media infra (deferred).
        let previewOnSelect = (block.field_config?["gallery_preview_on_select"]?.value as? Bool) ?? false
        let galleryAlignment: Alignment = block.gallery_align == "start" ? .leading : (block.gallery_align == "end" ? .trailing : .center)
        /*
         An optional title above the strip, belonging to the ELEMENT rather than to a
         separate heading block an author has to add and keep aligned with it.

         🔴 It sits INSIDE the empty check on purpose: a cleared gallery renders nothing at all,
         and a lone title over no images is a worse artefact than no title. Unset it draws nothing,
         so every gallery authored before this is pixel-identical.
        */
        if images.isEmpty {
            // Parity with Android (ContentBlockRenderer.kt:1841 `if (images.isEmpty()) return`) and
            // preview: a cleared gallery renders nothing rather than reserving a blank itemH-tall gap.
            EmptyView()
        } else if let title = block.gallery_title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            VStack(alignment: galleryTitleAlignment(block), spacing: 8) {
                // Unset, the title takes the unstyled ink for what is behind it (`GalleryTitleInk`); it was
                // white everywhere, so on a light step a default title was invisible.
                BackdropReader { behind, dark in
                    let ink = GalleryTitleInk.resolve(authored: block.gallery_title_color, behind: behind, darkAppearance: dark)
                    Text(title)
                        .font(.headline)
                        .foregroundColor(ink == "light" ? .white : (ink == "dark" ? .black : Color(hex: ink)))
                        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: galleryTitleAlignment(block), vertical: .center))
                }
                mediaGalleryStrip(block, images: images, itemW: itemW, itemH: itemH, cr: cr, spacing: spacing, fill: fill, autoscroll: autoscroll, cycle: cycle, previewOnSelect: previewOnSelect, galleryAlignment: galleryAlignment)
            }
        } else {
            mediaGalleryStrip(block, images: images, itemW: itemW, itemH: itemH, cr: cr, spacing: spacing, fill: fill, autoscroll: autoscroll, cycle: cycle, previewOnSelect: previewOnSelect, galleryAlignment: galleryAlignment)
        }
    }

    /// The title's horizontal alignment follows the gallery's own, so the two cannot disagree.
    private func galleryTitleAlignment(_ block: ContentBlock) -> HorizontalAlignment {
        switch block.gallery_align {
        case "start": return .leading
        case "end": return .trailing
        default: return .center
        }
    }

    /// The strip itself — extracted so the titled and untitled paths draw exactly the same thing.
    @ViewBuilder
    private func mediaGalleryStrip(
        _ block: ContentBlock, images: [String], itemW: CGFloat, itemH: CGFloat, cr: CGFloat,
        spacing: CGFloat, fill: Bool, autoscroll: Bool, cycle: Double, previewOnSelect: Bool,
        galleryAlignment: Alignment
    ) -> some View {
        if autoscroll {
            MediaGalleryAutoScrollRow(images: images, itemW: itemW, itemH: itemH, cornerRadius: cr, spacing: spacing, fill: fill, cycleSeconds: cycle)
        } else if previewOnSelect {
            MediaGalleryPreviewRow(images: images, itemW: itemW, itemH: itemH, cornerRadius: cr, spacing: spacing, fill: fill, galleryAlignment: galleryAlignment)
        } else {
            GeometryReader { geo in
                let tileW = fill ? geo.size.width : itemW
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: fill ? 0 : spacing) {
                        ForEach(Array(images.enumerated()), id: \.offset) { _, urlString in
                            mediaGalleryTile(urlString, width: tileW, height: itemH, cornerRadius: fill ? 0 : cr)
                        }
                    }
                    .padding(.horizontal, fill ? 0 : 2)
                    // Settable align (start/center/end) when tiles fit; scrolls when they overflow.
                    .frame(minWidth: geo.size.width, alignment: fill ? .leading : galleryAlignment)
                }
            }
            .frame(height: itemH)
        }
    }

    // Media-gallery v2 — shared tile builder (placeholder bg + cover image, rounded/clipped).
    @ViewBuilder
    private func mediaGalleryTile(_ urlString: String, width: CGFloat, height: CGFloat, cornerRadius: CGFloat) -> some View {
        ZStack {
            Color(hex: "#2A2A2E")
            if let url = URL(string: urlString) {
                BundledAsyncPhaseImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image.resizable().aspectRatio(contentMode: .fill)
                    }
                }
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }

    /// Shared image styling: image_fit (cover/contain/fill/none), aspect_ratio,
    /// and image_position alignment. Mirrors the console preview + Android ImageBlock.
    /// `ratioBox` (a plain image with no set width or frame, `ImageRatioBox`): the box is exactly the ratio and the
    /// height is a maximum, min(column, maxHeight x ratio) wide and width / ratio tall; the picture is drawn in it by `fit`.
    /// `pictureHeight` (a plain image with no ratio and no fixed size, `ImageMaxHeightBox`): the column's width and the
    /// picture's own height at that width, up to `maxHeight`; the picture is drawn in it by `fit`.
    @ViewBuilder
    private func styledImage(_ image: Image, fit: String, aspect: CGFloat?, maxHeight: CGFloat, alignment: Alignment, ratioBox useRatioBox: Bool = false, pictureHeight: Bool = false) -> some View {
        let fitMode: ContentMode = (fit == "contain" || fit == "fit") ? .fit : .fill
        if pictureHeight, aspect == nil, fit != "none" {
            // The box is sized from the PICTURE, never from the height the parent proposes. A flexible
            // `.frame(maxHeight:)` takes the proposed height when one is given (a CENTER-zone step proposes the
            // viewport), so the same 8:1 picture was 99 pt tall there and 41 pt in the top zone.
            ImageMaxHeightLayout(maxHeight: maxHeight) {
                image.resizable().hidden()
                Group {
                    if fit == "fill" {
                        image.resizable()
                    } else {
                        image.resizable().aspectRatio(contentMode: fitMode)
                    }
                }
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: alignment)
                .clipped()
            }
        } else if useRatioBox, let aspect {
            ratioBox(aspect: aspect, maxHeight: maxHeight)
                .overlay(
                    Group {
                        if fit == "none" {
                            image
                        } else if fit == "fill" {
                            image.resizable()
                        } else {
                            image.resizable().aspectRatio(contentMode: fitMode)
                        }
                    },
                    alignment: alignment
                )
                .clipped()
        } else if fit == "none" {
            // No resize — intrinsic pixels; objectFit: none. aspect_ratio (when set) still
            // constrains the FRAME ratio independently of fit — Android/preview apply the ratio
            // frame regardless of image_fit, so a 1:1 ratio is honored even with fit=none.
            if let aspect {
                image
                    .aspectRatio(aspect, contentMode: .fit)
                    .frame(maxHeight: maxHeight, alignment: alignment)
            } else {
                image
                    .frame(maxHeight: maxHeight, alignment: alignment)
            }
        } else if fit == "fill" {
            // True stretch — fill BOTH dimensions ignoring the image's own ratio (objectFit: fill /
            // Android ContentScale.FillBounds). When aspect_ratio is set the FRAME takes that ratio
            // and the resizable image stretches to fill it; otherwise stretch to width × maxHeight.
            if let aspect {
                image.resizable()
                    .aspectRatio(aspect, contentMode: fitMode)
                    .frame(maxHeight: maxHeight, alignment: alignment)
            } else {
                image.resizable()
                    .frame(maxWidth: .infinity, maxHeight: maxHeight, alignment: alignment)
            }
        } else if fitMode == .fill {
            // `cover`: the picture fills the column and is cropped to it, never wider.
            //
            // 🔴 Without the width cap, a cover picture sized itself to fill BOTH proposed dimensions. Where the parent
            // proposes a concrete height (a step whose blocks are all in the CENTER zone: its VStack is stretched to the
            // viewport, so every child gets a height), a landscape picture at `height` came out `height × its ratio`
            // wide: wider than the column, centred over it, and the corner clip followed that over-wide box, so the
            // image reached both screen edges with square corners. In the top zone the proposed height is open, so the
            // same block filled the column exactly; Android and the console preview crop to the column in both.
            Group {
                if let aspect {
                    image.resizable().aspectRatio(aspect, contentMode: fitMode)
                } else {
                    image.resizable().aspectRatio(contentMode: fitMode)
                }
            }
            // `minWidth: 0` is the fix: a flexible frame with no minimum is never narrower than its child, so the
            // over-wide picture set the frame's width and the clip below cut nothing.
            .frame(minWidth: 0, maxWidth: .infinity, maxHeight: maxHeight, alignment: alignment)
            .clipped()
        } else if let aspect {
            image.resizable()
                .aspectRatio(aspect, contentMode: fitMode)
                .frame(maxHeight: maxHeight, alignment: alignment)
        } else {
            image.resizable()
                .aspectRatio(contentMode: fitMode)
                .frame(maxHeight: maxHeight, alignment: alignment)
        }
    }

    /// The empty box of a ratio-box image (`ImageRatioBox`): the ratio wins and the height is a maximum. Capping the
    /// width at maxHeight x ratio and fitting the ratio inside it gives min(column, maxHeight x ratio) wide and
    /// width / ratio tall, whatever height the parent proposes (a scroll column proposes none).
    func ratioBox(aspect: CGFloat, maxHeight: CGFloat) -> some View {
        Color.clear
            .aspectRatio(aspect, contentMode: .fit)
            .frame(maxWidth: maxHeight * aspect)
    }

    /// A plain image: exactly `fixed` (width x height, cropped to fill unless `fit` says otherwise) when the block is a
    /// fixed box, else `styledImage` with the height as a maximum.
    @ViewBuilder
    private func plainImage(_ image: Image, fit: String, aspect: CGFloat?, maxHeight: CGFloat, alignment: Alignment, fixed: CGSize?, ratioBox: Bool = false) -> some View {
        if let fixed {
            Group {
                if fit == "none" {
                    image
                } else if fit == "fill" {
                    image.resizable()
                } else {
                    image.resizable().aspectRatio(contentMode: (fit == "contain" || fit == "fit") ? .fit : .fill)
                }
            }
            .frame(width: fixed.width, height: fixed.height, alignment: alignment)
            .clipped()
        } else {
            styledImage(image, fit: fit, aspect: aspect, maxHeight: maxHeight, alignment: alignment, ratioBox: ratioBox, pictureHeight: true)
        }
    }

    /// `ImageMaxHeightBox` as a layout: subview 0 is the bare resizable picture (asked for its natural size only, and
    /// placed at zero size), subview 1 is the drawn picture, placed at the box. The width is the proposed width (the
    /// column); with none, or an infinite one, the picture's natural width.
    struct ImageMaxHeightLayout: Layout {
        let maxHeight: CGFloat

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            guard subviews.count == 2 else { return .zero }
            let natural = subviews[0].sizeThatFits(.unspecified)
            var width = proposal.width ?? natural.width
            if !width.isFinite { width = natural.width }
            return CGSize(width: width, height: ImageMaxHeightBox.height(width: width, natural: natural, maxHeight: maxHeight))
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            guard subviews.count == 2 else { return }
            subviews[0].place(at: bounds.origin, proposal: .zero)
            subviews[1].place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
        }
    }

    private func imageBlock(_ block: ContentBlock) -> some View {
        // An image bled to both side edges (`ImageBleed`) has square corners: a radius there would cut the screen edge.
        let bledSides = ImageBleed.sides(block.field_config?.mapValues { $0.value })
        let cr = bledSides ? 0 : CGFloat(block.corner_radius ?? 0)
        let isCircle = !bledSides && (block.corner_radius ?? 0) >= 9999
        let imgHeight = CGFloat(block.height ?? 200)
        // image_fit. Match preview objectFit values + Android ContentScale:
        // contain/fit → .fit; fill → .fill (stretch-fill); none → no resize (intrinsic); else cover → .fill.
        let imageFit = block.image_fit ?? "cover"
        // aspect_ratio routed through field_config (JVM-255 budget); preview applies it too.
        let aspectRatioValue: CGFloat? = ImageRatioBox.ratio(block.field_config?["aspect_ratio"]?.value as? String)
        // An image with a ratio and no frame (and not an icon): the ratio wins and the height is a maximum (`ImageRatioBox`);
        // a px element_width caps the width, which is the same as capping the height at width / ratio.
        let useRatioBox = aspectRatioValue != nil && ImageRatioBox.applies(elementWidth: block.element_width, imageFrame: block.image_frame)
        let ratioMaxHeight: CGFloat = aspectRatioValue.map {
            ImageRatioBox.maxHeight(height: block.height, ratio: $0, elementWidth: block.element_width)
        } ?? imgHeight
        // image_position top/bottom routed through field_config; preview uses objectPosition.
        let positionAlignment: Alignment = {
            switch block.field_config?["image_position"]?.value as? String {
            case "top": return .top
            case "bottom": return .bottom
            default: return .center
            }
        }()

        // A px width above an icon's with an authored height is a FIXED box of that size (`ImageBlockBox`), as the console
        // draws it; drawn with the height as a maximum, a landscape photo in a 120 x 120 tile shrank to a strip.
        let fixedBox: CGSize? = {
            guard !useRatioBox, ImageBlockBox.resolve(elementWidth: block.element_width, height: block.height) == "fixed",
                  case .px(let w)? = SizeValue.parse(block.element_width) else { return nil }
            return CGSize(width: w, height: imgHeight)
        }()
        return Group {
            if block.image_frame == "phone" || block.image_frame == "phone_thin",
               let urlString = block.image_url, let url = URL(string: urlString) {
                phoneMockup(url: url, height: imgHeight, thin: block.image_frame == "phone_thin", fit: imageFit)
            } else if block.image_frame == "glow" || block.image_frame == "color_frame",
                      let urlString = block.image_url, let url = URL(string: urlString) {
                // Effects on the plain image rather than mockups. Settings come from
                // `field_config`: ContentBlock sits at the JVM 255-argument ceiling, so a new
                // top-level field would compile and then die at runtime with a bare ClassFormatError.
                let isGlow = block.image_frame == "glow"
                let glowColor = Color(hex: (block.field_config?["frame_glow_color"]?.value as? String) ?? "#6366F1")
                let frameColor = Color(hex: (block.field_config?["frame_color"]?.value as? String) ?? "#374151")
                // Authored numbers arrive as Int or Double depending on how the console serialised
                // them, so both are read — a Double-only cast silently falls back to the default.
                let frameRadius: CGFloat = {
                    if let d = block.field_config?["frame_corner_radius"]?.value as? Double { return CGFloat(d) }
                    if let i = block.field_config?["frame_corner_radius"]?.value as? Int { return CGFloat(i) }
                    return 16
                }()
                // 🔴 The frame and the glow wrap the WHOLE phase view, not just `.success`.
                //
                // Nested inside the success case they vanished whenever the image was slow or
                // failed: an author sets an amber frame, the image 404s, and the frame is gone too
                // — leaving a bare placeholder that looks like the setting did nothing. Android
                // already decorated the container rather than the loaded image, so this was also a
                // silent divergence between the two.
                BundledAsyncPhaseImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        styledImage(image, fit: imageFit, aspect: aspectRatioValue, maxHeight: imgHeight, alignment: positionAlignment)
                            .clipShape(RoundedRectangle(cornerRadius: isGlow ? cr : max(0, frameRadius - 6)))
                    case .failure:
                        imageStandIn(failed: true, aspect: aspectRatioValue, height: imgHeight)
                    default:
                        imageStandIn(failed: false, aspect: aspectRatioValue, height: imgHeight)
                            .clipShape(RoundedRectangle(cornerRadius: isGlow ? cr : max(0, frameRadius - 6)))
                    }
                }
                .padding(isGlow ? 0 : 6)
                .background(
                    RoundedRectangle(cornerRadius: isGlow ? cr : frameRadius)
                        .fill(isGlow ? Color.clear : frameColor)
                )
                // A coloured bloom BEHIND the image, not a border — "color added on the bg to make
                // it glowing" is a shadow, and a border is the other option this dropdown offers.
                .shadow(color: isGlow ? glowColor : .clear, radius: 16)
            } else if let urlString = block.image_url, let url = URL(string: urlString) {
                BundledAsyncPhaseImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        // Honor overflow="visible" (no clip), matching Android + preview.
                        // `field_config.overlay_gradient`: a scrim over the photo, clipped with it.
                        let scrim = OverlayGradientScrim(raw: block.field_config?["overlay_gradient"]?.value)
                        if block.overflow == "visible" {
                            plainImage(image, fit: imageFit, aspect: aspectRatioValue, maxHeight: useRatioBox ? ratioMaxHeight : imgHeight, alignment: positionAlignment, fixed: fixedBox, ratioBox: useRatioBox)
                                .overlay(scrim)
                        } else if isCircle {
                            plainImage(image, fit: imageFit, aspect: aspectRatioValue, maxHeight: useRatioBox ? ratioMaxHeight : imgHeight, alignment: positionAlignment, fixed: fixedBox, ratioBox: useRatioBox)
                                .overlay(scrim)
                                .clipShape(Circle())
                        } else {
                            plainImage(image, fit: imageFit, aspect: aspectRatioValue, maxHeight: useRatioBox ? ratioMaxHeight : imgHeight, alignment: positionAlignment, fixed: fixedBox, ratioBox: useRatioBox)
                                .overlay(scrim)
                                .clipShape(RoundedRectangle(cornerRadius: cr))
                        }
                    case .failure:
                        imageStandIn(failed: true, aspect: aspectRatioValue, height: useRatioBox ? ratioMaxHeight : imgHeight, ratioBox: useRatioBox)
                    default:
                        if isCircle {
                            imageStandIn(failed: false, aspect: aspectRatioValue, height: useRatioBox ? ratioMaxHeight : imgHeight, ratioBox: useRatioBox).clipShape(Circle())
                        } else {
                            imageStandIn(failed: false, aspect: aspectRatioValue, height: useRatioBox ? ratioMaxHeight : imgHeight, ratioBox: useRatioBox)
                                .clipShape(RoundedRectangle(cornerRadius: block.overflow == "visible" ? 0 : cr))
                        }
                    }
                }
            } else {
                // No image URL — render nothing (don't show broken placeholder)
                EmptyView()
            }
        }
        // Every branch and every phase: a described image is one element read as its alt, a decorative one
        // (blank alt) is skipped — while it loads and if it fails, too.
        .authoredImageAccessibility(block.imageAccessibilityLabel)
        .frame(maxWidth: .infinity)
    }

    /// Phone mockup: device bezel + dynamic-island notch, image as the "screen".
    /// `thin: true` is the same mockup with a narrower bezel. One function rather than two,
    /// because everything except the padding and the two radii is identical, and a copy is how the
    /// notch or the width cap ends up different between them.
    private func phoneMockup(url: URL, height: CGFloat, thin: Bool = false, fit: String = "cover") -> some View {
        let pad: CGFloat = thin ? 4 : 10
        let outerR: CGFloat = thin ? 32 : 40
        let innerR: CGFloat = thin ? 28 : 30
        // The screen was `height` tall by a HARDCODED 260 wide, so Height changed only the
        // height: at the default 200 the "phone" was LANDSCAPE (260×200) and every other height was
        // some other arbitrary shape. A phone has a FIXED shape, so the screen takes a 9:19.5 aspect
        // (modern iPhone) and the authored height scales the whole device proportionally. The 260
        // cap is kept, but it now clamps the device rather than only its width.
        let screenAspect: CGFloat = 9.0 / 19.5
        let maxScreenW: CGFloat = 260 - pad * 2
        let screenW = min(max(height, 1) * screenAspect, maxScreenW)
        let screenH = screenW / screenAspect
        // Proportional too: a fixed 96pt notch overflowed a narrow phone.
        let notchW = min(96, screenW * 0.42)
        return ZStack(alignment: .top) {
            BundledAsyncPhaseImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    // Image_fit is honored INSIDE the mockup. It was hardcoded to .fill,
                    // which is why the reporter's "Fit" attempt did nothing. Same semantics as
                    // styledImage: none → intrinsic, fill → stretch, contain/fit → .fit, else cover.
                    if fit == "none" {
                        image
                    } else if fit == "fill" {
                        image.resizable()
                    } else {
                        image.resizable()
                            .aspectRatio(contentMode: (fit == "contain" || fit == "fit") ? .fit : .fill)
                    }
                case .failure:
                    Color(hex: "#2A2A2E")
                default:
                    ZStack { Color(hex: "#2A2A2E"); ImageLoadingShimmer() }
                }
            }
            .frame(width: screenW, height: screenH)
            .clipShape(RoundedRectangle(cornerRadius: innerR))
            Capsule()
                .fill(Color.black)
                .frame(width: notchW, height: 26)
                .padding(.top, 8)
        }
        .padding(pad)
        .background(RoundedRectangle(cornerRadius: outerR).fill(Color(hex: "#101012")))
    }

    /// An image block before its picture arrives (`ImageLoadingLook`): the shimmer while it loads, nothing once it has
    /// failed, at the block's own size either way — the authored height, or the authored aspect ratio capped by it.
    @ViewBuilder
    func imageStandIn(failed: Bool, aspect: CGFloat?, height: CGFloat, ratioBox useRatioBox: Bool = false) -> some View {
        let fill = Group {
            if failed { Color.clear.accessibilityIdentifier("image_loading.clear") } else { ImageLoadingShimmer() }
        }
        if let aspect, useRatioBox {
            ratioBox(aspect: aspect, maxHeight: height).overlay(fill)
        } else if let aspect {
            fill.aspectRatio(aspect, contentMode: .fit).frame(maxWidth: .infinity, maxHeight: height)
        } else {
            fill.frame(maxWidth: .infinity).frame(height: height)
        }
    }

    // MARK: - Button (with outline variant)

    private func buttonBlock(_ block: ContentBlock, onTapOverride: (() -> Void)? = nil) -> some View {
        let btnVariant = block.variant ?? "primary"
        let radius = CGFloat(block.button_corner_radius ?? 12)
        // Device QA (2026-08-04) — consent CTA: `cta_enabled_bg_color` / `cta_disabled_bg_color` drive the
        // button background off whether the step's required fields (incl. a consent checkbox) are satisfied.
        // Reuses the SAME RequiredFieldGate the advance gate uses (over `blocks` + live `inputValues`), so the
        // CTA recolors reactively as the user toggles consent. Both nil → plain `bg_color` (non-breaking).
        // `cta_dependencies`: the button is inactive (a tap does nothing) until every named condition on the step holds,
        // drawn in `cta_disabled_bg_color`, or its own colour faded when none is set.
        let hasDependencies = CtaDependencies.has(block)
        let dependenciesMet = !hasDependencies
            || CtaDependencies.met(button: block, blocks: gateBlocks ?? blocks, inputValues: inputValues)
        // A field the host refused (or could not answer, under "block") draws the CTA disabled, like an empty required field.
        let remoteRefuses = remoteValidation?.blocksCta(gateBlocks ?? blocks, inputValues: inputValues) ?? false
        let fillHex: String = {
            let enabledHex = block.field_config?["cta_enabled_bg_color"]?.value as? String
            let disabledHex = block.field_config?["cta_disabled_bg_color"]?.value as? String
            let fallback = block.bg_color ?? (AppDNA.brandAccentHex ?? "#6366F1")
            if hasDependencies {
                let gateMet = (enabledHex == nil && disabledHex == nil)
                    || (RequiredFieldGate.evaluate(blocks: gateBlocks ?? blocks, inputValues: inputValues, rawResolvedIds: rawResolvedIds).canAdvance
                        && !remoteRefuses)
                return dependenciesMet && gateMet ? (enabledHex ?? fallback) : (disabledHex ?? fallback)
            }
            guard enabledHex != nil || disabledHex != nil else { return fallback }
            // The step's ONE layered list (every zone), markers honoured.
            let satisfied = RequiredFieldGate.evaluate(blocks: gateBlocks ?? blocks, inputValues: inputValues, rawResolvedIds: rawResolvedIds).canAdvance
                && !remoteRefuses
            return satisfied ? (enabledHex ?? fallback) : (disabledHex ?? enabledHex ?? fallback)
        }()
        let bgColor = Color(hex: fillHex)
        let txtColor = Color(hex: block.text_color ?? "#FFFFFF")
        // Authored width/colour win; the outline default is the fallback, not the rule.
        let borderColourHex = authoredButtonBorderColorHex(block.border_color)
        let borderWidth = CGFloat(authoredButtonBorderWidth(
            block.border_width, variant: btnVariant, hasColour: borderColourHex != nil,
        ))
        let borderColor = borderColourHex.map { Color(hex: $0) } ?? bgColor
        let labelText = loc?("block.\(block.id).text", block.text ?? "Continue") ?? block.text ?? "Continue"
        let fgColor = btnVariant == "outline" ? bgColor : (btnVariant == "text" ? bgColor : txtColor)
        // The step channel applies only to a `refresh_step` button with no
        // tap override (a `sound_button` plays audio instead and never dispatches its action).
        let isRefresh = onTapOverride == nil && (block.action ?? "next") == "refresh_step"
        let channel: StepInteraction? = isRefresh ? stepInteraction : nil
        // A Continue tapped while a field is being checked waits for the answer, drawn as this button's loading state.
        let advancesStep = onTapOverride == nil && ["next", "continue"].contains(block.action ?? "next")
        let isLoading = channel?.loadingBlockId == block.id || (advancesStep && remoteValidation?.ctaWaiting == true)
        // The colour the label draws in, and the spinner with it: `text_color ?? style.color ?? the
        // variant's default`, shared with Android through `ButtonLabelColour.label`. A Typography style
        // that sets no colour used to bake `.primary` here (`applyTextStyle`), so a styled button on a
        // dark fill drew near-black text in a light appearance while Android drew white.
        let labelHex = ButtonLabelColour.label(
            textColor: block.text_color, styleColor: block.style?.color, variant: btnVariant, fillHex: fillHex)
        let labelColor = Color(hex: labelHex)

        let fadesInactive = hasDependencies && !dependenciesMet
            && (block.field_config?["cta_disabled_bg_color"]?.value as? String) == nil
        // `cta_unmet_display: "hidden"`: not drawn at all (its space kept) until the dependencies hold.
        let hidesUnmet = hasDependencies && !dependenciesMet
            && CtaUnmetDisplay.resolve(block.field_config?.mapValues { $0.value }) == "hidden"
        let buttonIcon = ButtonIconLook.resolve(block.field_config?.mapValues { $0.value })
        // Drawn in its inactive look: dependencies unmet (faded or in the disabled colour), or a consent CTA showing its
        // disabled colour. The chunky edge then goes flat with it.
        let drawsDisabled: Bool = {
            if hasDependencies && !dependenciesMet { return true }
            guard let disabledHex = block.field_config?["cta_disabled_bg_color"]?.value as? String else { return false }
            let enabledHex = (block.field_config?["cta_enabled_bg_color"]?.value as? String) ?? block.bg_color ?? (AppDNA.brandAccentHex ?? "#6366F1")
            return fillHex == disabledHex && disabledHex != enabledHex
        }()
        let chunkyEdge = ChunkyEdge.button(block.field_config?.mapValues { $0.value }, fillHex: fillHex, disabled: drawsDisabled)
        // Drawn inactive, the label and its icon take `cta_disabled_text_color` (`CtaDisabledInk`); unset keeps the label's colour.
        let disabledInk: String? = drawsDisabled && !hidesUnmet ? CtaDisabledInk.resolve(block.field_config?.mapValues { $0.value }) : nil
        let inkHex = disabledInk ?? labelHex

        return Button {
            // Inactive until its dependencies hold: the tap is not an action.
            guard dependenciesMet else { return }
            // A Yes / No style button stores its answer first (`answer_field` + `answer_value`), so the advance it
            // triggers carries it and next-step rules can route on it.
            if let answer = ButtonAnswer.resolve(block.field_config?.mapValues { $0.value }) {
                inputValues[answer.field] = answer.value
            }
            if let onTapOverride {
                onTapOverride()
            } else if isRefresh {
                // Refresh the step in place. Until now `onElementInteraction` could only be
                // fired by a fixed set of interactive blocks (OTP, press-hold, the pickers…), never
                // by a button, so a "show more" or "refresh results" button had no way to ask the host
                // for new content without ALSO advancing — which sent the user to the next screen.
                // The host returns `advance: false` (the default) and the step re-renders.
                if let channel {
                    // Locked while any interaction is in flight or host data is
                    // pending: the button draws normally, and a tap is not a call.
                    channel.tapRefresh(blockId: block.id, actionValue: block.action_value)
                } else {
                    onInteract(block.id, "refresh", block.action_value)
                }
            } else if block.action == WidgetActionChannel.actionName, let widgetAction {
                // The channel gets the block itself: its how-to blocks and id ride with it, so a child
                // button at any depth — with or without an authored id — reaches the step's attempt.
                OnboardingPressedButton.shared.record(block.id, action: WidgetActionChannel.actionName)
                widgetAction.tap(block)
            } else if block.action == ShareAction.actionName {
                // `share` is dispatched HERE, where the block is: its payload is two fields
                // (`share_text`, `share_url`) that `onAction`'s (action, value) pair cannot carry.
                // The text goes through `loc` exactly as the label does — the same translation lookup
                // and `{{…}}` interpolation. The tap never reaches `onAction`: a share does not
                // advance, calls no host hook and tracks no event (Android cannot report whether a
                // share completed). This one site covers every button — top-level, and every child
                // of Multi-buttons / Row / Stack, all of which render through `buttonBlock`.
                let rawShareText = ShareAction.authoredText(of: block) ?? ""
                let shareText = loc?("block.\(block.id).share_text", rawShareText) ?? rawShareText
                ShareAction.perform(text: shareText, url: block.share_url)
            } else if block.action == StepSheets.openAction {
                // a sheet inside the step: the value the step needs is the button's `sheet_id`.
                onAction(StepSheets.openAction, block.sheet_id)
            } else {
                OnboardingPressedButton.shared.record(block.id, action: block.action ?? "next")
                onAction(block.action ?? "next", block.action_value)
            }
        } label: {
            // The icon and its spacing are authored. `sound_icon_gap` defaults to the 8 the
            // button has always used, so a button with no icon settings lays out identically.
            HStack(spacing: CGFloat(numFromConfig(block, "sound_icon_gap") ?? 8)) {
                // A library icon (`button_icon`), before the label unless authored `trailing`. Tinted
                // with the label colour when it sets none. Absent: nothing drawn, the old layout.
                if let icon = buttonIcon, !icon.trailing {
                    IconView(ref: CtaDisabledInk.icon(icon, labelHex: labelHex, disabledInk: disabledInk), size: CGFloat(icon.size))
                }
                // Gap 6: icon_emoji
                if let emoji = block.icon_emoji, !emoji.isEmpty {
                    Text(emoji)
                }
                // An authored icon: a built-in play triangle, or an uploaded image.
                //
                // Defaults to "none". The button has never drawn an icon, so anything else would
                // change the appearance of every sound button already authored — a fix nobody asked
                // for arriving as a surprise on customers' screens.
                soundButtonIcon(block)
                // Gap 6: image_url icon
                if let imageUrl = block.image_url, let url = URL(string: imageUrl) {
                    BundledAsyncImage(url: url) { image in
                        image.resizable().aspectRatio(contentMode: .fit).frame(width: 20, height: 20)
                    } placeholder: {
                        EmptyView()
                    }
                }
                // The button-specific `text_color` beats the generic Typography colour.
                // 
                // It was the other way round: `block.style.color` was applied last and silently won, so the "Text"
                // picker sitting right beside "Background" did nothing whenever a Typography colour was also set —
                // "only the separate Color setting works", exactly as reported.
                // 
                // Specificity decides, the same rule used everywhere else here (a per-plan price colour beats the
                // section's price style). Only an EXPLICITLY set `text_color` wins; unset leaves Typography in
                // charge, so a flow that styles its buttons through Typography alone is untouched.
                // 
                // ⚠️ A flow with BOTH set changes appearance — it now shows the button's own colour instead of the
                // typography one. That is the point of the fix, and it is why the override is gated on the field
                // being set rather than on its non-nil default.
                //
                // `applyTextStyle` BAKES a colour into the Text when the style sets one, so a later
                // `.foregroundColor` on the wrapping stack is a no-op — the override has to be
                // applied to the Text itself, after the style.
                // 🔴 With a style, the colour must go IN the style. `applyTextStyle` returns an
                // `AnyView`, so a `.foregroundColor` after it only sets the environment, and the Text's
                // own baked colour (`style.color ?? .primary`) wins — every styled button drew its label
                // in `.primary`, whatever `text_color` or variant said (see `TextStyleConfig.color`).
                // Without a style the Text bakes nothing, and the concrete `labelColor` reaches it.
                // Never `.foregroundColor(nil)`: it RESETS rather than inherits.
                let labelStyle: TextStyleConfig? = block.style.map { var s = $0; s.color = inkHex; return s }
                // 🔴 The label's font is set ON the Text. `applyTextStyle` and `applyButtonFontSize` set it as an
                // environment font around it, which a font already on the Text beats — so an authored size 21 / weight
                // 400 drew as the default semibold body. Same resolution as Android: the button's own `font_size`, else
                // the style's, else 17; the style's weight, else semibold; the style's family. Nothing authored: the
                // same `.body` semibold as always.
                // `button_underline` underlines the LABEL (never the icon), on every variant (`ButtonUnderline`).
                Text(labelText)
                    .font(ButtonLabelFont.font(style: block.style, fontSize: block.font_size))
                    .underline(ButtonUnderline.resolve(block.field_config?.mapValues { $0.value }))
                    .applyTextStyle(labelStyle)
                    .foregroundColor(disabledInk.map { Color(hex: $0) } ?? labelColor)
                if let icon = buttonIcon, icon.trailing {
                    IconView(ref: CtaDisabledInk.icon(icon, labelHex: labelHex, disabledInk: disabledInk), size: CGFloat(icon.size))
                }
            }
            .foregroundColor(fgColor)
            // The tapped refresh button, while its call is in flight: label and
            // icon at opacity 0 (the frame, colours and border stay), a centred platform spinner
            // tinted with the label colour on top.
            .opacity(isLoading ? 0 : 1)
            .overlay {
                if isLoading {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(labelColor)
                }
            }
            // Apply authored button_height (resize the button) instead of only intrinsic padding.
            .padding(.vertical, block.button_height == nil ? 14 : 0)
            // An auto-width pill pads its label 20pt each side, as the console does (`px-5`). With none, the pill was
            // exactly as wide as the label and its rounded corners clipped the first and last glyphs.
            // A `text` button is a bare label, as the console draws it (`py-2`, no side padding): the 20pt pill padding put
            // an auto-width "Skip" ~26pt from the text beside it, where the console and the source sit it right after it.
            .padding(.horizontal, buttonFillsWidth(block.element_width) || btnVariant == "text" ? 0 : 20)
            // `element_width: "auto"` means "as wide as the label"; this was an
            // unconditional `.infinity`, so an auto-width button still spanned the row. `nil` here
            // means unconstrained, which is exactly the content width SwiftUI would pick anyway.
            .frame(maxWidth: buttonFillsWidth(block.element_width) ? .infinity : nil)
            .frame(height: block.button_height.map { CGFloat($0) })
            .background(buttonBackground(block: block, btnVariant: btnVariant, bgColor: bgColor))
            .clipShape(RoundedRectangle(cornerRadius: radius))
            // The AUTHORED border. "Border color" and "Border width" sit on every button
            // panel and on every multi-buttons child, and this overlay read neither: it stroked the
            // BACKGROUND colour at a hardcoded 1.5, and only for `outline`. A filled button with a
            // yellow border at width 40 therefore drew nothing, which is what was reported.
            //
            // Unset is unchanged: `outline` still rings itself at 1.5 and every other variant still
            // has no border, so no published flow shifts. Only an authored width draws a new ring.
            .overlay(
                borderWidth > 0
                    ? RoundedRectangle(cornerRadius: radius).stroke(borderColor, lineWidth: borderWidth)
                    : nil
            )
            // A chunky "3D" bottom edge (`border_bottom_width` / `border_bottom_color`). Absent: untouched.
            .chunkyBottomEdge(chunkyEdge?.width, color: Color(hex: chunkyEdge?.color ?? fillHex), cornerRadius: radius)
            // a soft drop shadow on the button's own shape (`button_shadow_*`); never on a `text` button.
            .buttonDropShadow(btnVariant == "text" ? nil : ButtonShadowLook.resolve(block.field_config?.mapValues { $0.value }))
        }
        .applyPressedStyle(block.pressed_style)
        // The loading button is not tappable: no pressed-style feedback, no tap.
        .allowsHitTesting(!isLoading)
        // The faded inactive look fades the button AS ONE PICTURE, as the console's CSS `opacity` does. Without
        // the group SwiftUI applied 0.4 to the face and the label separately, so the white label was blended over the
        // already-faded face and drew light grey (~#D2D2D4) where the console and the original keep it white.
        // Only the faded button is grouped: an active one draws exactly as before.
        .if(fadesInactive) { $0.compositingGroup() }
        .opacity(fadesInactive ? CtaDependencies.inactiveOpacity : 1)
        .opacity(hidesUnmet ? 0 : 1)
        .accessibilityHidden(hidesUnmet)
        .accessibilityValue(isLoading ? Text("Loading") : Text(dependenciesMet ? "" : "Inactive"))
    }

    // MARK: - Sound Button (Device QA — s20/s22)

    /// A CTA-style button that plays an uploaded/remote audio clip (mp3/wav/aac)
    /// from `block.audio_url` on tap — reuses ALL button styling fields via
    /// `buttonBlock`. When `block.autoplay == true`, the clip plays as the block
    /// appears. Playback is routed through the shared `AudioPlayer` helper.
    /// A number out of `field_config`, tolerating Int or Double — the console serialises either.
    private func numFromConfig(_ block: ContentBlock, _ key: String) -> Double? {
        if let d = block.field_config?[key]?.value as? Double { return d }
        if let i = block.field_config?[key]?.value as? Int { return Double(i) }
        return nil
    }

    /// The Sound Button's icon. Authored source, size, colour and spacing.
    @ViewBuilder
    private func soundButtonIcon(_ block: ContentBlock) -> some View {
        let kind = (block.field_config?["sound_icon"]?.value as? String) ?? "none"
        let size = CGFloat(numFromConfig(block, "sound_icon_size") ?? 18)
        let tint = Color(hex: (block.field_config?["sound_icon_color"]?.value as? String) ?? "#FFFFFF")
        if kind == "play" {
            // The built-in fallback the issue asks for: a filled triangle, tinted.
            Image(systemName: "play.fill")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: size, height: size)
                .foregroundColor(tint)
        } else if kind == "custom",
                  let raw = block.field_config?["sound_icon_url"]?.value as? String,
                  !raw.isEmpty, let url = URL(string: raw) {
            BundledAsyncImage(url: url) { image in
                image.resizable().aspectRatio(contentMode: .fit).frame(width: size, height: size)
            } placeholder: {
                EmptyView()
            }
        }
    }

    private func soundButtonBlock(_ block: ContentBlock) -> some View {
        buttonBlock(block, onTapOverride: {
            AudioPlayer.shared.play(urlString: block.audio_url)
        })
        .onAppear {
            if block.autoplay == true {
                AudioPlayer.shared.play(urlString: block.audio_url)
            }
        }
        // Stop playback + release the AVAudioSession when the block leaves the
        // hierarchy (step change / dismiss); otherwise autoplayed audio keeps
        // playing after the user navigates away.
        .onDisappear {
            AudioPlayer.shared.stop()
        }
    }

    /// Gap 5: Button background — gradient or solid color.
    @ViewBuilder
    private func buttonBackground(block: ContentBlock, btnVariant: String, bgColor: Color) -> some View {
        if btnVariant == "outline" || btnVariant == "text" {
            Color.clear
        } else if let grad = block.block_style?.background_gradient {
            LinearGradient(
                colors: [Color(hex: grad.start ?? "#000000"), Color(hex: grad.end ?? "#FFFFFF")],
                startPoint: gradientStartPointForButton(angle: grad.angle ?? 0),
                endPoint: gradientEndPointForButton(angle: grad.angle ?? 0)
            )
        } else {
            bgColor
        }
    }

    private func gradientStartPointForButton(angle: Double) -> UnitPoint {
        let rads = angle * .pi / 180
        return UnitPoint(x: 0.5 - sin(rads) / 2, y: 0.5 + cos(rads) / 2)
    }

    private func gradientEndPointForButton(angle: Double) -> UnitPoint {
        let rads = angle * .pi / 180
        return UnitPoint(x: 0.5 + sin(rads) / 2, y: 0.5 - cos(rads) / 2)
    }

    // warning/info banner: tinted rounded card + leading icon + message. Parity with Android.
    private func warningBannerBlock(_ block: ContentBlock) -> some View {
        let variant = (block.field_config?["banner_variant"]?.value as? String) ?? "warning"
        let accentHex: String
        let defaultIcon: String
        switch variant {
        case "error": accentHex = "#EF4444"; defaultIcon = "⛔"
        case "info": accentHex = "#3B82F6"; defaultIcon = "ℹ️"
        case "success": accentHex = "#10B981"; defaultIcon = "✓"
        default: accentHex = "#F59E0B"; defaultIcon = "⚠️"
        }
        let accent = Color(hex: block.active_color ?? accentHex)
        let authoredGlyph = block.field_config?["banner_icon"]?.value as? String
        let text = loc?("block.\(block.id).text", block.text ?? "") ?? block.text ?? ""
        // Device QA (2026-08-04): bg_color/text_color were uneditable. When set they override the
        // accent-tinted background / white message text; unset keeps the variant defaults (parity w/ Android).
        let bgOverride = block.bg_color.map { Color(hex: $0) }
        // Unset `text_color` no longer means white: `WarningBannerInk` picks it from the banner's own fill
        // or from what is behind it (read at the draw site, below), so a light step gets dark ink.
        // Subtitle + alignment, own border/radius, per-role font size, font family.
        // EVERY default below reproduces the earlier render (14/medium, radius 12, 1pt accent@0.45,
        // leading), so an already-published banner is pixel-identical until an author changes something.
        // Chrome is deliberately NOT routed through `block_style`: that wrapper clips at
        // `border_radius ?? 0` and strokes on top, so it would square these corners and double the border.
        let fc = block.field_config
        let rawSubtitle = (fc?["banner_subtitle"]?.value as? String) ?? ""
        let subtitle = rawSubtitle.isEmpty
            ? ""
            : (loc?("block.\(block.id).banner_subtitle", rawSubtitle) ?? rawSubtitle)
        let align = (fc?["banner_text_align"]?.value as? String) ?? "leading"
        let hAlign: HorizontalAlignment = align == "center" ? .center : (align == "trailing" ? .trailing : .leading)
        let tAlign: TextAlignment = align == "center" ? .center : (align == "trailing" ? .trailing : .leading)
        let fAlign: Alignment = align == "center" ? .center : (align == "trailing" ? .trailing : .leading)
        // One background: `block_style` styles this card rather than drawing a second one around it.
        let chrome = WarningBannerChrome.resolve(block: block)
        let radius = CGFloat(chrome.radius)
        let borderWidth = chrome.cardBorder ? CGFloat(cfgDouble(fc?["banner_border_width"]) ?? 1) : 0
        let borderColor = (fc?["banner_border_color"]?.value as? String).map { Color(hex: $0) }
            ?? accent.opacity(0.45)
        let family = fc?["banner_font_family"]?.value as? String
        let titleFont = FontResolver.font(family: family, size: cfgDouble(fc?["banner_title_size"]) ?? 14, weight: 500)
        let subtitleFont = FontResolver.font(family: family, size: cfgDouble(fc?["banner_subtitle_size"]) ?? 13, weight: 400)
        /*
         * The four things a real app's info banner needed and this did not have: the icon
         * beside the FIRST line rather than always centred, a way to leave the icon out, a colour
         * per text, and a link under the subtitle. Every default here is what was drawn before.
         */
        let hideIcon = (fc?["banner_hide_icon"]?.value as? Bool) ?? false
        let iconAlign = (fc?["banner_icon_align"]?.value as? String) ?? "center"
        /*
         * AN UPLOADED ICON, which is the half an emoji cannot cover: a real app's info
         * banner carries its own mark, and "paste any emoji" is not a way to set one. A URL wins
         * over the glyph; the size applies to BOTH, because an 18pt PNG is unreadable and the
         * glyph has to stay at 18 for every banner already published.
         */
        let mark = BannerIconResolution.mark(
            hidden: hideIcon,
            iconURL: fc?["banner_icon_url"]?.value as? String,
            glyph: authoredGlyph,
            variantDefault: defaultIcon,
        )
        let iconSize = CGFloat(BannerIconResolution.size(cfgDouble(fc?["banner_icon_size"])))
        let rowAlign: VerticalAlignment = iconAlign == "top" ? .top : (iconAlign == "bottom" ? .bottom : .center)
        let authoredTitleColor = (fc?["banner_title_color"]?.value as? String).map { Color(hex: $0) }
        let authoredSubtitleColor = (fc?["banner_subtitle_color"]?.value as? String).map { Color(hex: $0) }
        let rawLink = (fc?["banner_link_text"]?.value as? String) ?? ""
        let linkText = rawLink.isEmpty
            ? ""
            : (loc?("block.\(block.id).banner_link_text", rawLink) ?? rawLink)
        let rawLinkURL = fc?["banner_link_url"]?.value as? String
        let linkURL = rawLinkURL.flatMap { URL(string: $0) }
        let linkColor = (fc?["banner_link_color"]?.value as? String).map { Color(hex: $0) } ?? accent
        let linkFont = FontResolver.font(family: family, size: cfgDouble(fc?["banner_link_size"]) ?? 13, weight: 600)
        return HStack(alignment: rowAlign, spacing: 10) {
            switch mark {
            case .none:
                EmptyView()
            case .image(let urlString):
                if let url = URL(string: urlString) {
                    BundledAsyncImage(url: url) { image in
                        image.resizable().aspectRatio(contentMode: .fit).frame(width: iconSize, height: iconSize)
                    } placeholder: {
                        // Reserve the square while it loads, so the message does not jump sideways.
                        Color.clear.frame(width: iconSize, height: iconSize)
                    }
                } else {
                    // An unparseable address falls back to the variant's glyph rather than a hole.
                    Text(defaultIcon).font(.system(size: iconSize))
                }
            case .glyph(let text):
                Text(text).font(.system(size: iconSize))
            }
            BackdropReader { behind, dark in
            let textColor = Color(hex: WarningBannerInk.resolve(
                textColor: block.text_color, bgColor: block.bg_color ?? chrome.wrapper?.background_color, behind: behind, darkAppearance: dark))
            let titleColor = authoredTitleColor ?? textColor
            let subtitleColor = authoredSubtitleColor ?? textColor
            VStack(alignment: hAlign, spacing: 2) {
                Text(text).font(titleFont).foregroundColor(titleColor).multilineTextAlignment(tAlign)
                if !subtitle.isEmpty {
                    Text(subtitle).font(subtitleFont).foregroundColor(subtitleColor).multilineTextAlignment(tAlign)
                }
                if !linkText.isEmpty {
                    // A link with no URL still DRAWS — an author types the words first and the
                    // address second, and a control that vanishes between the two reads as broken.
                    if linkURL != nil {
                        /*
                         * 🔴 A BUTTON THROUGH `URLSafety.open`, NOT A SwiftUI `Link`.
                         *
                         * This was `Link(linkText, destination:)`, and on a device it drew in blue,
                         * reported itself to the accessibility tree as a button, and opened
                         * NOTHING. Measured in the walk: after tapping it, Safari's state was 1
                         * (not running) and the host app's was 4 (still foreground). A `Link`'s own
                         * activation does not survive the step's tap handling — the same consumer
                         * that sits above everything the blocks carry.
                         *
                         * Routing it through `URLSafety.open` fixes the second half too, which the
                         * walk could not see: Android's banner link goes through its own
                         * `URLSafety.open` (the scheme allowlist), and a raw `Link` here bypassed
                         * that entirely — a config-supplied `javascript:` or `file:` URL would have
                         * been handed straight to the system. "Every config-driven open goes
                         * through here" is what that helper's own comment says.
                         */
                        Button {
                            URLSafety.open(rawLinkURL)
                        } label: {
                            Text(linkText).font(linkFont).foregroundColor(linkColor)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Text(linkText).font(linkFont).foregroundColor(linkColor)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: fAlign)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(chrome.cardFill == .none ? Color.clear : (bgOverride ?? accent.opacity(0.14)))
        .clipShape(RoundedRectangle(cornerRadius: radius))
        .overlay(RoundedRectangle(cornerRadius: radius).stroke(borderColor, lineWidth: borderWidth))
    }

    // Password-strength meter: 4 segment bars + label, red→amber→yellow→green ramp. Parity w/ Android.
    private func passwordStrengthBlock(_ block: ContentBlock) -> some View {
        let rawLevel = (block.field_config?["strength_level"]?.value as? Int)
            ?? cfgDouble(block.field_config?["strength_level"]).map { Int($0) } ?? 0
        let level = min(max(rawLevel, 0), 4)
        let colorHex: String
        let defLabel: String
        switch level {
        case 1: colorHex = "#EF4444"; defLabel = "Weak"
        case 2: colorHex = "#F59E0B"; defLabel = "Fair"
        case 3: colorHex = "#EAB308"; defLabel = "Good"
        case 4: colorHex = "#10B981"; defLabel = "Strong"
        default: colorHex = "#6B7280"; defLabel = ""
        }
        let accent = Color(hex: block.active_color ?? colorHex)
        let label = (block.field_config?["strength_label"]?.value as? String) ?? defLabel
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                ForEach(0..<4, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(i < level ? accent : Color(hex: "#374151"))
                        .frame(height: 6)
                }
            }
            if !label.isEmpty {
                Text(label).font(.system(size: 13, weight: .medium)).foregroundColor(accent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // Speech bubble (mascot dialogue): rounded card + a tail under it, or on its leading side pointing at a mascot.
    // `SpeechBubbleLook` decides the tail, border and type; nothing authored draws the bubble as it always was.
    // Parity with Android `SpeechBubbleBlock` + the console preview.
    private func speechBubbleBlock(_ block: ContentBlock) -> some View {
        let bubbleHex = block.bg_color ?? "#FFFFFF"
        let bubbleColor = Color(hex: bubbleHex)
        let textColor = Color(hex: block.text_color ?? "#111827")
        let look = SpeechBubbleLook.resolve(block.field_config?.mapValues { $0.value })
        let tailPos = look.tail
        // Device QA — bubble interior font family (bubble_font_family; nil → system) + tail geometry
        // (tail_width/tail_length; default 18×9).
        let bubbleFont = FontResolver.font(
            family: block.field_config?["bubble_font_family"]?.value as? String,
            size: look.fontSize, weight: look.fontWeight)
        let tailWidth = CGFloat(look.tailWidth)
        let tailLength = CGFloat(look.tailLength)
        let border = CGFloat(look.borderWidth)
        let borderColor = Color(hex: look.borderColor)
        let text = loc?("block.\(block.id).text", block.text ?? "") ?? block.text ?? ""
        // A `[word](color:HEX)` run colours that word and a `**bold**` run bolds it (`BubbleRuns`); any other text draws
        // exactly as before.
        let copy: Text = BubbleRuns.has(text)
            ? Text(SpeechBubbleRuns.attributed(
                text, linkColor: textColor,
                boldFont: FontResolver.font(
                    family: block.field_config?["bubble_font_family"]?.value as? String,
                    size: look.fontSize, weight: max(look.fontWeight, 700))))
            : Text(text)
        // `element_width: "auto"` hugs the copy (the bubble is as wide as its text, up to the width offered); otherwise it
        // spans the width, as it always has.
        let hugs = (block.element_width ?? "").trimmingCharacters(in: .whitespaces).lowercased() == "auto"
        // An authored line height is the whole line on every row, the first and the last too, with the glyphs centred in it, as CSS
        // draws it: SwiftUI's spacing goes between lines, so half of it goes above the first and below the last. Never tighter than
        // the font's own line.
        let spacing: CGFloat = LineHeightPitch.lineSpacing(
            lineHeight: look.lineHeight, family: block.field_config?["bubble_font_family"]?.value as? String,
            size: look.fontSize, weight: look.fontWeight)
        let padV: CGFloat = CGFloat(look.paddingVertical) + spacing / 2
        let bubble = copy
            .font(bubbleFont)
            .lineSpacing(spacing)
            .foregroundColor(textColor)
            .fixedSize(horizontal: false, vertical: hugs)
            .frame(maxWidth: hugs ? nil : .infinity, alignment: .leading)
            .padding(.horizontal, CGFloat(look.paddingHorizontal))
            .padding(.vertical, padV)
            .background(bubbleColor)
            .clipShape(RoundedRectangle(cornerRadius: CGFloat(look.cornerRadius)))
            .overlay(border > 0 ? RoundedRectangle(cornerRadius: CGFloat(look.cornerRadius)).strokeBorder(borderColor, lineWidth: border) : nil)
        let tail = SpeechBubbleTail(
            leading: tailPos == "leading", tailWidth: tailWidth, tailLength: tailLength,
            border: border, fill: bubbleColor, stroke: borderColor)
        return Group {
            if tailPos == "leading" {
                HStack(alignment: .center, spacing: 0) {
                    tail.padding(.trailing, -border).zIndex(1)
                    bubble
                }
            } else if hugs {
                // The tail hangs under the hugging bubble, at the same place as below (24 in from the side, or centred).
                bubble
                    .overlay(alignment: tailPos == "center" ? .bottom : tailPos == "right" ? .bottomTrailing : .bottomLeading) {
                        tail
                            .padding(.leading, tailPos == "left" ? CGFloat(look.tailInset) : 0)
                            .padding(.trailing, tailPos == "right" ? CGFloat(look.tailInset) : 0)
                            .offset(y: tailLength)
                    }
                    .padding(.bottom, tailLength)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    bubble
                    HStack(spacing: 0) {
                        if tailPos == "left" { Spacer().frame(width: CGFloat(look.tailInset)) }
                        if tailPos == "center" || tailPos == "right" { Spacer() }
                        tail
                        if tailPos == "right" { Spacer().frame(width: CGFloat(look.tailInset)) }
                        if tailPos == "center" || tailPos == "left" { Spacer() }
                    }
                    .padding(.top, -border)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    // Quiz feedback panel (correct/wrong): tinted panel + circled icon + headline + detail.
    private func feedbackPanelBlock(_ block: ContentBlock) -> some View {
        let state = (block.field_config?["feedback_state"]?.value as? String) ?? "correct"
        let accentHex: String
        let icon: String
        let defHead: String
        switch state {
        case "wrong": accentHex = "#EF4444"; icon = "✗"; defHead = "Not quite"
        case "info": accentHex = "#3B82F6"; icon = "ℹ"; defHead = "Heads up"
        default: accentHex = "#10B981"; icon = "✓"; defHead = "Great job!"
        }
        let accent = Color(hex: block.active_color ?? accentHex)
        // Device QA (2026-08-04) — above-CTA feedback: `feedback_bg_color` overrides the tinted
        // panel background; `feedback_graphic_url` swaps the built-in ✓/✗ glyph for a custom image. Both
        // default nil → identical to the existing accent-tinted glyph panel (non-breaking). The runtime
        // correct/wrong EVENT that flips `feedback_state` is a host-driven behavioral concern (deferred);
        // this is the static/config render + state-driven styling.
        let panelBg = (block.field_config?["feedback_bg_color"]?.value as? String).map { Color(hex: $0) } ?? accent.opacity(0.15)
        let graphicURL = (block.field_config?["feedback_graphic_url"]?.value as? String).flatMap { URL(string: $0) }
        let headline = loc?("block.\(block.id).text", block.text ?? defHead) ?? block.text ?? defHead
        let detail = block.field_config?["feedback_detail"]?.value as? String
        return HStack(spacing: 14) {
            ZStack {
                Circle().fill(accent).frame(width: 40, height: 40)
                if let graphicURL = graphicURL {
                    BundledAsyncImage(url: graphicURL) { image in
                        image.resizable().aspectRatio(contentMode: .fill).frame(width: 40, height: 40).clipShape(Circle())
                    } placeholder: {
                        Text(icon).font(.system(size: 20, weight: .bold)).foregroundColor(.white)
                    }
                } else {
                    Text(icon).font(.system(size: 20, weight: .bold)).foregroundColor(.white)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(headline).font(.system(size: 17, weight: .bold)).foregroundColor(accent)
                if let detail = detail, !detail.isEmpty {
                    Text(detail).font(.system(size: 14)).foregroundColor(.white.opacity(0.85))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(panelBg)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    // Session summary screen (end-of-lesson): optional headline + 2-column stat-card grid.
    /// Stat sizes ride in the same string bag as `min`/`max`/`step`, so they arrive as
    /// strings from the console. Coerced the same way `statDouble` coerces those, with a fallback
    /// rather than a zero-size font on anything unparseable.
    private func summaryStatSize(_ stat: [String: Any], _ key: String, _ fallback: CGFloat) -> CGFloat {
        let raw = stat[key]
        if let d = raw as? Double, d > 0 { return CGFloat(d) }
        if let i = raw as? Int, i > 0 { return CGFloat(i) }
        if let s = raw as? String, let d = Double(s), d > 0 { return CGFloat(d) }
        return fallback
    }

    /// A stat's string value by key. Key-as-argument like `statDouble`, so the authorability gate
    /// can see WHICH key is read — a bare subscript on the loop variable tells it nothing.
    private func summaryStatString(_ stat: [String: Any], _ key: String) -> String? {
        stat[key] as? String
    }

    private func summaryStatAlignment(_ stat: [String: Any], _ key: String) -> Alignment {
        switch stat[key] as? String {
        case "center": return .center
        case "right": return .trailing
        default: return .leading
        }
    }

    private func summaryScreenBlock(_ block: ContentBlock) -> some View {
        let statsRaw = (block.field_config?["summary_stats"]?.value as? [Any]) ?? []
        let stats: [[String: Any]] = statsRaw.compactMap { $0 as? [String: Any] }
        let headline = loc?("block.\(block.id).text", block.text ?? "") ?? block.text ?? ""
        let defaultAccent = AppDNA.brandAccentHex ?? "#6366F1"
        // Device QA (2026-08-04): cards/headline were hardcoded (#1F2937 bg, white text, center, 2-col).
        // bg_color = card bg, text_color = headline + label, summary_align = headline align,
        // stats_layout = horizontal (2-col, default) | vertical (single full-width column). Parity w/ Android.
        let cardBg = Color(hex: block.bg_color ?? "#1F2937")
        // An invisible headline was a CONSOLE defect (the preview's step surface is light by default, so a white
        // headline was invisible there). On DEVICE the default stays #FFFFFF deliberately.
        //
        // 🔴 `.primary` was tried here and reverted: it follows the SYSTEM appearance, not the
        // step's painted background. An onboarding step paints its own background — usually dark —
        // so on a light-mode device `.primary` renders the headline BLACK ON DARK: the same
        // invisibility bug, inverted. It also made three goldens render differently on CI than on
        // a developer's Mac, purely because the two simulators were in different appearance modes,
        // which is how it was caught.
        let textColor = Color(hex: block.text_color ?? "#FFFFFF")
        // The headline sits on the step, not on a card: unauthored, it takes its ink from what is behind it
        // (`UnstyledInkReader`), as text does — white on cream was invisible. The card labels keep #FFFFFF on
        // their own dark card fill.
        let authoredHeadline: Color? = block.text_color.map { Color(hex: $0) }
        let alignStr = (block.field_config?["summary_align"]?.value as? String) ?? "center"
        let headlineAlign: Alignment = alignStr == "left" ? .leading : (alignStr == "right" ? .trailing : .center)
        let headlineTextAlign: TextAlignment = alignStr == "left" ? .leading : (alignStr == "right" ? .trailing : .center)
        let perRow = (block.field_config?["stats_layout"]?.value as? String) == "vertical" ? 1 : 2
        // Chunked WITH the stat's position in the block, because a stat's fallback input key is
        // derived from that position (`summaryStatFieldId`). Chunking the bare dictionaries loses it:
        // the inner ForEach offset is the index within the ROW, not within the block, so a stat in
        // the second column would derive a key that collides with the first column of the next row.
        let indexedStats = Array(stats.enumerated())
        let rows: [[(offset: Int, element: [String: Any])]] = stride(from: 0, to: indexedStats.count, by: perRow).map {
            Array(indexedStats[$0..<min($0 + perRow, indexedStats.count)])
        }
        return VStack(spacing: 12) {
            if !headline.isEmpty {
                UnstyledInkReader { ink in
                    Text(headline).font(.system(size: 22, weight: .bold)).foregroundColor(authoredHeadline ?? ink)
                        .multilineTextAlignment(headlineTextAlign)
                        .frame(maxWidth: .infinity, alignment: headlineAlign)
                }
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { _, rowStats in
                HStack(spacing: 12) {
                    ForEach(rowStats, id: \.offset) { statIndex, m in
                        // Coerce — a numeric stat value (Int/Double) cast `as? String` would blank the card.
                        let value = (m["value"] as? String) ?? (m["value"]).map { "\($0)" } ?? ""
                        let label = (m["label"] as? String) ?? (m["label"]).map { "\($0)" } ?? ""
                        let color = Color(hex: (m["color"] as? String) ?? defaultAccent)
                        // A stat may HOST a control instead of showing a fixed value.
                        // The required-gate half of this shipped without the rendering half, on both
                        // platforms: `RequiredFieldGate` blocks on an unanswered stat input while nothing
                        // ever drew one, so a stat marked required could not be satisfied and the step
                        // could not be advanced at all. A gate for a control that does not exist is worse
                        // than neither.
                        let statInput = (m["input"] as? String) ?? "none"
                        // An author who set an `input` but no `field_id` got an EMPTY CARD:
                        // the control was skipped on the blank id and the else-branch drew this stat's
                        // (also blank) value and label. Fall back to a stable derived key so the
                        // control renders. `RequiredFieldGate` derives the SAME key.
                        let statFieldId = summaryStatFieldId(blockId: block.id, index: statIndex, stat: m)
                        // The sub-headline's own type. `color` above styles the VALUE; the
                        // label under it had no colour, size or alignment at all, and neither did a
                        // slider/stepper's displayed number — the same text through a different
                        // control. An authored label colour drops the 0.7 opacity with it: an
                        // author who picked a colour meant that colour.
                        let statLabelColor = (summaryStatString(m, "label_color")).flatMap { $0.isEmpty ? nil : Color(hex: $0) }
                            ?? textColor.opacity(0.7)
                        let statLabelSize = summaryStatSize(m, "label_font_size", 13)
                        let statValueSize = summaryStatSize(m, "value_font_size", 24)
                        let statAlign = summaryStatAlignment(m, "align")
                        VStack(alignment: statAlign.horizontal, spacing: 4) {
                            if statInput != "none" {
                                SummaryStatInput(
                                    stat: m,
                                    fieldId: statFieldId,
                                    valueColor: color,
                                    labelColor: statLabelColor,
                                    labelSize: statLabelSize,
                                    valueSize: statValueSize,
                                    label: label,
                                    inputValues: $inputValues,
                                    onInteract: onInteract,
                                    blockId: block.id,
                                )
                            } else {
                                SummaryTileValue(value: value, size: statValueSize, color: color, alignment: statAlign.horizontal)
                                Text(label).font(.system(size: statLabelSize)).foregroundColor(statLabelColor)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: statAlign)
                        .padding(16)
                        // Tiles in a row share a height: the row is as tall as its tallest tile, and each fills it.
                        .frame(maxHeight: .infinity, alignment: .top)
                        .background(cardBg)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    if perRow == 2 && rowStats.count == 1 { Spacer().frame(maxWidth: .infinity) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // Health/HealthKit connect: a tappable card (icon + title + subtitle + chevron/✓). Native connect
    // flow is host-driven via onAction("health_connect"). Parity with Android.
    private func healthConnectBlock(_ block: ContentBlock) -> some View {
        // Provider is PLATFORM-FIXED: iOS always shows Apple Health (Google Fit is Android-only).
        let connected = (block.field_config?["connected"]?.value as? Bool) ?? false
        let icon = "❤️"
        let defLabel = "Connect Apple Health"
        let iconBgHex = "#FF2D55"
        let label = loc?("block.\(block.id).text", block.text ?? defLabel) ?? block.text ?? defLabel
        let subtitle = (block.field_config?["health_subtitle"]?.value as? String) ?? "Sync steps, workouts & vitals"
        return Button {
            onAction("health_connect", nil)
            // Provider is platform-fixed on iOS (Apple Health).
            onInteract(block.id, "health_connect", "apple_health")
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle().fill(Color(hex: iconBgHex).opacity(0.18)).frame(width: 44, height: 44)
                    Text(icon).font(.system(size: 22))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(label).font(.system(size: 16, weight: .semibold)).foregroundColor(.white)
                    Text(subtitle).font(.system(size: 13)).foregroundColor(.white.opacity(0.6))
                }
                Spacer(minLength: 0)
                if connected {
                    Text("✓").font(.system(size: 20, weight: .bold)).foregroundColor(Color(hex: "#10B981"))
                } else {
                    Text("›").font(.system(size: 26)).foregroundColor(.white.opacity(0.5))
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(hex: "#1F2937"))
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    // Interactive footer: dark-mode capsule toggle + language switcher pill. Custom capsule switch
    // (not the native widget) so both platforms pixel-match. Parity with Android.
    private func settingsFooterBlock(_ block: ContentBlock) -> some View {
        let darkMode = (block.field_config?["dark_mode"]?.value as? Bool) ?? false
        let language = (block.field_config?["language"]?.value as? String) ?? "English"
        let accent = Color(hex: block.active_color ?? (AppDNA.brandAccentHex ?? "#6366F1"))
        return HStack {
            HStack(spacing: 10) {
                Text("🌙").font(.system(size: 18))
                Button {
                    onAction("toggle_dark_mode", nil)
                    onInteract(block.id, "toggle_dark_mode", String(!darkMode))
                } label: {
                    ZStack(alignment: darkMode ? .trailing : .leading) {
                        RoundedRectangle(cornerRadius: 14)
                            .fill(darkMode ? accent : Color.white.opacity(0.22))
                            .frame(width: 46, height: 28)
                        Circle().fill(Color.white).frame(width: 22, height: 22).padding(3)
                    }
                }
                .buttonStyle(.plain)
            }
            Spacer()
            Button {
                onAction("switch_language", nil)
                onInteract(block.id, "switch_language", language)
            } label: {
                HStack(spacing: 7) {
                    Text("🌐").font(.system(size: 15))
                    Text(language).font(.system(size: 14, weight: .medium)).foregroundColor(.white)
                    Text("▾").font(.system(size: 13)).foregroundColor(.white.opacity(0.6))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color(hex: "#1F2937"))
                .clipShape(RoundedRectangle(cornerRadius: 20))
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
    }

    // MARK: - List

    private func listBlock(_ block: ContentBlock) -> some View {
        // Unstyled items and markers take their ink from what is behind the list, as text does.
        UnstyledInkReader { ink in
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array((block.items ?? []).enumerated()), id: \.offset) { index, item in
                HStack(spacing: 10) {
                    listMarker(style: block.list_style ?? "bullet", index: index, checkColor: block.check_color,
                               marker: ListMarkerInk.resolve(style: block.list_style, textColor: block.style?.color, checkColor: block.check_color),
                               ink: ink)
                    // Localize each list item using block id + index key
                    let itemText = Text(loc?("block.\(block.id).item.\(index)", item) ?? item)
                    if let style = block.style {
                        // MERGED over the item's own 17pt body default, as Android merges over its
                        // 17sp base: a colour-only style used to redraw the item at the legacy 16pt.
                        itemText.applyTextStyle(style, defaults: TextStyleDefaults(size: 17, weight: 400, color: ink))
                    } else {
                        itemText.foregroundColor(ink)
                    }
                }
            }
        }
        // A list with a width fills it BEFORE its card is drawn. The card is `block_style`, applied around this
        // content, so a hugging VStack drew a card only as wide as its longest row whatever `element_width` said.
        // The outer sizing frame decides how wide the fill is, as it does for every block.
        .frame(maxWidth: listFillsWidth(block.element_width) ? .infinity : nil, alignment: .leading)
        }
    }

    /// `marker` is `ListMarkerInk.resolve`: the item's own ink (the list's authored text colour, else `ink`, the
    /// unstyled ink read off the background) and its strength. A number is drawn at full strength, so it meets the
    /// contrast its item text does; at 0.6 a near-black brand ink fell below WCAG AA.
    private func listMarker(style: String, index: Int, checkColor: String? = nil, marker: ListMarkerInk.Resolved, ink: Color = .primary) -> AnyView {
        let markerColor = (marker.color.map { Color(hex: $0) } ?? ink).opacity(marker.alpha)
        switch style {
        case "numbered":
            return AnyView(Text("\(index + 1).")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(markerColor))
        case "check":
            // Honor authored check_color (editor default green #22C55E); was hardcoded brandAccent.
            return AnyView(Image(systemName: "checkmark.circle.fill")
                .font(.subheadline)
                .foregroundColor(markerColor))
        default:
            return AnyView(Circle()
                .fill(markerColor)
                .frame(width: 6, height: 6))
        }
    }

    // MARK: - Divider

    private func dividerBlock(_ block: ContentBlock) -> some View {
        DividerBlockView(block: block)
    }

    // MARK: - Badge

    private func badgeBlock(_ block: ContentBlock) -> some View {
        Text(loc?("block.\(block.id).badge", block.badge_text ?? "") ?? block.badge_text ?? "")
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(Color(hex: block.badge_bg_color ?? (AppDNA.brandAccentHex ?? "#6366F1")))
            .foregroundColor(Color(hex: block.badge_text_color ?? "#FFFFFF"))
            .clipShape(RoundedRectangle(cornerRadius: CGFloat(block.badge_corner_radius ?? 999)))
    }

    // MARK: - Icon

    private func iconBlock(_ block: ContentBlock) -> some View {
        let alignment: Alignment = {
            switch block.icon_alignment {
            case "left": return .leading
            case "right": return .trailing
            default: return .center
            }
        }()

        return Group {
            // Support IconReference (structured icon) or plain emoji string
            if let iconRef = block.icon_ref {
                IconView(ref: iconRef, size: CGFloat(block.icon_size ?? 32))
            } else {
                Text(block.icon_emoji ?? "")
                    .font(.system(size: CGFloat(block.icon_size ?? 32)))
            }
        }
        .frame(maxWidth: .infinity, alignment: alignment)
    }

    // MARK: - Toggle

    private func toggleBlock(_ block: ContentBlock) -> some View {
        let settings = ToggleSettings(fc: block.field_config)
        let binding = Binding<Bool>(
            get: { toggleValues[block.id] ?? (block.toggle_default ?? false) },
            set: { value in
                toggleValues[block.id] = value
                if let action = settings.action { onInteract(block.id, action, String(value)) }
            }
        )

        return VStack(alignment: .leading, spacing: 4) {
            Toggle(isOn: binding) {
                Text(loc?("block.\(block.id).label", block.toggle_label ?? "") ?? block.toggle_label ?? "")
                    .foregroundColor(settings.labelColor.map { Color(hex: $0) })
            }
                .tint(Color(hex: settings.onColor ?? (AppDNA.brandAccentHex ?? "#6366F1")))
            if let desc = block.toggle_description {
                Text(loc?("block.\(block.id).description", desc) ?? desc)
                    .font(.caption)
                    .foregroundColor(settings.descriptionColor.map { Color(hex: $0) } ?? .secondary)
            }
        }
    }

    // MARK: - Video (Full VideoBlockView with playback)

    private func videoBlock(_ block: ContentBlock) -> some View {
        let effectiveHeight = CGFloat(block.video_height ?? block.height ?? 200)
        let effectiveCornerRadius = CGFloat(block.video_corner_radius ?? block.corner_radius ?? 8)

        return Group {
            // Use VideoBlockView for full playback when video_url is present
            if let videoUrl = block.video_url {
                let videoBlock = VideoBlock(
                    video_url: videoUrl,
                    video_thumbnail_url: block.video_thumbnail_url ?? block.image_url,
                    video_height: Double(effectiveHeight),
                    video_corner_radius: Double(effectiveCornerRadius),
                    // Fall back to the video_*-prefixed
                    // keys the console editor + preview + Android write, so an
                    // authored video_autoplay/_loop/_muted/_controls is honored.
                    autoplay: block.autoplay ?? block.video_autoplay,
                    loop: block.loop ?? block.video_loop,
                    muted: block.muted ?? block.video_muted,
                    controls: block.controls ?? block.video_controls,
                    inline_playback: true
                )
                VideoBlockView(block: videoBlock)
            } else if let thumbUrl = block.video_thumbnail_url ?? block.image_url,
                      let url = URL(string: thumbUrl) {
                // Fallback: thumbnail-only display when no video_url
                BundledAsyncPhaseImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        ZStack {
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                                .frame(maxHeight: effectiveHeight)
                                .clipShape(RoundedRectangle(cornerRadius: effectiveCornerRadius))
                                .accessibilityLabel(block.alt ?? "Video")
                            Image(systemName: "play.circle.fill")
                                .font(.system(size: 48))
                                .foregroundColor(.white.opacity(0.9))
                                .shadow(radius: 4)
                        }
                    default:
                        ProgressView().frame(height: effectiveHeight)
                    }
                }
            } else {
                RoundedRectangle(cornerRadius: effectiveCornerRadius)
                    .fill(Color.gray.opacity(0.2))
                    .frame(height: effectiveHeight)
                    .overlay(Image(systemName: "play.circle").font(.largeTitle).foregroundColor(.gray))
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Lottie

    private func lottieBlock(_ block: ContentBlock) -> some View {
        Group {
            if let lottieUrl = block.lottie_url {
                let lottieData = LottieBlock(
                    lottie_url: lottieUrl,
                    autoplay: block.autoplay ?? true,
                    loop: block.loop ?? true,
                    speed: block.lottie_speed ?? 1.0,  // Editor now authors lottie_speed (decoupled from the overloaded string `speed` particle key)
                    width: block.lottie_width,
                    height: block.lottie_height ?? block.height ?? 160,
                    alignment: block.icon_alignment ?? block.alignment ?? "center",  // Editor writes block.alignment
                    play_on_scroll: block.play_on_scroll,
                    play_on_tap: block.play_on_tap
                )
                LottieBlockView(block: lottieData)
            } else {
                EmptyView()
            }
        }
    }

    // MARK: - Rive

    private func riveBlock(_ block: ContentBlock) -> some View {
        Group {
            if let riveUrl = block.rive_url {
                let riveData = RiveBlock(
                    rive_url: riveUrl,
                    artboard: block.artboard,
                    state_machine: block.state_machine,
                    autoplay: block.autoplay ?? true,
                    height: block.height ?? 160,
                    alignment: block.icon_alignment ?? block.alignment ?? "center",  // Editor writes block.alignment
                    // The authored state-machine inputs. This was `nil`, so `applyInputs` — which
                    // exists, and maps bool/number/other to the three Rive input kinds — could
                    // never run from an onboarding block.
                    inputs: block.inputs,
                    trigger_on_step_complete: block.trigger_on_step_complete
                )
                RiveBlockView(block: riveData)
            } else {
                EmptyView()
            }
        }
    }

    // MARK: - Page Indicator

    private func pageIndicatorBlock(_ block: ContentBlock) -> some View {
        // Clamp to a sane range; ForEach(0..<dotCount) crashes on a negative/huge count.
        let dotCount = min(max(block.dot_count ?? totalSteps, 0), 50)
        // Auto-bind active_index to current step index when not explicitly set
        let activeIdx = block.active_index ?? currentStepIndex
        let dotSize = CGFloat(block.dot_size ?? 8)
        let dotSpacing = CGFloat(block.dot_spacing ?? 8)
        let activeW = block.active_dot_width.map { CGFloat($0) }
        let activeColor = Color(hex: block.active_color ?? (AppDNA.brandAccentHex ?? "#6366F1"))
        let inactiveColor = Color(hex: block.inactive_color ?? "#D1D5DB")
        // SPEC — per-dot shape (default "circle" preserves the legacy Capsule/Circle look).
        let dotShape = (block.dot_shape ?? "circle").lowercased()

        let align: Alignment = {
            switch block.alignment {
            case "left": return .leading
            case "right": return .trailing
            default: return .center
            }
        }()

        return HStack(spacing: dotSpacing) {
            ForEach(0..<dotCount, id: \.self) { index in
                let isActive = index == activeIdx
                let color = isActive ? activeColor : inactiveColor
                let w = PageDotWidth.width(isActive: isActive, dotSize: dotSize, activeWidth: activeW,
                                           inactiveWidth: block.inactive_dot_width.map { CGFloat($0) })
                pageDot(shape: dotShape, color: color, width: w, height: dotSize, isActive: isActive)
            }
        }
        .frame(maxWidth: .infinity, alignment: align)
        .accessibilityLabel("Page \(activeIdx + 1) of \(dotCount)")
    }

    /// One page-indicator dot rendered in the configured shape. Circle keeps the
    /// legacy behaviour exactly: active pill (active_dot_width set) → Capsule,
    /// otherwise Circle.
    @ViewBuilder
    private func pageDot(shape: String, color: Color, width: CGFloat, height: CGFloat, isActive: Bool) -> some View {
        switch shape {
        case "rectangle":
            Rectangle().fill(color).frame(width: width, height: height)
        case "triangle":
            PageDotTriangle().fill(color).frame(width: width, height: height)
        case "star":
            Image(systemName: "star.fill")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .foregroundColor(color)
                .frame(width: width, height: height)
        default: // "circle"
            if width != height {
                Capsule().fill(color).frame(width: width, height: height)
            } else {
                Circle().fill(color).frame(width: width, height: height)
            }
        }
    }

    // MARK: - Social Login

    private func socialLoginBlock(_ block: ContentBlock) -> some View {
        let providerList = (block.providers ?? []).filter { $0.enabled != false }
        let btnStyle = block.button_style ?? "filled"
        let btnHeight = CGFloat(block.button_height ?? 50)
        let btnSpacing = CGFloat(block.spacing ?? 12)
        let btnRadius = CGFloat(block.button_corner_radius ?? 12)

        // When email_login_placement == "below_inputs"
        // the email provider renders first, then a spacer, then the other
        // providers. This is the expected layout when the social_login block
        // sits directly under email+password input blocks.
        let placement = block.email_login_placement ?? "with_providers"
        let emailSpacer = CGFloat(block.email_cta_spacing_below ?? 16)
        let textAlign = block.button_text_align ?? "center"
        // Social-Login styling v2 — divider color + placement.
        let dividerColor: Color = {
            if let hex = block.divider_color, !hex.isEmpty { return Color(hex: hex) }
            return Color.gray.opacity(0.3)
        }()
        // The LINE took `divider_color` and the TEXT between the segments was pinned to
        // `.secondary`, so "or continue with email" could not be themed at all: on a dark step it
        // read as unstyled grey next to lines the author had coloured. Unset keeps `.secondary`, so
        // every existing flow renders byte-identically.
        // Read from `field_config`, matching Android: `ContentBlock` there is one constructor
        // parameter away from the JVM's 255-argument ceiling, so this key cannot be a top-level
        // field on both platforms — and one wire location is the point.
        let dividerTextColor: Color? = {
            if let hex = block.field_config?["divider_text_color"]?.value as? String, !hex.isEmpty {
                return Color(hex: hex)
            }
            return nil
        }()
        let dividerPosition = block.divider_position ?? "bottom"
        let (topGroup, bottomGroup): ([SocialProviderConfig], [SocialProviderConfig]) = {
            if placement == "below_inputs", let emailIdx = providerList.firstIndex(where: { ($0.type ?? "") == "email" }) {
                var rest = providerList
                let email = rest.remove(at: emailIdx)
                return ([email], rest)
            }
            return (providerList, [])
        }()

        // Optional divider between social login and other options. Placement is
        // controlled by divider_position ("top" | "bottom").
        let divider = Group {
            if block.show_divider == true {
                HStack(spacing: 12) {
                    Rectangle().fill(dividerColor).frame(height: 1)
                    Text(loc?("block.\(block.id).divider", block.divider_text ?? "or") ?? block.divider_text ?? "or")
                        .font(.subheadline)
                        .foregroundColor(dividerTextColor ?? .secondary)
                    Rectangle().fill(dividerColor).frame(height: 1)
                }
            }
        }

        // The divider is a SLOT in the stack, not one of two fixed ends.
        //
        // `top` is slot 0 and `bottom` is the last slot, kept as their own values so no flow
        // authored before this release changes and an older SDK build still understands them.
        // `after` names an interior slot through `field_config.divider_after_index` (0-based, the
        // divider sits AFTER that provider) — ContentBlock is at the JVM argument ceiling, so the
        // index cannot be a top-level field.
        let dividerSlot: Int = {
            if dividerPosition == "top" { return 0 }
            guard dividerPosition == "after" else { return topGroup.count }
            let raw: Int = {
                if let i = block.field_config?["divider_after_index"]?.value as? Int { return i }
                if let d = block.field_config?["divider_after_index"]?.value as? Double { return Int(d) }
                return 0
            }()
            return min(max(raw + 1, 0), topGroup.count)
        }()

        // `provider_layout: "icon_row"`: round icon-only buttons in one centred row (`SocialLayoutLook`).
        let layout = SocialLayoutLook.resolve(block.field_config?.mapValues { $0.value })

        // Left-aligned labels share one icon column, so they line up whatever each glyph's own width is.
        let iconColumn: SocialIconColumn? = textAlign == "leading" && !layout.iconRow
            ? SocialIconColumn.resolve(providerList) { p in
                guard p.type == "google", p.icon_style != "monochrome_light", p.icon_style != "monochrome_dark" else { return false }
                let authored: String? = p.bg_color.flatMap { $0.isEmpty ? nil : $0 }
                let hex: String? = authored ?? socialLoginBgHex("google", style: btnStyle, blockAccent: block.accent_color, blockBg: block.bg_color)
                return GoogleMarkChip.isNeeded(buttonStyle: btnStyle, backgroundHex: hex, iconStyle: p.icon_style)
            } : nil

        return VStack(spacing: btnSpacing) {
            if layout.iconRow {
                if dividerPosition == "top" { divider }
                HStack(spacing: btnSpacing) {
                    ForEach(Array(providerList.enumerated()), id: \.offset) { index, provider in
                        socialLoginButton(
                            provider, index: index, blockId: block.id, btnStyle: btnStyle, btnHeight: btnHeight,
                            blockRadius: btnRadius, textAlign: textAlign, blockAccentColor: block.accent_color,
                            blockBgColor: block.bg_color, pressedStyle: block.pressed_style,
                            iconOnlySize: CGFloat(layout.size)
                        )
                    }
                }
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("social_login_icon_row")
                if dividerPosition != "top" { divider }
            } else {
            if dividerSlot == 0 { divider }
            ForEach(Array(topGroup.enumerated()), id: \.offset) { index, provider in
                socialLoginButton(provider, index: index, blockId: block.id, btnStyle: btnStyle, btnHeight: btnHeight, blockRadius: btnRadius, textAlign: textAlign, blockAccentColor: block.accent_color, blockBgColor: block.bg_color, pressedStyle: block.pressed_style, iconColumn: iconColumn)
                // `&& dividerSlot < topGroup.count` is load-bearing. "bottom" is the DEFAULT and
                // resolves to `topGroup.count`, so without it this fires on the last provider AND the end slot
                // below fires too: two dividers on every default-configured block, confirmed on a simulator and
                // two physical iPhones. Android (ContentBlockRenderer.kt:4465) and the console preview
                // (OnboardingStepPreview.tsx:1870) have always carried this guard; only iOS lacked it.
                if dividerSlot == index + 1 && dividerSlot < topGroup.count { divider }
            }
            if placement == "below_inputs" && !topGroup.isEmpty && !bottomGroup.isEmpty {
                // Subtract the VStack's own spacing so the visual gap between the
                // email button and the first OAuth button equals emailSpacer.
                Color.clear.frame(height: max(0, emailSpacer - btnSpacing))
            }
            ForEach(Array(bottomGroup.enumerated()), id: \.offset) { idx, provider in
                // Mirror Android's post-split index scheme: bottomGroup labels are
                // localized under topGroup.count + idx (see ContentBlockRenderer.kt).
                socialLoginButton(provider, index: topGroup.count + idx, blockId: block.id, btnStyle: btnStyle, btnHeight: btnHeight, blockRadius: btnRadius, textAlign: textAlign, blockAccentColor: block.accent_color, blockBgColor: block.bg_color, pressedStyle: block.pressed_style, iconColumn: iconColumn)
            }
            // The end slot. Guarded on the slot rather than "not top", so an interior slot does
            // not also draw one down here — which is what a `!= top` test would do.
            //
            // `topGroup.count > 0` closes the other overlap: with NO providers, "bottom" also resolves
            // to slot 0, so the head slot above and this one both fired. Head owns the empty case.
            if dividerSlot >= topGroup.count && topGroup.count > 0 { divider }
            }
        }
    }

    /// One social-login button with per-provider color/radius overrides applied.
    /// Any nil override falls back to the brand default
    /// (Apple=black, Google=#4285F4, email=#6366F1, etc.).
    private func socialLoginButton(_ provider: SocialProviderConfig, index: Int, blockId: String, btnStyle: String, btnHeight: CGFloat, blockRadius: CGFloat, textAlign: String = "center", blockAccentColor: String? = nil, blockBgColor: String? = nil, pressedStyle: PressedStyle? = nil, iconOnlySize: CGFloat? = nil, iconColumn: SocialIconColumn? = nil) -> some View {
        let providerType = provider.type ?? ""
        // `provider_layout: "icon_row"`: a circle `iconOnlySize` across, glyph only, the label as its accessibility name.
        let radius = iconOnlySize.map { $0 / 2 } ?? CGFloat(provider.corner_radius ?? Double(blockRadius))
        let labelText = loc?("block.\(blockId).provider.\(index)", provider.label ?? socialLoginDefaultLabel(providerType))
            ?? provider.label ?? socialLoginDefaultLabel(providerType)
        let bgColor: Color = {
            if let hex = provider.bg_color, !hex.isEmpty { return Color(hex: hex) }
            return socialLoginBgColor(providerType, style: btnStyle, blockAccent: blockAccentColor, blockBg: blockBgColor)
        }()
        /*
         * The same background as a HEX, because `Color` cannot be measured back and the
         * chip rule needs a luminance. Resolved through the same brand table the view uses, so the
         * two cannot answer differently.
         */
        let bgHex: String? = {
            if let hex = provider.bg_color, !hex.isEmpty { return hex }
            return socialLoginBgHex(providerType, style: btnStyle, blockAccent: blockAccentColor, blockBg: blockBgColor)
        }()
        let textColor: Color = {
            if let hex = provider.text_color, !hex.isEmpty { return Color(hex: hex) }
            return socialLoginTextColor(providerType, style: btnStyle)
        }()
        let borderColor: Color = {
            if let hex = provider.border_color, !hex.isEmpty { return Color(hex: hex) }
            return socialLoginBorderColor(providerType, style: btnStyle)
        }()
        let borderWidth: CGFloat = {
            if let w = provider.border_width { return CGFloat(w) }
            return btnStyle == "outlined" ? 1.5 : 0
        }()
        // Whether this button draws a glyph at all (the branches below). A button with none and no icon column must add no glyph slot:
        // an empty slot still takes the stack's spacing, which moved a centred "Continue with Email" half of it to the right.
        let drawsGlyph: Bool = provider.show_icon != false && (
            (provider.icon_url.map { !$0.isEmpty && URL(string: $0) != nil } ?? false)
                || SocialProviderGlyph.resolve(type: providerType, showIcon: provider.show_icon) == "envelope"
                || providerType != "email")
        return Button {
            for emit in SocialLoginActionDispatcher.actions(forProviderType: providerType) {
                onAction(emit.action, emit.value)
            }
        } label: {
            // The provider's own glyph-to-label space (`icon_spacing`); nil keeps 10, the Facebook mark's clear space.
            HStack(spacing: SocialIconSpacingLook.resolve(provider.icon_spacing?.value).map { CGFloat($0) } ?? iconColumn?.gap.map { CGFloat($0) } ?? 10) {
                // a left-aligned block's glyph sits centred in the block's one icon column, so every label lines up.
                if iconColumn != nil || drawsGlyph {
                ZStack {
                if let column = iconColumn { Color.clear.frame(width: CGFloat(column.width), height: 1) }
                // `show_icon` — false hides the glyph, true gives email its envelope (`SocialProviderGlyph`).
                let glyph = SocialProviderGlyph.resolve(type: providerType, showIcon: provider.show_icon)
                // the provider's own glyph size; nil keeps each glyph's size.
                let glyphSize = SocialIconSizeLook.resolve(provider.icon_size?.value).map { CGFloat($0) }
                // Social-Login styling v2 — a custom icon_url overrides the built-in
                // provider glyph (email still suppresses its glyph unless a URL is set).
                if provider.show_icon == false {
                    EmptyView()
                } else if let iconURL = provider.icon_url, !iconURL.isEmpty, let url = URL(string: iconURL) {
                    BundledAsyncImage(url: url) { image in
                        image.resizable().aspectRatio(contentMode: .fit).frame(width: glyphSize ?? 20, height: glyphSize ?? 20)
                    } placeholder: {
                        EmptyView()
                    }
                } else if glyph == "envelope" {
                    socialLoginIcon("email", iconStyle: provider.icon_style, buttonTextColor: textColor, btnStyle: btnStyle, backgroundHex: bgHex, size: glyphSize)
                        .accessibilityIdentifier("social_login_email_mark")
                } else if providerType != "email" {
                    // No glyph for the email provider (parity with Android): the
                    // envelope rendered awkwardly on the brand-tinted "Continue with Email"
                    // button and its reserved spacing offset the label. Plain centered CTA.
                    socialLoginIcon(providerType, iconStyle: provider.icon_style, buttonTextColor: textColor, btnStyle: btnStyle, backgroundHex: bgHex, size: glyphSize)
                }
                }
                .frame(width: iconColumn.map { CGFloat($0.width) })
                }
                // Localize the provider label like Android (loc "block.<id>.provider.<index>"),
                // falling back to the authored label then the brand default.
                if iconOnlySize == nil {
                    Text(labelText)
                        // Per-provider label size. `.body` is ~17pt, which is the size this
                        // rendered at before the field existed, so an unset value is byte-identical to
                        // the previous behaviour rather than a silent restyle of every existing flow.
                        // the provider's own `font_weight`, else the semibold it always was.
                        .font(.system(size: provider.font_size.map { CGFloat($0) } ?? 17,
                                      weight: SocialLabelWeightLook.fontWeight(SocialLabelWeightLook.resolve(provider.font_weight?.value))))
                }
            }
            .padding(.horizontal, textAlign == "leading" && iconOnlySize == nil ? 16 : 0)
            .frame(maxWidth: iconOnlySize ?? .infinity, alignment: textAlign == "leading" && iconOnlySize == nil ? .leading : .center)
            .frame(height: iconOnlySize ?? btnHeight)
            .foregroundColor(textColor)
            .background(bgColor)
            .clipShape(RoundedRectangle(cornerRadius: radius))
            .overlay(
                RoundedRectangle(cornerRadius: radius)
                    .stroke(borderColor, lineWidth: borderWidth)
            )
        }
        .applyPressedStyle(pressedStyle)
        // An icon-only button is named by its label.
        .accessibilityLabel(Text(labelText))
    }

    // Social login helpers

    /// Social login icon with configurable style.
    /// icon_style: "default", "monochrome_light" (white icons), "monochrome_dark" (black icons),
    ///             "filled" (colored bg), "outline" (border only).
    /// `size`: the provider's `icon_size` (points); nil keeps each glyph's own size.
    private func socialLoginIcon(_ type: String, iconStyle: String? = nil, buttonTextColor: Color = .primary, btnStyle: String = "filled", backgroundHex: String? = nil, size: CGFloat? = nil) -> AnyView {
        let style = iconStyle ?? "default"
        // Monochrome styles force icon color; default uses provider-native colors
        let monoColor: Color? = style == "monochrome_light" ? .white
            : style == "monochrome_dark" ? .black
            : nil

        switch type {
        case "apple":
            // The mark takes the label's colour unless a monochrome style forces one. `.foregroundColor(nil)` here
            // RESET the ink to the Button's tint, so the default style drew a system-blue logo on the black pill while
            // the console and the original draw it white with the label.
            return AnyView(Image(systemName: "applelogo")
                .font(size.map { Font.system(size: $0, weight: .medium) } ?? Font.body.weight(.medium))
                .foregroundColor(monoColor ?? buttonTextColor))
        case "google":
            if let mono = monoColor {
                // A monochrome style is an explicit author choice, and Google's guidelines allow a
                // white or black mark on a coloured button — the letterform stands in for it at
                // these sizes, as it always has.
                return AnyView(Text("G")
                    .font(.system(size: size ?? 18, weight: .bold, design: .rounded))
                    .foregroundColor(mono))
            }
            /*
             * THE OFFICIAL MARK, not a letter.
             *
             * This drew `Text("G")` in a rounded bold font, so a Sign in with Google button could
             * not be made to match Google's own branding guidelines — which require the official
             * asset, unmodified. The file ships in the SDK bundle
             * (`Resources/appdna_google_g.png`, provenance in its `.LICENSE` sidecar) rather than
             * being fetched, so the button draws correctly offline and on first launch.
             *
             * The letterform stays as the fallback: a host that strips SPM resources, or an older
             * cached bundle, gets what it has always had rather than an empty button.
             */
            if let url = AppDNAResources.bundle?.url(forResource: "appdna_google_g", withExtension: "png"),
               let data = try? Data(contentsOf: url),
               let image = UIImage(data: data) {
                /*
                 * A WHITE CHIP WHEN THE BUTTON IS TOO DARK TO READ A BLUE ARM AGAINST.
                 *
                 * The mark is red, yellow, green and BLUE, and the Google provider's default fill
                 * is `#4285F4`: the blue arm and crossbar disappear into it and the mark reads as
                 * a "C" — intact at 4×, illegible at 18pt. Google's guidelines put the mark on a
                 * white surface, so the chip is what they ask for and it keeps the author's chosen
                 * button colour, which tinting the asset would not (and the guidelines forbid).
                 */
                let mark = Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: size ?? 18, height: size ?? 18)
                if GoogleMarkChip.isNeeded(buttonStyle: btnStyle, backgroundHex: backgroundHex, iconStyle: iconStyle) {
                    return AnyView(
                        mark
                            .padding(3)
                            .background(Circle().fill(Color.white))
                    )
                }
                return AnyView(mark)
            }
            return AnyView(Text("G")
                .font(.system(size: size ?? 18, weight: .bold, design: .rounded)))
        case "email":
            // Drawn only when the provider opts in (`show_icon: true`): an outline envelope in the label's colour.
            return AnyView(Image(systemName: "envelope")
                .font(size.map { Font.system(size: $0, weight: .medium) } ?? Font.body.weight(.medium))
                .foregroundColor(monoColor ?? buttonTextColor))
        case "facebook":
            /*
             * META'S OFFICIAL MARK, not a letter.
             *
             * This drew a bold `Text("f")`, and Meta's brand guidelines say "don't use just the 'f'
             * from our logo". The SDK ships Meta's logo pack files UNMODIFIED (provenance in
             * NOTICE.md), and `FacebookMark` picks Meta's primary (blue) or secondary (white)
             * expression for the button's surface — Meta allows no other colour, so a monochrome
             * style picks between those two rather than recolouring. Drawn at 20pt, above Meta's
             * 16px digital minimum; the button's `HStack(spacing: 10)` is the half-logo clear space Meta
             * asks for (`FacebookMark.spacing`).
             *
             * The letterform stays as the fallback for a host that strips SPM resources.
             */
            let variant = FacebookMark.variant(buttonStyle: btnStyle, backgroundHex: backgroundHex, iconStyle: iconStyle)
            if let image = FacebookMarkImage.image(variant) {
                return AnyView(Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: size ?? CGFloat(FacebookMark.size), height: size ?? CGFloat(FacebookMark.size))
                    .accessibilityIdentifier("social_login_facebook_mark_\(variant.rawValue)"))
            }
            let fbColor: Color = monoColor
                ?? ((btnStyle == "outlined" || btnStyle == "minimal") ? Color(hex: "#1877F2") : buttonTextColor)
            return AnyView(Text("f")
                .font(.system(size: size ?? 20, weight: .bold, design: .rounded))
                .foregroundColor(fbColor))
        case "github":
            // No glyph (parity with Android, which renders no github icon, + console preview).
            return AnyView(EmptyView())
        default:
            // Unknown/custom provider types render NO glyph (parity with Android
            // ContentBlockRenderer.kt — empty icon for unrecognized providers). Known
            // providers above keep their real icons; only the fallback is now empty.
            return AnyView(EmptyView())
        }
    }

    private func socialLoginDefaultLabel(_ type: String) -> String {
        switch type {
        case "apple": return "Continue with Apple"
        case "google": return "Continue with Google"
        case "email": return "Continue with Email"
        case "facebook": return "Continue with Facebook"
        case "github": return "Continue with GitHub"
        // Parity with Android (ContentBlockRenderer.kt:3636) + preview (OnboardingStepPreview.tsx:1572):
        // unknown/custom provider types use "Continue with {Type}" (type capitalized).
        default:
            guard !type.isEmpty else { return "Continue" }
            return "Continue with " + type.prefix(1).uppercased() + type.dropFirst()
        }
    }

    /// Built FROM the hex table rather than restating it. Parity with Android
    /// (`ContentBlockRenderer.kt`): email and unknown providers honour the block's `accent_color`
    /// then `bg_color` before the brand accent, and that order now lives in one place.
    private func socialLoginBgColor(_ type: String, style: String, blockAccent: String? = nil, blockBg: String? = nil) -> Color {
        guard let hex = socialLoginBgHex(type, style: style, blockAccent: blockAccent, blockBg: blockBg) else {
            return .clear
        }
        return Color(hex: hex)
    }

    /// The hex the view above turns into a `Color`. ONE table, in `SocialBrandDefaults`:
    /// a `Color` carries no readable components, the chip rule needs a luminance, and two copies
    /// of a constant list is how `#24292E` and `#24292F` ended up one character apart.
    private func socialLoginBgHex(_ type: String, style: String, blockAccent: String? = nil, blockBg: String? = nil) -> String? {
        SocialBrandDefaults.backgroundHex(
            type: type, style: style,
            blockAccent: blockAccent, blockBg: blockBg,
            brandAccent: AppDNA.brandAccentHex,
        )
    }

    private func socialLoginTextColor(_ type: String, style: String) -> Color {
        if style == "outlined" || style == "minimal" {
            return type == "apple" ? .primary : .primary
        }
        switch type {
        case "apple": return .white
        case "google": return .white // White text on Google brand blue
        case "facebook": return .white
        case "github": return .white
        default: return .white
        }
    }

    private func socialLoginBorderColor(_ type: String, style: String) -> Color {
        if style != "outlined" { return .clear }
        switch type {
        case "google": return Color(hex: "#DADCE0")
        default: return Color.gray.opacity(0.4)
        }
    }

    // MARK: - Timeline

    @ViewBuilder
    private func timelineBlock(_ block: ContentBlock) -> some View {
        let look = TimelineLook.resolve(block.field_config?.mapValues { $0.value })
        if look.cards {
            timelineCardsBlock(block, look: look)
        } else {
            timelineDotsBlock(block, lineWidth: CGFloat(look.lineWidth))
        }
    }

    /// every item on its own card (`TimelineLook`); the connector runs between the cards under the discs, in
    /// the completed colour below a completed item; a not-completed item's `image_url` or `icon` sits in its disc
    /// (`TimelineItemMarker`).
    private func timelineCardsBlock(_ block: ContentBlock, look: TimelineLook.Resolved) -> some View {
        let itemList = block.timeline_items ?? []
        let isCompact = block.compact ?? false
        let showConnector = block.show_line ?? true
        let completedCol = Color(hex: block.completed_color ?? "#22C55E")
        let currentCol = Color(hex: block.current_color ?? (AppDNA.brandAccentHex ?? "#6366F1"))
        let upcomingCol = Color(hex: block.upcoming_color ?? "#D1D5DB")
        let lineCol = Color(hex: block.line_color ?? "#E5E7EB")
        let lw = CGFloat(look.lineWidth)
        let radius = CGFloat(look.cardRadius)

        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(itemList.enumerated()), id: \.offset) { index, item in
                let outline = item.status == "current" ? look.currentBorderColor : nil
                HStack(alignment: .center, spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(timelineStatusColor(item.status ?? "upcoming", completed: completedCol, current: currentCol, upcoming: upcomingCol))
                            .frame(width: 28, height: 28)
                        switch TimelineItemMarker.resolve(status: item.status, imageURL: item.image_url, icon: item.icon) {
                        case .check:
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(.white)
                        case .image(let raw):
                            BundledAsyncImage(url: URL(string: raw)) { image in
                                image.resizable().aspectRatio(contentMode: .fill)
                            } placeholder: {
                                Color.clear
                            }
                            .frame(width: 28, height: 28)
                            .clipShape(Circle())
                            .accessibilityIdentifier("timeline_disc_image_\(index)")
                        case .icon(let icon):
                            Text(icon).font(.system(size: 14))
                        case .dot:
                            Circle().fill(Color.white).frame(width: 10, height: 10)
                        case .none:
                            EmptyView()
                        }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title ?? "")
                            .font(.subheadline.weight(.semibold))
                            .applyTextStyle(block.title_style)
                            .foregroundColor(item.status == "upcoming" ? .secondary : .primary)
                        if let subtitle = item.subtitle, !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.caption)
                                .applyTextStyle(block.subtitle_style)
                                .foregroundColor(.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: radius).fill(Color(hex: look.cardColor ?? "#FFFFFF")))
                .overlay(
                    RoundedRectangle(cornerRadius: radius)
                        .stroke(outline.map { Color(hex: $0) } ?? Color.clear, lineWidth: outline == nil ? 0 : 2)
                )
                .accessibilityIdentifier("onboarding.timeline.card.\(index)")

                if index < itemList.count - 1 {
                    ZStack(alignment: .topLeading) {
                        Color.clear
                        if showConnector {
                            Rectangle()
                                .fill(item.status == "completed" ? completedCol : lineCol)
                                .frame(width: lw)
                                .offset(x: 28 - lw / 2)
                        }
                    }
                    .frame(height: isCompact ? 12 : 20)
                }
            }
        }
    }

    private func timelineDotsBlock(_ block: ContentBlock, lineWidth: CGFloat) -> some View {
        let itemList = block.timeline_items ?? []
        let isCompact = block.compact ?? false
        let showConnector = block.show_line ?? true
        let completedCol = Color(hex: block.completed_color ?? "#22C55E")
        let currentCol = Color(hex: block.current_color ?? (AppDNA.brandAccentHex ?? "#6366F1"))
        let upcomingCol = Color(hex: block.upcoming_color ?? "#D1D5DB")

        return VStack(alignment: .leading, spacing: isCompact ? 0 : 8) {
            ForEach(Array(itemList.enumerated()), id: \.element.id) { index, item in
                HStack(alignment: .top, spacing: 16) {
                    // Left column: status indicator + connecting line
                    VStack(spacing: 0) {
                        ZStack {
                            Circle()
                                .fill(timelineStatusColor(item.status ?? "upcoming", completed: completedCol, current: currentCol, upcoming: upcomingCol))
                                .frame(width: 28, height: 28)

                            if item.status == "completed" {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(.white)
                            } else if item.status == "current" {
                                Circle()
                                    .fill(Color.white)
                                    .frame(width: 10, height: 10)
                            }
                        }

                        if showConnector && index < itemList.count - 1 {
                            Rectangle()
                                .fill(Color(hex: block.line_color ?? "#E5E7EB"))
                                .frame(width: lineWidth)
                                .frame(minHeight: isCompact ? 20 : 32)
                        }
                    }

                    // Right column: title + subtitle
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title ?? "")
                            .font(.subheadline.weight(.semibold))
                            .applyTextStyle(block.title_style)
                            .foregroundColor(item.status == "upcoming" ? .secondary : .primary)

                        if let subtitle = item.subtitle, !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.caption)
                                .applyTextStyle(block.subtitle_style)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.bottom, isCompact ? 8 : 12)

                    Spacer()
                }
            }
        }
    }

    private func timelineStatusColor(_ status: String, completed: Color, current: Color, upcoming: Color) -> Color {
        switch status {
        case "completed": return completed
        case "current": return current
        default: return upcoming
        }
    }

    // MARK: - Rich Text

    /**
     Fold markdown the parsers do NOT know into the subset they do.

     Both platforms parse the same documented subset (`**bold**`, `*italic*`,
     `[link](url)`, `++underline++`) and NEITHER knows a blockquote, so a `>` reached the screen
     verbatim: a generated testimonial rendered as `> "I always quit after missing a day…"`,
     chevron and all, on a social-proof screen. Seen on a device.

     🔴 Converting rather than teaching the parsers a new rule, and that is the point: `*…*` is
     already supported on both, already styled the same on both, and already covered by whatever
     tests those paths have. A second blockquote implementation in two languages is two things
     that can drift, and not worth risking for a chevron.

     A line already containing `*` is left exactly as it is: wrapping it would nest emphasis
     markers and the parser would make a worse mess than the one being fixed. Mirrors Android
     `ContentBlockRenderer.normaliseMarkdown`.
     */
    static func normaliseMarkdown(_ markdown: String) -> String {
        // Fast path — most content carries none of the markers this pass folds.
        guard markdown.contains(where: { ">#-*+`|".contains($0) }) else { return markdown }

        var out: [String] = []
        for line in markdown.components(separatedBy: "\n") {
            let trimmed = String(line.drop(while: { $0 == " " || $0 == "\t" }))

            // A table's separator row carries no words at all.
            if trimmed.hasPrefix("|"), trimmed.contains("-"),
               trimmed.allSatisfy({ "|-: ".contains($0) }) { continue }

            var body: String
            if trimmed.hasPrefix(">") {
                let q = String(trimmed.dropFirst()).drop(while: { $0 == " " || $0 == "\t" })
                body = (q.isEmpty || q.contains("*")) ? String(q) : "*\(q)*"
            } else if let h = Self.strip(trimmed, pattern: "^#{1,6}[ \t]+") {
                body = (h.isEmpty || h.contains("*")) ? h : "**\(h)**"
            } else if let item = Self.strip(trimmed, pattern: "^[-*+][ \t]+") {
                body = "\u{2022} " + item
            } else if trimmed.hasPrefix("|") {
                body = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "|"))
                    .components(separatedBy: "|")
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .joined(separator: " \u{00B7} ")
            } else {
                body = line
            }

            // Inline code anywhere on the line: keep the word, drop the ticks.
            if body.contains("`") {
                body = body.replacingOccurrences(
                    of: "`([^`]*)`", with: "$1", options: .regularExpression)
            }
            out.append(body)
        }
        return out.joined(separator: "\n")
    }

    /// The line with `pattern` removed, or nil when it does not match.
    private static func strip(_ line: String, pattern: String) -> String? {
        guard let r = line.range(of: pattern, options: .regularExpression) else { return nil }
        return String(line[r.upperBound...])
    }

    private func richTextBlock(_ block: ContentBlock) -> some View {
        let rawContent = block.markdown_content ?? block.text ?? ""
        let localised = loc?("block.\(block.id).content", rawContent) ?? rawContent  // localize like Android (block.<id>.content)
        let content = ContentBlockRendererView.normaliseMarkdown(localised)
        let isLegal = block.rich_text_variant == "legal"
        let linkCol = Color(hex: block.link_color ?? (AppDNA.brandAccentHex ?? "#6366F1"))
        // Mirror Android + preview: rich_text resolves its font/color/decorations/
        // alignment from base_style, falling back to `style` when base_style is nil,
        // so a style-only rich_text block renders identically across platforms.
        let rtStyle = block.base_style ?? block.style

        // Adjacent fix: honor `base_style.alignment` for rich_text.
        // Previously both `.multilineTextAlignment` and the outer frame alignment
        // were hardcoded based ONLY on `rich_text_variant == "legal"`, which
        // meant authored center/right alignment was silently dropped — most
        // visible inside `child_row` where the frame fills the cell and the
        // left-alignment overrode the authored value. Now: authored alignment
        // wins; legal keeps its center default when author didn't set one.
        let authored = rtStyle?.alignment
        let textAlign: TextAlignment = {
            switch authored {
            case "center": return .center
            case "right": return .trailing
            case "left": return .leading
            default: return isLegal ? .center : .leading
            }
        }()
        let frameAlign: Alignment = {
            switch authored {
            case "center": return .center
            case "right": return .trailing
            case "left": return .leading
            default: return isLegal ? .center : .leading
            }
        }()

        return Group {
            // Resolve the authored base_style font DIRECTLY on the Text so it wins
            // over the env .font() applyTextStyle would apply (see heading/text
            // pattern at ~line 314). Previously `.font(isLegal ? .caption : .body)`
            // baked a font onto the Text that silently dropped base_style.font_family
            // / font_size / font_weight on iOS.
            let styleFont = FontResolver.font(
                family: rtStyle?.font_family,
                size: rtStyle?.font_size ?? (isLegal ? 12 : 17),
                weight: rtStyle?.font_weight
            )
            if #available(iOS 15.0, *) {
                let textCol: Color? = rtStyle?.color.map { Color(hex: $0) }
                // field_config.link_underline: false draws the links with no underline.
                let attributed = MarkdownText.attributed(content, linkColor: linkCol, textColor: textCol, underlineMarkers: true,
                                                         linkUnderline: LinkUnderline.resolve(block: block), baseFont: styleFont)
                // Unstyled runs take their ink from what is behind the block (light on a dark step or
                // fill), as text does; an authored colour is on the runs themselves and wins.
                UnstyledInkReader { ink in
                if JustifiedText.isJustify(authored) {
                    // Justify: SwiftUI's Text cannot, so the same runs are drawn through UIKit, links
                    // still opening through the step's `openURL`.
                    let uiFont = FontResolver.uiFont(family: rtStyle?.font_family,
                                                    size: rtStyle?.font_size ?? (isLegal ? 12 : 17),
                                                    weight: rtStyle?.font_weight)
                    JustifiedText(
                        text: AuthoredTextDecoration.decorate(JustifiedText.nsAttributed(attributed, base: uiFont), rtStyle?.text_decoration),
                        font: uiFont,
                        color: UIColor(isLegal ? ink.opacity(0.6) : ink),
                        lineLimit: block.max_lines
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                Text(attributed)
                    .font(styleFont)
                    .foregroundColor(isLegal ? ink.opacity(0.6) : ink)
                    .applyTextStyleDecorations(rtStyle)
                    // Honor max_lines like Android (ClickableText maxLines)
                    .lineLimit(block.max_lines)
                    // Apply AFTER applyTextStyleDecorations — its internal multilineTextAlignment
                    // would otherwise override ours when base_style.alignment is unset.
                    .multilineTextAlignment(textAlign)
                    .frame(maxWidth: .infinity, alignment: frameAlign)
                }
                }
            } else {
                // Fallback: render as plain text, stripping markdown tokens
                Text(stripMarkdown(content))
                    .font(styleFont)
                    .foregroundColor(textColForFallback(rtStyle) ?? (isLegal ? .secondary : .primary))
                    .applyTextStyleDecorations(rtStyle)
                    .lineLimit(block.max_lines)
                    .multilineTextAlignment(textAlign)
                    .frame(maxWidth: .infinity, alignment: frameAlign)
            }
        }
    }

    private func textColForFallback(_ style: TextStyleConfig?) -> Color? { style?.color.map { Color(hex: $0) } }

    /// Strip markdown tokens for pre-iOS 15 fallback.
    private func stripMarkdown(_ text: String) -> String {
        var result = text
        // Bold: **text** or __text__
        result = result.replacingOccurrences(of: "\\*\\*(.+?)\\*\\*", with: "$1", options: .regularExpression)
        result = result.replacingOccurrences(of: "__(.+?)__", with: "$1", options: .regularExpression)
        // Italic: *text* or _text_
        result = result.replacingOccurrences(of: "\\*(.+?)\\*", with: "$1", options: .regularExpression)
        result = result.replacingOccurrences(of: "_(.+?)_", with: "$1", options: .regularExpression)
        // Links: [text](url)
        result = result.replacingOccurrences(of: "\\[(.+?)\\]\\(.+?\\)", with: "$1", options: .regularExpression)
        return result
    }

    // MARK: - Progress Bar

    private func progressBarBlock(_ block: ContentBlock) -> some View {
        let variant = block.progress_variant ?? "continuous"
        // Auto-bind to step index when no explicit values set
        // Clamp; ForEach(0..<totalSegs) crashes on a negative/huge count.
        // Unequal segments (`field_config.segment_weights`): one weight per segment, and the count follows the weights.
        let segWeights = SegmentedBarLook.weights(block.field_config?.mapValues { $0.value })
        let totalSegs = segWeights?.count ?? min(max(block.total_segments ?? totalSteps, 0), 50)
        let filledSegs: Int = {
            if let explicit = block.filled_segments { return explicit }
            // Auto-bind: current step index + 1 (1-based fill). Note: when only
            // progress_value is set (continuous fill), the label still tracks the
            // step index — matching Android + the console preview. (Previously a
            // `progress_value != nil` branch here forced this to 1, freezing the
            // label at "Step 1".)
            return currentStepIndex + 1
        }()
        // Progress/Loading v2 — clamp to the console slider max (24) so an
        // out-of-range published value can't render a giant bar the editor
        // can't reproduce (s7). Default 8 matches editor+preview.
        let barH = min(CGFloat(block.bar_height ?? 8), 24)
        let barRadius = CGFloat(block.corner_radius ?? 3)
        let fillColor = Color(hex: block.bar_color ?? (AppDNA.brandAccentHex ?? "#6366F1"))
        // Multiple progress colors at once (horizontal gradient across the fill).
        let gradCols = (block.bar_gradient_colors ?? []).map { Color(hex: $0) }
        let fillStyle: AnyShapeStyle = gradCols.count >= 2
            ? AnyShapeStyle(LinearGradient(colors: gradCols, startPoint: .leading, endPoint: .trailing))
            : AnyShapeStyle(fillColor)
        let trackCol = Color(hex: block.track_color ?? "#E5E7EB")
        let gap = CGFloat(block.segment_gap ?? 4)
        // the segmented variant's fill and track (`field_config.segment_fill` / `segment_track_shape`).
        let segLook = SegmentedBarLook.resolve(block.field_config?.mapValues { $0.value }, progressValue: block.progress_value,
                                               filled: filledSegs, total: totalSegs)
        // Explicit continuous fill from `progress_value`
        // (0–1 fraction OR 0–100 percent), clamped. When unset the bar keeps
        // auto-binding to the step index (filledSegs/totalSegs). Matches the
        // console preview which fills `width: progress_value%`.
        let pvFraction: CGFloat? = block.progress_value.map {
            min(1, max(0, CGFloat($0 > 1 ? $0 / 100 : $0)))
        }
        // Correctness — the percentage/fraction label must use
        // the SAME normalization as the fill (`pvFraction`). Previously the
        // label rendered the RAW `progress_value` → `progress_value=0.75` filled
        // 75% but the label read "0%". Matches Android pvPercent.
        let effFraction = pvFraction ?? (variant == "segmented" ? 0 : (totalSegs > 0 ? CGFloat(filledSegs) / CGFloat(totalSegs) : 0))
        let pvPercent = Int((effFraction * 100).rounded())
        // Honor `label_format`/`custom_label`; default keeps
        // the existing "Step X of Y" when no format is authored. Mirrors the
        // console preview progress_bar label logic.
        let labelText: String = {
            guard let fmt = block.label_format else { return "Step \(filledSegs) of \(totalSegs)" }
            switch fmt {
            case "fraction":
                return variant == "segmented" ? "\(filledSegs)/\(totalSegs)" : "\(pvPercent)/100"
            case "custom":
                return block.custom_label ?? ""
            default: // percentage
                return variant == "segmented"
                    ? "\(Int((Double(filledSegs) / Double(max(totalSegs, 1))) * 100))%"
                    : "\(pvPercent)%"
            }
        }()

        // show_label defaults TRUE (unset) to match the
        // editor (inits true) + preview (`show_label !== false`).
        let showLbl = block.show_label != false
        // Progress/Loading v2 — label placement relative to the bar.
        let placement = block.label_placement ?? "above"
        // The label's own colour and size. It rendered in `.secondary` with no control at
        // all, so an author could style the bar and its track and not the words beside them. Every
        // displayed piece of text should be colourable on its own.
        let labelView = AnyView(
            Text(labelText)
                .font(.system(size: cfgDouble(block.field_config?["progress_label_font_size"]).map { CGFloat($0) } ?? 12))
                .foregroundColor(
                    (block.field_config?["progress_label_color"]?.value as? String)
                        .flatMap { $0.isEmpty ? nil : Color(hex: $0) } ?? .secondary
                )
        )
        let barView = AnyView(
            Group {
                if variant == "segmented" && (segLook.proportional || segLook.capsule || segWeights != nil) {
                    // a proportional fill (a segment can be part-filled) and/or a capsule track (only the
                    // two outer ends rounded; inner segment ends square). `SegmentedBarLook`. Weighted segments share
                    // the track (after the gaps) by their weights; otherwise equally.
                    GeometryReader { outer in
                        let weightSum = segWeights?.reduce(0, +) ?? Double(max(totalSegs, 1))
                        let room = max(0, outer.size.width - gap * CGFloat(max(totalSegs - 1, 0)))
                        HStack(spacing: gap) {
                            ForEach(0..<totalSegs, id: \.self) { index in
                                let amount = CGFloat(SegmentedBarLook.fill(segLook, index: index, total: totalSegs, filled: filledSegs, weights: segWeights))
                                let segW = room * CGFloat((segWeights?[index] ?? 1) / weightSum)
                                ZStack(alignment: .leading) {
                                    Rectangle().fill(trackCol)
                                    Rectangle().fill(fillColor).frame(width: segW * amount)
                                }
                                .frame(width: segW, height: barH)
                                .clipShape(RoundedRectangle(cornerRadius: segLook.capsule ? 0 : barRadius))
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: segLook.capsule ? barH / 2 : 0))
                    }
                    .frame(height: barH)
                    .accessibilityIdentifier("progress_segmented_look")
                } else if variant == "segmented" {
                    // Segmented: individual rounded bars
                    HStack(spacing: gap) {
                        ForEach(0..<totalSegs, id: \.self) { index in
                            RoundedRectangle(cornerRadius: barRadius)
                                .fill(index < filledSegs ? fillColor : trackCol)
                                .frame(height: barH)
                        }
                    }
                } else {
                    // Continuous: single track + fill
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: barRadius)
                                .fill(trackCol)
                                .frame(height: barH)

                            let fraction = pvFraction ?? (totalSegs > 0 ? CGFloat(filledSegs) / CGFloat(totalSegs) : 0)
                            RoundedRectangle(cornerRadius: barRadius)
                                .fill(fillStyle)
                                .frame(width: geometry.size.width * min(fraction, 1.0), height: barH)
                        }
                    }
                    .frame(height: barH)
                }
            }
        )

        return Group {
            switch placement {
            case "left":
                HStack(spacing: 8) {
                    if showLbl { labelView }
                    barView
                }
            case "right":
                HStack(spacing: 8) {
                    barView
                    if showLbl { labelView }
                }
            case "below":
                VStack(spacing: 8) {
                    barView
                    if showLbl { labelView.frame(maxWidth: .infinity, alignment: .leading) }
                }
            default: // "above"
                VStack(spacing: 8) {
                    if showLbl { labelView.frame(maxWidth: .infinity, alignment: .leading) }
                    barView
                }
            }
        }
    }

    // MARK: - Stack (ZStack container)

    @ViewBuilder
    private func stackBlock(_ block: ContentBlock) -> some View {
        let childBlocks = containerChildren(block).sorted { ($0.z_index ?? 0) < ($1.z_index ?? 0) } // stack_children = the editor's key (match rowBlock); was dropped → ZStack rendered empty
        // The stack's own alignment, read the way a child's `stack_align` is (`StackPlace`): the editor writes
        // `top_leading`, `top-left`, `topLeading` and the rest. `top_leading` was missing from the old switch, so a
        // stack authored top-leading CENTRED its unplaced children: a corner badge at the top of a padded card row sat
        // half the card's spare height low. Anything unknown stays centred, as before.
        let align: Alignment = StackPlace.resolve(["stack_align": block.alignment as Any]).map(StackPlace.alignment) ?? .center

        // Placement rules 2: a stack child's `element_width` (a percentage of the stack, px, or a bare number) is honoured,
        // as the console preview draws it (owner: "SDKs honour %"). Rules 1 (a flow published before the stamp) keeps the
        // child as it always drew: its authored width ignored.
        let sizesChildren = PlacementRules.centres(placementRules)
        let hasHeight = block.height != nil
        ZStack(alignment: align) {
            // A stack with nothing in it is still its authored box (a colour tile): an empty ZStack has no width, so its
            // background drew nothing. Android's `StackBlock` is as wide as its slot.
            if childBlocks.isEmpty, block.block_style != nil {
                Color.clear.frame(maxWidth: .infinity).frame(height: hasHeight ? nil : 0).accessibilityHidden(true)
            }
            ForEach(childBlocks) { child in
                let place = StackPlace.resolve(child.field_config?.mapValues { $0.value })
                renderBlock(child).applyBlockContainerStyle(child)
                    .if(sizesChildren && child.element_width != nil) { $0.applyRelativeSizing(width: child.element_width, height: nil) }
                    // a child's own `stack_align` wins over the stack's alignment for that child (`StackPlace`).
                    .if(place != nil) {
                        $0.frame(maxWidth: .infinity, maxHeight: hasHeight ? .infinity : nil, alignment: StackPlace.alignment(place ?? "center"))
                    }
                    // a nudge from that place (`stack_offset_x` / `_y`), past the stack's edge if need be.
                    .offset(x: CGFloat(BlockTransform.resolve(child.field_config?.mapValues { $0.value }).offsetX),
                            y: CGFloat(BlockTransform.resolve(child.field_config?.mapValues { $0.value }).offsetY))
            }
        }
        // Apply authored `height` to the stack container
        // (the editor default-inits 200; preview applies block.height at
        // OnboardingStepPreview.tsx:1735). A bare ZStack only sized to its
        // children, so authored heights were dropped on-device.
        .frame(height: block.height.map { CGFloat($0) }, alignment: align)
    }

    // MARK: - Row (HStack container)

    /// The Multi-buttons element: several CTAs laid out N per row, on one shared background.
    ///
    /// The answer to "use a Row" was rejected for a good reason: these have to BE buttons, with
    /// every Button setting, because each one triggers a different thing in the host app. So the
    /// children are real `button` blocks rendered through `renderBlock`, and this element only owns
    /// the arrangement — which means any styling or action a Button gains later works here for free.
    ///
    /// An incomplete last row (the 3rd button under two) centres at natural width by default, which
    /// is the layout that was asked for; `last_row: "stretch"` makes it fill instead.
    @ViewBuilder
    private func multiButtonsBlock(_ block: ContentBlock) -> some View {
        // A child the host-data raw pass hid is not drawn, as in every other container (and on Android).
        let children = containerChildren(block)
        let perRow = max(1, min(3, Int(cfgDouble(block.field_config?["buttons_per_row"]) ?? 2)))
        let gap = CGFloat(block.spacing ?? block.gap ?? 12)
        let stretchLastRow = (block.field_config?["last_row"]?.value as? String) == "stretch"
        // The row split is a pure, tested rule (multiButtonRowPlan), not an inline stride.
        let rows: [[ContentBlock]] = {
            var out: [[ContentBlock]] = []
            var cursor = 0
            for size in multiButtonRowPlan(childCount: children.count, perRow: perRow) {
                out.append(Array(children[cursor..<(cursor + size)]))
                cursor += size
            }
            return out
        }()
        /*
         * A shared background that reaches the screen edges.
         *
         * The background itself is drawn by `applyBlockStyle` around this view, so the bleed is two
         * paddings: the rows gain the step's inset BACK (so the buttons do not move at all), and
         * `renderBlock` pulls the whole styled box outward by the same amount. Changing the width
         * cannot do this — `element_width: 100%` is 100% of a column that is already inset.
         */
        MultiButtonsRows(rows: rows, perRow: perRow, gap: gap, stretchLastRow: stretchLastRow) { child in
            renderBlock(child).applyBlockContainerStyle(child)
        }
        // Every side the background reaches out by (`renderBlock`), given back to the rows.
        .padding(bleedInsets(block).edgeInsets)
    }

    @ViewBuilder
    private func rowBlock(_ block: ContentBlock) -> some View {
        // Device QA: `row.wrap == true` must flow children onto multiple lines
        // (chips/badges) instead of a single clipped HStack. iOS 16+ Layout;
        // pre-16 falls back to the normal HStack. Parity with Android FlowRow.
        if block.wrap == true, (block.row_direction ?? "horizontal") == "horizontal",
           parseColumnRatios((block.field_config?["column_ratios"]?.value as? String) ?? block.column_ratios).isEmpty {
            wrappedRowBlock(block)
        } else {
            standardRowBlock(block)
        }
    }

    @ViewBuilder
    private func wrappedRowBlock(_ block: ContentBlock) -> some View {
        let childBlocks = containerChildren(block)
        let rowGap = CGFloat(block.spacing ?? block.gap ?? 8)
        let rowFill = RowFill.resolve(block.field_config)
        let rowBgOpacity = CGFloat(rowFill?.opacity ?? 1)
        let rowUseBlur = (block.field_config?["blur_background"]?.value as? Bool) == true
        let rowBorderW = CGFloat((cfgDouble(block.field_config?["border_width"])) ?? 0)
        let rowBorderCol = (block.field_config?["border_color"]?.value as? String).map { Color(hex: $0) }
        let rowBgCol = rowFill.map { Color(hex: $0.hex) }
        let rowCornerR = CGFloat((cfgDouble(block.field_config?["corner_radius"])) ?? 0)
        // Leading icon slot — must render inside the wrap too (parity with
        // standardRowBlock + Android FlowRow's LeadingIconSlot()).
        let leadingIcon = block.field_config?["leading_icon"]?.value as? String
        let leadingIconSize = CGFloat((cfgDouble(block.field_config?["leading_icon_size"])) ?? 24)
        let leadingIconColor = (block.field_config?["leading_icon_color"]?.value as? String).map { Color(hex: $0) }
        let leadingIconBgColor = (block.field_config?["leading_icon_bg_color"]?.value as? String).map { Color(hex: $0) }
        let leadingIconBgSize = CGFloat((cfgDouble(block.field_config?["leading_icon_bg_size"])) ?? (leadingIconSize + 16))
        Group {
            if #available(iOS 16.0, *) {
                WrapLayout(hSpacing: rowGap, vSpacing: rowGap) {
                    if let icon = leadingIcon {
                        rowLeadingIconView(icon: icon, size: leadingIconSize, color: leadingIconColor, bgColor: leadingIconBgColor, bgSize: leadingIconBgSize)
                    }
                    ForEach(childBlocks) { child in
                        renderBlock(child).environment(\.rowChildFlush, true).applyBlockContainerStyle(child)
                            .applyRelativeSizing(width: child.element_width, height: child.element_height)
                            .zIndex(child.overflow == "visible" ? 1 : 0)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                // Pre-iOS16 fallback: standard single-line row.
                standardRowBlock(block)
            }
        }
        // `row_padding` sets the inset (unset: 12 inside a border, else 0) and, authored, clips the children.
        .if(rowBgCol != nil || rowBorderW > 0 || rowUseBlur) { view in
            view.modifier(RowContainerChrome(
                inset: RowPaddingLook.resolve(block.field_config?.mapValues { $0.value }), corner: rowCornerR,
                fill: rowBgCol, fillOpacity: rowBgOpacity, blur: rowUseBlur, borderWidth: rowBorderW, borderColor: rowBorderCol,
                bleedTop: CGFloat(bleedInsets(block).top), bleedBottom: CGFloat(bleedInsets(block).bottom)
            ))
        }
    }

    @ViewBuilder
    private func standardRowBlock(_ block: ContentBlock) -> some View {
        let childBlocks = containerChildren(block)
        // The editor writes `spacing` (preview reads `spacing`); `gap` is the legacy/
        // imported key. Read spacing first so authored row gap isn't lost on-device.
        let rowGap = CGFloat(block.spacing ?? block.gap ?? 8)
        let direction = block.row_direction ?? "horizontal"
        // unset, an icon / small mark + text row is content-sized (`RowChildFill`).
        let childFill = RowChildFill.resolve(block)

        // Column ratios: "1:2", "1:1:2", "2:3" — proportional widths for horizontal layout.
        // Each number is a flex weight. Children map 1:1 to ratios; extra children get equal weight.
        let ratioStr = (block.field_config?["column_ratios"]?.value as? String) ?? block.column_ratios
        let ratios: [CGFloat] = parseColumnRatios(ratioStr)

        // Row background: opacity + blur (same as select options)
        let rowFill = RowFill.resolve(block.field_config)
        let rowBgOpacity = CGFloat(rowFill?.opacity ?? 1)
        let rowUseBlur = (block.field_config?["blur_background"]?.value as? Bool) == true
        let rowBorderW = CGFloat((cfgDouble(block.field_config?["border_width"])) ?? 0)
        let rowBorderCol = (block.field_config?["border_color"]?.value as? String).map { Color(hex: $0) }
        let rowBgCol = rowFill.map { Color(hex: $0.hex) }
        let rowCornerR = CGFloat((cfgDouble(block.field_config?["corner_radius"])) ?? 0)

        // Leading icon slot (for info-card pattern: icon + children layout)
        let leadingIcon = block.field_config?["leading_icon"]?.value as? String
        let leadingIconSize = CGFloat((cfgDouble(block.field_config?["leading_icon_size"])) ?? 24)
        let leadingIconColor = (block.field_config?["leading_icon_color"]?.value as? String).map { Color(hex: $0) }
        let leadingIconBgColor = (block.field_config?["leading_icon_bg_color"]?.value as? String).map { Color(hex: $0) }
        let leadingIconBgSize = CGFloat((cfgDouble(block.field_config?["leading_icon_bg_size"])) ?? (leadingIconSize + 16))

        // Vertical alignment for HStack, horizontal for VStack
        let vAlign: VerticalAlignment = {
            switch block.align_items {
            case "top": return .top
            case "bottom": return .bottom
            default: return .center
            }
        }()
        let hAlign: HorizontalAlignment = {
            switch block.align_items {
            case "leading", "start": return .leading
            case "trailing", "end": return .trailing
            default: return .center
            }
        }()

        // row_distribution for the horizontal HStack. iOS decoded this but never applied
        // it (Android maps it to Arrangement; preview to justifyContent). Like the preview
        // (`justifyContent: rowChildFill ? undefined : rowDist`) + Android (weight(1f) when childFill),
        // distribution only takes effect when children DON'T fill — filling children make it moot.
        // Ratio-driven rows ignore it entirely (column_ratios path is untouched below).
        let distribution = (block.row_distribution ?? "start").replacingOccurrences(of: "-", with: "_")
        let applyDistribution = !childFill
        let useSpacers = applyDistribution &&
            (distribution == "space_between" || distribution == "space_around" || distribution == "space_evenly")
        let edgeSpacers = applyDistribution &&
            (distribution == "space_around" || distribution == "space_evenly")
        // space_around: edge gaps are HALF the between gaps. Double-spacer trick — between gaps get 2
        // adjacent Spacers (2 units) while edges stay 1 Spacer (1 unit). space_evenly keeps all gaps
        // equal (single); space_between has no edges. Matches Android SpaceAround + CSS space-around.
        let doubleBetweenSpacer = applyDistribution && distribution == "space_around"
        // Horizontal alignment for center/end (HStack) ...
        let distAlignment: Alignment = {
            switch distribution {
            case "center": return .center
            case "end": return .trailing
            default: return .leading // start
            }
        }()
        // ... and the vertical equivalent for direction == "vertical" (VStack).
        let distAlignmentV: Alignment = {
            switch distribution {
            case "center": return .center
            case "end": return .bottom
            default: return .top // start
            }
        }()

        Group {
            if direction == "vertical" {
                // Apply row_distribution vertically too (Android applies vArrangement for
                // Column; preview applies justifyContent regardless of direction). Inert without a
                // bounded height (Spacers→0, maxHeight:.infinity→content) — matches Android/preview.
                VStack(alignment: hAlign, spacing: useSpacers ? 0 : rowGap) {
                    if edgeSpacers { Spacer(minLength: 0) }
                    if let icon = leadingIcon {
                        rowLeadingIconView(icon: icon, size: leadingIconSize, color: leadingIconColor, bgColor: leadingIconBgColor, bgSize: leadingIconBgSize)
                        if useSpacers { Spacer(minLength: 0); if doubleBetweenSpacer { Spacer(minLength: 0) } }
                    }
                    ForEach(Array(childBlocks.enumerated()), id: \.element.id) { idx, child in
                        renderBlock(child).environment(\.rowChildFlush, true).applyBlockContainerStyle(child)
                            .applyRelativeSizing(width: child.element_width, height: child.element_height)
                            .frame(maxWidth: childFill ? .infinity : nil)
                            .zIndex(child.overflow == "visible" ? 1 : 0)
                        if useSpacers && idx < childBlocks.count - 1 {
                            Spacer(minLength: 0)
                            if doubleBetweenSpacer { Spacer(minLength: 0) }
                        }
                    }
                    if edgeSpacers { Spacer(minLength: 0) }
                }
                .if(applyDistribution) { view in
                    view.frame(maxHeight: .infinity, alignment: distAlignmentV)
                }
            } else if !ratios.isEmpty {
                // Ratio-driven horizontal row — explicit proportional
                // widths. Leading icon (if present) sits outside the
                // proportional block since it has its own intrinsic
                // size; the ratio applies only to the actual children.
                HStack(alignment: vAlign, spacing: rowGap) {
                    if let icon = leadingIcon {
                        rowLeadingIconView(icon: icon, size: leadingIconSize, color: leadingIconColor, bgColor: leadingIconBgColor, bgSize: leadingIconBgSize)
                    }
                    ProportionalHStack(ratios: ratios, spacing: rowGap, alignment: vAlign) {
                        ForEach(childBlocks) { child in
                            renderBlock(child).environment(\.rowChildFlush, true).applyBlockContainerStyle(child)
                                .applyRelativeSizing(width: child.element_width, height: child.element_height)
                                .zIndex(child.overflow == "visible" ? 1 : 0)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                // Apply row_distribution. When children fill (childFill), distribution is
                // moot (matches preview/Android). When they don't, center/end use frame alignment;
                // space_between/around/evenly interleave Spacers (around/evenly add leading+trailing).
                HStack(alignment: vAlign, spacing: useSpacers ? 0 : rowGap) {
                    if edgeSpacers { Spacer(minLength: 0) }
                    if let icon = leadingIcon {
                        rowLeadingIconView(icon: icon, size: leadingIconSize, color: leadingIconColor, bgColor: leadingIconBgColor, bgSize: leadingIconBgSize)
                        if useSpacers { Spacer(minLength: 0); if doubleBetweenSpacer { Spacer(minLength: 0) } }
                    }
                    ForEach(Array(childBlocks.enumerated()), id: \.element.id) { idx, child in
                        // An `auto` or px child keeps its own width (`RowChildSizing`): it used to share the row
                        // equally under `row_child_fill`, squeezing the text beside a small icon to half the width.
                        let sizing = RowChildSizing.mode(child.element_width, childFill: childFill)
                        renderBlock(child).environment(\.rowChildFlush, true)
                            // A content-sized text child is as wide as its text (wrapping when the row is too narrow),
                            // as a flex item is in the console: its full-width frame took the row's slack and, with
                            // the text right-aligned, pushed a centred "text + Skip" group to the right edge.
                            .environment(\.rowHugsText, RowChildSizing.yieldsWidth(child.type.rawValue, mode: sizing))
                            .applyBlockContainerStyle(child)
                            .applyRelativeSizing(width: child.element_width, height: child.element_height)
                            // An `auto` child is as wide as its content. An icon block lays its glyph out in a
                            // full-width frame (for `icon_alignment`), which made it as flexible as the fill column
                            // and split the row in half; fixing it to its ideal width hugs the glyph. Text keeps
                            // wrapping, so text-like children are left to the HStack.
                            // A small mark (icon / small image) in a content-sized row (the default) hugs its glyph
                            // too: unfixed, its full-width icon frame split the row in half and pushed the label right.
                            .fixedSize(horizontal: (sizing == "hug" && !RowChildSizing.yieldsWidth(child.type.rawValue, mode: sizing))
                                       || (sizing == "content" && RowChildFill.isSmallMark(child)), vertical: false)
                            .frame(maxWidth: sizing == "fill" || (sizing == "percent" && childFill) ? .infinity : nil)
                            .zIndex(child.overflow == "visible" ? 1 : 0)
                        // space_around → between gaps are 2 Spacers (= 2× the single-Spacer edge gap).
                        if useSpacers && idx < childBlocks.count - 1 {
                            Spacer(minLength: 0)
                            if doubleBetweenSpacer { Spacer(minLength: 0) }
                        }
                    }
                    if edgeSpacers { Spacer(minLength: 0) }
                }
                .if(applyDistribution) { view in
                    view.frame(maxWidth: .infinity, alignment: distAlignment)
                }
                // A percentage child is a fraction of THIS row (shrunk to fit), not of the step column:
                // a result row of a 32pt icon + 36% + 52% in a padded card pushed the whole step off-screen.
                .modifier(RowPercentScope(budget: Self.rowPercentBudget(childBlocks, gap: useSpacers ? 0 : rowGap,
                                                                        leadingIcon: leadingIcon == nil ? nil : leadingIconBgSize),
                                          alignment: applyDistribution ? distAlignment : .leading))
            }
        }
        // Row container styling: bg, border, blur, opacity
        // `row_padding` sets the inset (unset: 12 inside a border, else 0) and, authored, clips the children.
        .if(rowBgCol != nil || rowBorderW > 0 || rowUseBlur) { view in
            view.modifier(RowContainerChrome(
                inset: RowPaddingLook.resolve(block.field_config?.mapValues { $0.value }), corner: rowCornerR,
                fill: rowBgCol, fillOpacity: rowBgOpacity, blur: rowUseBlur, borderWidth: rowBorderW, borderColor: rowBorderCol,
                bleedTop: CGFloat(bleedInsets(block).top), bleedBottom: CGFloat(bleedInsets(block).bottom)
            ))
        }
    }

    /// Leading icon with optional circle background (for screenshot 11 info-card rows).
    @ViewBuilder
    private func rowLeadingIconView(icon: String, size: CGFloat, color: Color?, bgColor: Color?, bgSize: CGFloat) -> some View {
        ZStack {
            if let bgColor {
                Circle()
                    .fill(bgColor.opacity(0.15))
                    .frame(width: bgSize, height: bgSize)
            }
            if UIImage(systemName: icon) != nil {
                Image(systemName: icon)
                    // Render the glyph at the CONFIGURED leading_icon_size (was
                    // size * 0.6, which shrank a 24pt setting to a tiny 14pt glyph). Now the
                    // console's leading_icon_size IS the glyph point size, so it scales
                    // directly. .fixedSize() keeps it from being clipped/compressed when the
                    // icon is enlarged.
                    .font(.system(size: size))
                    .foregroundColor(color ?? .primary)
                    .fixedSize()
            } else {
                Text(icon).font(.system(size: size)).fixedSize()
            }
        }
        // Reserve at least the glyph's own footprint (and the bg circle when present) so a
        // larger icon is never cut by a tight row/frame.
        .frame(minWidth: bgColor != nil ? bgSize : size, minHeight: bgColor != nil ? bgSize : size)
    }

    /// Parse "1:2" or "1:1:2" into proportional CGFloat weights.
    private func parseColumnRatios(_ str: String?) -> [CGFloat] {
        guard let str, !str.isEmpty else { return [] }
        return str.split(separator: ":").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }.map { CGFloat($0) }
    }

    /// Proportional horizontal layout for row children. Previously the
    /// renderer used `.layoutPriority(weight)` which SwiftUI interprets
    /// as "first in line for ideal size when space is tight" — it is NOT
    /// a proportional width ratio. On a row like [image, text] with
    /// ratios "1:2" that meant the text's higher priority squeezed the
    /// image down to near-zero width → the image silently disappeared
    /// from the render.
    ///
    /// This Layout assigns each child an explicit fraction of the
    /// available width via the real weights, so "1:2" produces a true
    /// 1/3 and 2/3 split regardless of the child's intrinsic size.
    private struct ProportionalHStack: Layout {
        let ratios: [CGFloat]
        let spacing: CGFloat
        let alignment: VerticalAlignment

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            let proposedWidth = proposal.width ?? 0
            // Propose each child its fractional width and take the tallest.
            let widths = allocate(width: proposedWidth, count: subviews.count)
            var maxH: CGFloat = 0
            for (idx, sv) in subviews.enumerated() {
                let w = idx < widths.count ? widths[idx] : 0
                let h = sv.sizeThatFits(ProposedViewSize(width: w, height: proposal.height)).height
                if h > maxH { maxH = h }
            }
            return CGSize(width: proposedWidth, height: maxH)
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            let widths = allocate(width: bounds.width, count: subviews.count)
            var x = bounds.minX
            for (idx, sv) in subviews.enumerated() {
                let w = idx < widths.count ? widths[idx] : 0
                let anchorY: CGFloat
                switch alignment {
                case .top: anchorY = bounds.minY
                case .bottom: anchorY = bounds.maxY
                default: anchorY = bounds.midY
                }
                sv.place(
                    at: CGPoint(x: x, y: anchorY),
                    anchor: (alignment == .top) ? .topLeading : ((alignment == .bottom) ? .bottomLeading : .leading),
                    proposal: ProposedViewSize(width: w, height: bounds.height)
                )
                x += w + spacing
            }
        }

        private func allocate(width: CGFloat, count: Int) -> [CGFloat] {
            guard count > 0 else { return [] }
            let gapTotal = spacing * CGFloat(max(count - 1, 0))
            let avail = max(width - gapTotal, 0)
            // Extend/truncate ratios to match child count. If fewer ratios
            // than children, extra children each get the last ratio's
            // weight (matches existing behavior at the HStack call site).
            var weights: [CGFloat] = []
            for i in 0..<count {
                if i < ratios.count {
                    weights.append(ratios[i])
                } else {
                    weights.append(ratios.last ?? 1)
                }
            }
            let total = weights.reduce(0, +)
            guard total > 0 else { return Array(repeating: avail / CGFloat(count), count: count) }
            return weights.map { avail * ($0 / total) }
        }
    }

    /// The Map block, resolved through this ladder:
    ///   1. a host-registered map view, handed the authored config
    ///   2. the Mapbox static image
    ///   3. the authored fallback text
    /// Only rung 3 is a visible degradation, and it is labelled rather than blank.
    @ViewBuilder
    private func mapBlock(_ block: ContentBlock) -> some View {
        let height = mapHeight(block)
        let radius = CGFloat(mapDouble(block, "map_corner_radius") ?? (mapPlacement == .inline ? 12 : 0))
        // Read straight off `field_config` rather than through `mapCfg`: the authorability gate
        // classifies `<read> ?? "#hex"` as a default behind an editable field, and a helper call on
        // the left of the `??` hides the read from it. Same value, honest shape.
        let surface = Color(hex: (block.field_config?["map_surface_color"]?.value as? String) ?? "#E5E7EB")
        let viewKey = (mapCfg(block, "map_view_key") as? String) ?? "default"
        // An author who turned interactivity OFF wants a picture, not a map the user can drag away
        // from the place the step is about. So this is a gate on the host tier, not a flag passed
        // into it: a registered map view is skipped entirely rather than asked to behave.
        let interactive = (mapCfg(block, "map_interactive") as? Bool) != false
        let infoPosition = (mapCfg(block, "place_info_position") as? String) ?? "overlay_bottom"
        let card = mapInfoCard(block)

        VStack(spacing: 8) {
            if infoPosition == "overlay_top", card != nil {
                // Overlaid by a negative offset rather than a ZStack: the card keeps its natural
                // height, which a fixed inset guess would get wrong the moment a subtitle wraps.
                EmptyView()
            }
            ZStack(alignment: infoPosition == "overlay_top" ? .top : .bottom) {
                Group {
                    // Tier precedence, highest first. A host that registered its own
                    // view still wins: an app already shipping a map must not end up running two
                    // engines just because AppDNA now bundles one.
                    if interactive, let factory = AppDNA.registeredMapViews[viewKey] {
                        // Tier 1 — the host's own map, given everything the author set.
                        factory(mapResolvedConfig(block))
                    } else if interactive, mapProviderOf(block) == "google", GoogleMapsBootstrap.ready() {
                        // Tier 2 — a real pannable map from the bundled SDK, which on iOS needs
                        // nothing from the host: the key arrives in the bootstrap payload and
                        // `GMSServices.provideAPIKey` takes it at runtime. `ready()` is what keeps a
                        // keyless app on the static tier instead of constructing a GMSMapView that
                        // would raise.
                        GoogleInteractiveMap(block: block, rawResolved: isRawResolved(block))
                    } else if let url = mapStaticURL(block, token: AppDNA.mapboxToken, width: 390, height: height, googleKey: AppDNA.googleMapsApiKey, rawResolved: isRawResolved(block)) {
                        BundledAsyncPhaseImage(url: url) { phase in
                            switch phase {
                            case .success(let image):
                                image.resizable().aspectRatio(contentMode: .fill)
                            default:
                                surface
                            }
                        }
                    } else {
                        ZStack {
                            surface
                            Text((mapCfg(block, "map_fallback_text") as? String) ?? "Map unavailable")
                                .font(.footnote)
                                .foregroundColor(Color(hex: mapFallbackTextColor(
                                    block.field_config?["map_surface_color"]?.value as? String,
                                    block.field_config?["map_fallback_text_color"]?.value as? String)))
                        }
                    }
                }
                // A backdrop takes the step's real height rather than the 844pt reference the
                // static image is REQUESTED at: the request needs a number, the layout must not be
                // one, or the map falls short of the bottom edge on a tall phone and is clipped on
                // a short one.
                .frame(maxWidth: .infinity, maxHeight: mapPlacement == .backdrop ? .infinity : nil)
                .frame(height: mapPlacement == .backdrop ? nil : height)
                .clipShape(RoundedRectangle(cornerRadius: radius))

                if infoPosition != "below", let card {
                    card.padding(8)
                }
            }
            if infoPosition == "below", let card {
                card
            }
        }
        // Full-bleed cancels the step's horizontal padding so the map meets both screen edges. The
        // negative margin is applied to the WHOLE stack, card included, so an overlaid card stays
        // inset relative to the map rather than sliding off it.
        .padding(.horizontal, (mapCfg(block, "map_full_bleed") as? Bool) == true && mapPlacement == .inline ? -20 : 0)
        // `map_alt`, not the top-level `alt`: every Map setting rides in `field_config` (ContentBlock
        // is at the JVM 255-argument ceiling), so `alt` has no control in the Map panel and reading
        // it would be a field the SDK honours and no author can set.
        .accessibilityLabel(mapCfg(block, "map_alt") as? String ?? "Map")
    }

    /// The map's drawn height, from whichever sizing mode the author chose.
    ///
    /// `aspect` is resolved against a 390pt reference width rather than the live container width.
    /// The container's width is not known at this point without a `GeometryReader`, and wrapping
    /// the block in one changes how it lays out inside a stack; 390 is the width the console
    /// preview composes at, so the two agree.
    private func mapHeight(_ block: ContentBlock) -> CGFloat { mapResolvedHeight(block) }

    /// The place info card — a name, a line of description and optionally a photo.
    ///
    /// Only in `place` mode, and only when there is something to say: an empty card floating over a
    /// map is worse than no card. Returns nil rather than an empty view so the caller can decide
    /// the layout without reserving space for nothing.
    @ViewBuilder
    private func mapInfoCard(_ block: ContentBlock) -> (some View)? {
        let title = (mapCfg(block, "place_title") as? String) ?? ""
        let subtitle = (mapCfg(block, "place_subtitle") as? String) ?? ""
        let show = (mapCfg(block, "map_mode") as? String) == "place"
            && (mapCfg(block, "place_show_info") as? Bool) != false
            && !(title.isEmpty && subtitle.isEmpty)
        if show {
            HStack(spacing: 8) {
                if let img = (mapCfg(block, "place_image_url") as? String), !img.isEmpty,
                   let url = URL(string: img) {
                    BundledAsyncPhaseImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().aspectRatio(contentMode: .fill)
                        default:
                            Color.clear
                        }
                    }
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                VStack(alignment: .leading, spacing: 2) {
                    if !title.isEmpty {
                        Text(title).font(.footnote.weight(.semibold))
                    }
                    if !subtitle.isEmpty {
                        Text(subtitle).font(.caption).opacity(0.8)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color(hex: (block.field_config?["place_info_bg"]?.value as? String) ?? "#FFFFFF"))
            .foregroundColor(Color(hex: (block.field_config?["place_info_text"]?.value as? String) ?? "#111827"))
            .clipShape(RoundedRectangle(cornerRadius: CGFloat(mapDouble(block, "place_info_radius") ?? 12)))
            .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
        }
    }

    /// What a host map view receives. Plain Foundation types only — a host should not have to
    /// import our DTOs to draw a map.
    private func mapResolvedConfig(_ block: ContentBlock) -> [String: Any] {
        var out: [String: Any] = [:]
        for (k, v) in block.field_config ?? [:] { out[k] = v.value }
        out["resolved_stops"] = mapStops(block).map { ["lat": $0.lat, "lng": $0.lng] }
        return out
    }

    // MARK: - Custom View

    @ViewBuilder
    private func customViewBlock(_ block: ContentBlock) -> some View {
        let key = block.view_key ?? ""
        if let factory = AppDNA.registeredCustomViews[key] {
            factory()
                .frame(
                    maxWidth: .infinity,
                    maxHeight: block.height.map { CGFloat($0) }
                )
        } else if let placeholderUrl = block.placeholder_image_url, let url = URL(string: placeholderUrl) {
            BundledAsyncPhaseImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().aspectRatio(contentMode: .fit)
                case .failure:
                    // The authored text, else the debug key in a DEBUG build only, else nothing.
                    if let text = CustomViewFallback.text(viewKey: key, placeholderText: block.placeholder_text) {
                        placeholderTextView(text)
                    }
                default:
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: block.height.map { CGFloat($0) })
        } else if let text = CustomViewFallback.text(viewKey: key, placeholderText: block.placeholder_text) {
            // An unregistered custom_view never draws its debug key in a release build: nothing authored, nothing drawn.
            placeholderTextView(text)
        }
    }

    private func placeholderTextView(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundColor(.secondary)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(8)
    }
}

// MARK: - Social-login action dispatch

/// Which host actions a social-login provider button fires, in order.
///
/// The email provider in a `social_login` block is not actually OAuth — it emits `email_login` so
/// hosts can branch their auth handler cleanly. The legacy `social_login` action is dual-emitted this
/// release so existing handlers that switch on `social_login` + value == "email" keep working; the
/// legacy emit is removed in v1.1.0. Extracted from the button closure because a dual-emit that
/// silently degrades to a single emit is invisible to every test that can't reach inside a SwiftUI
/// `Button` action.
enum SocialLoginActionDispatcher {
    static func actions(forProviderType providerType: String) -> [(action: String, value: String?)] {
        if providerType == "email" {
            return [
                ("email_login", providerType),
                ("social_login", providerType), // deprecated; remove in v1.1.0
            ]
        }
        return [("social_login", providerType)]
    }
}

// MARK: - WrapLayout (Device QA: row.wrap == true → FlowRow parity)

/// Flow layout that lays subviews left-to-right and wraps to the next line when
/// the available width is exceeded (chip/badge behavior). Mirrors Android
/// Compose FlowRow. iOS 16+ only; the row renderer falls back to HStack below that.
@available(iOS 16.0, *)
struct WrapLayout: Layout {
    var hSpacing: CGFloat = 8
    var vSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for sv in subviews {
            let sz = sv.sizeThatFits(.unspecified)
            if x > 0 && x + sz.width > maxWidth {
                x = 0; y += rowHeight + vSpacing; rowHeight = 0
            }
            x += sz.width + hSpacing
            rowHeight = max(rowHeight, sz.height)
            widest = max(widest, x - hSpacing)
        }
        let w = maxWidth.isFinite ? min(maxWidth, widest) : widest
        return CGSize(width: max(0, w), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x: CGFloat = bounds.minX, y: CGFloat = bounds.minY, rowHeight: CGFloat = 0
        for sv in subviews {
            let sz = sv.sizeThatFits(.unspecified)
            if x > bounds.minX && x + sz.width > bounds.maxX {
                x = bounds.minX; y += rowHeight + vSpacing; rowHeight = 0
            }
            sv.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(sz))
            x += sz.width + hSpacing
            rowHeight = max(rowHeight, sz.height)
        }
    }
}

/// Upward-pointing triangle used by the page_indicator `dot_shape = "triangle"`.
struct PageDotTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

// Media-gallery v2 (Device QA) — continuous auto-scroll marquee. The image track is duplicated and
// offset by exactly one copy-width per cycle, so the loop wraps seamlessly (no jump). Only instantiated
// when gallery_autoscroll == true; a static gallery pays zero animation cost.
struct MediaGalleryAutoScrollRow: View {
    let images: [String]
    let itemW: CGFloat
    let itemH: CGFloat
    let cornerRadius: CGFloat
    let spacing: CGFloat
    let fill: Bool
    let cycleSeconds: Double

    @State private var offset: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let tileW = fill ? geo.size.width : itemW
            let gap = fill ? 0 : spacing
            // One copy = n tiles + n gaps; shifting by this aligns the 2nd copy onto the 1st → seamless.
            let copyWidth = (tileW + gap) * CGFloat(images.count)
            HStack(spacing: gap) {
                ForEach(0..<(images.count * 2), id: \.self) { idx in
                    tile(images[idx % images.count], width: tileW)
                }
            }
            .offset(x: offset)
            .onAppear {
                offset = 0
                withAnimation(.linear(duration: max(cycleSeconds, 1)).repeatForever(autoreverses: false)) {
                    offset = -copyWidth
                }
            }
        }
        .frame(height: itemH)
        .clipped()
    }

    @ViewBuilder
    private func tile(_ urlString: String, width: CGFloat) -> some View {
        ZStack {
            Color(hex: "#2A2A2E")
            if let url = URL(string: urlString) {
                BundledAsyncPhaseImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image.resizable().aspectRatio(contentMode: .fill)
                    }
                }
            }
        }
        .frame(width: width, height: itemH)
        .clipShape(RoundedRectangle(cornerRadius: fill ? 0 : cornerRadius))
    }
}

/// Device QA (2026-08-04) — selectable gallery: the same static tile row as `mediaGalleryBlock`, but each
/// tile is tappable and opens a full-screen enlarged overlay of the selected image (`gallery_preview_on_select`).
/// Image preview only — video/gif/sound preview playback is net-new host media infra (deferred).
struct MediaGalleryPreviewRow: View {
    let images: [String]
    let itemW: CGFloat
    let itemH: CGFloat
    let cornerRadius: CGFloat
    let spacing: CGFloat
    let fill: Bool
    let galleryAlignment: Alignment

    @State private var previewURL: String? = nil

    var body: some View {
        GeometryReader { geo in
            let tileW = fill ? geo.size.width : itemW
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: fill ? 0 : spacing) {
                    ForEach(Array(images.enumerated()), id: \.offset) { _, urlString in
                        tile(urlString, width: tileW)
                            .contentShape(Rectangle())
                            .onTapGesture { previewURL = urlString }
                    }
                }
                .padding(.horizontal, fill ? 0 : 2)
                .frame(minWidth: geo.size.width, alignment: fill ? .leading : galleryAlignment)
            }
        }
        .frame(height: itemH)
        .fullScreenCover(isPresented: Binding(
            get: { previewURL != nil },
            set: { if !$0 { previewURL = nil } }
        )) {
            ZStack {
                Color.black.ignoresSafeArea()
                if let urlString = previewURL, let url = URL(string: urlString) {
                    BundledAsyncPhaseImage(url: url) { phase in
                        if case .success(let image) = phase {
                            image.resizable().aspectRatio(contentMode: .fit)
                        }
                    }
                    .padding(20)
                }
                VStack {
                    HStack {
                        Spacer()
                        Button { previewURL = nil } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 30))
                                .foregroundColor(.white.opacity(0.9))
                        }
                        .padding(20)
                    }
                    Spacer()
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { previewURL = nil }
        }
    }

    @ViewBuilder
    private func tile(_ urlString: String, width: CGFloat) -> some View {
        ZStack {
            Color(hex: "#2A2A2E")
            if let url = URL(string: urlString) {
                BundledAsyncPhaseImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image.resizable().aspectRatio(contentMode: .fill)
                    }
                }
            }
        }
        .frame(width: width, height: itemH)
        .clipShape(RoundedRectangle(cornerRadius: fill ? 0 : cornerRadius))
    }
}


// MARK: - Template resolution (file scope)

/// The real whitelist + binding pass. It lived as a `private` method on the View above, which made
/// the WHITELIST untestable: a fixture could only call `resolveTemplateString` directly, proving the
/// resolver handles a token while proving nothing about whether this pass applies it to a given key.
/// Bug injection deleted the `label` line and the whole suite stayed green.
/// Same reason `RequiredFieldGate` and `mergeFieldConfigOverrides` are free functions.
func resolveBlockTemplates(
    _ block: ContentBlock,
    hookData: [String: Any]?,
    responses: [String: Any],
    // The LIVE values typed on the current step, addressable as `{{step.field_id}}`.
    // resolveTemplateString has accepted a stepInputs map since the `step` root landed, but NO caller
    // ever passed one, so the console's "This Step (live)" picker group offered authors a namespace
    // that resolved to nothing on device. Declaring the parameter is not wiring it.
    stepInputs: [String: Any]? = nil,
    /// Where the block is drawn. Off an onboarding step (a Screen) nothing credits Google, so every
    /// token resolves a Google answer — and a picked option's Google key — to the text the user typed.
    surface: TemplateSurface = .onboarding
) -> ContentBlock {
        guard block.bindings != nil || blockContainsTemplates(block) else { return block }
        let allTyped = surface == .other
        // `resolveTemplateString` on this surface.
        func fill(_ s: String, _ inputs: [String: Any]?) -> String {
            resolveTemplateString(s, hookData: hookData, responses: responses, stepInputs: inputs, allTyped: allTyped)
        }

        // Since ContentBlock is a struct with let properties, we use JSON round-trip to create a mutable copy.
        // This is the simplest approach without refactoring the entire model to use var properties.
        guard let data = try? JSONEncoder().encode(block),
              var json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return block
        }

        // Resolve bindings map — override block properties from data context
        if let bindings = block.bindings {
            for (property, path) in bindings {
                // A stored value or a media URL takes a Google answer's typed text, as in the raw pass.
                if let resolved = resolveDotPath(
                    path, responses: responses, hookData: hookData, userTraits: nil, sessionData: nil,
                    stepInputs: stepInputs, typedText: allTyped || HostDataResolver.bindingTakesTypedText(property)
                ) {
                    json[property] = resolved
                }
            }
        }

        // Resolve template strings in text fields
        if let text = json["text"] as? String, text.contains("{{") {
            json["text"] = fill(text, stepInputs)
        }
        if let label = json["field_label"] as? String, label.contains("{{") {
            json["field_label"] = fill(label, stepInputs)
        }
        if let placeholder = json["field_placeholder"] as? String, placeholder.contains("{{") {
            json["field_placeholder"] = fill(placeholder, stepInputs)
        }
        if let badgeText = json["badge_text"] as? String, badgeText.contains("{{") {
            json["badge_text"] = fill(badgeText, stepInputs)
        }
        if let toggleLabel = json["toggle_label"] as? String, toggleLabel.contains("{{") {
            json["toggle_label"] = fill(toggleLabel, stepInputs)
        }
        // RichText v2 — rich_text's primary content field is `markdown_content`;
        // it must run the SAME `{{var}}` interpolation as `text` so a rich_text
        // block referencing a prior-screen answer (e.g. "{{email}}", "{{word_count}}
        // words") resolves on device instead of rendering the literal token.
        // NOT a `label` entry here, deliberately. An earlier note claimed Android resolving
        // block-level `label` and iOS not was a live parity bug; it is not. That field is a legacy
        // RATING key, and a later fix removed `?: block.label` from the renderers precisely so it
        // stops reaching the screen — iOS never declaring it is the same decision, reached from the
        // other side. Writing json["label"] on iOS was a no-op that the JSON round-trip discarded on
        // decode, which is why deleting it left every test green. The REAL gap was option text, above.
        // A sibling stat reading `{{step.<field_id>}}` must resolve on the FIRST frame.
        // The control seeds its authored default after composition, so on that first pass the id is
        // absent from `stepInputs`, the token does not resolve, and the suppression below then DROPS
        // the stat entirely: the live-value card the reporter asked for simply was not there until
        // the user touched the slider. Authored defaults are therefore merged in UNDER the live
        // values, which always win.
        var effectiveStepInputs = stepInputs ?? [:]
        if let cfgForDefaults = json["field_config"] as? [String: Any],
           let statsForDefaults = cfgForDefaults["summary_stats"] as? [[String: Any]] {
            for s in statsForDefaults {
                guard let fid = s["field_id"] as? String, !fid.isEmpty,
                      effectiveStepInputs[fid] == nil, let def = s["default"] else { continue }
                effectiveStepInputs[fid] = def
            }
        }
        let stepInputs = effectiveStepInputs.isEmpty ? stepInputs : effectiveStepInputs

        // OPTION text. `{{var}}` in a select/image-tile option was resolved by NOTHING
        // on either platform: the whitelist only ever touched the block's own top-level `label`. The
        // console's variable picker is available wherever an author types, options included, so this
        // rendered a raw token on BOTH platforms rather than differing between them — which is why
        // symmetric fixtures never noticed it.
        // An option key whose text takes a Google answer's content records it with the text as the user
        // typed it (`InputOption.googleKeys`), as the raw pass records an authored option's — so a host's
        // options, and a step drawn without raw capture, carry it to a later `selected` path too.
        var optionGoogleKeys: [Int: [String: String]] = [:]
        if let rawOpts = json["field_options"] as? [[String: Any]] {
            var optChanged = false
            let answers = GoogleCredit.Answers(
                accumulated: responses, stepInputs: stepInputs ?? [:], sessionStore: [:],
                selected: SelectedOptionStore.shared.snapshot
            )
            let nextOpts: [[String: Any]] = rawOpts.enumerated().map { i, opt in
                var next = opt
                for key in ["label", "subtitle", "leading_text"] {
                    if let s = opt[key] as? String, s.contains("{{") {
                        next[key] = fill(s, stepInputs)
                        // Recorded where the text, as drawn, shows Google content: a token that resolves, where the
                        // typed-text rule does not apply. A token that falls back, or one in a link's target, does not.
                        if !allTyped, resolveTemplateStringReadingGoogle(
                            s, hookData: hookData, responses: responses, stepInputs: stepInputs, key: key, isOption: true,
                            googleAnswers: answers
                        ).readGoogle {
                            optionGoogleKeys[i, default: [:]][key] = resolveTemplateString(
                                s, hookData: hookData, responses: responses, stepInputs: stepInputs, allTyped: true
                            )
                        }
                        optChanged = true
                    }
                }
                return next
            }
            if optChanged { json["field_options"] = nextOpts }
        }
        // Stats are an ARRAY OF DICTS nested inside field_config, so the resolver
        // has to walk into it. Every other entry here is a flat `json["key"] as? String`.
        if var cfg = json["field_config"] as? [String: Any],
           let rawStats = cfg["summary_stats"] as? [[String: Any]] {
            var changed = false
            let resolvedStats: [[String: Any]] = rawStats.map { stat in
                var next = stat
                for key in ["value", "label"] {
                    if let s = stat[key] as? String, s.contains("{{") {
                        next[key] = fill(s, stepInputs)
                        changed = true
                    }
                }
                return next
            }
            // AC — "no raw {{token}} can reach the screen from a stat". resolveTemplateString
            // returns the LITERAL when a path misses and no `| fallback` was written, which is correct
            // for a headline (an author sees their typo) and wrong for a stat: it puts `{{responses.x}}`
            // in the big colored number on a summary card. Dropping the stat here rather than in the
            // renderer means no current or future renderer can leak it, and a fixture can see it as a
            // count. A stat whose LABEL alone is unresolved keeps its value and loses the caption.
            //
            // 🔴 Dropping the stat was too much. A five-stat booking summary,
            // all bound to `hook_data.booking.*`. Until the host supplies them EVERY card vanished,
            // so the screen read as "the summary screen does not render at all" on both platforms —
            // and an author had no way to tell a mis-typed path from a host that sent nothing.
            //
            // A card with a resolved LABEL still has something true to show, so it keeps its shape
            // and shows a placeholder where the value goes. A card with neither is still dropped.
            // Either way no raw `{{token}}` reaches the screen, which is the point of the rule.
            let safeStats: [[String: Any]] = resolvedStats.compactMap { sanitizeSummaryStat($0) }
            if changed || safeStats.count != resolvedStats.count {
                cfg["summary_stats"] = safeStats
                json["field_config"] = cfg
            }
        }
        if let markdown = json["markdown_content"] as? String, markdown.contains("{{") {
            json["markdown_content"] = fill(markdown, stepInputs)
        }

        // RECURSE into container children.
        //
        // 🔴 Children never reached this resolver. `body` resolves each top-level block and then
        // hands it to `renderBlock`, but a container's children are rendered by `renderBlock(child)`
        // straight from `block.children`/`block.stack_children` — bypassing resolution entirely.
        // Resolving the container did not help either: everything above rewrites the container's OWN
        // top-level keys and never descended.
        //
        // So a `{{…}}` token or a `bindings` entry on a card INSIDE a row rendered unresolved, while
        // the identical block one level up resolved fine — and that is the ordinary recommendation-
        // card shape (image + title + subtitle nested in a `row`), i.e. exactly where per-item host
        // data lives. Android had the same gap, so no symmetric fixture could see it.
        //
        // Done here, rather than at each container's child-render site, because this is the one place
        // every container type passes through: row, stack, carousel, section_background and anything
        // added later all get it for free, and iOS/Android stay reachable-surface-identical.
        // Option Google keys never ride in JSON: gather the block tree's own (and its children's after
        // they resolve) to put back on the decoded result.
        var googleKeys = OnboardingStepPipeline.googleKeys(of: block)
        for key in ["children", "stack_children"] {
            guard let rawChildren = json[key] as? [[String: Any]] else { continue }
            let resolvedChildren: [[String: Any]] = rawChildren.map { childJSON in
                guard let childData = try? JSONSerialization.data(withJSONObject: childJSON),
                      let child = try? JSONDecoder().decode(ContentBlock.self, from: childData) else {
                    // Undecodable child: hand back the authored JSON untouched rather than dropping it.
                    return childJSON
                }
                let resolved = resolveBlockTemplates(
                    child, hookData: hookData, responses: responses, stepInputs: stepInputs, surface: surface
                )
                googleKeys.merge(OnboardingStepPipeline.googleKeys(of: resolved)) { $0.merging($1) { _, new in new } }
                guard let outData = try? JSONEncoder().encode(resolved),
                      let out = try? JSONSerialization.jsonObject(with: outData) as? [String: Any] else {
                    return childJSON
                }
                return out
            }
            json[key] = resolvedChildren
        }

        // Decode back to ContentBlock
        if let updatedData = try? JSONSerialization.data(withJSONObject: json),
           var resolved = try? JSONDecoder().decode(ContentBlock.self, from: updatedData) {
            if !googleKeys.isEmpty { resolved = OnboardingStepPipeline.stampGoogleKeys(resolved, googleKeys) }
            if !optionGoogleKeys.isEmpty, var opts = resolved.field_options {
                for (i, k) in optionGoogleKeys where i < opts.count {
                    opts[i].googleKeys = (opts[i].googleKeys ?? [:]).merging(k) { _, new in new }
                }
                resolved.field_options = opts
            }
            return resolved
        }
        return block
}

/// Gate for the pass above. Returning `false` here SKIPS resolution entirely, so every key the
/// resolver handles must be represented — otherwise the block short-circuits and ships raw `{{tokens}}`.
func blockContainsTemplates(_ block: ContentBlock) -> Bool {
        if let text = block.text, text.contains("{{") { return true }
        if let label = block.field_label, label.contains("{{") { return true }
        if let placeholder = block.field_placeholder, placeholder.contains("{{") { return true }
        if let badgeText = block.badge_text, badgeText.contains("{{") { return true }
        if let toggleLabel = block.toggle_label, toggleLabel.contains("{{") { return true }
        // RichText v2 — gate the resolve pass on rich_text markdown too.
        if let markdown = block.markdown_content, markdown.contains("{{") { return true }
        // The resolver handles OPTION text and the nested `field_config.summary_stats`,
        // but this gate did not, so a block whose ONLY templates live there returned early and rendered
        // the raw token. That is the COMMON summary-screen shape: static headline, variables in the
        // stats. Android was missing the same two.
        if let opts = block.field_options {
            for o in opts {
                for s in [o.label, o.subtitle, o.leading_text] {
                    if let s, s.contains("{{") { return true }
                }
            }
        }
        if let stats = block.field_config?["summary_stats"]?.value as? [Any] {
            for case let stat as [String: Any] in stats {
                for key in ["value", "label"] {
                    if let s = stat[key] as? String, s.contains("{{") { return true }
                }
            }
        }
        // A CONTAINER whose own keys hold no tokens but whose CHILDREN do must not
        // short-circuit, or the recursion added to the resolver never runs. This is the same trap
        // the note above this function warns about: every key the resolver handles has to be
        // represented here, and the resolver now handles children.
        for child in (block.children ?? []) + (block.stack_children ?? []) {
            if child.bindings != nil || blockContainsTemplates(child) { return true }
        }
        return false
}

#if DEBUG
/// DEBUG-only marker for a block this SDK version cannot render. Never compiled into a release
/// build, so it cannot reach a customer.
struct UnsupportedBlockPlaceholder: View {
    let blockId: String
    var body: some View {
        VStack(spacing: 4) {
            Text("Unsupported block").font(.system(size: 13, weight: .semibold))
            Text("\(blockId) — update the AppDNA SDK").font(.system(size: 11))
        }
        .foregroundColor(Color.orange)
        .frame(maxWidth: .infinity)
        .padding(12)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Color.orange.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        )
    }
}
#endif

/// The control a Summary Screen stat can host.
///
/// Kept as its own View, not inlined into `summaryScreenBlock`, because it owns writes to
/// `inputValues` and a `@Binding` mutated inside a `ForEach` closure in a large `some View`
/// builder is where SwiftUI type-checking gets slow and where a stale-value bug hides.
///
/// The value it writes is what a LATER step reads through `{{responses.<field_id>}}` and what a
/// stat on the SAME card reads live through `{{step.<field_id>}}` — the case the reporter actually
/// described. That live path works because the renderer passes `inputValues` into the template
/// resolver as `stepInputs`, so a write here recomposes the sibling stat.
struct SummaryStatInput: View {
    let stat: [String: Any]
    let fieldId: String
    let valueColor: Color
    let labelColor: Color
    /// Authored sizes, so a stat hosting a control matches one that shows a fixed value.
    var labelSize: CGFloat = 13
    var valueSize: CGFloat = 24
    let label: String
    @Binding var inputValues: [String: Any]
    var onInteract: (String, String, String?) -> Void = { _, _, _ in }
    var blockId: String = ""

    private func statDouble(_ key: String, _ fallback: Double) -> Double {
        if let d = stat[key] as? Double { return d }
        if let i = stat[key] as? Int { return Double(i) }
        // A numeric STRING survives here even though normalize-step-numerics coerces on save:
        // a flow imported or AI-generated outside that path still reaches the device as a string.
        if let s = stat[key] as? String, let d = Double(s) { return d }
        return fallback
    }

    /// Seed order, and the middle entry is the point.
    ///
    /// 1. what the user has already set on this step
    /// 2. the stat's own resolved `value` — this is the PRE-FILL. `value: "{{responses.group_size}}"`
    ///    has already been through the resolver by the time this renders, so it is the number an
    ///    earlier answer produced. Without this the control ignored it and opened on the authored
    ///    default, which is the "pre-filled value I cannot adjust" the reporter described: the
    ///    number shown before was not the number the control started from.
    /// 3. the authored `default`, for a stat with no binding
    /// 4. `min`
    ///
    /// Real data beats a static default, which is why `value` is checked first of the two.
    private var current: Double {
        if let d = inputValues[fieldId] as? Double { return d }
        if let i = inputValues[fieldId] as? Int { return Double(i) }
        if let s = inputValues[fieldId] as? String, let d = Double(s) { return d }
        if let v = statDoubleOrNil("value") { return v }
        return statDouble("default", statDouble("min", 0))
    }

    /// `value` is display text and is often NOT numeric ("3 nights", an unresolved token). Only a
    /// cleanly numeric one can seed a control, so this returns nil rather than a fallback.
    private func statDoubleOrNil(_ key: String) -> Double? {
        if let d = stat[key] as? Double { return d }
        if let i = stat[key] as? Int { return Double(i) }
        if let s = stat[key] as? String { return Double(s.trimmingCharacters(in: .whitespaces)) }
        return nil
    }

    private func write(_ v: Double) {
        // Only the range matters here: snapping is the control's own job, so this path does not
        // need the step at all.
        let lo = statDouble("min", 0)
        let hi = max(statDouble("max", 100), lo + 0.0001)
        let clamped = Swift.min(Swift.max(v, lo), hi)
        // Whole numbers go back as Int so `{{step.x}}` renders "4" and not "4.0" — the raw Double
        // is what a summary card shows the user, so the formatting is the feature.
        inputValues[fieldId] = clamped.rounded() == clamped ? Int(clamped) : clamped
        onInteract(blockId, "change", String(describing: inputValues[fieldId] ?? ""))
    }

    var body: some View {
        // A step at or below zero means "continuous" — the whole range in one stride — rather than
        // a 0.0001 floor, which on Android handed Compose 290,001 tick marks to lay out and would
        // hang the device on one `step: 0` typed into the editor. Kept identical here so the two
        // platforms agree about what a degenerate step means.
        let rawStep = statDouble("step", 1)
        let lo = statDouble("min", 0)
        let hi = max(statDouble("max", 100), lo + 0.0001)
        let stepV = rawStep > 0 ? rawStep : (hi - lo)
        let shown = current.rounded() == current ? String(Int(current)) : String(current)

        VStack(alignment: .leading, spacing: 6) {
            Text(shown).font(.system(size: valueSize, weight: .bold)).foregroundColor(valueColor)
            Text(label).font(.system(size: labelSize)).foregroundColor(labelColor)
            if (stat["input"] as? String) == "stepper" {
                HStack(spacing: 12) {
                    Button { write(current - stepV) } label: {
                        Image(systemName: "minus.circle.fill").font(.system(size: 22)).foregroundColor(valueColor)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Decrease \(label)")
                    Button { write(current + stepV) } label: {
                        Image(systemName: "plus.circle.fill").font(.system(size: 22)).foregroundColor(valueColor)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Increase \(label)")
                }
            } else {
                // Two Sliders, not one with a computed step. `step: (hi - lo)` is NOT continuous —
                // it snaps to the two endpoints, so a stat authored with `step: 0` would let the user
                // pick only the minimum or the maximum. Android reads the same input as continuous
                // (Compose `steps = 0`), so the single-expression version was a silent divergence in
                // the degenerate case.
                if rawStep > 0 {
                    Slider(value: Binding(get: { current }, set: { write($0) }), in: lo...hi, step: stepV)
                        .accentColor(valueColor)
                        .accessibilityLabel(label)
                        .accessibilityValue(shown)
                } else {
                    Slider(value: Binding(get: { current }, set: { write($0) }), in: lo...hi)
                        .accentColor(valueColor)
                        .accessibilityLabel(label)
                        .accessibilityValue(shown)
                }
            }
        }
        .onAppear {
            // Seed the authored default so a stat that is NOT required still reports a value, and
            // so the sibling `{{step.x}}` stat has something to show before the first drag.
            if inputValues[fieldId] == nil, stat["default"] != nil || statDoubleOrNil("value") != nil {
                write(current)
            }
        }
    }
}

// MARK: - Map URL composition
//
// File scope rather than methods on the renderer view, and `internal` rather than `private`, so the
// shared-fixture runner drives the SAME code the renderer does. A test-only copy of a URL recipe
// that exists three times already would pass forever while the renderer drifted underneath it —
// which is the exact failure the fixture exists to catch.

/// Google's encoded-polyline format, which is what Mapbox's `path` overlay takes.
///
/// 🔴 Implemented here, in TypeScript for the console preview, and again in Kotlin — three
/// times, because Mapbox forbids us proxying or caching the image, so there is no server-side
/// composer to be the single source of truth. A shared fixture pins the composed URL across all
/// three; without it a divergence would show a customer a different map than the console did.
internal func encodePolyline(_ points: [(Double, Double)]) -> String {
    var lastLat = 0, lastLng = 0
    var out = ""
    func chunk(_ v: Int) -> String {
        var value = v < 0 ? ~(v << 1) : (v << 1)
        var s = ""
        while value >= 0x20 {
            s.append(Character(UnicodeScalar(UInt8(0x20 | (value & 0x1f)) + 63)))
            value >>= 5
        }
        s.append(Character(UnicodeScalar(UInt8(value) + 63)))
        return s
    }
    for (lat, lng) in points {
        let iLat = Int((lat * 1e5).rounded()), iLng = Int((lng * 1e5).rounded())
        out += chunk(iLat - lastLat) + chunk(iLng - lastLng)
        lastLat = iLat; lastLng = iLng
    }
    return out
}

/// `#6366F1` -> `6366f1`. Mapbox overlays take a bare hex; anything else falls back rather
/// than emitting an overlay the API will reject.
/// A readable text colour for the map's fallback state, given the authored surface behind it.
///
/// 🔴 Found by a golden, not by reading: the label used `.secondary`, so on a dark authored surface
/// it rendered dark-grey-on-near-black and was effectively invisible. The fallback exists so a map
/// that cannot be drawn is LABELLED rather than blank, and an unreadable label is a blank space
/// with extra steps.
///
/// Relative luminance with the sRGB coefficients, thresholded at 0.5 — deliberately the plainest
/// formula all three implementations can share, since the console preview must agree with both
/// natives about a colour nobody authored.
internal func mapFallbackTextColor(_ surface: String?, _ authored: String?) -> String {
    // The authored value stays on the LEFT of the coalescer in every return below, rather than
    // being short-circuited at the top. Same result, and it keeps the shape the authorability gate
    // reads as "a default behind an editable field" — which these literals genuinely are.
    let trimmed = authored?.trimmingCharacters(in: .whitespaces)
    let picked = (trimmed?.isEmpty == false) ? trimmed : nil
    let hex = (surface ?? "#E5E7EB").trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "#", with: "")
    guard hex.count == 6, hex.allSatisfy({ $0.isHexDigit }) else { return picked ?? "#374151" }
    func channel(_ range: Range<String.Index>) -> Double {
        Double(UInt8(hex[range], radix: 16) ?? 0) / 255.0
    }
    let s = hex.startIndex
    let r = channel(s..<hex.index(s, offsetBy: 2))
    let g = channel(hex.index(s, offsetBy: 2)..<hex.index(s, offsetBy: 4))
    let b = channel(hex.index(s, offsetBy: 4)..<hex.index(s, offsetBy: 6))
    return (0.2126 * r + 0.7152 * g + 0.0722 * b) < 0.5 ? (picked ?? "#F9FAFB") : (picked ?? "#374151")
}

internal func mapboxHex(_ raw: String?, _ fallback: String) -> String {
    let s = (raw ?? fallback).trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "#", with: "")
    let ok = s.count == 6 && s.allSatisfy { $0.isHexDigit }
    return (ok ? s : fallback.replacingOccurrences(of: "#", with: "")).lowercased()
}

internal func mapCfg(_ block: ContentBlock, _ key: String) -> Any? {
    block.field_config?[key]?.value
}

/// A map number, accepting the STRING the console actually publishes.
///
/// 🔴 EVERY NUMERIC MAP SETTING WAS BEING SILENTLY DROPPED. A published map block carries
/// `map_height: "220"`, `map_zoom: "12"`, `marker_size: "28"`, `route_width: "4"` — strings. This
/// accepted only Double/Int, so each fell back to its default and the author's styling did nothing.
/// Android had the identical accessor, so it was consistent rather than divergent, which is why it
/// went unnoticed. Coercing on read fixes every already-published flow at next launch, with no
/// republish. A non-numeric string still yields nil, so "auto" cannot be mistaken for a number.
internal func mapDouble(_ block: ContentBlock, _ key: String) -> Double? {
    if let d = mapCfg(block, key) as? Double { return d }
    if let i = mapCfg(block, key) as? Int { return Double(i) }
    if let s = mapCfg(block, key) as? String { return Double(s.trimmingCharacters(in: .whitespaces)) }
    return nil
}

/// The stops this map draws, from whichever source won.
///
/// Precedence is delegate > variable > authored, and it is resolved BEFORE this point — the
/// renderer only ever sees the winner in `field_config.map_stops`. Anything without both
/// coordinates is dropped: a title alone is not a place.
internal func mapStops(_ block: ContentBlock) -> [(lat: Double, lng: Double)] {
    if (mapCfg(block, "map_mode") as? String) == "place" {
        guard let lat = mapDouble(block, "place_lat"), let lng = mapDouble(block, "place_lng") else { return [] }
        return [(lat, lng)]
    }
    let raw = (mapCfg(block, "map_stops") as? [Any]) ?? []
    return raw.compactMap { item in
        // `stop`, not `m`: a one-letter name here matches the authorability scanner's DTO read
        // shape and reports `lat`/`lng` as unauthorable BLOCK fields. They are a stop's members.
        guard let stop = item as? [String: Any] else { return nil }
        let lat = (stop["lat"] as? Double) ?? (stop["lat"] as? Int).map(Double.init)
        let lng = (stop["lng"] as? Double) ?? (stop["lng"] as? Int).map(Double.init)
        guard let la = lat, let ln = lng, la.isFinite, ln.isFinite else { return nil }
        return (la, ln)
    }
}

/// Percent-encode everything that is not an ASCII letter or digit.
///
/// 🔴 Deliberately stricter than any built-in, and NOT interchangeable with one. The three
/// implementations have three different escapers — JavaScript's `encodeURIComponent` leaves
/// `!\'()*-._~` alone, Java's `URLEncoder` turns a space into `+` and escapes `~`, Swift's
/// `.urlQueryAllowed` leaves more still. An encoded polyline contains `~`, backtick, `@`, `?`
/// and backslashes, so those differences produce three different URLs for one route. Escaping
/// everything non-alphanumeric is the one rule all three can implement identically.
internal func percentEncodeStrict(_ input: String) -> String {
    var out = ""
    for byte in Array(input.utf8) {
        let c = Character(UnicodeScalar(byte))
        if c.isASCII && (c.isLetter || c.isNumber) {
            out.append(c)
        } else {
            out += String(format: "%%%02X", byte)
        }
    }
    return out
}

/// `12.0` -> `"12"`, `0.85` -> `"0.85"`. Swift and Kotlin print a trailing `.0` where
/// JavaScript does not, which alone would break the shared fixture on a whole-number latitude.
internal func formatCoord(_ v: Double) -> String {
    v == v.rounded() && v.isFinite ? String(Int(v)) : String(v)
}

/// The encoded polyline this map draws, from whichever of the three route sources won.
///
/// Precedence — and it is a real ordering, not a tidy-looking chain:
///
///  1. `map_route_polyline` set by the DELEGATE. The merge writes it and clears
///     `map_route_variable`, so a host that answers `onBeforeStepRender` always wins.
///  2. `map_route_variable` — a `{{token}}` resolved against the flow's own state. Beats an
///     authored polyline because an author who wired a variable meant the variable; the static
///     one is the value they left behind for when it does not resolve.
///  3. `map_route_polyline` as authored — a fixed route pasted into the panel.
///  4. the stops, joined in order, which is a straight line between them and not a road route.
internal func mapRoutePolyline(_ block: ContentBlock, rawResolved: Bool = false) -> String? {
    // A raw-resolved block's `map_route_variable` is ALREADY resolved: use it as-is,
    // no `.interpolated()` and no `{{` guard. Encoded polylines use ASCII 63–126, so a real host
    // polyline can contain `{{` and the guard below would throw it away.
    if rawResolved {
        if let variable = (mapCfg(block, "map_route_variable") as? String) {
            let v = variable.trimmingCharacters(in: .whitespacesAndNewlines)
            if !v.isEmpty { return v }
        }
        return (mapCfg(block, "map_route_polyline") as? String).flatMap { $0.isEmpty ? nil : $0 }
    }
    if let variable = (mapCfg(block, "map_route_variable") as? String), !variable.isEmpty {
        let resolved = variable.interpolated().trimmingCharacters(in: .whitespacesAndNewlines)
        // An unresolved `{{token}}` comes back verbatim. Drawing it as a polyline would produce
        // a line through the Atlantic, so an unresolved variable falls through to the authored
        // route rather than replacing it with nonsense.
        if !resolved.isEmpty && !resolved.contains("{{") { return resolved }
    }
    return (mapCfg(block, "map_route_polyline") as? String).flatMap { $0.isEmpty ? nil : $0 }
}

/// The Mapbox style this map draws with, after the two overrides.
///
/// Precedence: an explicit Studio URL beats everything, then the theme (which only speaks when it is
/// not `auto`), then the named style. A Studio URL arrives as `mapbox://styles/user/id` and the
/// static API wants `user/id`, so the scheme is stripped rather than sent and silently 404'd.
internal func resolveMapboxStyle(_ block: ContentBlock, _ styles: [String: String]) -> String {
    if let url = (mapCfg(block, "map_style_url") as? String)?.trimmingCharacters(in: .whitespaces), !url.isEmpty {
        return url.replacingOccurrences(of: "mapbox://styles/", with: "")
    }
    switch (mapCfg(block, "map_theme") as? String) ?? "auto" {
    case "light": return styles["light"]!
    case "dark": return styles["dark"]!
    default: return styles[(mapCfg(block, "map_style") as? String) ?? "streets"] ?? styles["streets"]!
    }
}

/**
 The styled-map JSON for a theme, with every colour the author actually chose.

 🔴 DEFAULTS, NOT CONSTANTS. These four hexes used to live as bare literals inside a JSON blob, and
 `check:authorability` was right to call every one an orphan: a person could see them and nobody
 could change them. Under Critical Rule 8 a colour a person sees is a colour a person can set, so
 each is now the default behind an authored field with its own ColorPicker. A theme is a starting
 point, not a cage — pick `dark`, then push the water bluer.

 Nil for `auto` (and anything unrecognised): `auto` means "leave Google's own styling alone", and
 inventing a palette for it would make the one theme that promises not to restyle the map the one
 that does. An author who pasted their own `map_style_json` still wins outright, upstream of this.
 */
internal func googleThemeJson(_ block: ContentBlock) -> String? {
    let theme = (mapCfg(block, "map_theme") as? String) ?? "auto"
    guard theme == "dark" || theme == "light" else { return nil }
    let dark = theme == "dark"
    // Read straight off `field_config` rather than through `mapCfg` — the same choice, and the same
    // reason, as `map_surface_color` above. `mapCfg` IS `block.field_config?[key]?.value`, but
    // `check:authorability` credits `<read> ?? "#hex"` as a default behind an editable field by
    // looking for a member access to the left of the coalescer, and a free-function call hides it.
    // The gate is doing its job; this is the shape that lets it see one.
    let geometry = (block.field_config?["map_theme_geometry_color"]?.value as? String) ?? (dark ? "#1d2c4d" : "#f5f5f5")
    let label = (block.field_config?["map_theme_label_color"]?.value as? String) ?? (dark ? "#8ec3b9" : "#616161")
    let stroke = (block.field_config?["map_theme_label_stroke_color"]?.value as? String) ?? (dark ? "#1a3646" : "#ffffff")
    let water = (block.field_config?["map_theme_water_color"]?.value as? String) ?? (dark ? "#0e1626" : "#c9dced")
    return "[{\"elementType\":\"geometry\",\"stylers\":[{\"color\":\"\(geometry)\"}]},"
        + "{\"elementType\":\"labels.text.fill\",\"stylers\":[{\"color\":\"\(label)\"}]},"
        + "{\"elementType\":\"labels.text.stroke\",\"stylers\":[{\"color\":\"\(stroke)\"}]},"
        + "{\"featureType\":\"water\",\"elementType\":\"geometry\",\"stylers\":[{\"color\":\"\(water)\"}]}]"
}

/// The style JSON a Google map should use: the author's if they gave one, else the theme's.
internal func googleStyleJsonOf(_ block: ContentBlock) -> String? {
    if let authored = (mapCfg(block, "map_style_json") as? String), !authored.isEmpty { return authored }
    return googleThemeJson(block)
}

/// Which provider draws this map, defaulting to the one every published flow uses.
///
/// Pure, so the tier decision is asserted by a test and a shared fixture rather than inferred from
/// a screenshot. An unknown value falls back to mapbox: a typo in a provider name must not blank
/// the map. Mirrors Android `mapProviderOf`.
/**
 * Which engine draws this map.
 *
 * 🔴 The APP's setting decides, not the block. The provider began as a per-map dropdown, which made
 * an author re-pick the same value on every step and let them choose an engine their app had no key
 * for — a silent placeholder on device with nothing to explain it. It is account-level setup now
 * (console: Settings → Apps → Maps), delivered in the bootstrap payload beside the keys it selects
 * between.
 *
 * A block that NAMES a provider still wins, and that is deliberate: flows published while the
 * per-map dropdown existed carry `map_provider`, and they must keep rendering exactly as they do.
 *
 * An unknown value on either side falls back to mapbox — a typo must not blank the map.
 */
internal func mapProviderOf(_ block: ContentBlock) -> String {
    switch (mapCfg(block, "map_provider") as? String)?.lowercased() {
    case "google": return "google"
    case "mapbox": return "mapbox"
    default: return AppDNA.mapProvider?.lowercased() == "google" ? "google" : "mapbox"
    }
}

/// The static image URL for whichever provider the author chose.
///
/// Returns nil when that provider has no key, which drops the render to tier 4 (the labelled
/// surface). Tier 4 must stay reachable: a map with no key degrades to a caption, never a blank box.
internal func mapStaticURL(
    _ block: ContentBlock,
    token: String?,
    width: CGFloat,
    height: CGFloat,
    googleKey: String? = nil,
    rawResolved: Bool = false
) -> URL? {
    mapProviderOf(block) == "google"
        ? googleStaticURL(block, key: googleKey, width: width, height: height, rawResolved: rawResolved)
        : mapboxStaticURL(block, token: token, width: width, height: height, rawResolved: rawResolved)
}

/// Our style vocabulary mapped onto Google's four map types. Mirrors Android.
internal func googleMapType(_ style: String?) -> String {
    switch style {
    case "satellite": return "satellite"
    case "satellite_streets": return "hybrid"
    case "outdoors": return "terrain"
    default: return "roadmap"   // streets / light / dark — tone comes from style JSON
    }
}

/// A hex colour for Google, which wants `0xRRGGBB` or `0xRRGGBBAA`.
///
/// Opacity rides in the alpha byte because Google's static API has no opacity parameter, whereas
/// Mapbox takes it as a path suffix. Same authored `route_opacity`, two grammars. Mirrors Android.
internal func googleHex(_ value: String?, _ fallback: String, _ opacity: Double) -> String {
    let raw = (value ?? fallback).replacingOccurrences(of: "#", with: "").trimmingCharacters(in: .whitespaces)
    let fb = fallback.replacingOccurrences(of: "#", with: "")
    let rgb = raw.count >= 6 ? String(raw.prefix(6)) : fb
    if opacity >= 1.0 { return rgb }
    let a = Int((min(max(opacity, 0), 1) * 255).rounded())
    return rgb + String(format: "%02x", a)
}

/// Google styled-map JSON to repeated `style=` parameters.
///
/// Google's static API does not take the JSON array its own interactive SDK takes; it takes one
/// `style=` parameter per rule. Converting here means an author can paste the SAME JSON they would
/// use in the interactive map, and it works on both tiers. Malformed JSON yields NO style params
/// rather than a broken request. Mirrors Android `googleStyleParams`.
internal func googleStyleParams(_ json: String?) -> [String] {
    guard let json, !json.trimmingCharacters(in: .whitespaces).isEmpty,
          let data = json.data(using: .utf8),
          let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return [] }
    return arr.compactMap { rule in
        var bits: [String] = []
        if let f = rule["featureType"] as? String, !f.isEmpty { bits.append("feature:\(f)") }
        if let e = rule["elementType"] as? String, !e.isEmpty { bits.append("element:\(e)") }
        if let stylers = rule["stylers"] as? [[String: Any]] {
            for st in stylers {
                for (k, v) in st {
                    let sv = String(describing: v)
                    bits.append("\(k):" + (sv.hasPrefix("#") ? "0x" + sv.dropFirst() : sv))
                }
            }
        }
        return bits.isEmpty ? nil : "style=" + bits.joined(separator: "%7C")
    }
}

/// The Google Static Maps URL, with the SAME semantics as the Mapbox builder.
///
/// Same route-then-markers ordering (pins over the line), the same two-stacked-paths casing, the
/// same "one label character, only up to 9 stops" rule, the same fit behaviour. Two providers that
/// agree on everything except URL grammar is the point: switching provider should change the map's
/// look, not its design. Google auto-fits when centre/zoom are OMITTED.
internal func googleStaticURL(_ block: ContentBlock, key: String?, width: CGFloat, height: CGFloat, rawResolved: Bool = false) -> URL? {
    guard let key, !key.isEmpty else { return nil }
    let isPlace = (mapCfg(block, "map_mode") as? String) == "place"
    let stops = mapStops(block)
    var parts: [String] = []

    let w = Int(max(1, width.rounded())), h = Int(max(1, height.rounded()))
    parts.append("size=\(w)x\(h)")
    if (mapCfg(block, "map_retina") as? Bool) != false { parts.append("scale=2") }

    // A Cloud map ID carries its own styling, so it REPLACES maptype + style: Google ignores
    // `style` when `map_id` is present, and silently, which would look like our styling vanishing.
    if let cloudId = (mapCfg(block, "map_cloud_map_id") as? String), !cloudId.isEmpty {
        parts.append("map_id=\(cloudId)")
    } else {
        parts.append("maptype=\(googleMapType(mapCfg(block, "map_style") as? String))")
        parts.append(contentsOf: googleStyleParams(googleStyleJsonOf(block)))
    }

    // Route BEFORE markers, matching Mapbox: Google draws parameters in order.
    if !isPlace, (mapCfg(block, "route_show") as? Bool) != false {
        let encoded = mapRoutePolyline(block, rawResolved: rawResolved) ?? (stops.count >= 2 ? encodePolyline(stops.map { ($0.lat, $0.lng) }) : nil)
        if let encoded, !encoded.isEmpty {
            let routeW = Int(mapDouble(block, "route_width") ?? 4)
            let opacity = min(max(mapDouble(block, "route_opacity") ?? 1.0, 0), 1)
            let casingW = Int(mapDouble(block, "route_casing_width") ?? 2)
            let enc = percentEncodeStrict(encoded)
            if casingW > 0 {
                let casing = googleHex(mapCfg(block, "route_casing_color") as? String, "ffffff", 1.0)
                parts.append("path=color:0x\(casing)%7Cweight:\(routeW + casingW * 2)%7Cenc:\(enc)")
            }
            let routeC = googleHex(mapCfg(block, "route_color") as? String, "6366f1", opacity)
            parts.append("path=color:0x\(routeC)%7Cweight:\(routeW)%7Cenc:\(enc)")
        }
    }

    let markerStyle = (mapCfg(block, "marker_style") as? String) ?? "numbered"
    let custom: String? = (markerStyle == "custom" || markerStyle == "image")
        ? ((mapCfg(block, "marker_image_url") as? String).flatMap { $0.isEmpty ? nil : $0 })
        : nil
    let markerColor = googleHex(mapCfg(block, "marker_color") as? String, "6366f1", 1.0)
    let startColor = googleHex(
        mapCfg(block, "marker_start_color") as? String,
        (mapCfg(block, "marker_color") as? String) ?? "6366f1", 1.0)
    // Google's `size:` is a token, not a pixel value, so the console's pixel slider lands in the
    // nearer of the two the API offers — the same honest approximation pin-s/pin-l makes.
    let sizeTok = (mapDouble(block, "marker_size") ?? 28) >= 32 ? "mid" : "small"
    // 🔴 A NUMBERED marker must be at least `mid`, or Google silently drops the number.
    //
    // The Static Maps API renders `label:` only on markers of size `mid` and above — `small` and
    // `tiny` cannot display one. Emitting `size:small` with `label:1` succeeds, draws the pins, and
    // leaves the numbers off: a route whose stops the author numbered comes out as identical
    // anonymous pins. Nothing errors. It was found by LOOKING at a rendered PNG from a real key,
    // and Mapbox numbers its small pins happily — so it was a silent difference between providers
    // for one authored config.
    let numbered = markerStyle == "numbered" && stops.count <= 9
    let markerSize = numbered && sizeTok == "small" ? "mid" : sizeTok
    for (i, st) in stops.enumerated() {
        let at = "\(formatCoord(st.lat)),\(formatCoord(st.lng))"
        if let custom {
            parts.append("markers=icon:\(percentEncodeStrict(custom))%7C\(at)")
            continue
        }
        // One uppercase character or digit, so past 9 stops the label is dropped rather than
        // rendered wrong — identical to the Mapbox rule so the two agree stop for stop.
        let label = numbered ? "%7Clabel:\(i + 1)" : ""
        let colour = i == 0 ? startColor : markerColor
        parts.append("markers=color:0x\(colour)%7Csize:\(markerSize)\(label)%7C\(at)")
    }

    // Omitting centre+zoom is how Google is told to fit; with nothing to fit it needs an explicit
    // viewport or the request is an error — the same trap as Mapbox's `auto`.
    let fit = !isPlace && (mapCfg(block, "map_fit_to_stops") as? Bool) != false && !stops.isEmpty
    if !fit {
        let lat = isPlace ? (mapDouble(block, "place_lat") ?? 47.6205) : (mapDouble(block, "map_center_lat") ?? 47.6205)
        let lng = isPlace ? (mapDouble(block, "place_lng") ?? -122.3493) : (mapDouble(block, "map_center_lng") ?? -122.3493)
        parts.append("center=\(formatCoord(lat)),\(formatCoord(lng))")
        parts.append("zoom=\(Int(mapDouble(block, "map_zoom") ?? 12))")
    }
    parts.append("key=\(key)")
    return URL(string: "https://maps.googleapis.com/maps/api/staticmap?" + parts.joined(separator: "&"))
}

internal func mapboxStaticURL(_ block: ContentBlock, token: String?, width: CGFloat, height: CGFloat, rawResolved: Bool = false) -> URL? {
    guard let token, !token.isEmpty else { return nil }
    let styles = [
        "streets": "mapbox/streets-v12", "outdoors": "mapbox/outdoors-v12",
        "satellite": "mapbox/satellite-v9", "satellite_streets": "mapbox/satellite-streets-v12",
        "light": "mapbox/light-v11", "dark": "mapbox/dark-v11",
    ]
    let style = resolveMapboxStyle(block, styles)
    let isPlace = (mapCfg(block, "map_mode") as? String) == "place"
    let stops = mapStops(block)
    var overlays: [String] = []

    // Route BEFORE markers, so pins draw on top of the line rather than under it.
    let routeOn = !isPlace && (mapCfg(block, "route_show") as? Bool) != false
    if routeOn {
        let encoded = mapRoutePolyline(block, rawResolved: rawResolved)
            ?? (stops.count >= 2 ? encodePolyline(stops.map { ($0.lat, $0.lng) }) : nil)
        if let e = encoded, !e.isEmpty {
            let w = Int(mapDouble(block, "route_width") ?? 4)
            let c = mapboxHex(mapCfg(block, "route_color") as? String, "6366f1")
            let o = min(max(mapDouble(block, "route_opacity") ?? 1, 0), 1)
            let escaped = percentEncodeStrict(e)
            // The casing is a SECOND, WIDER path emitted BEFORE the route, so the route draws
            // on top of it and what shows is an outline. Mapbox's static API has no
            // stroke-outline primitive; two stacked paths is how every static-map product does
            // this. Opaque on purpose — a translucent outline over satellite imagery is none.
            let casingW = Int(mapDouble(block, "route_casing_width") ?? 2)
            if casingW > 0 {
                let casing = mapboxHex(mapCfg(block, "route_casing_color") as? String, "ffffff")
                overlays.append("path-\(w + casingW * 2)+\(casing)-1(\(escaped))")
            }
            overlays.append("path-\(w)+\(c)-\(formatCoord(o))(\(escaped))")
        }
    }
    let marker = mapboxHex(mapCfg(block, "marker_color") as? String, "6366f1")
    let startMarker = mapboxHex(mapCfg(block, "marker_start_color") as? String,
                                (mapCfg(block, "marker_color") as? String) ?? "6366f1")
    let markerStyle = (mapCfg(block, "marker_style") as? String) ?? "numbered"
    // Mapbox static offers exactly two marker sizes, `pin-s` and `pin-l`. The console's slider
    // is a pixel value because that is what an author thinks in; it lands in whichever of the
    // two is closer. Pretending to honour 41px exactly would be a nicer control and a false one.
    let pinSize = (mapDouble(block, "marker_size") ?? 28) >= 32 ? "pin-l" : "pin-s"
    let customMarker: String? = markerStyle == "custom"
        ? (mapCfg(block, "marker_image_url") as? String).flatMap { $0.isEmpty ? nil : $0 }
        : nil
    for (i, s) in stops.enumerated() {
        let at = "(\(formatCoord(s.lng)),\(formatCoord(s.lat)))"
        if let custom = customMarker {
            // `url-` takes a percent-encoded PNG/JPG URL. Mapbox fetches it itself, so it must
            // be publicly reachable — the console's uploader requires a remote URL for exactly
            // this reason.
            overlays.append("url-\(percentEncodeStrict(custom))\(at)")
            continue
        }
        // `pin-s-<label>` holds ONE character, so past 9 stops the number is dropped rather
        // than rendering a truncated, wrong one. `pin` style never labels.
        let label = (markerStyle == "numbered" && stops.count <= 9) ? "-\(i + 1)" : ""
        overlays.append("\(pinSize)\(label)+\(i == 0 ? startMarker : marker)\(at)")
    }
    let overlayPart = overlays.isEmpty ? "" : overlays.joined(separator: ",") + "/"

    // `auto` fits the overlays. With none there is nothing to fit and Mapbox treats it as an
    // error, so an explicit viewport is required; a single place is always centred on itself.
    let fit = !isPlace && (mapCfg(block, "map_fit_to_stops") as? Bool) != false && !overlays.isEmpty
    let centreLat = isPlace ? (mapDouble(block, "place_lat") ?? 47.6205) : (mapDouble(block, "map_center_lat") ?? 47.6205)
    let centreLng = isPlace ? (mapDouble(block, "place_lng") ?? -122.3493) : (mapDouble(block, "map_center_lng") ?? -122.3493)
    let viewport = fit
        ? "auto"
        : "\(formatCoord(centreLng)),\(formatCoord(centreLat)),\(Int(mapDouble(block, "map_zoom") ?? 12)),0"

    let w = Int(max(1, width.rounded())), h = Int(max(1, height.rounded()))
    // The token is `[A-Za-z0-9._-]` by construction, so it goes through unescaped — the same
    // choice the other two implementations make, and it keeps the URL readable in a log.
    return URL(string: "https://api.mapbox.com/styles/v1/\(style)/static/\(overlayPart)\(viewport)/\(w)x\(h)@2x?access_token=\(token)")
}

/// Hands its content the ink for text nobody coloured: `UnstyledInk` for what is behind it AT ITS PLACE in
/// the tree — the step, or the fill of the container it sits in (a section's zones, a row's colour), which
/// each block hands its content through `GoogleAttributionBlockBackdrop`. Read here, where the text is drawn,
/// not from the renderer's own environment (which is the step's, even for a block inside a container).
/// What is behind this place in the tree, and the appearance — for a view that picks its own ink from them.
struct BackdropReader<Content: View>: View {
    @SwiftUI.Environment(\.googleAttributionBackdrop) private var behind
    @SwiftUI.Environment(\.colorScheme) private var scheme
    @ViewBuilder let content: (GoogleMapsAttribution.Backdrop, Bool) -> Content
    var body: some View { content(behind, scheme == .dark) }
}

/**
 The secondary ink an onboarding step draws when nothing is authored: an input's placeholder, a loading checklist's
 pending row. A light step gets #636874 (5.58:1 on white, 4.51:1 on #E5E7EB); a dark, gradient or image step white at
 0.6 (4.89:1 on #374151). Both clear WCAG AA, where the #9CA3AF and the system placeholder (#3C3C43 at 0.3) they replace
 did not. Same on Android and in the console preview (shared fixture `dto_parsing/unstyled_secondary_ink`).
 */
enum UnstyledSecondaryInk {
    static let lightHex = "#636874"
    static let darkHex = "#FFFFFF"
    static let darkAlpha = 0.6

    static func resolve(onDark: Bool) -> (hex: String, alpha: Double) { onDark ? (darkHex, darkAlpha) : (lightHex, 1) }
    static func color(onDark: Bool) -> Color {
        let r = resolve(onDark: onDark)
        return Color(hex: r.hex).opacity(r.alpha)
    }
}

/// `UnstyledSecondaryInk` for what is behind the reader, as `UnstyledInkReader` reads the primary ink.
struct UnstyledSecondaryReader<Content: View>: View {
    @SwiftUI.Environment(\.googleAttributionBackdrop) private var behind
    @SwiftUI.Environment(\.colorScheme) private var scheme
    @ViewBuilder let content: (Color) -> Content
    var body: some View {
        content(UnstyledSecondaryInk.color(onDark: GoogleMapsAttribution.needsLightInk(on: behind, darkAppearance: scheme == .dark)))
    }
}

struct UnstyledInkReader<Content: View>: View {
    @SwiftUI.Environment(\.googleAttributionBackdrop) private var behind
    @SwiftUI.Environment(\.colorScheme) private var scheme
    @ViewBuilder let content: (Color) -> Content
    var body: some View { content(UnstyledInk.text(behind: behind, darkAppearance: scheme == .dark)) }
}


/// How far a block's slot sits from the top and bottom of the window (see `BlockFullBleed.resolve`).
struct BleedEdgeDistances: Equatable {
    var top: Double
    var bottom: Double
}

extension BlockFullBleed.Insets {
    var edgeInsets: EdgeInsets {
        EdgeInsets(top: CGFloat(top), leading: CGFloat(left), bottom: CGFloat(bottom), trailing: CGFloat(right))
    }
    var negatedEdgeInsets: EdgeInsets {
        EdgeInsets(top: -CGFloat(top), leading: -CGFloat(left), bottom: -CGFloat(bottom), trailing: -CGFloat(right))
    }
}

/// The gap a step's block column leaves above a block: none above the first, none above a `spacer` or a `divider`
/// (the console gives those no top margin, so their own height or `divider_margin_y` is the whole gap), else 12 (the
/// console's `mt-3`). Before, every block had 12 above it, so each spacer and step divider stood 12pt lower than in
/// the console. Twin of Android `StepBlockGap`; shared fixture `dto_parsing/step_block_gap`.
enum StepBlockGap {
    static let standard: CGFloat = 12

    /// `blockSpacing` is the flow's authored zone gap (`settings.block_spacing`). Set (finite, >= 0) it is EVERY gap
    /// after the first block, spacers and dividers included, as the console's flex `gap` draws it. Unset keeps the rule.
    static func above(index: Int, type: String, blockSpacing: Double? = nil) -> CGFloat {
        guard index > 0 else { return 0 }
        if let v = blockSpacing, v.isFinite, v >= 0 { return CGFloat(v) }
        return type == "spacer" || type == "divider" ? 0 : standard
    }
}

/// Whether a block is a child of a row: there its top margin is dropped, as the console's `ROW_CHILD_FLUSH` drops it
/// (`[&>*]:!mt-0`). Only the divider carries its own vertical margin on iOS, so only the divider reads it.
private struct RowChildFlushKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    var rowChildFlush: Bool {
        get { self[RowChildFlushKey.self] }
        set { self[RowChildFlushKey.self] = newValue }
    }
}

/// A divider: a `divider_thickness` rule with `divider_margin_y` (unset 16, as the editor and preview) above and below,
/// and none above as a row's child, where the console draws a list row divider flush under the row before it (a
/// grouped list's rows were ~16pt further apart than on the console and the source, with a blank band under its header).
struct DividerBlockView: View {
    let block: ContentBlock
    @SwiftUI.Environment(\.rowChildFlush) private var rowChildFlush

    var body: some View {
        let margin = CGFloat(block.divider_margin_y ?? 16)
        Rectangle()
            .fill(Color(hex: block.divider_color ?? "#E5E7EB"))
            .frame(height: CGFloat(block.divider_thickness ?? 1))
            .padding(.top, rowChildFlush ? 0 : margin)
            .padding(.bottom, margin)
    }
}

/// Whether a `text` block is laid out at its text's own width (a content-sized child of a horizontal row) instead of
/// the full width it is offered.
private struct RowHugsTextKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    var rowHugsText: Bool {
        get { self[RowHugsTextKey.self] }
        set { self[RowHugsTextKey.self] = newValue }
    }
}

/// A text block's width: the full width offered (its alignment placing the text), or, as a content-sized row child,
/// the text's own width.
struct TextBlockWidth: ViewModifier {
    let alignment: Alignment
    @SwiftUI.Environment(\.rowHugsText) private var hugs

    func body(content: Content) -> some View {
        if hugs {
            content
        } else {
            content.frame(maxWidth: .infinity, alignment: alignment)
        }
    }
}

/// A block's authored turn (`BlockTransform.rotation`). 0 (unset) applies no effect at all, as Android and the console do.
struct BlockRotation: ViewModifier {
    let degrees: Double
    @ViewBuilder func body(content: Content) -> some View {
        if degrees != 0 { content.rotationEffect(.degrees(degrees)) } else { content }
    }
}
