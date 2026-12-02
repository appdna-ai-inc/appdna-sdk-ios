import SwiftUI

/// Paywall header with optional title, subtitle, and background image.
struct HeaderSection: View {
    let data: PaywallSectionData?
    var loc: ((String, String) -> String)? = nil
    /// Per-section style with element overrides.
    var sectionStyle: SectionStyleConfig? = nil
    /**
     The width the floating dismiss control occupies in the top corner, reserved on BOTH
     sides so centred text stays centred.

     The header title is centred across the full width and the dismiss control is an overlay with
     nothing holding space for it, so a title whose first line reaches the edge runs under it. On a
     device, two different generated paywalls both put the ✕ on the word "going". It is a
     generated-content problem meeting a hand-authored default: the prompt asks for an outcome-led
     headline, so a generated title is a full sentence where a hand-authored one is a few words.

     Passed in rather than read here, because this view does not see `config.dismiss` — and the
     caller resolves it with the same arithmetic the control is laid out with.
     */
    var closeInset: CGFloat = 0
    /// The space above the title: 40 as the first body section, 0 below another (`PaywallHeaderInset.topInset`).
    var topInset: CGFloat = 40
    /**
     The background this header is drawn on, so an unauthored title colour is readable on
     it. It used `.primary`: black in light appearance, white in dark, on a paywall that forces no
     colour scheme — so a dark-backgrounded paywall opened on a light-appearance phone drew a black
     title on it, and the words were gone.
     */
    // `@SwiftUI.Environment`, qualified: the SDK exports its own `enum Environment`
    // (Configuration.swift) which shadows the property wrapper and fails to compile as
    // "enum 'Environment' cannot be used as an attribute".
    @SwiftUI.Environment(\.paywallBackgroundHex) private var backgroundHex: String?

    private var titleTextStyle: TextStyleConfig? {
        data?.title_style ?? sectionStyle?.elements?["title"]?.textStyle
    }
    private var subtitleTextStyle: TextStyleConfig? {
        data?.subtitle_style ?? sectionStyle?.elements?["subtitle"]?.textStyle
    }

    /// An element's authored container, by key. Every element that offers a text style
    /// offers a container beside it in the same console panel, so the two are read the same way.
    private func elementStyle(_ key: String) -> ElementStyleConfig? {
        sectionStyle?.elements?[key]?.container
    }

    /// Horizontal alignment for the header graphic: leading | center (default) | trailing.
    private var imageAlignment: Alignment {
        switch data?.imageAlignment {
        case "leading":  return .leading
        case "trailing": return .trailing
        default:         return .center
        }
    }

    private var imageMaxHeight: CGFloat { data?.imageMaxHeight ?? 200 }

    /// `text_wrap: balance` — the title and subtitle wrap balanced; unset keeps the platform's greedy wrap.
    private var balanced: Bool { PaywallHeaderInset.textWrap(data?.textWrap) == "balance" }

