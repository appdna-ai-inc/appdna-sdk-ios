import SwiftUI

/// What an onboarding image block draws before its picture arrives, the same on iOS, Android and the console
/// (shared fixture `dto_parsing/image_loading_look.fixture.json`):
///  - loading → a subtle SHIMMER at the block's own size: a neutral grey at `basePercent`% with a lighter band
///    (`highlightPercent`%) sweeping across every `periodMs` ms;
///  - loading with Reduce Motion → the same base fill, STATIC;
///  - failed → nothing visible, the block keeping its size so the step does not jump;
///  - loaded → the picture.
/// Before, a loading image was a spinner and a failed one a grey 120-pt box with a photo glyph.
enum ImageLoadingLook {
    static let basePercent = 8
    static let highlightPercent = 16
    static let periodMs = 1200

    /// `phase`: loading | failure | success. Returns shimmer | static | clear | image.
    static func resolve(phase: String, reduceMotion: Bool) -> String {
        switch phase {
        case "loading": return reduceMotion ? "static" : "shimmer"
        case "failure": return "clear"
        default: return "image"
        }
    }

    /// The three numbers every surface shares, as `base|highlight|period`.
    static var tokens: String { "\(basePercent)|\(highlightPercent)|\(periodMs)" }

    static let ink = Color(red: 128.0 / 255, green: 128.0 / 255, blue: 128.0 / 255)
}

/// The loading fill; it fills whatever frame the caller gives it (the image block's own size).
struct ImageLoadingShimmer: View {
    @SwiftUI.Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    /// Tests pin Reduce Motion; nil reads the system setting.
    var reduceMotion: Bool? = nil
    @State private var sweep: CGFloat

    /// `startSweep` 0…1 is where the band starts (tests draw it mid-block; the screen starts it off the left edge).
    private let animated: Bool

    init(reduceMotion: Bool? = nil, startSweep: CGFloat = 0, animated: Bool = true) {
        self.reduceMotion = reduceMotion
        self.animated = animated
        _sweep = State(initialValue: startSweep)
    }

    var body: some View {
        let reduce = reduceMotion ?? systemReduceMotion
        let base = ImageLoadingLook.ink.opacity(Double(ImageLoadingLook.basePercent) / 100)
        let highlight = ImageLoadingLook.ink.opacity(Double(ImageLoadingLook.highlightPercent) / 100)
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                base
                if ImageLoadingLook.resolve(phase: "loading", reduceMotion: reduce) == "shimmer" {
                    // A band one block-width wide, travelling from fully left of the block to fully right of it.
                    LinearGradient(colors: [.clear, highlight, .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: geo.size.width)
                        .offset(x: -geo.size.width + 2 * geo.size.width * sweep)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .accessibilityIdentifier(ImageLoadingLook.resolve(phase: "loading", reduceMotion: reduce) == "shimmer"
                                 ? "image_loading.shimmer" : "image_loading.static")
        .onAppear {
            guard animated, !reduce else { return }
            withAnimation(.linear(duration: Double(ImageLoadingLook.periodMs) / 1000).repeatForever(autoreverses: false)) {
                sweep = 1
            }
        }
    }
}
