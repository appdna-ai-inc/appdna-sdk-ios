import SwiftUI

/// How a paywall (`layout.presentation`) or a modal in-app message (`content.presentation`) is presented over the
/// app: full screen (the default, unchanged), a bottom sheet or a centred card, with its backdrop. Mirrors Android
/// `SurfacePresentation` and the console's `resolvePresentation`; pinned by the shared `surface_presentation`
/// fixture.
public struct SurfacePresentationConfig: Codable, Equatable {
    public let style: String?
    public let height: String?
    public let backdrop: String?
    public let backdrop_color: String?
    public let backdrop_opacity: Double?
    public let corner_radius: Double?
    public let grab_handle: Bool?
    public let drag_to_dismiss: Bool?
    public let tap_backdrop_to_dismiss: Bool?

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        style = c.lenient(String.self, .style)
        height = c.lenient(String.self, .height)
        backdrop = c.lenient(String.self, .backdrop)
        backdrop_color = c.lenient(String.self, .backdrop_color)
        backdrop_opacity = c.lenient(Double.self, .backdrop_opacity)
        corner_radius = c.lenient(Double.self, .corner_radius)
        grab_handle = c.lenient(Bool.self, .grab_handle)
        drag_to_dismiss = c.lenient(Bool.self, .drag_to_dismiss)
        tap_backdrop_to_dismiss = c.lenient(Bool.self, .tap_backdrop_to_dismiss)
    }
}

public struct ResolvedSurfacePresentation: Equatable {
    public enum Style: String { case fullscreen, bottom_sheet, centered_card }
    public enum Height: String { case fit, medium, large }
    public let style: Style
    public let height: Height
    public let blur: Bool
    public let backdropColor: String
    public let backdropOpacity: Double
    public let cornerRadius: Double
    public let grabHandle: Bool
    public let dragToDismiss: Bool
    public let tapBackdropToDismiss: Bool

    /// The fraction of the window a `medium` / `large` sheet or card takes; `fit` takes its content (capped at large).
    public static let mediumFraction: CGFloat = 0.5
    public static let largeFraction: CGFloat = 0.9

    public var isFullscreen: Bool { style == .fullscreen }

    public static func resolve(_ c: SurfacePresentationConfig?, dismissible: Bool) -> ResolvedSurfacePresentation {
        let style = Style(rawValue: c?.style ?? "") ?? .fullscreen
        let height = Height(rawValue: c?.height ?? "") ?? .fit
        let op = c?.backdrop_opacity.flatMap { $0.isFinite ? Swift.min(1, Swift.max(0, $0)) : nil } ?? 0.4
        let r = c?.corner_radius.flatMap { $0.isFinite ? Swift.min(40, Swift.max(0, $0)) : nil } ?? (style == .centered_card ? 16 : 20)
        var hex = "#000000"
        if let raw = c?.backdrop_color?.trimmingCharacters(in: .whitespaces) {
            let h = raw.hasPrefix("#") ? String(raw.dropFirst()) : raw
            if (h.count == 6 || h.count == 8) && h.allSatisfy(\.isHexDigit) { hex = "#" + h.uppercased() }
        }
        return ResolvedSurfacePresentation(
            style: style, height: height, blur: c?.backdrop == "blur",
            backdropColor: hex, backdropOpacity: op,
            cornerRadius: style == .fullscreen ? 0 : r,
            grabHandle: style == .bottom_sheet && (c?.grab_handle ?? true),
            dragToDismiss: style == .bottom_sheet && dismissible && (c?.drag_to_dismiss ?? true),
            tapBackdropToDismiss: style != .fullscreen && dismissible && (c?.tap_backdrop_to_dismiss ?? true))
    }
}

/// Draws `content` presented as a sheet or card over a dim / blurred backdrop. Full screen draws `content` alone.
/// `greedy` content (a paywall, which scrolls) takes the `medium` / `large` height even when `fit` is asked for.
struct PresentedSurface<Content: View>: View {
    let presentation: ResolvedSurfacePresentation
    var greedy: Bool = false
    /// The sheet's fill, drawn under the content and the home indicator (the surface's own background).
    var fill: Color = .clear
    let onDismiss: () -> Void
    @ViewBuilder let content: () -> Content

    /**
     The live drag, as GESTURE state: SwiftUI resets it (with a spring) when the gesture ENDS or is CANCELLED.

     🔴 It was `@State` set in `onChanged` and zeroed only in `onEnded`. A drag the system cancels (an interruption,
     another recogniser taking the touch over) never calls `onEnded`, so the sheet stayed where the finger
     left it: half off the screen, neither closed nor back in place (walked on a simulator, a 300 pt drag from the
     grab handle). The close decision still happens in `onEnded`; only the offset moved.
     */
    @GestureState(resetTransaction: Transaction(animation: .spring())) private var drag: CGFloat = 0
    @State private var shown = false