    var body: some View {
        VStack(spacing: 8) {
            if let imageUrl = data?.imageUrl, let url = URL(string: imageUrl) {
                BundledAsyncImage(url: url) { image in
                    image
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: imageMaxHeight)
                } placeholder: {
                    Color.clear.frame(height: imageMaxHeight)
                }
                .frame(maxWidth: .infinity, alignment: imageAlignment)
            }

            // The title's authored container style, applied to the whole branch.
            Group { if let title = data?.title {
                if let ts = titleTextStyle {
                    // MERGED over the unstyled branch below: a colour-only style — what the
                    // server's contrast pass writes — keeps the large bold centred title.
                    InlineRichText.text(loc?("section-header.title", title) ?? title)
                        .applyTextStyle(ts, defaults: TextStyleDefaults(
                            font: .title.bold(), size: 28, weight: 700, alignment: "center",
                            color: PaywallTextDefaults.readable(on: backgroundHex)))
                        .balancedWrap(balanced)
                        // A left / right title is a block at that edge, not a centred block of left-aligned lines.
                        .paywallBlockAlignment(ts.alignment)
                } else {
                    InlineRichText.text(loc?("section-header.title", title) ?? title)
                        .font(.title.bold())
                        .foregroundColor(PaywallTextDefaults.readable(on: backgroundHex))
                        .multilineTextAlignment(.center)
                        .balancedWrap(balanced)
                }
            } }
            .applyElementStyle(elementStyle("title"))

            // The subtitle's authored container, applied to the whole branch exactly as
            // the title's is.
            Group { if let subtitle = data?.subtitle {
                if let ts = subtitleTextStyle {
                    InlineRichText.text(loc?("section-header.subtitle", subtitle) ?? subtitle)
                        .applyTextStyle(ts, defaults: TextStyleDefaults(
                            font: .body, size: 17, weight: 400, alignment: "center",
                            color: Color(hex: "#6B7280")))
                        .balancedWrap(balanced)
                        .paywallBlockAlignment(ts.alignment)
                } else {
                    InlineRichText.text(loc?("section-header.subtitle", subtitle) ?? subtitle)
                        .font(.body)
                        // Shared cross-platform default: muted grey that reads on both light and
                        // dark backgrounds (Android uses the same #6B7280). Was white@0.6 which
                        // vanished on light paywalls.
                        .foregroundColor(Color(hex: "#6B7280"))
                        .multilineTextAlignment(.center)
                        .balancedWrap(balanced)
                }
            } }
            .applyElementStyle(elementStyle("subtitle"))
        }
        .padding(.top, topInset)
        // Only the close control's footprint on each side, inside the page's own padding, as Android lays it out. An
        // extra 16pt here narrowed every header by 32pt, so a large title wrapped a line earlier than on Android.
        .padding(.horizontal, closeInset)
    }
}

/// The block edge a text's authored alignment names: left / right put the whole block at that edge (full width, aligned),
/// anything else (centre, unset) leaves the view exactly as it was. Mirrors Android `PaywallHeaderAlignment`.
enum PaywallBlockAlignment {
    static func edge(_ alignment: String?) -> Alignment? {
        switch alignment?.trimmingCharacters(in: .whitespaces).lowercased() {
        case "left", "leading", "start": return .leading
        case "right", "trailing", "end": return .trailing
        default: return nil
        }
    }
}

extension View {
    @ViewBuilder
    func paywallBlockAlignment(_ alignment: String?) -> some View {
        if let edge = PaywallBlockAlignment.edge(alignment) {
            self.frame(maxWidth: .infinity, alignment: edge)
        } else {
            self
        }
    }
}


/// A header title / subtitle wraps BALANCED: the narrowest width that keeps the same number of lines, so a two-line
/// title does not leave one word alone on its second line. Android (`LineBreak.Heading`) and the console
/// (`text-wrap: balance`) same. A single line is left at its own width.
struct BalancedWrap: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let sub = subviews.first else { return .zero }
        guard let w = proposal.width, w.isFinite, w > 0 else { return sub.sizeThatFits(proposal) }
        return CGSize(width: BalancedWrap.width(sub, available: w), height: sub.sizeThatFits(ProposedViewSize(width: w, height: nil)).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let sub = subviews.first else { return }
        sub.place(at: CGPoint(x: bounds.midX, y: bounds.minY), anchor: .top, proposal: ProposedViewSize(width: bounds.width, height: nil))
    }

    /// The narrowest width (to half a point) at which the text is no taller than at the full width.
    static func width(_ sub: LayoutSubview, available w: CGFloat) -> CGFloat {
        let full = sub.sizeThatFits(ProposedViewSize(width: w, height: nil))
        let oneLine = sub.sizeThatFits(ProposedViewSize(width: nil, height: nil))
        if oneLine.width <= w { return full.width }
        var lo = w / 2, hi = w
        while hi - lo > 0.5 {
            let mid = (lo + hi) / 2
            if sub.sizeThatFits(ProposedViewSize(width: mid, height: nil)).height <= full.height + 0.5 { hi = mid } else { lo = mid }
        }
        return hi
    }
}

extension View {
    /// Wrap this text balanced (`BalancedWrap`) when `on`; otherwise leave it as it is.
    @ViewBuilder func balancedWrap(_ on: Bool) -> some View {
        if on { BalancedWrap { self } } else { self }
    }
}