    var body: some View {
        if presentation.isFullscreen {
            content()
        } else {
            // The home-indicator inset is read OUTSIDE the safe-area escape: a GeometryReader that ignores the bottom
            // safe area reports a bottom inset of 0, which put a sheet's last control under the home indicator.
            GeometryReader { safe in
            let homeInset = safe.safeAreaInsets.bottom
            GeometryReader { geo in
                ZStack(alignment: presentation.style == .bottom_sheet ? .bottom : .center) {
                    backdrop
                        .opacity(shown ? 1 : 0)
                        .onTapGesture { if presentation.tapBackdropToDismiss { onDismiss() } }
                        .accessibilityIdentifier("surface.backdrop")
                        .accessibilityLabel(presentation.tapBackdropToDismiss ? "Close" : "")
                        // A VoiceOver double-tap runs the same close a touch does (a tap gesture alone is not an action).
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { if presentation.tapBackdropToDismiss { onDismiss() } }
                        .accessibilityHidden(!presentation.tapBackdropToDismiss)
                    surface(in: geo.size, bottomInset: presentation.style == .bottom_sheet ? homeInset : 0)
                        .offset(y: presentation.style == .bottom_sheet ? (shown ? Swift.max(0, drag) : geo.size.height) : 0)
                        .scaleEffect(presentation.style == .centered_card ? (shown ? 1 : 0.94) : 1)
                        .opacity(presentation.style == .centered_card ? (shown ? 1 : 0) : 1)
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
            .ignoresSafeArea(.container, edges: presentation.style == .bottom_sheet ? .bottom : [])
            }
            .onAppear { withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { shown = true } }
        }
    }

    /// A swipe down closes the sheet once it travelled 120pt, or was flung far enough to travel 260pt (Android: 120dp of travel).
    static func swipeCloses(translation: CGFloat, predicted: CGFloat) -> Bool { translation > 120 || predicted > 260 }

    @ViewBuilder private var backdrop: some View {
        let colour = Color(hex: presentation.backdropColor).opacity(presentation.backdropOpacity)
        if presentation.blur {
            Rectangle().fill(.ultraThinMaterial).overlay(colour).ignoresSafeArea()
        } else {
            colour.ignoresSafeArea()
        }
    }

    private func maxHeight(_ size: CGSize) -> CGFloat {
        switch presentation.height {
        case .medium: return size.height * ResolvedSurfacePresentation.mediumFraction
        case .large, .fit: return size.height * ResolvedSurfacePresentation.largeFraction
        }
    }

    /// The swipe-down: the live offset follows the finger; past the threshold (or flung) it closes on release.
    private var sheetDrag: some Gesture {
        DragGesture()
            .updating($drag) { v, state, _ in state = v.translation.height }
            .onEnded { v in
                if Self.swipeCloses(translation: v.translation.height, predicted: v.predictedEndTranslation.height) { onDismiss() }
            }
    }

    @ViewBuilder private func surface(in size: CGSize, bottomInset: CGFloat) -> some View {
        let fixed: CGFloat? = (presentation.height != .fit || greedy) ? maxHeight(size) : nil
        let radius = CGFloat(presentation.cornerRadius)
        if presentation.style == .bottom_sheet {
            VStack(spacing: 0) {
                if presentation.grabHandle {
                    Capsule().fill(Color.gray.opacity(0.45)).frame(width: 36, height: 5)
                        .padding(.top, 8).padding(.bottom, 4)
                        .accessibilityIdentifier("surface.grab_handle")
                        .accessibilityHidden(true)
                }
                content().frame(maxWidth: .infinity)
                    // What a message card may fill: the cap less the grab handle (`MessageRoomProposal`).
                    .environment(\.messageRoomHeight, maxHeight(size) - (presentation.grabHandle ? 17 : 0))
            }
            .padding(.bottom, bottomInset)
            .frame(maxWidth: SurfaceColumn.maxWidth)
            // The height is settled BEFORE the fill and the clip: a `fit` sheet is as tall as its content (capped), so
            // its rounded top sits on the content. A `maxHeight`-only frame takes the whole cap and centres the content
            // in it, which drew a fit sheet floating mid-screen with square corners.
            .sheetHeight(fixed: fixed.map { $0 + bottomInset }, cap: maxHeight(size) + bottomInset)
            .background(fill)
            .clipShape(TopRoundedRectangle(radius: radius))
            .gesture(sheetDrag, including: presentation.dragToDismiss ? .all : .subviews)
            // VoiceOver's escape (two-finger Z) closes a sheet a swipe would close: the same rule, the same path.
            .accessibilityAction(.escape) { if presentation.dragToDismiss { onDismiss() } }
            .accessibilityIdentifier("surface.sheet")
        } else {
            content()
                .environment(\.messageRoomHeight, maxHeight(size))
                .frame(maxWidth: SurfaceColumn.maxWidth)
                .frame(height: fixed)
                .frame(maxHeight: maxHeight(size))
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                .padding(.horizontal, 24)
                .accessibilityIdentifier("surface.card")
        }
    }
}

/// A rectangle with only its top corners rounded (a sheet's shape; `UnevenRoundedRectangle` needs iOS 17).
struct TopRoundedRectangle: Shape {
    let radius: CGFloat
    func path(in rect: CGRect) -> Path {
        Path(UIBezierPath(roundedRect: rect, byRoundingCorners: [.topLeft, .topRight],
                          cornerRadii: CGSize(width: radius, height: radius)).cgPath)
    }
}

private extension View {
    /// A fixed height, or the content's own height capped at `cap`.
    @ViewBuilder func sheetHeight(fixed: CGFloat?, cap: CGFloat) -> some View {
        if let fixed {
            // Top-aligned: a medium / large sheet whose content is shorter than the sheet keeps its grab handle and
            // content at the TOP edge. Centred (the default), a short message in a large sheet drew its handle and
            // close button halfway down the sheet (world-class proof, 30 Nov), unlike the console and Android.
            self.frame(height: fixed, alignment: .top)
        } else {
            self.frame(maxHeight: cap).fixedSize(horizontal: false, vertical: true)
        }
    }
}
