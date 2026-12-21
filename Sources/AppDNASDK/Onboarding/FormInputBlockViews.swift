import SwiftUI
import PhotosUI
// MARK: - Form Input Block Views

/// Helper view to render a form field label above the input control.
struct FormFieldLabelView: View {
    let block: ContentBlock
    /// What the block draws on (its own fill, else the step's), and the appearance: the label's ink.
    @SwiftUI.Environment(\.googleAttributionBackdrop) private var backdrop
    @SwiftUI.Environment(\.colorScheme) private var colorScheme

    var body: some View {
        // `label_position: "hidden"` was IGNORED here, so a label the
        // author hid in the console still rendered on device. The console has offered this
        // control for months and it did nothing on either native; the web preview honoured
        // it, so the editor showed one thing and the device another.
        // `inline` / `floating` are not distinct behaviours on ANY surface yet (the preview
        // renders them as `above` too) — deliberately left alone rather than invented
        // differently per platform, which is how the two natives drift apart.
        let position = block.field_style?.label_position ?? "above"
        if position != "hidden",
           let label = block.field_label ?? block.rating_label ?? block.text, !label.isEmpty {
            let required = block.field_required ?? false
            // SPEC — honor authored label_font_size (field_style first, then
            // top-level), default .subheadline (~15pt). Parity with Android
            // FormFieldLabel (field_style?.label_font_size ?: 15sp). Was hardcoded.
            let labelSize = block.field_style?.label_font_size ?? block.label_font_size
            // label_font_family + label_align were missing entirely.
            let family = block.field_style?.label_font_family
            // An AUTHORED `field_style.label_font_weight` is the label's weight (it was read by the toggle label
            // only, so a field label drew medium whatever was authored). Unset keeps medium on the system font
            // ([FormFieldLabelWeight]), as Android and the console preview draw it.
            let authoredWeight: Font.Weight? = formFontWeight(block.field_style?.label_font_weight).map(swiftUIWeight)
            let baseFont: Font = {
                if let f = family, !f.isEmpty {
                    let custom = Font.custom(f, size: CGFloat(labelSize ?? 15))
                    return authoredWeight.map { custom.weight($0) } ?? custom
                }
                let weight = swiftUIWeight(FormFieldLabelWeight.system(block.field_style?.label_font_weight))
                return labelSize.map { Font.system(size: CGFloat($0), weight: weight) } ?? .subheadline.weight(weight)
            }()
            let alignment: HorizontalAlignment = {
                switch block.field_style?.label_align {
                case "center": return .center
                case "right": return .trailing
                default: return .leading
                }
            }()
            let frameAlignment: Alignment = {
                switch block.field_style?.label_align {
                case "center": return .center
                case "right": return .trailing
                default: return .leading
                }
            }()
            // One Text, so the asterisk trails the last word when the label wraps.
            let labelText = Text(label)
                .font(baseFont)
                .foregroundColor(block.field_style?.label_color.map { Color(hex: $0) }
                    ?? UnstyledInk.label(behind: backdrop, darkAppearance: colorScheme == .dark))
            VStack(alignment: alignment, spacing: 0) {
                required ? labelText + Text(" *").font(baseFont).foregroundColor(.red) : labelText
            }
            .frame(maxWidth: .infinity, alignment: frameAlignment)
        }
    }
}

/// Helper function for calling FormFieldLabelView from within views.
@ViewBuilder
func formFieldLabel(_ block: ContentBlock) -> some View {
    FormFieldLabelView(block: block)
}

/// Extract a numeric value from AnyCodable, handling both Int and Double.
/// JSON integers decode as Int via AnyCodable, so `as? Double` silently fails.
func cfgDouble(_ val: AnyCodable?) -> Double? {
    guard let v = val?.value else { return nil }
    if let d = v as? Double { return d }
    if let i = v as? Int { return Double(i) }
    return nil
}

/// Gradient direction helpers for angle-based gradients.
func gradientStart(_ angleDeg: Double) -> UnitPoint {
    let rad = angleDeg * .pi / 180
    return UnitPoint(x: 0.5 - cos(rad) * 0.5, y: 0.5 + sin(rad) * 0.5)
}
func gradientEnd(_ angleDeg: Double) -> UnitPoint {
    let rad = angleDeg * .pi / 180
    return UnitPoint(x: 0.5 + cos(rad) * 0.5, y: 0.5 - sin(rad) * 0.5)
}

/// Read configurable field height — checks element_height first (console sizing),
/// then falls back to field_config.field_height (legacy).
/// Returns nil if neither is set.
func fieldHeight(_ block: ContentBlock) -> CGFloat? {
    // element_height takes priority (set via console height control)
    if let eh = block.element_height {
        if let sv = SizeValue.parse(eh) {
            switch sv {
            case .px(let val): return val
            case .percent(let frac): return SurfaceMetrics.windowBounds.height * frac
            default: break
            }
        }
    }
    // Fallback: field_config.field_height (points)
    return cfgDouble(block.field_config?["field_height"]).map { CGFloat($0) }
}

/// Effective field border width. When the block ALREADY draws a container
/// border (block_style.border_width > 0 — e.g. the login input blocks author a capsule
/// outline via applyBlockStyle), the field must NOT add its own or the two outlines stack
/// into a double border. Parity with Android FormInput*Block.
func fieldBorderWidth(_ block: ContentBlock) -> CGFloat {
    if (block.block_style?.border_width ?? 0) > 0 { return 0 }
    return CGFloat(block.field_style?.border_width ?? 1)
}

/// The input text's size — `field_style.font_size` first, then the two `field_config`
/// spellings the console writes, then 14.
///
/// 🔴 THREE SPELLINGS OF ONE IDEA, and `field_style.font_size` was the one nothing read. The
/// console's "Font Size" slider writes `field_config.font_size` and its "Input Text Size" slider
/// writes `field_config.input_text_size`; both renderers read that pair and ignored the
/// `field_style` key they both DECODE. So a document carrying it — a generator's output, an import,
/// a hand-written flow — rendered at 14 with no sign that an authored value had been dropped. It is
/// the FIRST rung rather than a fourth control, because a fourth control over the same pixel is how
/// the three got here.
func fieldInputFontSize(_ block: ContentBlock) -> CGFloat {
    CGFloat(
        block.field_style?.font_size
            ?? cfgDouble(block.field_config?["input_text_size"])
            ?? cfgDouble(block.field_config?["font_size"])
            ?? 14
    )
}

/// The input text's weight from `field_style.font_weight`. `nil` means "leave the system
/// default", which is not the same as `.regular` for a UIFont.
func fieldInputFontWeight(_ block: ContentBlock) -> UIFont.Weight? {
    formFontWeight(block.field_style?.font_weight)
}

/// A form weight name or number (`semibold`, `600`) as a font weight; nil when unset or unknown.
func formFontWeight(_ raw: String?) -> UIFont.Weight? {
    switch raw?.lowercased() {
    case "thin": return .thin
    case "light": return .light
    case "regular", "normal", "400": return .regular
    case "medium", "500": return .medium
    case "semibold", "600": return .semibold
    case "bold", "700": return .bold
    case "heavy", "800": return .heavy
    case "black", "900": return .black
    default: return nil
    }
}

/// A form field label's weight on the system font: the authored `field_style.label_font_weight` (a name or
/// 400…900), else medium. Android `FormFieldLabelWeight`, the console preview's field label; shared fixture
/// `dto_parsing/form_field_label_weight.fixture.json`.
enum FormFieldLabelWeight {
    static func system(_ raw: String?) -> UIFont.Weight { formFontWeight(raw) ?? .medium }

    /// The weight as 100…900, for the shared fixture.
    static func numeric(_ raw: String?) -> Int {
        switch system(raw) {
        case .ultraLight: return 100
        case .thin: return 200
        case .light: return 300
        case .medium: return 500
        case .semibold: return 600
        case .bold: return 700
        case .heavy: return 800
        case .black: return 900
        default: return 400
        }
    }
}

/// A UIKit weight as SwiftUI's (the nine named weights).
func swiftUIWeight(_ w: UIFont.Weight) -> Font.Weight {
    switch w {
    case .ultraLight: return .ultraLight
    case .thin: return .thin
    case .light: return .light
    case .medium: return .medium
    case .semibold: return .semibold
    case .bold: return .bold
    case .heavy: return .heavy
    case .black: return .black
    default: return .regular
    }
}

/// The font for an input's text, size and weight together.
func fieldInputFont(_ block: ContentBlock) -> UIFont {
    let size = fieldInputFontSize(block)
    if let weight = fieldInputFontWeight(block) {
        return UIFont.systemFont(ofSize: size, weight: weight)
    }
    return UIFont.systemFont(ofSize: size)
}

/// A field's border colour, swapping to `field_style.error_border_color` while it is in
/// error.
///
/// `error_text_color` was already drawn beside it on both platforms; the border was not, so an
/// authored error colour showed on the message and not on the field it belonged to.
func fieldBorderColor(_ block: ContentBlock, hasError: Bool = false) -> Color {
    if hasError, let hex = block.field_style?.error_border_color { return Color(hex: hex) }
    return Color(hex: block.field_style?.border_color ?? "#D1D5DB")
}

/// The border a single-line text input strokes, as a hex: `error_border_color` while the field is in error, else
/// `focused_border_color` while it has the keyboard, else `border_color`, else `#D1D5DB`. Each falls back to the next
/// when unset. Shared with Android (`textInputBorderHex`) and pinned by the `resolve_text_input_border` fixture.
///
/// iOS stroked `border_color` in every state, so the console's Focused Border and Error Border colours did nothing
/// on an `input_text` here while Android drew the focused one.
func textInputBorderHex(_ style: FormFieldBlockStyle?, focused: Bool, hasError: Bool) -> String {
    if hasError, let hex = style?.error_border_color, !hex.isEmpty { return hex }
    if focused, let hex = style?.focused_border_color, !hex.isEmpty { return hex }
    if let hex = style?.border_color, !hex.isEmpty { return hex }
    return "#D1D5DB"
}

/// Generic text-based input (text, number, email, phone, url).
struct FormInputTextBlock: View {
    let block: ContentBlock
    @Binding var inputValues: [String: Any]
    let keyboardType: UIKeyboardType
    /// The field is in error. Nothing on a step sets it yet: remote validation, when it ships, is the first state that
    /// will. The border already draws it, so the error colour has a state to apply to.
    var hasError: Bool = false
    /// What the block draws on and the appearance: the ink of an unstyled field (`UnstyledInk`).
    @SwiftUI.Environment(\.googleAttributionBackdrop) private var inkBackdrop
    @SwiftUI.Environment(\.colorScheme) private var inkScheme

    /// The step's live validation, when the step has one; read only for a block whose author turned it on.
    @SwiftUI.Environment(\.appdnaRemoteValidation) private var remoteValidation
    /// The step's localiser, for the field's validation texts.
    var loc: ((String, String) -> String)? = nil
    /// flows10 — the step's action sink, for a `field_config.trailing_button` whose action is "next".
    var onAction: ((_ action: String, _ actionValue: String?) -> Void)? = nil

    @State private var text: String = ""
    // SPEC — focus tracking so focused_background_color can swap the field fill
    // while editing (parity with Android isFocused). UIKitTextField already
    // drives this binding from textFieldDidBegin/EndEditing.
    @State private var isFocused: Bool = false

    private var validationConfig: RemoteValidationConfig? {
        remoteValidation == nil ? nil : RemoteValidationConfig.of(block, loc: loc)
    }

    var body: some View {
        let fieldId = block.field_id ?? block.id
        let placeholder = block.field_placeholder ?? block.text ?? ""
        let config = validationConfig
        let vstate = config == nil ? nil : remoteValidation?.fields[fieldId]
        // The state applies only to the value it was reached for (a stale state never paints a new value).
        let live = (vstate?.value == text) ? vstate : nil
        let drawsProgress = remoteValidation?.drawsProgress ?? false
        let borderColor = Color(hex: live == nil
            ? textInputBorderHex(block.field_style, focused: isFocused, hasError: hasError)
            : remoteValidationBorderHex(block.field_style, focused: isFocused, phase: live?.phase, drawsProgress: drawsProgress))
        let cornerRadius = CGFloat(block.field_style?.corner_radius ?? 8)
        // Always use UIKitTextField — SwiftUI TextField has focus/dark mode issues.
        let keyboardAppearanceRaw = block.field_config?["keyboard_appearance"]?.value as? String
        // Honor field_config.input_text_size (preferred) /
        // font_size (default 14), mirroring preview precedence. Was no font set +
        // a fixed inner height of 24 that clipped larger fonts.
        let inputFontSize = fieldInputFontSize(block)
        // SPEC — focused_background_color swaps the field fill while editing;
        // falls back to background_color when unset. Parity with Android.
        let baseBg = Color(hex: block.field_style?.background_color ?? "transparent")
        let focusedBg = block.field_style?.focused_background_color.map { Color(hex: $0) } ?? baseBg

        // flows10 — a button inside the field at its trailing edge (InputTrailingButton).
        let trailing = InputTrailingButton.resolve(block.field_config?.mapValues { $0.value })

        VStack(alignment: .leading, spacing: 6) {
            formFieldLabel(block)

            HStack(spacing: 8) {
            UIKitTextField(
                text: $text,
                placeholder: placeholder,
                keyboardType: keyboardType,
                keyboardAppearance: .from(keyboardAppearanceRaw),
                returnKeyType: .done,
                font: fieldInputFont(block),
                textColor: block.field_style?.text_color.map { UIColor(Color(hex: $0)) } ?? UnstyledInk.input(behind: inkBackdrop, darkAppearance: inkScheme == .dark).text,
                tintColor: UnstyledInk.cursor(behind: inkBackdrop, darkAppearance: inkScheme == .dark),
                placeholderColor: block.field_style?.placeholder_color.map { UIColor(Color(hex: $0)) } ?? UnstyledInk.input(behind: inkBackdrop, darkAppearance: inkScheme == .dark).placeholder,
                textAlignment: InputTextAlign.ns(block: block.field_config),
                isFocused: $isFocused,
                accessibilityLabel: FieldAccessibility.name(label: block.field_label, placeholder: placeholder)
            )
            .frame(height: max(24, inputFontSize + 6))
            .frame(maxWidth: .infinity, alignment: .leading)
                // The live-validation mark takes the trailing edge when it shows (Android's trailingIcon slot does the same).
                if let trailing, !(live != nil && config != nil) {
                    InputTrailingButtonView(config: trailing, enabled: InputTrailingButton.enabled(text)) {
                        // "submit" confirms the field and stays; "next" also advances, as the step's CTA does.
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        if trailing.action == "next" { onAction?("next", nil) }
                    }
                }
            }
            .padding(.leading, 12)
            .padding(.vertical, trailing == nil ? 12 : 6)
            .padding(.trailing, trailing == nil ? 12 : 6)
            .frame(minHeight: fieldHeight(block), alignment: .center)
            .background(isFocused ? focusedBg : baseBg)
            .cornerRadius(cornerRadius)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(borderColor, lineWidth: fieldBorderWidth(block))
            )
            .overlay(alignment: .trailing) {
                if let live, config != nil {
                    RemoteValidationIndicator(phase: live.phase, drawsProgress: drawsProgress,
                                              tint: Color(hex: remoteValidationBorderHex(block.field_style, focused: isFocused, phase: live.phase, drawsProgress: drawsProgress)))
                        .padding(.trailing, 12)
                }
            }
            .onChange(of: text) { typed in
                // `field_config.text_transform` (uppercase / lowercase) applies to what is shown and stored.
                let newValue = InputTextTransform.apply(typed, block.field_config?["text_transform"]?.value)
                if newValue != typed { text = newValue; return }
                inputValues[fieldId] = newValue
                if let config { remoteValidation?.coordinator.valueChanged(fieldId, newValue, config: config) }
            }
            .onChange(of: isFocused) { focused in
                // Return or leaving the field checks at once (the `confirm` trigger's moment; skips the rest of a debounce).
                if !focused, config != nil { remoteValidation?.coordinator.confirm(fieldId) }
            }

            if let live, let config, let message = live.message, !(live.showsProgress && !drawsProgress) {
                Text(message)
                    .font(.caption)
                    .foregroundColor(Color(hex: remoteValidationMessageHex(block.field_style, phase: live.phase, blocksWhenUnavailable: config.blocksWhenUnavailable)))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("appdna.validation.\(fieldId)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            if text.isEmpty, let saved = inputValues[fieldId] as? String { text = saved }
            // A restored value is checked again (results are not kept across presentations).
            if let config, !text.isEmpty { remoteValidation?.coordinator.valueChanged(fieldId, text, config: config, immediate: true) }
        }
        .onChange(of: live?.phase) { phase in
            // VoiceOver hears each result once.
            guard let phase, [.valid, .invalid, .unavailable].contains(phase) else { return }
            let spoken = live?.message ?? (phase == .valid ? "Valid" : phase == .invalid ? RemoteValidationConfig.builtInInvalid : nil)
            if let spoken { UIAccessibility.post(notification: .announcement, argument: spoken) }
        }
    }
}

/// The spinner or check mark at the trailing edge of a validated field.
struct RemoteValidationIndicator: View {
    let phase: RemoteValidationCoordinator.Phase
    let drawsProgress: Bool
    let tint: Color

    var body: some View {
        switch phase {
        case .waiting, .checking:
            if drawsProgress {
                ProgressView().controlSize(.small).accessibilityLabel(Text("Checking"))
            }
        case .valid:
            Image(systemName: "checkmark.circle.fill").foregroundColor(tint).accessibilityHidden(true)
        default:
            EmptyView()
        }
    }
}

/// Multi-line text area input.
struct FormInputTextAreaBlock: View {
    let block: ContentBlock
    @Binding var inputValues: [String: Any]
    /// What the block draws on and the appearance: the ink of an unstyled field (`UnstyledInk`).
    @SwiftUI.Environment(\.googleAttributionBackdrop) private var inkBackdrop
    @SwiftUI.Environment(\.colorScheme) private var inkScheme

    @State private var text: String = ""

    var body: some View {
        let fieldId = block.field_id ?? block.id
        let borderColor = Color(hex: block.field_style?.border_color ?? "#D1D5DB")
        let cornerRadius = CGFloat(block.field_style?.corner_radius ?? 8)
        let minLines = (block.field_config?["min_lines"]?.value as? Int) ?? 3
        // Honor field_config.field_height as an additional minimum
        // (the editor shows "Field Height" for textarea too). min_lines stays the floor.
        let minLinesHeight = CGFloat(minLines * 22)
        let textAreaMinHeight = max(minLinesHeight, fieldHeight(block) ?? 0)
        // Honor field_style.text_color + placeholder_color (Android + preview already do).
        let onDark = GoogleMapsAttribution.needsLightInk(on: inkBackdrop, darkAppearance: inkScheme == .dark)
        let textColor = block.field_style?.text_color.map { Color(hex: $0) }
            ?? Color(UnstyledInk.input(behind: inkBackdrop, darkAppearance: inkScheme == .dark).text)
        let placeholderColor = block.field_style?.placeholder_color.map { Color(hex: $0) }
            ?? UnstyledSecondaryInk.color(onDark: onDark)

        VStack(alignment: .leading, spacing: 6) {
            formFieldLabel(block)

            ZStack(alignment: .topLeading) {
                TextEditor(text: $text)
                    .appdnaTextInputName(FieldAccessibility.name(label: block.field_label, placeholder: block.field_placeholder))
                    // The editor's own system-background layer (white / black) would cover the authored fill below.
                    .scrollContentBackground(.hidden)
                    .foregroundColor(textColor)
                    .accentColor(onDark ? .white : nil)
                    // The authored field font applies to a textarea as well, which is
                    // where a larger size is most visible. `Font(UIFont)` keeps one source for the
                    // size/weight ladder rather than a second SwiftUI-side copy of it.
                    .font(Font(fieldInputFont(block)))
                    .frame(minHeight: textAreaMinHeight)
                    .padding(4)
                    .background(Color(hex: block.field_style?.background_color ?? "transparent"))
                    .cornerRadius(cornerRadius)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .strokeBorder(borderColor, lineWidth: fieldBorderWidth(block))
                    )
                    .onChange(of: text) { newValue in
                        inputValues[fieldId] = newValue
                    }
                if text.isEmpty, let ph = block.field_placeholder, !ph.isEmpty {
                    Text(ph)
                        .foregroundColor(placeholderColor)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 12)
                        .allowsHitTesting(false)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { if text.isEmpty, let saved = inputValues[fieldId] as? String { text = saved } }
    }
}

/// Password input with show/hide toggle.
/// The colours an `input_password` block draws with when its `field_style` leaves them unset, picked
/// from what is behind the block (`GoogleMapsAttribution.needsLightInk`). On a light surface: a
/// `#D1D5DB` outline and the system's light-appearance text, placeholder and secondary colours, so the
/// field reads the same in a dark appearance as in a light one. On a dark, gradient or image surface:
/// white, so the field stays visible there. The Kotlin twin is `UnstyledPasswordField` in
/// `ContentBlockRenderer.kt`.
enum UnstyledPasswordField {
    struct Palette: Equatable {
        let border: UIColor
        let text: UIColor
        let placeholder: UIColor
        let icon: UIColor
    }

    static let light = Palette(
        border: UIColor(red: 0xD1 / 255, green: 0xD5 / 255, blue: 0xDB / 255, alpha: 1),
        text: .black,
        // AA on a light step (`UnstyledSecondaryInk`); the system placeholder (#3C3C43 at 0.3) was about 1.7:1 on white.
        placeholder: UIColor(UnstyledSecondaryInk.color(onDark: false)),
        icon: UIColor(red: 0x3C / 255, green: 0x3C / 255, blue: 0x43 / 255, alpha: 0.6)
    )

    static let dark = Palette(
        border: UIColor(white: 1, alpha: 0.3),
        text: .white,
        placeholder: UIColor(UnstyledSecondaryInk.color(onDark: true)),
        icon: UIColor(white: 1, alpha: 0.7)
    )

    static func palette(behind: GoogleMapsAttribution.Backdrop, darkAppearance: Bool) -> Palette {
        GoogleMapsAttribution.needsLightInk(on: behind, darkAppearance: darkAppearance) ? dark : light
    }
}

struct FormInputPasswordBlock: View {
    let block: ContentBlock
    @Binding var inputValues: [String: Any]

    @State private var text: String = ""
    @State private var showPassword: Bool = false
    @SwiftUI.Environment(\.googleAttributionBackdrop) private var backdrop
    @SwiftUI.Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let fieldId = block.field_id ?? block.id
        let placeholder = block.field_placeholder ?? "Password"
        let unstyled = UnstyledPasswordField.palette(behind: backdrop, darkAppearance: colorScheme == .dark)
        let borderColor = block.field_style?.border_color.map { Color(hex: $0) } ?? Color(unstyled.border)
        let cornerRadius = CGFloat(block.field_style?.corner_radius ?? 8)
        let keyboardAppearanceRaw = block.field_config?["keyboard_appearance"]?.value as? String
        // Mirror FormInputTextBlock font sizing onto the password sibling.
        let inputFontSize = fieldInputFontSize(block)

        VStack(alignment: .leading, spacing: 6) {
            formFieldLabel(block)

            HStack {
                UIKitTextField(
                    text: $text,
                    placeholder: placeholder,
                    keyboardAppearance: .from(keyboardAppearanceRaw),
                    isSecure: !showPassword,
                    textContentType: .password,
                    autocorrection: false,
                    autocapitalization: .none,
                    returnKeyType: .done,
                    font: fieldInputFont(block),
                    textColor: block.field_style?.text_color.map { UIColor(Color(hex: $0)) } ?? unstyled.text,
                    placeholderColor: block.field_style?.placeholder_color.map { UIColor(Color(hex: $0)) } ?? unstyled.placeholder,
                    textAlignment: InputTextAlign.ns(block: block.field_config),
                    accessibilityLabel: FieldAccessibility.name(label: block.field_label, placeholder: placeholder)
                )
                .frame(height: max(24, inputFontSize + 6))

                // `show_reveal_toggle: false` draws no eye (`PasswordRevealToggle`).
                if PasswordRevealToggle.resolve(block.field_config?.mapValues { $0.value }) {
                    Button {
                        showPassword.toggle()
                    } label: {
                        // `reveal_icon_color` / `reveal_icon_size` (`PasswordRevealIconLook`); unset size = 22, the console's.
                        let eye = PasswordRevealIconLook.resolve(block.field_config?.mapValues { $0.value })
                        // Lucide's own eye, as the console draws it (`Eye`, 22, stroke 1.75). SF's `eye` is a different
                        // glyph: flatter (1.64 wide-to-tall vs ~1.4) and full-width in its box. SF stays the fallback if the
                        // glyph data is ever missing.
                        let revealSize = CGFloat(eye.size ?? 22)
                        Group {
                            if let nodes = LucideGlyphs.nodes[showPassword ? "eye-off" : "eye"] {
                                LucideGlyphShape(nodes: nodes)
                                    .stroke(style: StrokeStyle(lineWidth: revealSize * 1.75 / 24, lineCap: .round, lineJoin: .round))
                                    .frame(width: revealSize, height: revealSize)
                            } else if let size = eye.size {
                                Image(systemName: showPassword ? "eye.slash" : "eye")
                                    .resizable().scaledToFit().frame(width: CGFloat(size), height: CGFloat(size))
                            } else {
                                Image(systemName: showPassword ? "eye.slash" : "eye")
                            }
                        }
                        .foregroundColor(eye.color.map { Color(hex: $0) } ?? Color(unstyled.icon))
                    }
                    .accessibilityIdentifier("onboarding.password.reveal")
                }
            }
            .padding(12)
            .frame(minHeight: fieldHeight(block))
            .background(Color(hex: block.field_style?.background_color ?? "transparent"))
            .cornerRadius(cornerRadius)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(borderColor, lineWidth: fieldBorderWidth(block))
            )
            .onChange(of: text) { newValue in
                inputValues[fieldId] = newValue
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear { if text.isEmpty, let saved = inputValues[fieldId] as? String { text = saved } }
    }
}

/// Date, Time, or DateTime picker input.
/// The compact date field's sheet: the wheel, its Done button and the sheet's own fill, all in one scheme. The wheel
/// was forced light while the sheet followed the phone, so a phone in Dark drew black rows on a dark sheet.
struct CompactDateSheet: View {
    @Binding var selection: Date
    let components: DatePickerComponents
    let accent: Color
    let locale: Locale
    let timeZone: TimeZone
    let scheme: ColorScheme
    let onDone: () -> Void

    /// The system sheet colour in `scheme` (a sheet is an elevated surface), painted rather than inherited so it cannot
    /// disagree with the wheel's ink.
    static func fill(_ scheme: ColorScheme) -> Color {
        let traits = UITraitCollection(traitsFrom: [UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light),
                                                    UITraitCollection(userInterfaceLevel: .elevated)])
        return Color(UIColor.systemBackground.resolvedColor(with: traits))
    }

    var body: some View {
        let content = VStack(spacing: 16) {
            DatePicker("", selection: $selection, displayedComponents: components)
                .datePickerStyle(.wheel)
                .labelsHidden()
                .tint(accent)
                .environment(\.locale, locale)
                .environment(\.timeZone, timeZone)
            Button("Done", action: onDone)
                .buttonStyle(.borderedProminent)
                .tint(accent)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Self.fill(scheme).ignoresSafeArea())
        .environment(\.colorScheme, scheme)
        if #available(iOS 16.4, *) {
            content.presentationDetents([.medium]).presentationBackground(Self.fill(scheme))
        } else if #available(iOS 16.0, *) {
            content.presentationDetents([.medium])
        } else {
            content
        }
    }
}

struct FormInputDateBlock: View {
    let block: ContentBlock
    @Binding var inputValues: [String: Any]
    let components: DatePickerComponents

    @State private var selectedDate = Date()
    @State private var showCompactPopover = false
    /// What the field is drawn on and the phone's own appearance: the ink of an unstyled field.
    @SwiftUI.Environment(\.googleAttributionBackdrop) private var inkBackdrop
    @SwiftUI.Environment(\.colorScheme) private var inkScheme
    // allow_future/allow_past validation message for the form-input date variant.
    @State private var dateError: String?

    /// What this field stores, the shapes the date wheel stores: `date` is a calendar date; a `time` or
    /// `datetime` is the wall time picked in the app's zone (`AnswerTime.zone`, UTC unless set), with its offset.
    /// Every mode is drawn and picked in that zone, so a date's day and its "today" are the app's.
    private var answerMode: String {
        components == .date ? "date" : components == .hourAndMinute ? "time" : "datetime"
    }
    private var answerZone: TimeZone { DateWheelPickerBlockView.wheelZone(mode: answerMode) }
    private var answerCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = answerZone
        return calendar
    }

    /// The colour scheme of the surface an unstyled picker draws on: its own authored fill when it has one, else
    /// what is behind the block (`DropdownFieldInk`, the rule the dropdown field's ink follows).
    private func pickerSurfaceScheme(variant: String, fieldBgHex: String?, wheelBgHex: String?, calendarBgHex: String?) -> ColorScheme {
        let fill: String? = {
            switch variant {
            case "wheel": return wheelBgHex ?? fieldBgHex
            case "graphical": return calendarBgHex ?? fieldBgHex
            default: return fieldBgHex
            }
        }()
        return DropdownFieldInk.light(fieldBackground: fill, behind: inkBackdrop, darkAppearance: inkScheme == .dark) ? .dark : .light
    }

    var body: some View {
        let fieldId = block.field_id ?? block.id
        // Honor highlight_color first (editor + preview key); fall back to fill_color/active_color.
        let accentColor = Color(hex: block.highlight_color ?? block.field_style?.fill_color ?? block.active_color ?? (AppDNA.brandAccentHex ?? "#6366F1"))
        // Dark theme detection: explicit color_scheme override, else auto-detect
        // from text_color being a light color (onboarding flows with dark
        // backgrounds set white text, and the native date wheel popover must
        // match, otherwise it renders white-on-white and is unreadable).
        let schemeOverride = block.field_config?["color_scheme"]?.value as? String
        let resolvedScheme: ColorScheme? = {
            switch schemeOverride?.lowercased() {
            case "dark": return .dark
            case "light": return .light
            default:
                if let hex = block.field_style?.text_color, Color.isLightHex(hex) { return .dark }
                return nil
            }
        }()

        // Picker variant (UI: "Picker Variant" select on input_date/datetime).
        // Falls back to .compact when unset so existing flows don't change.
        // block.picker_presentation (editor "Presentation" control) takes precedence, matching
        // Android (ContentBlockRenderer.kt:7780-7784) + preview: "field" → tap-to-open compact,
        // "inline" → graphical (only for variants that include a date component; time-only has no
        // graphical style so it falls through to picker_variant).
        // The console's "Picker Variant" decides for an inline field too; it used to be overridden by the
        // calendar whenever the presentation was `inline`, the default (DatePickerStyle.formField).
        let variant: String = DatePickerStyle.formField(
            presentation: block.picker_presentation,
            variant: block.field_config?["picker_variant"]?.value as? String,
            hasDate: components.contains(.date)
        )
        // SPEC — honor time_format ("12h"/"24h") + time_text_size on the time
        // picker. The console writes both to input_time/input_datetime which
        // route here (not to DateWheelPickerBlockView). Locale en_GB forces 24h
        // (HH:mm, no AM/PM); en_US forces 12h (h:mm a). Only applies when a time
        // component is shown; unset time_format keeps the device locale.
        let isTimeComponent = components.contains(.hourAndMinute)
        let timeLocale: Locale? = {
            guard isTimeComponent, let tf = block.time_format?.lowercased() else { return nil }
            return Locale(identifier: tf == "24h" ? "en_GB" : "en_US")
        }()
        // Non-optional so the compact display text never falls back to SwiftUI's
        // ~17pt body when time_text_size is unset. Mirrors Android's 14.sp default
        // (time components honor time_text_size ?? 14; non-time components use 14).
        let displayFont: Font = Font.system(size: CGFloat(isTimeComponent ? (block.time_text_size ?? 14) : 14))
        // Per-variant bg — both controls already exist in the console editor.
        let wheelBgHex = block.field_config?["wheel_bg_color"]?.value as? String
        let calendarBgHex = block.field_config?["calendar_bg_color"]?.value as? String
        // Fall through to the shared field_style.background_color (the
        // "Background" picker every input_* block shares) so the compact pill
        // can finally be styled like every other input field.
        let fieldBgHex = block.field_style?.background_color
        let cornerRadius = CGFloat(block.field_style?.corner_radius ?? 8)
        // Opacity control for the per-variant surface, mirrors wheel_opacity
        // on the standalone date_wheel_picker block.
        let wheelOpacity = CGFloat((cfgDouble(block.field_config?["wheel_opacity"])) ?? 1.0)
        let calendarOpacity = CGFloat((cfgDouble(block.field_config?["calendar_opacity"])) ?? 1.0)

        // Height control for the compact pill (wheel/graphical have intrinsic
        // heights set by the picker itself). Accepts a numeric `input_height`
        // or `height` in field_config, or the semantic `sm | md | lg` shorthand
        // on field_style.height.
        // Through CompactPickerHeight, which the shared fixture drives and Android now
        // calls too. Never re-stated here.
        let numericHeight: Double? = cfgDouble(block.field_config?["input_height"])
            ?? cfgDouble(block.field_config?["height"])
        let compactHeight: CGFloat? = (numericHeight != nil || block.field_style?.height != nil)
            ? CompactPickerHeight.resolve(numeric: numericHeight, token: block.field_style?.height)
            : nil

        // Honor picker_border_color/_width/_corner_radius/_padding
        // + wheel_text_color on ALL date variants (was standalone date_wheel_picker only).
        // Mirrors editor field_config keys + preview OnboardingStepPreview.tsx:2576-2580.
        let pickerCornerRadius = CGFloat((cfgDouble(block.field_config?["picker_corner_radius"])) ?? 12)
        let wheelTextColorHex = block.field_config?["wheel_text_color"]?.value as? String
        let pickerBorderColorHex = block.field_config?["picker_border_color"]?.value as? String
        let pickerBorderWidth = CGFloat((cfgDouble(block.field_config?["picker_border_width"])) ?? (pickerBorderColorHex != nil ? 1 : 0))
        let pickerPadding = CGFloat((cfgDouble(block.field_config?["picker_padding"])) ?? 0)

        VStack(alignment: .leading, spacing: 6) {
            formFieldLabel(block)

            Group {
                switch variant {
                case "wheel":
                    DatePicker("", selection: $selectedDate, displayedComponents: components)
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                        .tint(accentColor)
                        .environment(\.locale, timeLocale ?? Locale.current)
                        .frame(maxWidth: .infinity)
                        // #12 — wheel_text_color tints the spinning labels (.white = identity).
                        .colorMultiply(wheelTextColorHex.map { Color(hex: $0) } ?? .white)
                        .background(Color(hex: wheelBgHex ?? fieldBgHex ?? "transparent").opacity(wheelOpacity))
                        .cornerRadius(cornerRadius)
                case "graphical" where components.contains(.date):
                    // The SDK's own month grid, as the Date Picker draws it: the system calendar's day cells took no
                    // tap inside an onboarding step. Out-of-bounds days are greyed here; the checks below still run.
                    // A date and time adds the time under the grid, as the system calendar drew it: a compact time
                    // field that opens the time wheel.
                    let now = Date()
                    let lo = DateWheelPickerBlockView.parseDate(block.min_date, zone: answerZone, now: now)
                        ?? (block.allow_past == false ? now : answerCalendar.date(byAdding: .year, value: -150, to: now)!)
                    let hi = DateWheelPickerBlockView.parseDate(block.max_date, zone: answerZone, now: now)
                        ?? (block.allow_future == false ? now : answerCalendar.date(byAdding: .year, value: 50, to: now)!)
                    VStack(spacing: 0) {
                        DateRangeCalendarView(
                            selection: Binding(
                                get: { DateRangeSelection(start: DateRangeCalendarView.dayKey(selectedDate, in: answerZone), end: nil) },
                                set: { new in
                                    if let k = new.start, let d = DateRangeCalendarView.moving(selectedDate, toDayKey: k, in: answerZone) { selectedDate = d }
                                }
                            ),
                            bounds: lo...Swift.max(lo, hi), accent: accentColor, rangeFill: .clear,
                            text: wheelTextColorHex.map { Color(hex: $0) } ?? .primary,
                            initialMonth: selectedDate, single: true, zone: answerZone
                        )
                        .padding(8)
                        if components.contains(.hourAndMinute) {
                            DatePicker("", selection: $selectedDate, displayedComponents: .hourAndMinute)
                                .datePickerStyle(.compact)
                                .labelsHidden()
                                .tint(accentColor)
                                .environment(\.locale, timeLocale ?? Locale.current)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                                .padding(.horizontal, 8)
                                .padding(.bottom, 8)
                                .accessibilityIdentifier("date_field.time")
                        }
                    }
                    .background(Color(hex: calendarBgHex ?? fieldBgHex ?? "transparent").opacity(calendarOpacity))
                    .cornerRadius(cornerRadius)
                default: // compact
                    // Fully custom tap-to-open pattern instead of SwiftUI's
                    // `.datePickerStyle(.compact)`. The native compact style
                    // draws its own rounded pill (system tertiary fill) which
                    // layered underneath any chrome we added and made the
                    // outer border's corners look bolder than the straight
                    // edges. A plain Text + icon button sidesteps the pill
                    // entirely so our border is the only rounded shape drawn.
                    // Default border to 1pt when a color is authored but the
                    // width is left unset — prevents the border from vanishing
                    // when the author clicks a color picker without touching
                    // the width slider.
                    let authoredBorderColor = block.field_style?.border_color
                    /*
                     `field_style.error_border_color` while the field IS in error. The error
                     MESSAGE already honoured `error_text_color` here on both platforms; the border
                     did not, so an authored error colour showed on the text and not on the field it
                     belonged to. `dateError` is the one real per-field error state either renderer
                     has — the required-field gate raises a toast rather than marking a field.
                     */
                    let errorBorderColor = dateError != nil ? block.field_style?.error_border_color : nil
                    let borderColorHex = errorBorderColor ?? authoredBorderColor ?? "#D1D5DB"
                    /*
                     An error border must be VISIBLE even when the author set no ordinary border, or
                     the colour they chose for the error state would draw at width 0.
                     */
                    let borderWidth = block.field_style?.border_width
                        .map { CGFloat($0) }
                        ?? ((authoredBorderColor ?? errorBorderColor) != nil ? 1 : 0)
                    let bg = Color(hex: fieldBgHex ?? "transparent")
                    let fgColor: Color = {
                        if let hex = block.field_style?.text_color { return Color(hex: hex) }
                        return resolvedScheme == .dark ? .white : .primary
                    }()
                    let fmt: DateFormatter = {
                        let f = DateFormatter()
                        if components == .date { f.dateStyle = .medium; f.timeStyle = .none }
                        else if components == .hourAndMinute { f.dateStyle = .none; f.timeStyle = .short }
                        else { f.dateStyle = .medium; f.timeStyle = .short }
                        f.timeZone = answerZone
                        // Force 12h/24h display per time_format when a time is shown.
                        if let loc = timeLocale { f.locale = loc }
                        return f
                    }()
                    let chevron = components == .hourAndMinute ? "clock" : "calendar"

                    Button {
                        showCompactPopover.toggle()
                    } label: {
                        HStack(spacing: 8) {
                            Text(fmt.string(from: selectedDate))
                                .font(displayFont)
                                .foregroundColor(fgColor)
                            Spacer()
                            Image(systemName: chevron)
                                .foregroundColor(accentColor)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, minHeight: compactHeight ?? fieldHeight(block), alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    // Single-path background — fill + stroke on the SAME
                    // RoundedRectangle so the corner antialiasing is identical
                    // to the straight edges.
                    .background(
                        ZStack {
                            RoundedRectangle(cornerRadius: cornerRadius).fill(bg)
                            RoundedRectangle(cornerRadius: cornerRadius)
                                .strokeBorder(Color(hex: borderColorHex), lineWidth: borderWidth)
                        }
                    )
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
                    .sheet(isPresented: $showCompactPopover) {
                        // The sheet draws on its own surface, not the step: an authored scheme, else the phone's.
                        CompactDateSheet(selection: $selectedDate, components: components, accent: accentColor,
                                         locale: timeLocale ?? Locale.current, timeZone: answerZone,
                                         scheme: resolvedScheme ?? inkScheme,
                                         onDone: { showCompactPopover = false })
                    }
                }
            }
            // #11 — opt-in picker border + padding around the whole picker (any variant).
            .padding(pickerPadding)
            .overlay(
                RoundedRectangle(cornerRadius: pickerCornerRadius)
                    .strokeBorder(Color(hex: pickerBorderColorHex ?? "#00000000"), lineWidth: pickerBorderWidth)
            )
            // An unstyled picker takes its scheme from what is behind it: `.light` here drew a black value on a
            // dark step on a phone in Light.
            .environment(\.colorScheme, resolvedScheme ?? pickerSurfaceScheme(variant: variant, fieldBgHex: fieldBgHex, wheelBgHex: wheelBgHex, calendarBgHex: calendarBgHex))
            // Every mode is picked in the app's zone: a date's day too, so its today is the app's.
            .environment(\.timeZone, answerZone)
            .onChange(of: selectedDate) { newValue in
                // Enforce allow_future / allow_past on the form-input date variant,
                // matching Android's FormInputDateBlock and iOS's own DateWheelPickerBlockView. Before
                // this, input_date silently accepted any date. An out-of-range pick is NOT committed
                // (so the required gate still blocks the step) and surfaces the inline message.
                let now = Date()
                // A date is compared as a day of the app's calendar: today is allowed either way, whatever the time
                // of day the picker's Date carries. A time or date-and-time is compared as the moment it names.
                let pastToday: Bool, beforeToday: Bool
                if answerMode == "date" {
                    let picked = DateRangeCalendarView.dayKey(newValue, in: answerZone), today = DateRangeCalendarView.dayKey(now, in: answerZone)
                    pastToday = picked > today; beforeToday = picked < today
                } else {
                    pastToday = newValue > now; beforeToday = newValue < now
                }
                if block.allow_future == false && pastToday {
                    dateError = block.date_validation_message ?? "Future dates are not allowed"
                    inputValues[fieldId] = nil
                    return
                }
                if block.allow_past == false && beforeToday {
                    dateError = block.date_validation_message ?? "Past dates are not allowed"
                    inputValues[fieldId] = nil
                    return
                }
                // Device QA — also enforce block.min_date / block.max_date on the form-input date
                // variant (the editor's Min/Max Date controls). Previously only the standalone
                // date_wheel_picker honored these; input_date/time/datetime silently dropped them.
                // Parsed with the same helper the standalone picker uses (relative + ISO forms).
                if let minD = DateWheelPickerBlockView.parseDate(block.min_date, zone: answerZone), newValue < minD {
                    dateError = block.date_validation_message ?? "Date is before the earliest allowed date"
                    inputValues[fieldId] = nil
                    return
                }
                if let maxD = DateWheelPickerBlockView.parseDate(block.max_date, zone: answerZone), newValue > maxD {
                    dateError = block.date_validation_message ?? "Date is after the latest allowed date"
                    inputValues[fieldId] = nil
                    return
                }
                dateError = nil
                inputValues[fieldId] = DateWheelAnswer.string(for: newValue, mode: answerMode, calendar: answerCalendar)
            }
            if let dateError {
                Text(dateError)
                    .font(.caption)
                    // Honor field_style.error_text_color (parity with Android, which uses
                    // error_text_color ?? colorScheme.error) — was hardcoded system red.
                    .foregroundColor(block.field_style?.error_text_color.map { Color(hex: $0) } ?? .red)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The compact field opens UIKit's wheel in a sheet; warm it so the first drag does not stall.
        .onAppear {
            DatePickerPrewarmer.prewarmOnce()
            // The saved answer, shown again on return, in any shape this SDK has stored.
            if let saved = inputValues[block.field_id ?? block.id] as? String,
               let date = answerMode == "date" ? DateWheelAnswer.day(from: saved, calendar: answerCalendar, phone: Calendar.current)
                                               : DateWheelAnswer.date(from: saved, calendar: answerCalendar) {
                selectedDate = date
            }
        }
    }
}

/// Dropdown select input with display_style support (dropdown, stacked, grid).
struct FormInputSelectBlock: View {
    let block: ContentBlock
    @Binding var inputValues: [String: Any]
    /// Advances the step. Set by the step's block renderer; a form field's Select has none.
    var onAdvance: (() -> Void)? = nil
    /// The pending advance after a pick. Leaving the view (Back, a host advance) cancels it.
    @State private var advanceTimer = StepAutoAdvanceTimer()
    /// The question asked before an advance (`field_config.advance_confirm`), while it is showing.
    @State private var pendingConfirmation: SelectAdvanceOnPick.Confirmation? = nil

    @State private var selectedValue: String = ""
    // An ordered [String] (append-on-select, acting as an ordered set) so the
    // written array preserves SELECTION order, matching Android's LinkedHashSet. A Swift Set is
    // hash-ordered and non-deterministic across runs, so `Array(Set)` produced arbitrary ordering.
    @State private var selectedValues: [String] = []
    /// The active category chip. Empty means "first chip".
    @State private var activeCategory: String = ""
    /// The option whose bottom sheet is presented, if any.
    @State private var sheetOption: InputOption? = nil
    // Options fetched for this block's Option Set. Empty until a refresh lands,
    // which is why the ladder falls back to `field_options` rather than waiting on it.
    @State private var dynamicOptions: [InputOption] = []
    // The search box. `searchResults` is nil when no search is active, which is a
    // different state from "searched and found nothing" and must render differently.
    @State private var searchText: String = ""
    @State private var searchResults: [InputOption]? = nil
    @State private var isSearching: Bool = false
    @State private var searchTask: Task<Void, Never>? = nil
    // paging. `nextCursor` nil means "no more, or not started"; `isPaging` stops a
    // burst of onAppear callbacks from firing several identical requests for the same page.
    @State private var nextCursor: String? = nil
    @State private var isPaging: Bool = false
    /// The in-memory query for an AUTHORED / repeat list. Stored as the query, not
    /// as results, so the filter re-runs whenever the resolved `field_options` change (host data
    /// landing mid-search), not only on a keystroke.
    @State private var localQuery: String = ""
    /// This block came out of the raw host-data pass (markers honoured, sheets not re-scanned).
    @SwiftUI.Environment(\.appdnaRawResolved) private var rawResolved: Bool
    /// What is behind the options here, for the ink of option labels nobody coloured.
    @SwiftUI.Environment(\.googleAttributionBackdrop) private var optionInkBackdrop
    @SwiftUI.Environment(\.colorScheme) private var optionInkScheme

    /// An option label nobody coloured: from the option's own fill when it has one, else from what is behind the field.
    private func unstyledOptionInk(fill: String?) -> Color {
        UnstyledInk.onFill(fill) ?? UnstyledInk.text(behind: optionInkBackdrop, darkAppearance: optionInkScheme == .dark)
    }

    /// `empty_state` (text in place of the options) on a raw-pass block.
    private var emptyStateText: String? {
        guard let es = OnboardingStepPipeline.emptyState(block, rawResolved: rawResolved), es.mode == "text" else { return nil }
        return es.text
    }

    /// Whether the author asked for a search box.
    private var showsSearch: Bool {
        (block.field_config?["options_search"]?.value as? Bool) == true
    }

    /// The set this Select is bound to, or nil for an authored list.
    private var optionSetId: String? { Self.optionSetId(of: block) }

    /// The Option Set a Select would load (and query) — nil/empty when host `fieldOptions` stripped
    /// it. Static so the fixture runner reads the same field the view's `.task` keys on.
    static func optionSetId(of block: ContentBlock) -> String? {
        block.field_config?["option_set_id"]?.value as? String
    }

    /// The version the flow config was published with. The store treats a cached entry at or
    /// above this as current, which is what makes an author's edit land on next launch rather
    /// than only after some cache TTL expires.
    private var optionSetVersion: Int? {
        if let v = block.field_config?["option_set_version"]?.value as? Int { return v }
        if let d = block.field_config?["option_set_version"]?.value as? Double { return Int(d) }
        return nil
    }

    private var isMultiSelect: Bool {
        block.multi_select == true ||
        (block.field_config?["multi_select"]?.value as? Bool) == true
    }

    /// Read display_style from field_config; defaults to "dropdown".
    private var displayStyle: String {
        (block.field_config?["display_style"]?.value as? String) ?? "dropdown"
    }

    /// The GLOBAL selected-border colour. It existed per-option only, so
    /// matching the selected border across N options meant editing N options by hand. A
    /// per-option `selected_border_color` still wins; this is the shared fallback.
    private var globalSelectedBorderHex: String? {
        block.field_config?["selected_border_color"]?.value as? String
    }

    // Sweep — the remaining per-option styling fields that had no global. Same defect
    // shape as Selected Border: consistency meant editing every option by hand. Per-option wins.
    private var globalTextAlignment: String? { block.field_config?["text_alignment"]?.value as? String }
    private var globalTitleWeight: String? { block.field_config?["title_font_weight"]?.value as? String }
    private var globalImageShape: String? { block.field_config?["image_shape"]?.value as? String }
    private var globalOverlayHex: String? { block.field_config?["image_overlay_color"]?.value as? String }
    private var globalSelectedOverlayHex: String? { block.field_config?["selected_image_overlay_color"]?.value as? String }
    private var globalOverlayOpacity: Double? {
        (block.field_config?["image_overlay_opacity"]?.value as? Double)
            ?? (block.field_config?["image_overlay_opacity"]?.value as? Int).map(Double.init)
    }

    // MARK: - category chips

    /// A scrollable row of chips above the options; the active chip filters what shows.
    /// Authored as `field_config.categories` = [{ id, label, icon? }].
    private var categories: [(id: String, label: String, icon: String?)] {
        guard let raw = block.field_config?["categories"]?.value as? [Any] else { return [] }
        return raw.compactMap { entry in
            guard let m = entry as? [String: Any],
                  let id = m["id"] as? String,
                  let label = m["label"] as? String else { return nil }
            return (id: id, label: label, icon: m["icon"] as? String)
        }
    }

    private var showCategoryHeader: Bool {
        (block.field_config?["category_header"]?.value as? Bool) ?? true
    }

    private var resolvedActiveCategory: String {
        activeCategory.isEmpty ? (categories.first?.id ?? "") : activeCategory
    }

    /// Options in section order: uncategorised first, then each category's options in the
    /// authored category order.
    ///
    /// The chips are scroll-spy NAVIGATION, not a filter — every category renders as its own
    /// titled section in one scrolling list. (An earlier build filtered to the active chip;
    /// that was a misread of a screenshot showing only the first section.)
    private func optionsForActiveCategory(_ options: [InputOption]) -> [InputOption] {
        guard !categories.isEmpty else { return options }
        let uncategorised = options.filter { $0.category == nil }
        let grouped = categories.flatMap { cat in options.filter { $0.category == cat.id } }
        return uncategorised + grouped
    }

    /// The category whose section STARTS at this index, or nil when the option continues the
    /// previous section.
    private func sectionStart(_ options: [InputOption], _ i: Int) -> (id: String, label: String, icon: String?)? {
        guard !categories.isEmpty, let cat = options[i].category else { return nil }
        if i > 0, options[i - 1].category == cat { return nil }
        return categories.first { $0.id == cat }
    }

    @ViewBuilder
    private var categoryChipRow: some View {
        if !categories.isEmpty {
            let active = resolvedActiveCategory
            let accent = Color(hex: AppDNA.brandAccentHex ?? "#6366F1")
            VStack(alignment: .leading, spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(categories, id: \.id) { cat in
                            Button(action: { activeCategory = cat.id }) {
                                Text(cat.icon.map { "\($0) " + cat.label } ?? cat.label)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(cat.id == active ? accent : .secondary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(
                                        Capsule().fill(cat.id == active ? accent.opacity(0.2) : Color.gray.opacity(0.15))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    /// Progress is shown INSIDE the search field and nowhere else.
    ///
    /// A spinner over the list would say "this screen is loading", which is false: the list is
    /// right there and still usable while a search is in flight. The rule the whole feature is
    /// built around is that it never looks like it is fetching.
    @ViewBuilder
    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13))
                .foregroundColor(.secondary)
            TextField("Search", text: $searchText)
                .font(.system(size: 15))
                .autocorrectionDisabled()
                .onChange(of: searchText) { newValue in
                    runSearch(newValue)
                }
            if isSearching {
                ProgressView().scaleEffect(0.7)
            } else if !searchText.isEmpty {
                Button {
                    searchText = ""
                    searchResults = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.secondary.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    /// Fetch the next page when the user reaches the end of the list.
    ///
    /// Triggered by the LAST rendered option appearing rather than by a scroll offset: offsets
    /// differ per display style (a grid, a stacked list and a dropdown all scroll differently) and
    /// would need separate maths for each, while "the last row became visible" means the same
    /// thing everywhere. Search results are never paged from here — the server already returned
    /// the matches for that query, and appending page 2 of the UNFILTERED list under them would
    /// silently mix the two.
    private func pageInIfNeeded(after option: InputOption) {
        guard searchResults == nil,
              let setId = optionSetId, !setId.isEmpty,
              let cursor = nextCursor, !isPaging,
              option.resolvedValue == allSourcedOptions.last?.resolvedValue
        else { return }

        isPaging = true
        Task {
            let page = await OptionSetStore.shared.nextPage(
                setId: setId, cursor: cursor, client: AppDNA.optionSetClient
            )
            await MainActor.run {
                isPaging = false
                guard let page else { return }
                // Read the merged list back from the store rather than appending here: the store
                // de-duplicates by value, and a reorder between two fetches can legitimately return
                // an item already held.
                nextCursor = page.next_cursor
            }
            let merged = await OptionSetStore.shared.cachedItems(for: setId)
            await MainActor.run { if !merged.isEmpty { dynamicOptions = merged } }
        }
    }

    /// Every option currently in play, by the same ladder the body uses. The multi-select branch
    /// needs the full objects to record, and it only holds values.
    private var allSourcedOptions: [InputOption] {
        if let results = searchResults { return results }
        guard let setId = optionSetId, !setId.isEmpty else {
            return filterOptionsLocally(block.field_options ?? [], query: localQuery)
        }
        return dynamicOptions.isEmpty ? (block.field_options ?? []) : dynamicOptions
    }

    /// Debounced remote search.
    ///
    /// Each keystroke cancels the previous task, so a fast typist issues one request rather than
    /// one per character — the endpoint has its own rate-limit bucket precisely because a search
    /// box is the chattiest thing pointed at it.
    private func runSearch(_ query: String) {
        searchTask?.cancel()

        let trimmed = query.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            // Clearing the box restores the full list rather than showing "no results" — an empty
            // query is not a filter.
            searchResults = nil
            localQuery = ""
            isSearching = false
            return
        }

        guard let setId = optionSetId, !setId.isEmpty else {
            // A locally-authored list is searched in memory. No network, no spinner, and it works
            // with no Option Set at all. The QUERY is kept, and the filter runs at read
            // time over the current resolved options (see `localQuery`).
            searchResults = nil
            localQuery = trimmed
            return
        }

        searchTask = Task {
            try? await Task.sleep(nanoseconds: 250_000_000) // debounce
            if Task.isCancelled { return }
            await MainActor.run { isSearching = true }
            let results = await OptionSetStore.shared.search(
                setId: setId, query: trimmed, client: AppDNA.optionSetClient
            )
            if Task.isCancelled { return }
            await MainActor.run {
                isSearching = false
                // nil means the search could NOT be performed. Leaving the previous list up is
                // right: replacing it with an empty one would tell the user their query matched
                // nothing, which is a different and wrong statement.
                if let results { searchResults = results }
            }
        }
    }
    var body: some View {
        let fieldId = block.field_id ?? block.id
        // A Select can source its options from an Option Set instead of the
        // authored list. The ladder is cache → embedded page → authored, resolved synchronously
        // so the FIRST frame has something real: making this await would put the network on the
        // render path, which is exactly the "looks like it is fetching" the spec forbids.
        // `field_options` doubles as the embedded page — the same array an SDK predating this
        // spec renders — so an old build degrades to a short list rather than an empty Select.
        let sourced: [InputOption] = {
            // An active search REPLACES the list, including an empty result — that is the honest
            // answer to "nothing matched", and falling back to the full list here would silently
            // ignore what the user typed.
            if let results = searchResults { return results }
            guard let setId = optionSetId, !setId.isEmpty else {
                return filterOptionsLocally(block.field_options ?? [], query: localQuery)
            }
            return dynamicOptions.isEmpty ? (block.field_options ?? []) : dynamicOptions
        }()
        // The active chip filters what the Select shows.
        let options = optionsForActiveCategory(sourced)

        VStack(alignment: .leading, spacing: 6) {
            formFieldLabel(block)
            categoryChipRow

            if let emptyText = emptyStateText {
                // A host-data-scoped Select with nothing to pick shows its empty text.
                Text(emptyText)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 8)
            } else {
            switch displayStyle {
            case "stacked":
                stackedSelectView(options: options, fieldId: fieldId)
            case "grid":
                gridSelectView(options: options, fieldId: fieldId)
            case "image_tiles":
                imageTilesSelectView(options: options, fieldId: fieldId)
            case "bubble":
                bubbleSelectView(options: options, fieldId: fieldId)
            // The category row: the same pills in ONE horizontally scrolling line.
            case "bubble_scroll":
                bubbleSelectView(options: options, fieldId: fieldId, scrolls: true)
            case "list":
                listSelectView(options: options, fieldId: fieldId)
            // one choice on a spinning wheel of the option labels (`SelectWheelLook`).
            case "wheel":
                wheelSelectView(options: options, fieldId: fieldId)
            default: // "dropdown"
                dropdownSelectView(options: options, fieldId: fieldId)
            }
            }
            // Right or wrong, once the user has answered (`field_config.correct_values`).
            if let feedback = SelectAnswerFeedback.message(
                block: block,
                selection: SelectOptionTap.isMultiSelect(block) ? selectedValues : [selectedValue]
            ) {
                Text(feedback.text)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(Color(hex: feedback.colorHex))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4)
                    .accessibilityIdentifier("select-answer-feedback")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // An option that owns sheet_blocks opens them in a bottom
        // sheet when picked. The blocks render through the ordinary renderer, which is what
        // lets one engine serve both the chooser and the detail screens.
        .sheet(item: $sheetOption) { opt in
            OptionBottomSheetView(option: opt, onDismiss: { sheetOption = nil }, rawResolved: rawResolved, blockId: block.id)
        }
        // "Are you sure?" before the advance. Cancel stays on the screen with the pick kept, so the user can pick again.
        .alert(
            pendingConfirmation?.text ?? "",
            isPresented: Binding(get: { pendingConfirmation != nil }, set: { if !$0 { pendingConfirmation = nil } })
        ) {
            Button(pendingConfirmation?.no ?? "No", role: .cancel) { pendingConfirmation = nil }
            Button(pendingConfirmation?.yes ?? "Yes") {
                pendingConfirmation = nil
                onAdvance?()
            }
        }
        .onAppear {
            let fieldId = block.field_id ?? block.id
            if selectedValue.isEmpty, let saved = inputValues[fieldId] as? String {
                selectedValue = saved
            }
            if selectedValues.isEmpty, let saved = inputValues[fieldId] as? [String] {
                selectedValues = saved
            }
            /*
             * A CATEGORY ROW OPENS ON ITS FIRST CATEGORY.
             *
             * `bubble_scroll` exists to filter the blocks beneath it, so a row with nothing chosen
             * filters all of them away: the step opens EMPTY, and the author has authored a screen
             * whose first frame shows a row of pills over nothing. Measured on the device walk —
             * the row drew, all eight bubbles were there, and the three conditioned selects were
             * correctly absent, which is right and useless.
             *
             * Only this presentation, and only single-select: every other Select still opens
             * unanswered, which is what a question wants. The rule is `SegmentedDefault`, the one
             * the Segmented control has always used — a first option is written only when nothing
             * is answered, so a restored answer and a host-patched value of another type both
             * stand.
             */
            /*
             * An author's default answer (`field_config.default_value`) is preselected AND written, as a tap writes it,
             * so a required question with a default can be continued at once and the answer leaves with the step like a
             * picked one. Without a default only the bubble_scroll row above keeps its first-option rule.
             */
            guard selectedValue.isEmpty, selectedValues.isEmpty else { return }
            let authored = block.field_options ?? []
            let written = SelectDefault.initial(
                current: inputValues[fieldId],
                optionValues: authored.map(\.resolvedValue),
                defaultValue: block.field_config?["default_value"]?.value,
                multi: isMultiSelect,
                maxSelections: cfgDouble(block.field_config?["max_selections"]).map { Int($0) },
                // a wheel with no placeholder row always has an option in its band, so that option is the answer
                // from the first frame, required or not (`SelectWheelLook.writesFirstRow`).
                required: block.field_required == true && !SelectWheelLook.writesFirstRow(block),
                firstOptionRule: (displayStyle == "bubble_scroll" && !isMultiSelect) || SelectWheelLook.writesFirstRow(block)
            )
            if let single = written as? String {
                selectedValue = single
                inputValues[fieldId] = single
                if let option = authored.first(where: { $0.resolvedValue == single }) { SelectedOptionStore.shared.record(fieldId: fieldId, option: option) }
            } else if let many = written as? [String] {
                selectedValues = many
                inputValues[fieldId] = many
                SelectedOptionStore.shared.record(fieldId: fieldId, options: many.compactMap { v in authored.first { $0.resolvedValue == v } })
            }
        }
        // The stored value changed from outside the view (a pruned selection, a host's
        // `inputValuePatches`, a restore): the view draws what the field now holds, so its selected state
        // and `inputValues` never disagree. A value of a type this Select cannot show (a host-patched `2`)
        // draws nothing selected and is left as stored: no Select presentation writes on a change of
        // `selectedValue` (the dropdown writes only through `pickFromDropdown`), so "" is not written back.
        .onChange(of: selectionSignature(inputValues[fieldId])) { _ in
            let v = inputValues[fieldId]
            selectedValues = SelectionResync.multiAfterExternalChange(v, drawn: selectedValues)
            selectedValue = SelectionResync.singleAfterExternalChange(v)
        }
        // Refresh the set AFTER the first frame has drawn. `.task` runs once the
        // view is on screen, so the list the user sees is whatever the ladder already had; when a
        // fresher one arrives it swaps in. Nothing here blocks a render, which is the difference
        // between a list that is occasionally a moment stale and one that visibly loads.
        .task(id: optionSetId) {
            guard let setId = optionSetId, !setId.isEmpty else { return }
            // Load any persisted copy FIRST, so a cold launch has a real cache rung rather than
            // falling to the embedded page and re-downloading on every app start.
            await OptionSetStore.shared.hydrate(setId: setId)
            let hydrated = await OptionSetStore.shared.cachedItems(for: setId)
            if !hydrated.isEmpty { dynamicOptions = hydrated }

            let fresh = await OptionSetStore.shared.refresh(
                setId: setId,
                client: AppDNA.optionSetClient,
                expectedVersion: optionSetVersion
            )
            // A failed refresh returns empty, and empty must NOT clear a working list — the
            // fallback ladder stays standing rather than being replaced by nothing.
            if !fresh.isEmpty { dynamicOptions = fresh }
            nextCursor = await OptionSetStore.shared.cursor(for: setId)
        }
    }

    // MARK: - List / separators

    @ViewBuilder
    private func listSelectView(options: [InputOption], fieldId: String) -> some View {
        let cfg = block.field_config
        let accentHex = block.field_style?.fill_color ?? block.field_style?.focused_border_color ?? block.active_color ?? (AppDNA.brandAccentHex ?? "#6366F1")
        let fillCol = Color(hex: accentHex)
        let separatorCol = (cfg?["separator_color"]?.value as? String).map { Color(hex: $0) } ?? Color(hex: "#D1D5DB")
        // separator_thickness (console Slider 0–4, default 1) drives the
        // divider height; thickness was previously hardcoded to 1pt.
        let separatorThickness = CGFloat((cfgDouble(cfg?["separator_thickness"])) ?? 1)
        let authoredTextCol: Color? = (cfg?["text_color"]?.value as? String).map { Color(hex: $0) } ?? block.field_style?.text_color.map { Color(hex: $0) }
        let textCol: Color = authoredTextCol ?? unstyledOptionInk(fill: nil)
        let selectedTextCol: Color = (cfg?["selected_text_color"]?.value as? String).map { Color(hex: $0) } ?? textCol
        let selectedBgCol = (cfg?["selected_bg_color"]?.value as? String).map { Color(hex: $0) } ?? fillCol.opacity(0.15)
        VStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.offset) { idx, option in
                let isSelected = isMultiSelect ? selectedValues.contains(option.resolvedValue) : selectedValue == option.resolvedValue
                let _ = pageInIfNeeded(after: option)
                // Parity with Android (ContentBlockRenderer list 8781/8795-8797) + preview:
                // honor per-option title/subtitle font size, and per-option title_color for the
                // unselected state (selected still uses the block-level selectedTextCol).
                let optTitleSize = CGFloat(option.title_font_size ?? 16)
                let optSubtitleSize = CGFloat(option.subtitle_font_size ?? 13)
                let rowInk = authoredTextCol ?? unstyledOptionInk(fill: option.bg_color)
                let optTitleCol = isSelected
                    ? (option.selected_text_color.map { Color(hex: $0) } ?? selectedTextCol)
                    : (option.title_color.map { Color(hex: $0) } ?? rowInk)
                let optSubtitleCol = isSelected
                    ? (option.selected_text_color.map { Color(hex: $0) } ?? selectedTextCol)
                    : (option.title_color.map { Color(hex: $0) } ?? rowInk)
                let optRowBg = isSelected
                    ? (option.selected_bg_color.map { Color(hex: $0) } ?? selectedBgCol)
                    : (option.bg_color.map { Color(hex: $0) } ?? Color.clear)
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(option.label ?? "").font(.system(size: optTitleSize)).foregroundColor(optTitleCol)
                        if let sub = option.subtitle, !sub.isEmpty {
                            Text(sub).font(.system(size: optSubtitleSize)).foregroundColor(optSubtitleCol)
                        }
                    }
                    Spacer()
                    if isSelected {
                        Text("✓").font(.system(size: 18, weight: .bold)).foregroundColor(fillCol)
                    }
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity)
                .background(optRowBg)
                .contentShape(Rectangle())
                .onTapGesture { toggleSelection(option: option, fieldId: fieldId) }
                if idx < options.count - 1 {
                    Rectangle().fill(separatorCol).frame(height: separatorThickness)
                }
            }
        }
    }

    // MARK: - Bubble / chip

    /// `scrolls` → ONE row that runs off the screen edge (`display_style: "bubble_scroll"`),
    /// rather than pills that wrap onto as many lines as they need. Same chip, same colours, same
    /// per-option overrides: only the container differs, which is the whole difference an author
    /// asked for when they wanted a category row instead of a block of tags.
    @ViewBuilder
    private func bubbleSelectView(options: [InputOption], fieldId: String, scrolls: Bool = false) -> some View {
        let cfg = block.field_config
        let accentHex = block.field_style?.fill_color ?? block.field_style?.focused_border_color ?? block.active_color ?? (AppDNA.brandAccentHex ?? "#6366F1")
        let fillCol = Color(hex: accentHex)
        let cfgOptBorder = (cfg?["border_color"]?.value as? String).map { Color(hex: $0) }
        let unselectedBorderCol: Color = cfgOptBorder ?? block.field_style?.border_color.map { Color(hex: $0) } ?? Color(hex: "#D1D5DB")
        let textCol: Color = (cfg?["text_color"]?.value as? String).map { Color(hex: $0) } ?? block.field_style?.text_color.map { Color(hex: $0) }
            ?? unstyledOptionInk(fill: (cfg?["bg_color"]?.value as? String) ?? block.field_style?.background_color)
        let selectedTextCol: Color = (cfg?["selected_text_color"]?.value as? String).map { Color(hex: $0) } ?? textCol
        let selectedBorderW = CGFloat((cfgDouble(cfg?["selected_border_width"])) ?? 2)
        let unselectedBorderW = CGFloat((cfgDouble(cfg?["unselected_border_width"])) ?? 1)
        let spacing = CGFloat((cfgDouble(cfg?["option_spacing"])) ?? 8)
        let chips = ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                let isSelected = isMultiSelect ? selectedValues.contains(option.resolvedValue) : selectedValue == option.resolvedValue
                let _ = pageInIfNeeded(after: option)
                let chipBorder = isSelected ? ((option.selected_border_color ?? globalSelectedBorderHex).map { Color(hex: $0) } ?? fillCol) : (option.border_color.map { Color(hex: $0) } ?? unselectedBorderCol)
                // Parity with Android + preview: honor per-option bg_color / selected_bg_color
                // (was hardcoded fillCol / clear, dropping per-option chip backgrounds).
                let chipBg = isSelected
                    ? (option.selected_bg_color.map { Color(hex: $0) } ?? fillCol)
                    : (option.bg_color.map { Color(hex: $0) } ?? Color.clear)
                Text(option.label ?? "")
                    // Parity with Android bubble (ContentBlockRenderer.kt:8760): honor per-option title_font_size.
                    .font(.system(size: CGFloat(option.title_font_size ?? 14), weight: .medium))
                    .foregroundColor(isSelected ? selectedTextCol : textCol)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(chipBg)
                    .clipShape(Capsule())
                    .overlay(Capsule().strokeBorder(chipBorder, lineWidth: isSelected ? selectedBorderW : unselectedBorderW))
                    .contentShape(Capsule())
                    .onTapGesture { toggleSelection(option: option, fieldId: fieldId) }
        }
        if scrolls {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: spacing) { chips }
                    // The row is inset by the step's own padding, so a chip must be able to sit
                    // flush against the leading edge and the last one must not be clipped.
                    .padding(.vertical, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            ChipFlowLayout(spacing: spacing) { chips }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Image-fill tiles

    @ViewBuilder
    private func imageTilesSelectView(options: [InputOption], fieldId: String) -> some View {
        let cfg = block.field_config
        let accentHex = block.field_style?.fill_color ?? block.field_style?.focused_border_color ?? block.active_color ?? (AppDNA.brandAccentHex ?? "#6366F1")
        let fillCol = Color(hex: accentHex)
        let cornerR = CGFloat(block.field_style?.corner_radius ?? 10)
        let cfgOptBorder = (cfg?["border_color"]?.value as? String).map { Color(hex: $0) }
        let unselectedBorderCol: Color = cfgOptBorder ?? block.field_style?.border_color.map { Color(hex: $0) } ?? Color(hex: "#D1D5DB")
        let cols = max(Int((cfgDouble(cfg?["grid_columns"])) ?? 2), 1)
        let tileHeight = CGFloat((cfgDouble(cfg?["tile_height"])) ?? 140)
        // tile_aspect_ratio ("W:H", console Select 1:1/4:3/16:9/3:4) sizes the
        // tile by its (flexible) width × the ratio. When set it overrides the fixed tile_height;
        // falls back to tile_height when unset.
        let tileAspect = parseAspectRatio(cfg?["tile_aspect_ratio"]?.value as? String)
        let selectedBorderW = CGFloat((cfgDouble(cfg?["selected_border_width"])) ?? 2)
        let unselectedBorderW = CGFloat((cfgDouble(cfg?["unselected_border_width"])) ?? 1)
        let spacing = CGFloat((cfgDouble(cfg?["option_spacing"])) ?? 8)
        // Where the TEXT sits relative to the image. `full_bleed` is the default
        // and renders exactly as before; the other two give the label a surface of its own instead
        // of relying on a scrim to dim the photograph.
        let tileLayout = (cfg?["tile_image_layout"]?.value as? String) ?? "full_bleed"
        let stripRatio = min(0.95, max(0.5, (cfgDouble(cfg?["tile_strip_ratio"])) ?? 0.75))
        let surfaceHex = (cfg?["tile_surface_color"]?.value as? String)
            ?? block.field_style?.background_color ?? "#111827"
        let imgInset = CGFloat((cfgDouble(cfg?["tile_image_inset"])) ?? 8)
        let frameW = CGFloat((cfgDouble(cfg?["tile_image_frame_width"])) ?? 0)
        let frameHex = (cfg?["tile_image_frame_color"]?.value as? String) ?? "#374151"
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: spacing), count: cols), spacing: spacing) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                let isSelected = isMultiSelect ? selectedValues.contains(option.resolvedValue) : selectedValue == option.resolvedValue
                let _ = pageInIfNeeded(after: option)
                let optBorderCol = (option.selected_border_color ?? globalSelectedBorderHex).map { Color(hex: $0) } ?? fillCol
                let optUnselBorderCol = option.border_color.map { Color(hex: $0) } ?? unselectedBorderCol
                ZStack(alignment: .bottomLeading) {
                    if tileLayout != "full_bleed" {
                        // The text surface sits under everything; the image is then laid over its
                        // own share of the tile, so the label never has a photograph behind it.
                        Color(hex: surfaceHex)
                    }
                    if let imgUrl = option.resolvedImageURL(isSelected: isSelected), let url = URL(string: imgUrl) {
                        GeometryReader { geo in
                            BundledAsyncImage(url: url) { image in
                                image.resizable().scaledToFill()
                            } placeholder: {
                                Color.gray.opacity(0.2)
                            }
                            .frame(
                                width: tileLayout == "contained" ? geo.size.width - imgInset * 2 : geo.size.width,
                                height: tileLayout == "full_bleed"
                                    ? geo.size.height
                                    : geo.size.height * CGFloat(stripRatio) - (tileLayout == "contained" ? imgInset : 0),
                            )
                            .clipped()
                            .overlay(
                                frameW > 0 && tileLayout == "contained"
                                    ? RoundedRectangle(cornerRadius: 8).stroke(Color(hex: frameHex), lineWidth: frameW)
                                    : nil,
                            )
                            .cornerRadius(tileLayout == "contained" ? 8 : 0)
                            .offset(x: tileLayout == "contained" ? imgInset : 0, y: tileLayout == "contained" ? imgInset : 0)
                        }
                    }
                    // Selected uses selected_image_overlay_* (falls back to base). Parity with Android.
                    if let ovHex = (isSelected ? (option.selected_image_overlay_color ?? globalSelectedOverlayHex ?? option.image_overlay_color ?? globalOverlayHex) : (option.image_overlay_color ?? globalOverlayHex)) {
                        let ovOpacity = (isSelected ? (option.selected_image_overlay_opacity ?? option.image_overlay_opacity ?? globalOverlayOpacity) : (option.image_overlay_opacity ?? globalOverlayOpacity)) ?? 0.3
                        // AC — the overlay covers the IMAGE REGION ONLY in the two surfaced
                        // layouts. Unconstrained it fills the ZStack, so authoring a dark scrim and then
                        // switching layout dimmed the text band too: the very surface these layouts exist
                        // to provide, tinted by a setting meant for the photograph. The bottom scrim below
                        // was already gated on full_bleed; this is that same reasoning applied to the other
                        // overlay. Geometry mirrors the image exactly, inset included.
                        // Its own GeometryReader, for the same reason the image above has one: the
                        // overlay has to be measured against the TILE to cover the image's share of it.
                        GeometryReader { ovGeo in
                            Color(hex: ovHex).opacity(ovOpacity)
                                .frame(
                                    width: tileLayout == "contained" ? ovGeo.size.width - imgInset * 2 : ovGeo.size.width,
                                    height: tileLayout == "full_bleed"
                                        ? ovGeo.size.height
                                        : ovGeo.size.height * CGFloat(stripRatio) - (tileLayout == "contained" ? imgInset : 0)
                                )
                                .cornerRadius(tileLayout == "contained" ? 8 : 0)
                                .offset(x: tileLayout == "contained" ? imgInset : 0, y: tileLayout == "contained" ? imgInset : 0)
                        }
                    }
                    // Bottom scrim so the label stays legible over any image — only meaningful when
                    // the text is ON the image. With a text surface it would dim the very surface
                    // these layouts exist to provide.
                    if tileLayout == "full_bleed" {
                        LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .center, endPoint: .bottom)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(option.label ?? "")
                            // Parity with Android image_tiles: honour the per-option font size.
                            .font(.system(size: CGFloat(option.title_font_size ?? 15), weight: .semibold))
                            .foregroundColor(.white)
                        if let sub = option.subtitle, !sub.isEmpty {
                            Text(sub).font(.system(size: CGFloat(option.subtitle_font_size ?? 12))).foregroundColor(.white.opacity(0.85))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    // The band is painted UNDER THE TEXT, so it is exactly as tall as the
                    // text needs. A band sized as a fixed share of the tile puts the title back on
                    // the photograph the moment two lines do not fit that share. Parity with Android.
                    .background(tileLayout == "full_bleed" ? Color.clear : Color(hex: surfaceHex))
                }
                .frame(maxWidth: .infinity)
                .tileSize(aspectRatio: tileAspect, height: tileHeight)
                .clipShape(RoundedRectangle(cornerRadius: cornerR))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerR)
                        .stroke(isSelected ? optBorderCol : optUnselBorderCol, lineWidth: isSelected ? selectedBorderW : unselectedBorderW)
                )
                .contentShape(Rectangle())
                .onTapGesture { toggleSelection(option: option, fieldId: fieldId) }
            }
        }
    }

    /// the text-option wheel. A pick is a single answer whatever `multi_select` says: the placeholder row clears
    /// it, an option row records that option, through the dropdown's own single-pick write (`DropdownSelectPick`).
    @ViewBuilder
    private func wheelSelectView(options: [InputOption], fieldId: String) -> some View {
        let look = SelectWheelLook(block: block, options: options)
        let row: Int = selectedValue.isEmpty
            ? (look.hasPlaceholderRow ? 0 : look.startRow(stored: nil, defaultValue: block.field_config?["default_value"]))
            : look.startRow(stored: selectedValue, defaultValue: nil)
        let ink = look.ink.map { Color(hex: $0) } ?? unstyledOptionInk(fill: nil)
        SelectTextWheel(look: look, selectedRow: row, ink: ink, name: block.field_label ?? block.field_placeholder ?? "Options") { picked in
            guard look.rows.indices.contains(picked) else { return }
            let value = look.rows[picked].value ?? ""
            guard value != selectedValue else { return }
            selectedValue = value
            let sheet = SelectWheelLook.recordPick(value: value, options: options, block: block, inputValues: &inputValues)
            advanceAfterPick(before: [], after: [value], opensSheet: sheet != nil)
            if let sheet { sheetOption = sheet }
        }
    }

    // MARK: - Dropdown (default)

    @ViewBuilder
    private func dropdownSelectView(options: [InputOption], fieldId: String) -> some View {
        if SelectOptionTap.isMultiSelect(block) {
            multiDropdownSelectView(options: options, fieldId: fieldId)
        } else {
            singleDropdownSelectView(options: options, fieldId: fieldId)
        }
    }

    /// A dropdown-style Select with `multi_select`: a menu whose every pick toggles that option, through
    /// the tap path's one write (`SelectOptionTap.apply` — the list in `inputValues`, the options in
    /// `SelectedOptionStore`, `max_selections` on the add path). The field draws the picked labels in
    /// pick order; the menu draws a check beside each picked option. The menu closes after each pick, as
    /// a SwiftUI `Menu` does; it opens again on the next tap.
    @ViewBuilder
    private func multiDropdownSelectView(options: [InputOption], fieldId: String) -> some View {
        let label = DropdownSelectPick.multiLabel(drawn: selectedValues, options: options, placeholder: block.field_placeholder ?? "Select...")
        // The field's ink follows what it sits on: its own authored fill, else what is behind the block. It
        // was `.primary` / `.secondary` always, so on a dark step in a light appearance the field read as blank.
        let lightInk = DropdownFieldInk.light(fieldBackground: block.field_style?.background_color,
                                              behind: optionInkBackdrop, darkAppearance: optionInkScheme == .dark)
        Menu {
            ForEach(options) { option in
                Button {
                    pickMultiFromDropdown(option.resolvedValue, options: options, fieldId: fieldId)
                } label: {
                    if selectedValues.contains(option.resolvedValue) {
                        Label(option.label ?? "", systemImage: "checkmark")
                    } else {
                        Text(option.label ?? "")
                    }
                }
            }
        } label: {
            HStack {
                Text(label.text)
                    .foregroundColor(label.isPlaceholder
                        ? (lightInk ? Color.white.opacity(0.6) : UnstyledInk.lightChrome)
                        : (lightInk ? Color.white : Color.black))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Image(systemName: "chevron.up.chevron.down").font(.caption)
                    .foregroundColor(lightInk ? Color.white.opacity(0.6) : UnstyledInk.lightChrome)
            }
        }
        .accessibilityValue(label.isPlaceholder ? "" : label.text)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .frame(minHeight: fieldHeight(block), alignment: .center)
        .background(Color(hex: block.field_style?.background_color ?? "transparent"))
        .cornerRadius(CGFloat(block.field_style?.corner_radius ?? 8))
        .overlay(
            RoundedRectangle(cornerRadius: CGFloat(block.field_style?.corner_radius ?? 8))
                .stroke(Color(hex: block.field_style?.border_color ?? "#D1D5DB"), lineWidth: fieldBorderWidth(block))
        )
    }

    /// A pick from the multi-pick dropdown's menu: toggles that option through `DropdownSelectPick`, then
    /// draws what was stored. An option that owns a sheet opens it once the menu has closed.
    private func pickMultiFromDropdown(_ value: String, options: [InputOption], fieldId: String) {
        let before = selectedValues
        let sheet = DropdownSelectPick.apply(
            value: value, options: options, block: block, selectedValues: selectedValues,
            sourcedOptions: allSourcedOptions, inputValues: &inputValues
        )
        selectedValues = SelectionResync.multiAfterExternalChange(inputValues[fieldId], drawn: selectedValues)
        advanceAfterPick(before: before, after: selectedValues, opensSheet: sheet != nil, delay: DropdownSelectPick.sheetDelay)
        guard let sheet else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + DropdownSelectPick.sheetDelay) {
            sheetOption = sheet
        }
    }

    @ViewBuilder
    private func singleDropdownSelectView(options: [InputOption], fieldId: String) -> some View {
        // The picker writes through `pickFromDropdown`, not `onChange(of: selectedValue)`: the
        // setter runs on every pick, a re-pick of the current option included, which is what lets
        // picking the same option again re-open its sheet. A programmatic change to `selectedValue`
        // (a restore or a resync) is not a pick and writes nothing.
        Picker("", selection: Binding(
            get: { selectedValue },
            set: { pickFromDropdown($0, options: options) }
        )) {
            Text(block.field_placeholder ?? "Select...").tag("")
            ForEach(options) { option in
                Text(option.label ?? "").tag(option.resolvedValue)
            }
        }
        .pickerStyle(.menu)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .frame(minHeight: fieldHeight(block), alignment: .center)
        .background(Color(hex: block.field_style?.background_color ?? "transparent"))
        .cornerRadius(CGFloat(block.field_style?.corner_radius ?? 8))
        .overlay(
            RoundedRectangle(cornerRadius: CGFloat(block.field_style?.corner_radius ?? 8))
                .stroke(Color(hex: block.field_style?.border_color ?? "#D1D5DB"), lineWidth: fieldBorderWidth(block))
        )
    }

    /// A pick from the dropdown's menu. The choice is recorded at once; an option that owns a sheet
    /// opens it once the menu has closed (`DropdownSelectPick.sheetDelay`), through the same
    /// presenter as every other style.
    private func pickFromDropdown(_ value: String, options: [InputOption]) {
        selectedValue = value
        let picked = DropdownSelectPick.apply(
            value: value, options: options, block: block, inputValues: &inputValues
        )
        // The menu is still closing, so the advance waits for it as the sheet does.
        advanceAfterPick(before: [], after: [value], opensSheet: picked != nil, delay: DropdownSelectPick.sheetDelay)
        guard let sheet = picked else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + DropdownSelectPick.sheetDelay) {
            sheetOption = sheet
        }
    }

    // MARK: - Stacked (vertical cards with configurable selection indicator)

    @ViewBuilder
    private func stackedSelectView(options: [InputOption], fieldId: String) -> some View {
        let cfg = block.field_config
        let accentHex = block.field_style?.fill_color
            ?? block.field_style?.focused_border_color
            ?? block.active_color
            ?? (AppDNA.brandAccentHex ?? "#6366F1")
        let fillCol = Color(hex: accentHex)
        // Select v2 — option card corner: `option_corner_radius` wins, else legacy `corner_radius`, else 10.
        let cornerR = CGFloat(block.field_style?.option_corner_radius ?? block.field_style?.corner_radius ?? 10)
        // Select v2 — per-option styling extras (Device QA).
        let optionFontFamily = block.field_style?.option_font_family
        // Default TRUE = full wrap (preserves prior native behavior + the QA ask
        // that long option text stays fully visible). Authors opt into single-line
        // truncation by setting option_text_wrap=false.
        let optionTextWrap = block.field_style?.option_text_wrap ?? true
        let optionImageScale = block.field_style?.option_image_scale ?? "contain"
        // checkmark_color decouples the indicator tint from the accent/fill; falls back to fillCol when unset.
        let checkmarkCol: Color = block.field_style?.checkmark_color.map { Color(hex: $0) } ?? fillCol

        // Colors from field_config
        let cfgOptBg = (cfg?["bg_color"]?.value as? String).map { Color(hex: $0) }
        let cfgOptText = (cfg?["text_color"]?.value as? String).map { Color(hex: $0) }
        let cfgOptBorder = (cfg?["border_color"]?.value as? String).map { Color(hex: $0) }
        let cfgSelectedBg = (cfg?["selected_bg_color"]?.value as? String).map { Color(hex: $0) }
        let cfgSelectedText = (cfg?["selected_text_color"]?.value as? String).map { Color(hex: $0) }

        let selectedBgCol = cfgSelectedBg ?? fillCol.opacity(0.15)
        let optionBg: Color = cfgOptBg
            ?? block.field_style?.background_color.map { Color(hex: $0) }
            ?? Color.clear
        // An option label nobody coloured takes its ink from the option's own fill, else from what is behind the field.
        let textCol: Color = cfgOptText
            ?? block.field_style?.text_color.map { Color(hex: $0) }
            ?? block.text_color.map { Color(hex: $0) }
            ?? block.style?.color.map { Color(hex: $0) }
            ?? unstyledOptionInk(fill: (cfg?["bg_color"]?.value as? String) ?? block.field_style?.background_color)
        let selectedTextCol: Color = cfgSelectedText ?? textCol
        let unselectedBorderCol: Color = cfgOptBorder
            ?? block.field_style?.border_color.map { Color(hex: $0) }
            // Neutral gray default (was accent fillCol@0.3 = the "purple-border bug").
            // Matches the other iOS field borders (#D1D5DB). Selected stays accent.
            ?? Color(hex: "#D1D5DB")

        // Selection indicator: "radio" (default), "border", "both", "none"
        let selectionIndicator = (cfg?["selection_indicator"]?.value as? String) ?? "radio"
        let showRadio = selectionIndicator == "radio" || selectionIndicator == "both"
        let showBorderHighlight = selectionIndicator == "border" || selectionIndicator == "both"
        let selectionAnimation = (cfg?["selection_animation"]?.value as? String) ?? "none"
        // Radio fill: "circle" (default), "checkmark", or any emoji/SF Symbol
        let radioFill = (cfg?["radio_fill"]?.value as? String) ?? "circle"
        // Radio position
        let radioPosition = (cfg?["radio_position"]?.value as? String) ?? "right"
        let radioOnLeft = radioPosition == "left" || radioPosition == "leading"
        // Border widths
        let selectedBorderW = CGFloat((cfgDouble(cfg?["selected_border_width"])) ?? 2)
        let unselectedBorderW = CGFloat((cfgDouble(cfg?["unselected_border_width"])) ?? 1)
        // Background opacity + blur
        let bgOpacity = CGFloat((cfgDouble(cfg?["background_opacity"])) ?? 1.0)
        let useBlur = (cfg?["blur_background"]?.value as? Bool) == true

        // Text sizes
        let defaultTitleSize = (cfgDouble(cfg?["title_font_size"])) ?? 15
        let defaultSubtitleSize = (cfgDouble(cfg?["subtitle_font_size"])) ?? 12
        let defaultSubtitleColor = (cfg?["subtitle_color"]?.value as? String).map { Color(hex: $0) }
            ?? textCol.opacity(0.65)

        // Option layout: configurable spacing + optional height. Resolution
        // order matches text/date inputs so the console "Height" control works
        // uniformly: block.element_height (px) → field_config.option_height →
        // field_config.size → field_config.field_height → nil (intrinsic).
        let optionSpacing = CGFloat((cfgDouble(cfg?["option_spacing"])) ?? 8)
        let optionHeight: CGFloat? = (cfgDouble(cfg?["option_height"]) ?? cfgDouble(cfg?["size"])).map { CGFloat($0) }
            ?? fieldHeight(block)
        // Stacked-list image size default (32). Shares the `option_image_size`
        // config with the grid path so one console slider governs both.
        let stackedImageSize = CGFloat((cfgDouble(cfg?["option_image_size"])) ?? 32)
        // show_item_separators (console Switch, stacked only) draws a divider
        // between stacked options, honoring separator_color + separator_thickness like the list
        // variant. Off by default (cards already have borders).
        let showItemSeparators = (cfg?["show_item_separators"]?.value as? Bool) == true
        let separatorCol = (cfg?["separator_color"]?.value as? String).map { Color(hex: $0) } ?? Color(hex: "#D1D5DB")
        let separatorThickness = CGFloat((cfgDouble(cfg?["separator_thickness"])) ?? 1)
        let chunkyCfg = cfg?.mapValues { $0.value }
        let chunkyOption: (Bool) -> ChunkyEdge.Resolved? = { ChunkyEdge.option(chunkyCfg, selected: $0) }
        // A trailing image flush with the card, and a trailing chevron (`OptionRowLook`). Absent: the row as it was.
        let rowLook = OptionRowLook.resolve(chunkyCfg)
        // A checkbox box instead of a circle, and a trailing ✓ on the selected row only (`OptionIndicatorLook`).
        let indicatorLook = OptionIndicatorLook.resolve(chunkyCfg)
        // the authored space between the indicator and the row's next element; nil keeps the HStack's 12.
        let indicatorGap = OptionIndicatorGapLook.resolve(chunkyCfg)
        let flushW = CGFloat(rowLook.flushImageWidth)

        // Select v2 — resolve the option font family once (falls back to the system font when
        // the family isn't natively available). Applied to title/subtitle/leading/trailing.
        let optFont: (CGFloat, Font.Weight) -> Font = { size, weight in
            if let fam = optionFontFamily {
                let resolved = FontResolver.resolve(fam)
                if resolved != ".AppleSystemUIFont" {
                    return .custom(resolved, size: size).weight(weight)
                }
            }
            return .system(size: size, weight: weight)
        }

        VStack(spacing: optionSpacing) {
            ForEach(Array(options.enumerated()), id: \.offset) { pair in
                let oi = pair.offset                 // Per-index parity node key
                let option = pair.element
                // Section header before the first option of each category.
                if showCategoryHeader, let sec = sectionStart(options, oi) {
                    Text(sec.icon.map { "\($0) " + sec.label } ?? sec.label)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, oi == 0 ? 0 : 8)
                }
                let isSelected = isMultiSelect
                    ? selectedValues.contains(option.resolvedValue)
                    : selectedValue == option.resolvedValue

                // Per-option color overrides — each option can have its own highlight
                let optUnselectedBg = option.bg_color.map { Color(hex: $0) } ?? optionBg
                let optSelectedBg = option.selected_bg_color.map { Color(hex: $0) } ?? selectedBgCol
                let optSelectedText = option.selected_text_color.map { Color(hex: $0) } ?? selectedTextCol
                // Selected state always wins so `selected_text_color` applies
                // even when `title_color` is also set. Previously `title_color`
                // was resolved statically, which silently swallowed the selected
                // color and left white-on-white / black-on-black after tap.
                let optTitleColor: Color = isSelected
                    ? optSelectedText
                    : (option.title_color.map { Color(hex: $0) } ?? textCol)
                // Legibility rule — when selected, the subtitle adopts the option's
                // selected text color so it stays readable on the selected background (fixes the
                // "subtitle invisible on the green selected row" bug). Matches the console preview.
                let optSubtitleColor: Color = isSelected
                    ? (option.selected_text_color.map { Color(hex: $0) }
                        ?? option.subtitle_color.map { Color(hex: $0) }
                        ?? defaultSubtitleColor)
                    : (option.subtitle_color.map { Color(hex: $0) } ?? defaultSubtitleColor)
                let optTitleSize: CGFloat = CGFloat(option.title_font_size ?? defaultTitleSize)
                let optSubtitleSize: CGFloat = CGFloat(option.subtitle_font_size ?? defaultSubtitleSize)
                let optTitleWeight: Font.Weight = fontWeight(option.title_font_weight ?? globalTitleWeight)

                // Per-option border color overrides
                let optBorderCol = (option.selected_border_color ?? globalSelectedBorderHex).map { Color(hex: $0) } ?? fillCol
                let optUnselBorderCol = option.border_color.map { Color(hex: $0) } ?? unselectedBorderCol

                OptionTapTarget(hasLinks: MarkdownLinks.hasRealLinks(option.label_markdown)) {
                    toggleSelection(option: option, fieldId: fieldId)
                } label: {
                    HStack(spacing: 12) {
                        // Radio on left — indicator tint uses checkmark_color when set (else fillCol).
                        if showRadio && radioOnLeft {
                            // `option_indicator_gap`: the space after the indicator (the row's own spacing is 12).
                            optionIndicator(isSelected: isSelected, fillCol: checkmarkCol, radioFill: radioFill, look: indicatorLook)
                                .padding(.trailing, indicatorGap.map { CGFloat($0) - 12 } ?? 0)
                        }
                        // Image with optional overlay circle — swaps between
                        // selected/unselected variants when the option defines
                        // them, otherwise falls back to the default image_url.
                        if !rowLook.trailingFlushImage, let imgUrl = option.resolvedImageURL(isSelected: isSelected), let url = URL(string: imgUrl) {
                            imageWithOverlay(url: url, option: option, isSelected: isSelected, size: stackedImageSize, imageScale: optionImageScale)
                        }
                        // An icon-library glyph (`icon_ref`, `OptionIconLook`) wins over the `icon` emoji.
                        if let iconLook = OptionIconLook.resolve(option.icon_ref, chunkyCfg) {
                            optionLibraryIcon(iconLook, titleColor: optTitleColor)
                                .accessibilityIdentifier("option.\(oi).icon")
                        } else if let icon = option.icon, !icon.isEmpty {
                            Text(icon)
                        }
                        // Leading label at the START of the row
                        if let lt = option.leading_text, !lt.isEmpty {
                            Text(lt)
                                // Parity with Android + console preview which render the leading label at 14pt.
                                .font(optFont(14, .semibold))
                                .foregroundColor(optTitleColor)
                                .accessibilityIdentifier("option.\(oi).leading_text")
                        }
                        // Title + subtitle — option_text_wrap true → full multi-line wrap;
                        // false (default) → single-line truncate (parity with the console preview).
                        VStack(alignment: ((option.text_alignment ?? globalTextAlignment) == "center" ? .center : .leading), spacing: 2) {
                            optionTitle(option, linkColor: Color(hex: (cfg?["option_link_color"]?.value as? String) ?? "#6366F1"), titleColor: optTitleColor)
                                .font(optFont(optTitleSize, optTitleWeight))
                                .foregroundColor(optTitleColor)
                                .lineLimit(optionTextWrap ? nil : 1)
                                .truncationMode(.tail)
                                .fixedSize(horizontal: false, vertical: optionTextWrap)
                                // A wrapped title centres EVERY line (the console's text-align: center), not
                                // only the first: the VStack's alignment places the text box, not its lines.
                                .multilineTextAlignment((option.text_alignment ?? globalTextAlignment) == "center" ? .center : .leading)
                                .accessibilityIdentifier("option.\(oi).title")
                            if let sub = option.subtitle, !sub.isEmpty {
                                Text(sub)
                                    .font(optFont(optSubtitleSize, .regular))
                                    .foregroundColor(optSubtitleColor)
                                    .lineLimit(optionTextWrap ? nil : 1)
                                    .truncationMode(.tail)
                                    .fixedSize(horizontal: false, vertical: optionTextWrap)
                                    .multilineTextAlignment((option.text_alignment ?? globalTextAlignment) == "center" ? .center : .leading)
                                    .accessibilityIdentifier("option.\(oi).subtitle")
                            }
                        }
                        // When centered, expand to fill the row so .center actually
                        // centers the text (a content-sized VStack stays pinned left). Mirrors
                        // Android's Column(weight 1f) + CenterHorizontally.
                        .frame(maxWidth: (option.text_alignment ?? globalTextAlignment) == "center" ? .infinity : nil)
                        .layoutPriority(1)
                        // No trailing Spacer in the centered case — it would compete with the
                        // VStack's maxWidth:.infinity and split the row (text drifts left).
                        if (option.text_alignment ?? globalTextAlignment) != "center" {
                            Spacer(minLength: 0)
                        }
                        // Trailing label at the END of the row (e.g. "Casual")
                        if let tt = option.trailing_text, !tt.isEmpty {
                            Text(tt)
                                // Parity with Android + console preview which render the trailing label at a fixed 12pt.
                                .font(optFont(12, .regular))
                                .foregroundColor(optSubtitleColor)
                                .accessibilityIdentifier("option.\(oi).trailing_text")
                        }
                        // Radio on right — indicator tint uses checkmark_color when set (else fillCol).
                        if showRadio && !radioOnLeft {
                            optionIndicator(isSelected: isSelected, fillCol: checkmarkCol, radioFill: radioFill, look: indicatorLook)
                                .padding(.leading, indicatorGap.map { CGFloat($0) - 12 } ?? 0)
                        }
                        if indicatorLook.indicator == "check" && isSelected {
                            Image(systemName: "checkmark")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundColor(checkmarkCol)
                                .accessibilityIdentifier("option.\(oi).check")
                        }
                        if rowLook.chevron {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(optTitleColor)
                                .accessibilityIdentifier("option.\(oi).chevron")
                        }
                    }
                    .padding(12)
                    // Room for the flush trailing image, which is drawn over the card below.
                    .padding(.trailing, rowLook.trailingFlushImage && option.resolvedImageURL(isSelected: isSelected) != nil ? flushW : 0)
                    .frame(maxWidth: .infinity, minHeight: optionHeight, alignment: .leading)
                    .background {
                        ZStack {
                            if useBlur {
                                RoundedRectangle(cornerRadius: cornerR)
                                    .fill(.ultraThinMaterial)
                            }
                            RoundedRectangle(cornerRadius: cornerR)
                                .fill((isSelected ? optSelectedBg : optUnselectedBg).opacity(bgOpacity))
                            if showBorderHighlight || selectionIndicator == "radio" || selectionIndicator == "none" || selectionIndicator == "check" {
                                RoundedRectangle(cornerRadius: cornerR)
                                    .strokeBorder(
                                        isSelected ? optBorderCol : optUnselBorderCol,
                                        lineWidth: isSelected && showBorderHighlight ? selectedBorderW : unselectedBorderW
                                    )
                            }
                        }
                    }
                    // A chunky "3D" bottom edge under the card (`border_bottom_width`, `border_bottom_color`,
                    // `selected_border_bottom_color`), in the card's own border colour unless authored. Absent: untouched.
                    // The trailing flush image: the row's full height, `flushW` wide, cropped, inside the card's shape.
                    .overlay {
                        if rowLook.trailingFlushImage, let imgUrl = option.resolvedImageURL(isSelected: isSelected), let url = URL(string: imgUrl) {
                            HStack(spacing: 0) {
                                Spacer(minLength: 0)
                                BundledAsyncImage(url: url) { image in
                                    image.resizable().aspectRatio(contentMode: .fill)
                                } placeholder: {
                                    Color.gray.opacity(0.15)
                                }
                                .frame(width: flushW)
                                // `minHeight: 0`: with no minimum a flexible frame cannot be shorter than its
                                // child, so a filled picture taller than the row made this frame, and the clip with
                                // it, as tall as the picture, and it ran into the neighbouring rows.
                                .frame(minHeight: 0, maxHeight: .infinity)
                                .clipped()
                                .accessibilityIdentifier("option.\(oi).image")
                            }
                            .clipShape(RoundedRectangle(cornerRadius: cornerR))
                            .allowsHitTesting(false)
                        }
                    }
                    .chunkyBottomEdge(
                        chunkyOption(isSelected)?.width,
                        color: chunkyOption(isSelected)?.color.map { Color(hex: $0) } ?? (isSelected ? optBorderCol : optUnselBorderCol),
                        cornerRadius: cornerR
                    )
                    // selection_animation glow: accent halo on the selected option (static
                    // glow now; pulse/sparkle motion is a future dynamic layer). Parity with Android.
                    .shadow(color: isSelected && selectionAnimation != "none" ? fillCol.opacity(0.4) : .clear,
                            radius: isSelected && selectionAnimation != "none" ? 6 : 0)
                    // row.bg parity node: a dedicated, non-propagating accessibility
                    // element behind the row content (a bare identifier on the content propagates
                    // to every child and overrides their ids). This clear overlay carries ONLY the
                    // row.bg id + the full row frame, so the harness reads the row box + samples the
                    // selected-bg colour from the screenshot at it.
                    .overlay {
                        Color.clear
                            .contentShape(Rectangle())
                            .allowsHitTesting(false)
                            .accessibilityElement()
                            .accessibilityIdentifier("option.\(oi).row.bg")
                    }
                    // Per-option badge (e.g. RECOMMENDED) STRADDLING the option's
                    // top border: vertical center on the border line (half above / half below),
                    // inset 12pt from the trailing edge — the premium "notch on the card edge" look.
                    .overlay(alignment: badgeAlignment(option.badge?.position)) {
                        if let badge = option.badge, let bText = badge.text, !bText.isEmpty, OptionBadgeLook.isCornerTab(badge.position) {
                            // A tab flush with the card's top-trailing corner: the card's radius on that corner.
                            Text(bText)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(badge.text_color.map { Color(hex: $0) } ?? .white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(CornerTabShape(topTrailing: cornerR, bottomLeading: 8).fill(badge.bg_color.map { Color(hex: $0) } ?? Color.green))
                                .accessibilityIdentifier("option.\(oi).badge")
                        } else if let badge = option.badge, let bText = badge.text, !bText.isEmpty {
                            Text(bText)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(badge.text_color.map { Color(hex: $0) } ?? .white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(badge.bg_color.map { Color(hex: $0) } ?? Color.green))
                                .offset(x: badgeOffsetX(option.badge?.position), y: -9)
                                .accessibilityIdentifier("option.\(oi).badge")
                        }
                    }
                    // Whole rectangle is tappable, not just the text + radio.
                    // Without this, empty space between the radio and the
                    // trailing edge falls through to the parent scroll view.
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // Principle 3 — expose each per-index parity node (row.bg/title/subtitle/
                // leading_text/trailing_text/badge) as a discrete accessibility element so the
                // structural parity harness can read each box, instead of the Button merging them.
                .accessibilityElement(children: .contain)
                // Optional divider between stacked options (parity with list).
                if showItemSeparators && oi < options.count - 1 {
                    Rectangle().fill(separatorCol).frame(height: separatorThickness)
                }
            }
        }
    }

    // Parse a "W:H" aspect-ratio string into a width/height ratio
    // for `.aspectRatio(_:contentMode:)`. Returns nil for unset/malformed values so the
    // caller can fall back to a fixed height.
    private func parseAspectRatio(_ s: String?) -> CGFloat? {
        guard let s = s else { return nil }
        let parts = s.split(separator: ":")
        guard parts.count == 2, let w = Double(parts[0]), let h = Double(parts[1]), w > 0, h > 0 else { return nil }
        return CGFloat(w / h)
    }

    // MARK: - Badge alignment helper

    private func badgeAlignment(_ pos: String?) -> Alignment {
        switch pos {
        case "top_leading": return .topLeading
        case "bottom_leading": return .bottomLeading
        case "bottom_trailing": return .bottomTrailing
        case "leading": return .leading
        case "trailing": return .trailing
        default: return .topTrailing
        }
    }

    // Horizontal inset for the straddling badge: 12pt in from the trailing
    // edge (trailing/default), or 12pt in from the leading edge for leading positions.
    private func badgeOffsetX(_ pos: String?) -> CGFloat {
        switch pos {
        case "top_leading", "bottom_leading", "leading": return 12
        default: return -12
        }
    }

    // MARK: - Radio indicator helper

    /// An option's title: its inline markdown when authored, else the plain label.
    private func optionTitle(_ option: InputOption, linkColor: Color, titleColor: Color) -> Text {
        if let markdown = option.label_markdown, !markdown.isEmpty, #available(iOS 15.0, *) {
            return Text(MarkdownText.attributed(markdown, linkColor: linkColor, textColor: titleColor, underlineMarkers: false))
        }
        return Text(option.label ?? "")
    }

    /// The stacked option's indicator: a checkbox box when `radio_shape` asks for one, else the radio as it was.
    @ViewBuilder
    private func optionIndicator(isSelected: Bool, fillCol: Color, radioFill: String, look: OptionIndicatorLook.Resolved) -> some View {
        let unselectedFill: Color? = isSelected ? nil : look.unselectedFill.map { Color(hex: $0) }
        let ringLook = RadioRingLook.resolve(block.field_config?.mapValues { $0.value })
        if look.box {
            ZStack {
                RoundedRectangle(cornerRadius: CGFloat(look.boxRadius))
                    .fill(isSelected ? fillCol : (unselectedFill ?? Color.clear))
                RoundedRectangle(cornerRadius: CGFloat(look.boxRadius))
                    .strokeBorder(isSelected ? fillCol : Color(hex: look.boxBorder), lineWidth: 2)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                }
            }
            .frame(width: 22, height: 22)
        } else if let disc = unselectedFill {
            // `radio_unselected_fill_color`: an unselected round indicator is a solid disc, no ring (Android + console parity).
            // the authored ring's size (`radio_size`), so the disc matches the selected ring; else 22.
            let d = CGFloat(ringLook?.size ?? 22)
            Circle()
                .fill(disc)
                .frame(width: d, height: d)
                .accessibilityIdentifier("select_indicator_disc")
        } else if let ring = ringLook, !Self.isEmojiRadioFill(radioFill) {
            // `radio_size` / `radio_stroke_width`: the authored ring (Android + console parity).
            RadioRingView(look: ring, isSelected: isSelected, check: isMultiSelect || radioFill == "checkmark", fill: fillCol)
        } else {
            radioIndicator(isSelected: isSelected, fillCol: fillCol, radioFill: radioFill)
        }
    }

    /// An option's icon-library glyph (`OptionIconLook`), in its own colour or the title's, optionally in a tinted disc.
    @ViewBuilder
    private func optionLibraryIcon(_ look: OptionIconLook.Resolved, titleColor: Color) -> some View {
        // A symbol is drawn here so it can take the title's colour (`IconView` resets a nil colour); an emoji or an
        // unmapped name goes through `IconView` as everywhere else.
        let glyph: AnyView = {
            // `option_icon_style: "outline"`: ONE icon set at ONE weight. A Lucide name draws Lucide's own stroke glyph (the
            // console's lucide-react paths), never an SF Symbol stand-in or a filled silhouette. Android and the console match.
            if let nodes = OptionIconLook.strokeNodes(look) {
                return AnyView(LucideGlyphView(nodes: nodes, size: CGFloat(look.size))
                    .foregroundColor(look.color.map { Color(hex: $0) } ?? titleColor))
            }
            if let symbol = IconMapping.symbolName(library: look.library, name: look.name) {
                return AnyView(Image(systemName: symbol)
                    .font(.system(size: CGFloat(look.size)))
                    .foregroundColor(look.color.map { Color(hex: $0) } ?? titleColor))
            }
            return AnyView(IconView(ref: IconReference(library: look.library, name: look.name, color: look.color, size: look.size), size: CGFloat(look.size)))
        }()
        if let disc = look.disc {
            glyph
                .frame(width: CGFloat(look.size + 16), height: CGFloat(look.size + 16))
                .background(Circle().fill(Color(hex: disc)))
        } else {
            glyph
        }
    }

    /// An emoji `radio_fill` (short, all non-ASCII) draws its glyph, as `radioIndicator` does.
    static func isEmojiRadioFill(_ radioFill: String) -> Bool {
        radioFill.count <= 2 && !radioFill.isEmpty && radioFill.unicodeScalars.allSatisfy({ $0.value > 127 })
    }

    @ViewBuilder
    private func radioIndicator(isSelected: Bool, fillCol: Color, radioFill: String) -> some View {
        switch radioFill {
        case "checkmark":
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .foregroundColor(isSelected ? fillCol : .gray.opacity(0.4))
                .font(.title3)
        case "circle":
            Image(systemName: isSelected
                ? (isMultiSelect ? "checkmark.circle.fill" : "largecircle.fill.circle")
                : "circle")
                .foregroundColor(isSelected ? fillCol : .gray.opacity(0.4))
                .font(.title3)
        default:
            // Emoji or custom SF Symbol name
            if radioFill.count <= 2 && radioFill.unicodeScalars.allSatisfy({ $0.value > 127 }) {
                // Emoji
                Text(isSelected ? radioFill : "○")
                    .font(.title3)
            } else if UIImage(systemName: radioFill) != nil {
                // SF Symbol
                Image(systemName: isSelected ? radioFill : "circle")
                    .foregroundColor(isSelected ? fillCol : .gray.opacity(0.4))
                    .font(.title3)
            } else {
                // Fallback to default circle
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .foregroundColor(isSelected ? fillCol : .gray.opacity(0.4))
                    .font(.title3)
            }
        }
    }

    // MARK: - Image with overlay helper

    /// Corner radius for the option image clip + overlay, by image_shape.
    /// circle (default) = size/2 → a true circle; rounded = 12; square = 0. Parity with Android.
    private func optionImageCornerRadius(_ shape: String?, size: CGFloat) -> CGFloat {
        switch shape {
        case "rounded": return 12
        case "square": return 0
        default: return size / 2
        }
    }

    @ViewBuilder
    private func imageWithOverlay(url: URL, option: InputOption, isSelected: Bool, size: CGFloat, imageScale: String = "contain") -> some View {
        let radius = optionImageCornerRadius(option.image_shape ?? globalImageShape, size: size)
        // Select v2 — option_image_scale: "cover" crops/fills the frame; "contain"/"fit" fit the
        // whole image inside so an oversized image is not cropped.
        let useFill = imageScale == "cover"
        ZStack {
            BundledAsyncImage(url: url) { image in
                useFill ? AnyView(image.resizable().scaledToFill()) : AnyView(image.resizable().scaledToFit())
            } placeholder: {
                Color.gray.opacity(0.2)
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: radius))

            // Overlay tint follows image_shape; selected uses selected_image_overlay_* (falls back to base).
            if let ovHex = (isSelected ? (option.selected_image_overlay_color ?? globalSelectedOverlayHex ?? option.image_overlay_color ?? globalOverlayHex) : (option.image_overlay_color ?? globalOverlayHex)) {
                let ovOpacity = (isSelected ? (option.selected_image_overlay_opacity ?? option.image_overlay_opacity ?? globalOverlayOpacity) : (option.image_overlay_opacity ?? globalOverlayOpacity)) ?? 0.3
                RoundedRectangle(cornerRadius: radius)
                    .fill(Color(hex: ovHex).opacity(ovOpacity))
                    .frame(width: size, height: size)
            }
        }
    }

    // MARK: - Selection toggle helper

    private func toggleSelection(option: InputOption, fieldId: String) {
        let before = selectedValues
        guard let next = SelectOptionTap.apply(
            option: option, block: block, selectedValues: selectedValues,
            sourcedOptions: allSourcedOptions, inputValues: &inputValues
        ) else { return }
        selectedValues = next.selectedValues
        selectedValue = next.selectedValue
        // Picking an option that owns a sheet opens it. The choice is
        // already recorded above; the sheet only presents, so nothing else is reported.
        let sheet = SelectOptionSheet.opened(by: option)
        if let sheet {
            sheetOption = sheet
        }
        advanceAfterPick(before: before, after: SelectOptionTap.isMultiSelect(block) ? next.selectedValues : [next.selectedValue], opensSheet: sheet != nil)
    }

    /// A pick that the block's `auto_advance` says moves the step on, after a beat so the pick is seen.
    /// A later pick replaces the pending advance, so a double tap advances once.
    private func advanceAfterPick(before: [String], after: [String], opensSheet: Bool, delay: Double = SelectAdvanceOnPick.delaySeconds) {
        guard let onAdvance, SelectAdvanceOnPick.shouldAdvance(block: block, before: before, after: after, opensSheet: opensSheet) else { return }
        // The author asked to confirm: the beat draws the pick, then the question; only its confirm advances.
        if let ask = SelectAdvanceOnPick.confirmation(block: block) {
            advanceTimer.schedule(after: delay) { pendingConfirmation = ask }
        } else {
            advanceTimer.schedule(after: delay, onAdvance)
        }
    }

    private func fontWeight(_ raw: String?) -> Font.Weight {
        switch raw {
        case "regular": return .regular
        case "medium": return .medium
        case "semibold": return .semibold
        case "bold": return .bold
        default: return .regular
        }
    }

    // MARK: - Grid (configurable columns with toggle icons, blur, tooltip)

    /// The padding inside a grid tile, each side. `option_height` includes it.
    static let gridCellPadding: CGFloat = 10

    @ViewBuilder
    private func gridSelectView(options: [InputOption], fieldId: String) -> some View {
        let cfg = block.field_config
        let accentHex = block.field_style?.fill_color
            ?? block.field_style?.focused_border_color
            ?? block.active_color
            ?? (AppDNA.brandAccentHex ?? "#6366F1")
        let fillCol = Color(hex: accentHex)
        let cornerR = CGFloat(block.field_style?.corner_radius ?? 10)

        let cfgOptBg = (cfg?["bg_color"]?.value as? String).map { Color(hex: $0) }
        let cfgOptText = (cfg?["text_color"]?.value as? String).map { Color(hex: $0) }
        let cfgOptBorder = (cfg?["border_color"]?.value as? String).map { Color(hex: $0) }
        let cfgSelectedBg = (cfg?["selected_bg_color"]?.value as? String).map { Color(hex: $0) }
        let cfgSelectedText = (cfg?["selected_text_color"]?.value as? String).map { Color(hex: $0) }

        let selectedBgCol = cfgSelectedBg ?? fillCol.opacity(0.15)
        let optionBg: Color = cfgOptBg
            ?? block.field_style?.background_color.map { Color(hex: $0) }
            ?? Color.clear
        // An option label nobody coloured takes its ink from the option's own fill, else from what is behind the field.
        let textCol: Color = cfgOptText
            ?? block.field_style?.text_color.map { Color(hex: $0) }
            ?? block.text_color.map { Color(hex: $0) }
            ?? block.style?.color.map { Color(hex: $0) }
            ?? unstyledOptionInk(fill: (cfg?["bg_color"]?.value as? String) ?? block.field_style?.background_color)
        let selectedTextCol: Color = cfgSelectedText ?? textCol
        let unselectedBorderCol: Color = cfgOptBorder
            ?? block.field_style?.border_color.map { Color(hex: $0) }
            // Neutral gray default (was accent fillCol@0.3 = the "purple-border bug").
            // Matches the other iOS field borders (#D1D5DB). Selected stays accent.
            ?? Color(hex: "#D1D5DB")

        // Grid configuration
        let colCount = max(Int((cfgDouble(cfg?["grid_columns"])) ?? 2), 1)
        let selectedBorderW = CGFloat((cfgDouble(cfg?["selected_border_width"])) ?? 2)
        let unselectedBorderW = CGFloat((cfgDouble(cfg?["unselected_border_width"])) ?? 1)
        let bgOpacity = CGFloat((cfgDouble(cfg?["background_opacity"])) ?? 1.0)
        let useBlur = (cfg?["blur_background"]?.value as? Bool) == true
        // Default toggle icons for grid (per-option overrides take priority)
        let defaultSelectedIcon = (cfg?["selected_icon"]?.value as? String)
        let defaultUnselectedIcon = (cfg?["unselected_icon"]?.value as? String)
        // Show toggle icon overlay (+/check badge). Position, size, and
        // colors are all configurable — previously hardcoded to top-right,
        // 20×20, accent fill.
        let showToggleIcon = (cfg?["show_toggle_icon"]?.value as? Bool) ?? (defaultSelectedIcon != nil)
        let toggleIconPositionKey = (cfg?["toggle_icon_position"]?.value as? String) ?? "top_trailing"
        let toggleBadgeAlignment: Alignment = {
            switch toggleIconPositionKey {
            case "top_leading": return .topLeading
            case "bottom_trailing": return .bottomTrailing
            case "bottom_leading": return .bottomLeading
            default: return .topTrailing
            }
        }()
        let toggleIconSize = CGFloat((cfgDouble(cfg?["toggle_icon_size"])) ?? 20)
        let toggleIconSelectedBg = (cfg?["toggle_icon_selected_bg_color"]?.value as? String).map { Color(hex: $0) }
        let toggleIconUnselectedBg = (cfg?["toggle_icon_unselected_bg_color"]?.value as? String).map { Color(hex: $0) }
        let toggleIconSelectedFg = (cfg?["toggle_icon_selected_fg_color"]?.value as? String).map { Color(hex: $0) }
        let toggleIconUnselectedFg = (cfg?["toggle_icon_unselected_fg_color"]?.value as? String).map { Color(hex: $0) }
        // Tooltip below grid
        let tooltipText = (cfg?["tooltip_text"]?.value as? String)
        let tooltipIcon = (cfg?["tooltip_icon"]?.value as? String) ?? "info.circle"

        // Grid layout: same configurable spacing + height as the stacked variant.
        // `fieldHeight(block)` respects the console "Height" control the same
        // way text/date inputs do.
        let optionSpacing = CGFloat((cfgDouble(cfg?["option_spacing"])) ?? 8)
        let optionHeight: CGFloat? = (cfgDouble(cfg?["option_height"]) ?? cfgDouble(cfg?["size"])).map { CGFloat($0) }
            ?? fieldHeight(block)

        // Block-level cell content alignment (default for every cell).
        // Individual options may override via option.cell_alignment.
        let blockCellAlignmentKey = (cfg?["grid_cell_alignment"]?.value as? String) ?? "center"
        // where the content sits up and down a tile taller than it (`GridCellVerticalAlignment`, centre unset).
        let cellVAlign = GridCellVerticalAlignment.vertical(cfg?.mapValues { $0.value })

        // Per-option image size for grid cells (previously hardcoded 40).
        // Falls through to 40 so existing flows look unchanged.
        let gridImageSize = CGFloat((cfgDouble(cfg?["option_image_size"])) ?? 40)

        // Block-level font-size defaults (parity with stackedSelectView + console preview).
        // The grid previously ignored block-level title/subtitle sizes. The preview shrinks
        // the grid title by 0.85 (OnboardingStepPreview ~3548) — match that here; subtitle
        // keeps the raw default (no factor).
        let defaultTitleSize = (cfgDouble(cfg?["title_font_size"])) ?? 15
        let defaultSubtitleSize = (cfgDouble(cfg?["subtitle_font_size"])) ?? 12

        VStack(spacing: optionSpacing) {
            // Manual grid — LazyVGrid clips wrapped text (ignores fixedSize for row height).
            let rowCount = (options.count + colCount - 1) / colCount
            ForEach(0..<rowCount, id: \.self) { rowIdx in
                HStack(spacing: optionSpacing) {
                    ForEach(0..<colCount, id: \.self) { colIdx in
                        let optIdx = rowIdx * colCount + colIdx
                        if optIdx < options.count {
                            let option = options[optIdx]
                            let isSelected = isMultiSelect
                                ? selectedValues.contains(option.resolvedValue)
                                : selectedValue == option.resolvedValue
                            let optBorderCol = (option.selected_border_color ?? globalSelectedBorderHex).map { Color(hex: $0) } ?? fillCol
                            let optUnselBorderCol = option.border_color.map { Color(hex: $0) } ?? unselectedBorderCol
                            let optUnselectedBg = option.bg_color.map { Color(hex: $0) } ?? optionBg
                            let optSelectedBg = option.selected_bg_color.map { Color(hex: $0) } ?? selectedBgCol
                            let optSelectedText = option.selected_text_color.map { Color(hex: $0) } ?? selectedTextCol

                            // Resolve cell alignment: per-option override → block default → center.
                            let cellAlignmentKey = option.cell_alignment ?? blockCellAlignmentKey
                            let cellHAlign: HorizontalAlignment = {
                                switch cellAlignmentKey {
                                case "leading", "left": return .leading
                                case "trailing", "right": return .trailing
                                default: return .center
                                }
                            }()
                            let cellFrameAlign = Alignment(horizontal: cellHAlign, vertical: cellVAlign)
                            let cellTextAlign: TextAlignment = {
                                switch cellAlignmentKey {
                                case "leading", "left": return .leading
                                case "trailing", "right": return .trailing
                                default: return .center
                                }
                            }()

                            Button {
                                toggleSelection(option: option, fieldId: fieldId)
                            } label: {
                                ZStack(alignment: toggleBadgeAlignment) {
                                    VStack(alignment: cellHAlign, spacing: 6) {
                                        // Image with optional overlay — respects
                                        // selected_image_url / unselected_image_url
                                        // when the option defines state variants.
                                        if let imgUrl = option.resolvedImageURL(isSelected: isSelected), let url = URL(string: imgUrl) {
                                            // Grid images keep fill/crop (unchanged) — option_image_scale
                                            // is a stacked-list control; pin "cover" so the shared helper's
                                            // new "contain" default doesn't letterbox grid cells.
                                            imageWithOverlay(url: url, option: option, isSelected: isSelected, size: gridImageSize, imageScale: "cover")
                                        }
                                        // Icon with state change (selected/unselected variants)
                                        if let icon = option.icon, !icon.isEmpty {
                                            let resolvedIcon = isSelected
                                                ? (option.selected_icon ?? defaultSelectedIcon ?? icon)
                                                : (option.unselected_icon ?? defaultUnselectedIcon ?? icon)
                                            if UIImage(systemName: resolvedIcon) != nil {
                                                Image(systemName: resolvedIcon)
                                                    .font(.title2)
                                                    .foregroundColor(isSelected ? optSelectedText : textCol)
                                            } else {
                                                Text(resolvedIcon).font(.title2)
                                            }
                                        }
                                        // Label + subtitle
                                        Text(option.label ?? "")
                                            // Grid title honors per-option title_font_weight (parity with the
                                            // stacked branch's optTitleWeight + Android's grid) — was weightless.
                                            .font(.system(size: CGFloat(option.title_font_size ?? defaultTitleSize * 0.85), weight: fontWeight(option.title_font_weight ?? globalTitleWeight)))
                                            // Grid title honors per-option title_color for the unselected state
                                            // (parity with the stacked branch + Android grid optTitleColor); the
                                            // selected state still wins via optSelectedText.
                                            .foregroundColor(isSelected ? optSelectedText : (option.title_color.map { Color(hex: $0) } ?? textCol))
                                            .multilineTextAlignment(cellTextAlign)
                                            .fixedSize(horizontal: false, vertical: true)
                                        if let sub = option.subtitle, !sub.isEmpty {
                                            Text(sub)
                                                .font(.system(size: CGFloat(option.subtitle_font_size ?? defaultSubtitleSize)))
                                                // Honor per-option subtitle_color when set (was hardcoded 0.65 alpha),
                                                // then block-level field_config.subtitle_color (parity with the stacked branch's
                                                // defaultSubtitleColor + the console preview), else the faded step text color.
                                                .foregroundColor(option.subtitle_color.map { Color(hex: $0) } ?? (cfg?["subtitle_color"]?.value as? String).map { Color(hex: $0) } ?? textCol.opacity(0.65))
                                                .multilineTextAlignment(cellTextAlign)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                    }
                                    // `option_height` is the TILE's height, padding included, as the console's
                                    // `min-height` on the border-box cell is: the content's minimum is 20 less (the
                                    // 10pt padding each side). It was the content's, so every tile drew 20pt taller.
                                    .frame(maxWidth: .infinity, minHeight: optionHeight.map { max(0, $0 - 2 * Self.gridCellPadding) }, maxHeight: .infinity, alignment: cellFrameAlign)
                                    .padding(Self.gridCellPadding)

                                    // Toggle icon badge. Position, size, and
                                    // colors driven by field_config so the
                                    // same grid can show a top-left "+" or a
                                    // bottom-right filled check on selected,
                                    // custom palette — not just the accent
                                    // color fallback.
                                    if showToggleIcon {
                                        let selIcon = option.selected_icon ?? defaultSelectedIcon ?? "checkmark"
                                        let unselIcon = option.unselected_icon ?? defaultUnselectedIcon ?? "plus"
                                        let badgeIcon = isSelected ? selIcon : unselIcon
                                        let badgeFg = isSelected
                                            ? (toggleIconSelectedFg ?? optSelectedText)
                                            : (toggleIconUnselectedFg ?? textCol.opacity(0.5))
                                        let badgeBg = isSelected
                                            ? (toggleIconSelectedBg ?? fillCol.opacity(0.2))
                                            : (toggleIconUnselectedBg ?? Color.clear)
                                        let glyphSize = toggleIconSize * 0.5
                                        Group {
                                            if UIImage(systemName: badgeIcon) != nil {
                                                Image(systemName: badgeIcon)
                                                    .font(.system(size: glyphSize, weight: .bold))
                                            } else {
                                                Text(badgeIcon).font(.system(size: glyphSize))
                                            }
                                        }
                                        .foregroundColor(badgeFg)
                                        .frame(width: toggleIconSize, height: toggleIconSize)
                                        .background(Circle().fill(badgeBg))
                                        .padding(6)
                                    }
                                }
                                .background {
                                    ZStack {
                                        if useBlur {
                                            RoundedRectangle(cornerRadius: cornerR)
                                                .fill(.ultraThinMaterial)
                                        }
                                        RoundedRectangle(cornerRadius: cornerR)
                                            .fill((isSelected ? optSelectedBg : optUnselectedBg).opacity(bgOpacity))
                                        RoundedRectangle(cornerRadius: cornerR)
                                            .strokeBorder(
                                                isSelected ? optBorderCol : optUnselBorderCol,
                                                lineWidth: isSelected ? selectedBorderW : unselectedBorderW
                                            )
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        } else {
                            Color.clear.frame(maxWidth: .infinity)
                        }
                    }
                }
                // One height per row, the tallest cell's: with `maxHeight: .infinity` on each cell, a date line that wraps in
                // one tile and not its neighbour no longer draws a ragged row (a 3-column sign grid, walked on a simulator).
                .fixedSize(horizontal: false, vertical: true)
            }

            // Tooltip below grid
            if let tooltip = tooltipText, !tooltip.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: tooltipIcon)
                        .font(.caption)
                        .foregroundColor(textCol.opacity(0.5))
                    Text(tooltip)
                        .font(.caption)
                        .foregroundColor(textCol.opacity(0.5))
                }
                .padding(.top, 4)
            }
        }
    }
}

/// Slider input for single numeric value.
struct FormInputSliderBlock: View {
    let block: ContentBlock
    @Binding var inputValues: [String: Any]

    @State private var value: Double = 50
    /// The value in the binding's base unit, unrounded, so a unit switched there and back is the same number.
    @State private var base: Double = 0
    // Per-step selection haptic (parity with the native Slider / Android's tick).
    @State private var sliderHaptic = UISelectionFeedbackGenerator()

    var body: some View {
        let fieldId = block.field_id ?? block.id
        // Editor authors min/max/step/default into field_config
        // (StepContentEditor :5411/:5415/:5419/:5427); top-level keys are never populated
        // for these blocks. Top-level first (back-compat), then field_config, then literal.
        let bound = UnitBinding.of(block)
        let boundUnit = bound.map { $0.selected(inputValues[$0.fieldId]) }
        let rawMin = boundUnit?.min ?? block.min_value ?? cfgDouble(block.field_config?["min_value"]) ?? 0
        let rawMax = boundUnit?.max ?? block.max_value_picker ?? cfgDouble(block.field_config?["max_value"]) ?? 100
        let rawStep = boundUnit?.step ?? block.step_value ?? cfgDouble(block.field_config?["step"]) ?? 1
        // field_config min/max/step are now authorable (were always 0...100);
        // clamp so the range can't violate ClosedRange (lower<=upper) or stall (step>0).
        let stepVal = rawStep > 0 ? rawStep : 1
        let minVal = min(rawMin, rawMax)
        let maxVal = max(rawMax, minVal + stepVal)
        let showValue = (block.field_config?["show_value"]?.value as? Bool) ?? true
        let unitStr = boundUnit.map { " \($0.label)" } ?? block.unit ?? ""
        // Device QA: custom slider so track_color (inactive/max track) + thumb_color
        // are honored — the native SwiftUI Slider's `.tint` colors only the
        // active/min track + thumb. The custom track keeps step-snapping, min/max
        // clamping and the value binding, with a Slider a11y proxy for VoiceOver.
        let trackCol = Color(hex: block.field_style?.track_color ?? block.track_color ?? "#E5E7EB")
        let thumbColor = Color(hex: block.field_style?.thumb_color ?? "#FFFFFF")
        let fillCol = Color(hex: block.field_style?.fill_color ?? block.active_color ?? (AppDNA.brandAccentHex ?? "#6366F1"))

        // What the user does (drag, VoiceOver): the base follows the value in the unit shown.
        let userValue = Binding<Double>(get: { value }, set: { v in
            value = v
            if let bound {
                let u = bound.selected(inputValues[bound.fieldId])
                base = measurementToBase(v, u)
                UnitBinding.store(v, unit: u, fieldId: fieldId, into: &inputValues)
            }
        })

        VStack(alignment: .leading, spacing: 6) {
            // `field_config.slider_style: "ruler"`: a large value over a sliding tick ruler (RulerSlider.swift).
            if RulerSlider.isRuler(block) {
                RulerSliderBody(
                    value: userValue, minVal: minVal, maxVal: maxVal, step: stepVal, unit: unitStr,
                    accent: fillCol, tickColor: Color(hex: block.field_style?.track_color ?? block.track_color ?? "#9CA3AF"),
                    label: AnyView(formFieldLabel(block)),
                    onStep: { sliderHaptic.selectionChanged(); sliderHaptic.prepare() }
                )
            } else {
            if SliderHeadline.isHeadline(block.field_config?.mapValues { $0.value }) {
                // flows10 — `slider_style: "headline"`: the label and the value large and centred above the track,
                // then up to three stop icons, the one nearest the value highlighted (SliderHeadline).
                let fc = block.field_config?.mapValues { $0.value }
                let stops = SliderHeadline.stopIcons(fc)
                let active = SliderHeadline.activeStop(value: value, min: minVal, max: maxVal, count: stops.count)
                let activeHex = (fc?["stop_icon_active_color"] as? String) ?? block.field_style?.fill_color ?? block.active_color ?? (AppDNA.brandAccentHex ?? "#6366F1")
                VStack(spacing: 12) {
                    formFieldLabel(block).frame(maxWidth: .infinity, alignment: .center)
                    Text(SliderHeadline.valueText(value, step: stepVal, unit: unitStr))
                        .font(.system(size: CGFloat(SliderHeadline.valueFontSize(fc)), weight: .bold))
                        .monospacedDigit()
                        .foregroundColor((fc?["value_color"] as? String).map { Color(hex: $0) } ?? .primary)
                        // `leading-none`, as the console draws the value: one line exactly the font size, the glyphs
                        // centred in it (the natural line is ~1.19 x the size).
                        .frame(height: CGFloat(SliderHeadline.valueLineHeight(fc)))
                        .accessibilityIdentifier("slider.headline_value")
                    if !stops.isEmpty {
                        HStack(spacing: 0) {
                            ForEach(Array(stops.enumerated()), id: \.offset) { i, ref in
                                if i > 0 { Spacer(minLength: 0) }
                                let on = i == active
                                Group {
                                    if ref.library == "image" {
                                        // an image stop, at the stop size, as authored (never tinted).
                                        BundledAsyncImage(url: URL(string: ref.name ?? "")) { img in img.resizable().scaledToFit() } placeholder: { Color.clear }
                                            .frame(width: SliderHeadline.stopSize(fc), height: SliderHeadline.stopSize(fc))
                                    } else {
                                        IconView(ref: IconReference(library: ref.library, name: ref.name, color: on ? activeHex : nil),
                                                 size: SliderHeadline.stopSize(fc))
                                            .foregroundColor(.primary)
                                    }
                                }
                                    .opacity(on ? 1 : SliderHeadline.inactiveStopOpacity(fc))
                                    .frame(width: SliderHeadline.stopSize(fc) + 8, height: SliderHeadline.stopSize(fc) + 8)
                                    .accessibilityIdentifier(on ? "slider.stop_active" : "slider.stop")
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(maxWidth: .infinity)
                // 6 here + the column's 6 = the console's 12 from the stops to the track.
                .padding(.bottom, SliderHeadline.trackGap - 6)
            } else {
            HStack {
                formFieldLabel(block)
                Spacer()
                if showValue {
                    // Decide the label format by the STEP, not the value. One decimal
                    // for ANY fractional step (was step<1, so a step of 2.5 truncated to "2";
                    // now "2.5" matching Android). Integer branch uses floor(x+0.5) — EXACTLY Kotlin
                    // roundToInt (Math.round, half toward +inf) — so it matches Android for every value
                    // incl. NEGATIVE ties (Int(v.rounded()) is half-AWAY-from-zero, which split
                    // -2.5 into iOS "-3" vs Android "-2" for a whole step with a fractional min).
                    let formatted = (stepVal > 0 && stepVal.truncatingRemainder(dividingBy: 1) != 0)
                        ? String(format: "%.1f", value) : "\(Int((value + 0.5).rounded(.down)))"
                    Text("\(formatted)\(unitStr)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(fillCol)
                }
            }
            }

            // A headline slider's own thumb size and drop shadow (`slider_thumb_size`, `slider_thumb_shadow_*`); unset keeps
            // the 24-point thumb and its faint shadow.
            let headlineFc: [String: Any]? = SliderHeadline.isHeadline(block.field_config?.mapValues { $0.value })
                ? block.field_config?.mapValues { $0.value } : nil
            let thumbD: CGFloat = SliderHeadline.thumbSize(headlineFc) ?? 24
            let thumbShadow = SliderHeadline.thumbShadow(headlineFc)
            // A headline slider's track takes only its own 4 points of layout (as the console lays it out): the thumb and a
            // 44-point touch area overhang it. Every other slider keeps its row.
            let isHeadline: Bool = headlineFc != nil
            let rowHeight: CGFloat = max(isHeadline ? SliderHeadline.touchHeight : 24, thumbD)
            let overhang: CGFloat = isHeadline ? (rowHeight - SliderHeadline.trackHeight) / 2 : 0
            GeometryReader { geo in
                let w = max(geo.size.width, 1)
                let frac = maxVal > minVal ? CGFloat((value - minVal) / (maxVal - minVal)) : 0
                let clampedFrac = max(0, min(1, frac))
                ZStack(alignment: .leading) {
                    Capsule().fill(trackCol).frame(height: 4)
                    Capsule().fill(fillCol).frame(width: w * clampedFrac, height: 4)
                    Circle().fill(thumbColor)
                        .frame(width: thumbD, height: thumbD)
                        .shadow(color: thumbShadow.map { Color(hex: $0.color) } ?? .black.opacity(0.15),
                                radius: thumbShadow.map { CGFloat($0.blur / 2) } ?? 2,
                                x: thumbShadow.map { CGFloat($0.x) } ?? 0,
                                y: thumbShadow.map { CGFloat($0.y) } ?? 1)
                        // the headline thumb is centred on its value at both ends too, past the track's end, as in the console.
                        .offset(x: isHeadline ? w * clampedFrac - thumbD / 2 : max(0, min(w - thumbD, w * clampedFrac - thumbD / 2)))
                        .accessibilityIdentifier("slider.thumb")
                }
                .frame(height: rowHeight)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { g in
                            let f = Double(max(0, min(1, g.location.x / w)))
                            let raw = minVal + f * (maxVal - minVal)
                            // MIN-anchored snapping (reachable = min + k·step) — matches
                            // the native iOS Slider(step:) + Android Slider(steps:), which
                            // both anchor at minVal, not at 0.
                            let snapped = minVal + ((raw - minVal) / stepVal).rounded() * stepVal
                            let clamped = max(minVal, min(maxVal, snapped))
                            if clamped != value {
                                userValue.wrappedValue = clamped
                                // inputValues is written by .onChange(of: value) below —
                                // the single sink that also catches the a11y proxy.
                                sliderHaptic.selectionChanged()   // per-step tick (parity)
                                sliderHaptic.prepare()
                            }
                        }
                )
            }
            .frame(height: rowHeight)
            // a headline slider's track (and thumb) inset from each side; the stop row keeps the full width.
            .padding(.horizontal, SliderHeadline.isHeadline(block.field_config?.mapValues { $0.value })
                     ? SliderHeadline.trackInset(block.field_config?.mapValues { $0.value }) : 0)
            .accessibilityIdentifier("slider.track")
            .accessibilityRepresentation {
                Slider(value: userValue, in: minVal...maxVal, step: stepVal)
            }
            .padding(.vertical, -overhang)
            }
        }
        // Single persistence sink — catches drag AND the VoiceOver accessibility
        // Slider proxy (which mutates `value` without firing the DragGesture).
        // Restores the catch-all the native Slider's .onChange used to provide.
        .onChange(of: value) { newValue in
            // Bound: every write below stores the number with its unit. Reading it here as an edit would mistake the first
            // value (or a converted one) for the user's when the choice sets its own default in the same update.
            if bound == nil { inputValues[fieldId] = newValue }
        }
        // The choice picked another unit: convert, and store the number with the unit it is now shown in.
        .onChange(of: boundUnit?.id) { newId in
            guard let bound, let u = bound.units.first(where: { $0.id == newId }) else { return }
            value = bound.shown(base, u)
            UnitBinding.store(value, unit: u, fieldId: fieldId, into: &inputValues)
        }
        .onAppear {
            sliderHaptic.prepare()
            if let bound, let u = boundUnit {
                base = bound.initialBase(saved: inputValues[fieldId], savedUnit: inputValues["\(fieldId)_unit"],
                                         defaultValue: block.default_picker_value ?? cfgDouble(block.field_config?["default_value"]))
                value = bound.shown(base, u)
                UnitBinding.store(value, unit: u, fieldId: fieldId, into: &inputValues)
            } else if let saved = inputValues[fieldId] as? Double { value = saved }
            else { value = block.default_picker_value ?? cfgDouble(block.field_config?["default_value"]) ?? minVal; inputValues[fieldId] = value }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Toggle (switch) input.
/**
 flows10 — the input_toggle's inline label: `field_style.label_font_size` (15, the size `.subheadline` draws),
 `label_font_weight` and `label_color`. Unset draws the label as it shipped (`.subheadline`, the platform's text
 colour). Twin of Android `ToggleLabelStyle` and the console's `toggleLabelStyle`; shared fixture
 `dto_parsing/toggle_label_style`.
 */
struct ToggleLabelStyle: Equatable {
    static let defaultSize: Double = 15
    let size: Double
    /// The canonical weight name, nil = the platform's regular.
    let weight: String?
    let color: String?
    /// Whether anything is authored (else the shipped `.subheadline` is drawn untouched).
    var isAuthored: Bool { size != Self.defaultSize || weight != nil || color != nil }

    init(_ style: FormFieldBlockStyle?) {
        size = style?.label_font_size.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? Self.defaultSize
        weight = Self.canonical(formFontWeight(style?.label_font_weight))
        color = style?.label_color.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
    }

    static func canonical(_ w: UIFont.Weight?) -> String? {
        switch w {
        case .thin?: return "thin"
        case .light?: return "light"
        case .regular?: return "regular"
        case .medium?: return "medium"
        case .semibold?: return "semibold"
        case .bold?: return "bold"
        case .heavy?: return "heavy"
        case .black?: return "black"
        default: return nil
        }
    }

    var fontWeight: Font.Weight {
        switch weight {
        case "thin": return .thin
        case "light": return .light
        case "medium": return .medium
        case "semibold": return .semibold
        case "bold": return .bold
        case "heavy": return .heavy
        case "black": return .black
        default: return .regular
        }
    }

    /// The one-line summary the shared fixture compares across the three renderers.
    var summary: String {
        let sz = size.rounded() == size ? String(Int(size)) : String(size)
        return "\(sz)|\(weight ?? "-")|\(color ?? "-")"
    }
}

struct FormInputToggleBlock: View {
    let block: ContentBlock
    @Binding var inputValues: [String: Any]

    @State private var isOn: Bool = false

    var body: some View {
        let fieldId = block.field_id ?? block.id
        let onColor = Color(hex: block.field_style?.toggle_on_color ?? (AppDNA.brandAccentHex ?? "#6366F1"))
        // Device QA (2026-08-03): toggle_off_color + thumb_color were decoded but the native
        // SwiftUI Toggle only exposes `.tint` (the on-track). Use a custom capsule toggle so all
        // three colors apply, with `.accessibilityRepresentation` preserving the native Switch a11y.
        // Parity with Android SwitchDefaults.colors(checked/unchecked track+thumb).
        let offColor = Color(hex: block.field_style?.toggle_off_color ?? "#E5E5EA")
        let thumbColor = Color(hex: block.field_style?.thumb_color ?? "#FFFFFF")
        let label = block.field_label ?? block.toggle_label ?? ""

        let labelStyle = ToggleLabelStyle(block.field_style)
        let sides = ToggleSideLabels(block.field_config?.mapValues { $0.value })

        let knob = ZStack(alignment: isOn ? .trailing : .leading) {
            Capsule().fill(isOn ? onColor : offColor).frame(width: 51, height: 31)
            Circle().fill(thumbColor).frame(width: 27, height: 27).padding(2)
                .shadow(color: .black.opacity(0.15), radius: 1, y: 1)
        }
        .animation(.spring(response: 0.2, dampingFraction: 0.75), value: isOn)
        .contentShape(Rectangle())
        .onTapGesture { isOn.toggle() }
        .accessibilityRepresentation { Toggle(label, isOn: $isOn) }

        Group {
            if let offLabel = sides?.offLabel {
                // `field_config.label_off`: a two-sided switch, "Imperial (o) Metric", centred. The side the switch
                // selects is drawn in the label's colour and weight; the other side in `inactive_label_color`.
                HStack(spacing: 12) {
                    sideLabel(offLabel, active: !isOn, style: labelStyle, sides: sides)
                        .onTapGesture { isOn = false }
                    knob
                    sideLabel(label, active: isOn, style: labelStyle, sides: sides)
                        .onTapGesture { isOn = true }
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .accessibilityIdentifier("input_toggle.sides")
            } else {
                HStack {
                    // flows10 — the label's authored size / weight / colour; unset is the shipped `.subheadline`.
                    if labelStyle.isAuthored {
                        Text(label)
                            .font(.system(size: CGFloat(labelStyle.size), weight: labelStyle.fontWeight))
                            .foregroundColor(labelStyle.color.map { Color(hex: $0) } ?? Color.primary)
                    } else {
                        Text(label)
                            .font(.subheadline)
                    }
                    Spacer()
                    knob
                }
            }
        }
        // Persist on ANY change to isOn — covers the visual tap AND the VoiceOver
        // accessibilityRepresentation Toggle (which flips $isOn without firing the
        // tap gesture). Persisting only in onTapGesture dropped a11y toggles.
        .onChange(of: isOn) { newValue in
            inputValues[fieldId] = newValue
        }
        .onAppear {
            if let saved = inputValues[fieldId] as? Bool { isOn = saved }
            // Honor field_config.default_value first (parity with Android, which falls
            // back to field_config["default_value"] as Boolean), then block.toggle_default.
            else { isOn = (block.field_config?["default_value"]?.value as? Bool) ?? block.toggle_default ?? false; inputValues[fieldId] = isOn }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension FormInputToggleBlock {
    /// One side of a two-sided switch: the label's size; the selected side in the label's weight (semibold unset) and
    /// colour (the platform's text colour unset), the other side regular in `inactive_label_color`.
    @ViewBuilder
    func sideLabel(_ text: String, active: Bool, style: ToggleLabelStyle, sides: ToggleSideLabels?) -> some View {
        Text(text)
            .font(.system(size: CGFloat(style.size), weight: active ? (style.weight == nil ? .semibold : style.fontWeight) : .regular))
            .foregroundColor(active ? (style.color.map { Color(hex: $0) } ?? Color.primary) : Color(hex: sides?.inactiveColor ?? ToggleSideLabels.defaultInactiveColor))
    }
}

/// `field_config.label_off` on an `input_toggle`: the label drawn on the switch's OFF side, which turns the row into a
/// centred two-sided switch ("Imperial (o) Metric"; `field_label` is the ON side). `inactive_label_color` colours the
/// side not selected. Twins: Android `ToggleSideLabels`, console `toggleSideLabels`; fixture `dto_parsing/toggle_side_labels`.
struct ToggleSideLabels: Equatable {
    static let defaultInactiveColor = "#C7C7CC"
    let offLabel: String
    let inactiveColor: String

    /// nil when `label_off` is absent, blank or not a string (the row keeps today's label-and-switch look).
    init?(_ cfg: [String: Any]?) {
        guard let raw = cfg?["label_off"] as? String else { return nil }
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        offLabel = t
        let c = (cfg?["inactive_label_color"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        inactiveColor = (c?.isEmpty ?? true) ? Self.defaultInactiveColor : c!
    }
}

/// One consent of an Agreement that holds several: its own checkbox, copy and colours (each falling back to the
/// block's), its answer stored as a Bool under `<field_id>.<consent_id>`.
struct ConsentRow: View {
    let block: ContentBlock
    let consent: AgreementConsents.Consent
    @Binding var inputValues: [String: Any]
    @State private var isChecked = false

    private func cfg(_ key: String) -> String? { block.field_config?[key]?.value as? String }

    var body: some View {
        let key = AgreementConsents.key(fieldId: block.field_id ?? block.id, consentId: consent.id)
        let checkboxColor = Color(hex: consent.checkboxColor ?? cfg("checkbox_color") ?? (AppDNA.brandAccentHex ?? "#6366F1"))
        let borderColor = Color(hex: consent.checkboxBorderColor ?? cfg("checkbox_border_color") ?? "#C7C7CC")
        let checkmarkColor = Color(hex: cfg("checkmark_color") ?? "#FFFFFF")
        let textColor = Color(hex: consent.textColor ?? cfg("text_color") ?? "#8E8E93")
        let linkColor = Color(hex: consent.linkColor ?? cfg("link_color") ?? (AppDNA.brandAccentHex ?? "#6366F1"))
        // the authored checkbox size, corner and copy size (`AgreementLook`); unset keeps 22, 6 and the footnote style.
        let look = AgreementLook.resolve(block: block)
        HStack(alignment: .top, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: CGFloat(look.checkboxRadius)).fill(isChecked ? checkboxColor : Color.clear)
                RoundedRectangle(cornerRadius: CGFloat(look.checkboxRadius)).stroke(isChecked ? checkboxColor : borderColor, lineWidth: 1.5)
                if isChecked {
                    Image(systemName: "checkmark").font(.system(size: CGFloat(look.checkboxSize * 12 / 22), weight: .bold)).foregroundColor(checkmarkColor)
                }
            }
            .frame(width: CGFloat(look.checkboxSize), height: CGFloat(look.checkboxSize))
            .contentShape(Rectangle())
            .onTapGesture { isChecked.toggle() }
            .accessibilityRepresentation { Toggle(consent.text, isOn: $isChecked) }
            .accessibilityIdentifier("agreement.consent.\(consent.id)")
            Text(MarkdownText.attributed(consent.text, linkColor: linkColor, textColor: textColor, underlineMarkers: false,
                                         linkUnderline: LinkUnderline.resolve(block: block), baseFont: look.font))
                .font(look.font)
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(ConsentLabelTap { isChecked.toggle() })
        }
        .onChange(of: isChecked) { inputValues[key] = $0 }
        .onAppear {
            if let saved = inputValues[key] as? Bool { isChecked = saved }
            else { isChecked = consent.defaultChecked; inputValues[key] = isChecked }
        }
    }
}

/// Device QA (2026-08-04, s1) — standalone consent / agreement element: a tappable checkbox +
/// a rich label whose `[terms](url)` / `[privacy](url)` markdown links open natively (SwiftUI
/// `Text(AttributedString)` renders `.link` runs tappable). Persists a Bool to `inputValues[field_id]`;
/// when `field_required` is set, `RequiredFieldGate` gates the CTA until the box is checked.
/// All authoring config travels through `field_config` (parity with the Android `AgreementBlock`
/// composable and the console editor keys).
struct AgreementBlock: View {
    let block: ContentBlock
    @Binding var inputValues: [String: Any]

    @State private var isChecked: Bool = false

    var body: some View {
        let consents = AgreementConsents.parse(block.field_config?["consents"]?.value)
        if consents.isEmpty {
            singleConsent
        } else {
            // Up to five consents, one under another, each its own checkbox, copy, colours and Required.
            VStack(alignment: .leading, spacing: 12) {
                ForEach(consents, id: \.id) { consent in
                    ConsentRow(block: block, consent: consent, inputValues: $inputValues)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var singleConsent: some View {
        let fieldId = block.field_id ?? block.id
        let checkboxColor = Color(hex: (block.field_config?["checkbox_color"]?.value as? String) ?? (AppDNA.brandAccentHex ?? "#6366F1"))
        let borderColor = Color(hex: (block.field_config?["checkbox_border_color"]?.value as? String) ?? "#C7C7CC")
        let checkmarkColor = Color(hex: (block.field_config?["checkmark_color"]?.value as? String) ?? "#FFFFFF")
        let textColor = Color(hex: (block.field_config?["text_color"]?.value as? String) ?? "#8E8E93")
        let linkColor = Color(hex: (block.field_config?["link_color"]?.value as? String) ?? (AppDNA.brandAccentHex ?? "#6366F1"))
        let agreementText = (block.field_config?["agreement_text"]?.value as? String)
            ?? block.text
            ?? "I agree to the [Terms of Service](https://example.com/terms) and [Privacy Policy](https://example.com/privacy)."
        // the authored checkbox size, corner and copy size (`AgreementLook`); unset keeps 22, 6 and the footnote style.
        let look = AgreementLook.resolve(block: block)

        HStack(alignment: .top, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: CGFloat(look.checkboxRadius))
                    .fill(isChecked ? checkboxColor : Color.clear)
                RoundedRectangle(cornerRadius: CGFloat(look.checkboxRadius))
                    .stroke(isChecked ? checkboxColor : borderColor, lineWidth: 1.5)
                if isChecked {
                    Image(systemName: "checkmark")
                        .font(.system(size: CGFloat(look.checkboxSize * 12 / 22), weight: .bold))
                        .foregroundColor(checkmarkColor)
                }
            }
            .frame(width: CGFloat(look.checkboxSize), height: CGFloat(look.checkboxSize))
            .contentShape(Rectangle())
            .onTapGesture { isChecked.toggle() }
            .accessibilityRepresentation { Toggle(agreementText, isOn: $isChecked) }

            agreementLabel(agreementText, linkColor: linkColor, textColor: textColor)
                .modifier(ConsentLabelTap { isChecked.toggle() })
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Persist on any change (visual tap OR the a11y Toggle representation).
        .onChange(of: isChecked) { newValue in inputValues[fieldId] = newValue }
        .onAppear {
            if let saved = inputValues[fieldId] as? Bool { isChecked = saved }
            else { isChecked = (block.field_config?["default_checked"]?.value as? Bool) ?? false; inputValues[fieldId] = isChecked }
        }
    }

    @ViewBuilder
    private func agreementLabel(_ text: String, linkColor: Color, textColor: Color) -> some View {
        let look = AgreementLook.resolve(block: block)
        if #available(iOS 15.0, *) {
            // Parsed per line so a `\n` in the consent copy is preserved (as rich_text); no `++underline++`.
            Text(MarkdownText.attributed(text, linkColor: linkColor, textColor: textColor, underlineMarkers: false,
                                         linkUnderline: LinkUnderline.resolve(block: block), baseFont: look.font))
                .font(look.font)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text(text)
                .font(look.font)
                .foregroundColor(textColor)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Stepper input for incrementing/decrementing numeric value.
struct FormInputStepperBlock: View {
    let block: ContentBlock
    @Binding var inputValues: [String: Any]

    @State private var value: Int = 0
    @State private var base: Double = 0

    var body: some View {
        let fieldId = block.field_id ?? block.id
        // Editor authors min/max/step into field_config for the stepper
        // (StepContentEditor :5388/:5392/:5396); top-level keys are never populated.
        let bound = UnitBinding.of(block)
        let boundUnit = bound.map { $0.selected(inputValues[$0.fieldId]) }
        let rawMin = Int(boundUnit?.min ?? block.min_value ?? cfgDouble(block.field_config?["min_value"]) ?? 0)
        let rawMax = Int(boundUnit?.max ?? block.max_value_picker ?? cfgDouble(block.field_config?["max_value"]) ?? 100)
        let rawStep = Int(boundUnit?.step ?? block.step_value ?? cfgDouble(block.field_config?["step"]) ?? 1)
        // Clamp the now-authorable range (min<max, step>0) to guard the ClosedRange.
        let stepVal = rawStep > 0 ? rawStep : 1
        let minVal = min(rawMin, rawMax)
        let maxVal = max(rawMax, minVal + stepVal)
        let unitStr = boundUnit.map { " \($0.label)" } ?? block.unit ?? ""

        let userValue = Binding<Int>(get: { value }, set: { v in
            value = v
            if let bound {
                let u = bound.selected(inputValues[bound.fieldId])
                base = measurementToBase(Double(v), u)
                UnitBinding.store(Double(v), unit: u, fieldId: fieldId, into: &inputValues)
            }
        })

        VStack(alignment: .leading, spacing: 6) {
            formFieldLabel(block)

            Stepper(value: userValue, in: minVal...maxVal, step: stepVal) {
                Text("\(value)\(unitStr)")
                    .font(.body.weight(.medium))
            }
            .onChange(of: value) { newValue in
                if bound == nil { inputValues[fieldId] = newValue }
            }
        }
        .onChange(of: boundUnit?.id) { newId in
            guard let bound, let u = bound.units.first(where: { $0.id == newId }) else { return }
            value = Int(bound.shown(base, u))
            UnitBinding.store(Double(value), unit: u, fieldId: fieldId, into: &inputValues)
        }
        .onAppear {
            if let bound, let u = boundUnit {
                base = bound.initialBase(saved: inputValues[fieldId], savedUnit: inputValues["\(fieldId)_unit"],
                                         defaultValue: block.default_picker_value ?? cfgDouble(block.field_config?["default_value"]))
                value = Int(bound.shown(base, u))
                UnitBinding.store(Double(value), unit: u, fieldId: fieldId, into: &inputValues)
            } else if let saved = inputValues[fieldId] as? Int { value = saved }
            else { value = Int(block.default_picker_value ?? cfgDouble(block.field_config?["default_value"]) ?? Double(minVal)); inputValues[fieldId] = value }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Segmented picker input.
/// A segmented answer's label wraps to at most this many lines, then is cut. Mirrors Android `SEGMENTED_LABEL_MAX_LINES`
/// and the console's `SEGMENTED_LABEL_MAX_LINES`, which warns when a label will not fit.
let segmentedLabelMaxLines = 2

struct FormInputSegmentedBlock: View {
    let block: ContentBlock
    @Binding var inputValues: [String: Any]

    @State private var selectedValue: String = ""

    /// The one authored key that decides whether this is a segmented control at all.
    /// See `SegmentedPresentation`: a Select presentation renders through the Select, which draws
    /// all seven of them; absent / `segmented` / unknown keeps the control, as before.
    private var displayStyle: String? {
        block.field_config?["display_style"]?.value as? String
    }

    var body: some View {
        if SegmentedPresentation.drawsSegmentedControl(displayStyle: displayStyle) {
            segmentedControl
        } else {
            FormInputSelectBlock(block: block, inputValues: $inputValues)
        }
    }

    /// An author's default answer beats the first-option rule and applies to a required question too (`SelectDefault`).
    private func initialAnswer(fieldId: String, options: [InputOption]) -> String? {
        SelectDefault.initial(
            current: inputValues[fieldId],
            optionValues: options.map(\.resolvedValue),
            defaultValue: block.field_config?["default_value"]?.value,
            multi: false,
            maxSelections: nil,
            required: block.field_required == true,
            firstOptionRule: true
        ) as? String
    }

    @ViewBuilder
    private var segmentedControl: some View {
        let fieldId = block.field_id ?? block.id
        let options = block.field_options ?? []

        VStack(alignment: .leading, spacing: 6) {
            formFieldLabel(block)

            // Drawn here rather than with a segmented `Picker`, whose selected segment ignores `.tint` and stays the
            // system grey. The selected segment fills with field_style.fill_color ?? active_color ?? brand, as on Android.
            let fillHex = block.field_style?.fill_color ?? block.active_color ?? (AppDNA.brandAccentHex ?? "#6366F1")
            // A long answer wraps to at most two lines, centred, then is cut, and every
            // segment is as tall as the tallest: the cells take the row's full height, which `fixedSize` makes the
            // tallest label's. It used to be one line shrunk to 80% and then cut, so the answer could not be read.
            HStack(spacing: 0) {
                ForEach(options) { option in
                    let isSelected = selectedValue == option.resolvedValue
                    Button { selectedValue = option.resolvedValue } label: {
                        Text(option.label ?? "")
                            .font(.system(size: 14, weight: isSelected ? .semibold : .regular))
                            .foregroundColor(isSelected ? (UnstyledInk.onFill(fillHex) ?? .white) : Color.primary.opacity(0.7))
                            .lineLimit(segmentedLabelMaxLines)
                            .truncationMode(.tail)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 4)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .padding(.vertical, 10)
                            .background(isSelected ? Color(hex: fillHex) : Color.clear)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.3), lineWidth: 1))
            .onChange(of: selectedValue) { newValue in
                // A resync to "nothing selected" (below) must not write an empty answer back.
                if newValue.isEmpty && inputValues[fieldId] == nil { return }
                inputValues[fieldId] = newValue
            }
        }
        .onAppear {
            if let saved = inputValues[fieldId] as? String, !saved.isEmpty { selectedValue = saved }
            else if selectedValue.isEmpty, let first = initialAnswer(fieldId: fieldId, options: options) {
                selectedValue = first
                inputValues[fieldId] = first
                if let option = options.first(where: { $0.resolvedValue == first }) { SelectedOptionStore.shared.record(fieldId: fieldId, option: option) }
            }
        }
        // Options that arrive only after pending ends (empty → non-empty) get the same
        // rule `.onAppear` applied, when nothing is selected yet.
        .onChange(of: options.isEmpty) { isEmpty in
            guard !isEmpty, selectedValue.isEmpty,
                  let first = initialAnswer(fieldId: fieldId, options: options) else { return }
            selectedValue = first
            inputValues[fieldId] = first
            if let option = options.first(where: { $0.resolvedValue == first }) { SelectedOptionStore.shared.record(fieldId: fieldId, option: option) }
        }
        // The step cleared a selection its rendered options no longer contain: the
        // view's selected state follows it (same resync as the Select). An unrecognised value type
        // leaves the view alone (no "" write-back over a host-patched answer).
        .onChange(of: selectionSignature(inputValues[fieldId])) { _ in
            if let single = SelectionResync.single(inputValues[fieldId]) { selectedValue = single }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Star rating input (form variant -- reuses rating block logic).
struct FormInputRatingBlock: View {
    let block: ContentBlock
    @Binding var inputValues: [String: Any]

    @State private var selectedRating: Double = 0

    var body: some View {
        let fieldId = block.field_id ?? block.id
        // Editor writes these into field_config (StepContentEditor:6312)
        // and Android promotes field_config→top-level; iOS read top-level only → all 4 dead.
        // Read field_config first, fall back to the top-level fields for back-compat.
        let cfg = block.field_config
        let fcInt: (String) -> Int? = { key in
            (cfg?[key]?.value as? Int) ?? (cfg?[key]?.value as? Double).map { Int($0) }
        }
        let fcStr: (String) -> String? = { key in cfg?[key]?.value as? String }
        let fcBool: (String) -> Bool? = { key in cfg?[key]?.value as? Bool }
        let maxStars = max(1, fcInt("max_stars") ?? block.max_stars ?? 5)  // clamp ≥1 — a field_config 0/negative would trap ForEach(1...maxStars)
        let starSz = CGFloat(fcInt("star_size").map { Double($0) } ?? block.star_size ?? 32)
        let filledCol = Color(hex: fcStr("filled_color") ?? block.filled_color ?? block.field_style?.fill_color ?? "#FBBF24")
        let emptyCol = Color(hex: fcStr("empty_color") ?? block.empty_color ?? "#D1D5DB")
        // Honor allow_half (Android already renders halves via
        // block.allow_half). Read field_config first like the other rating keys, fall
        // back to top-level. Half-star render mirrors the standalone RatingFieldView.
        let allowHalf = fcBool("allow_half") ?? block.allow_half ?? false

        VStack(alignment: .leading, spacing: 6) {
            formFieldLabel(block)

            HStack(spacing: 4) {
                ForEach(1...maxStars, id: \.self) { index in
                    let starState: Double = {
                        if selectedRating >= Double(index) { return 1.0 }
                        if allowHalf && selectedRating >= Double(index) - 0.5 { return 0.5 }
                        return 0.0
                    }()
                    Image(systemName: starState == 1.0 ? "star.fill" : (starState == 0.5 ? "star.leadinghalf.filled" : "star"))
                        .font(.system(size: starSz))
                        .foregroundColor(starState > 0 ? filledCol : emptyCol)
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onEnded { dg in
                                    let isLeftHalf = dg.location.x < starSz / 2
                                    let raw: Double = (allowHalf && isLeftHalf) ? Double(index) - 0.5 : Double(index)
                                    selectedRating = allowHalf ? raw : Double(Int(raw))
                                    inputValues[fieldId] = selectedRating
                                }
                        )
                }
            }
        }
        .onAppear {
            let fieldId = block.field_id ?? block.id
            if let saved = inputValues[fieldId] as? Double { selectedRating = saved }
            else { selectedRating = block.default_rating ?? 0 }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Range-slider value-label formatter: one decimal for ANY fractional step (
/// was step<1, so a step of 2.5 truncated to "2"; now "2.5", matching Android + the single slider).
/// Integer branch uses floor(v+0.5) — EXACTLY Kotlin roundToInt (half toward +inf) — so it matches
/// Android for every value incl. negative ties (v.rounded() is half-away-from-zero, splitting
/// -2.5 into iOS "-3" vs Android "-2").
private func rangeSliderValueText(_ v: Double, _ step: Double) -> String {
    (step > 0 && step.truncatingRemainder(dividingBy: 1) != 0)
        ? String(format: "%.1f", v) : "\(Int((v + 0.5).rounded(.down)))"
}

/// Range slider (dual-thumb) input.
struct FormInputRangeSliderBlock: View {
    let block: ContentBlock
    @Binding var inputValues: [String: Any]

    @State private var lowValue: Double = 0
    @State private var highValue: Double = 100

    var body: some View {
        let fieldId = block.field_id ?? block.id
        // Editor authors min/max into field_config for the range slider
        // (StepContentEditor :5411/:5415); top-level keys are never populated.
        let rawMin = block.min_value ?? cfgDouble(block.field_config?["min_value"]) ?? 0
        let rawMax = block.max_value_picker ?? cfgDouble(block.field_config?["max_value"]) ?? 100
        // Clamp the now-authorable range so minVal...maxVal can't trap (min<max).
        let minVal = min(rawMin, rawMax)
        let maxVal = max(rawMax, minVal + 1)
        // Honor the authored step (default 1.0) like the single slider + Android, which
        // snap both thumbs to the step grid. iOS ignored step here entirely → captured continuous values
        // (33.7) while Android snapped (34.0). The console writes the step under field_config["step"]
        // (NOT "step_value"). CLAMP > 0 like every sibling slider: the console number input has no min,
        // so a cleared/negative step yields 0, and `Slider(step: 0)` computes NaN → corrupt {min,max}
        // response + a potential fatal NaN→Int. Android already guards `step > 0`.
        let stepVal: Double = { let s = block.step_value ?? cfgDouble(block.field_config?["step"]) ?? 1; return s > 0 ? s : 1 }()
        let unitStr = block.unit ?? ""
        let fillCol = Color(hex: block.field_style?.fill_color ?? block.active_color ?? (AppDNA.brandAccentHex ?? "#6366F1"))
        // Device QA — custom track so track_color (inactive track) + thumb_color are honored on the
        // range slider too (native Slider().tint only colors the active/min track + thumb). Parity
        // with the single FormInputSliderBlock + Android's range slider track_color + the editor's
        // Track/Fill/Thumb controls for input_range_slider.
        let trackCol = Color(hex: block.field_style?.track_color ?? block.track_color ?? "#E5E7EB")
        let thumbColor = Color(hex: block.field_style?.thumb_color ?? "#FFFFFF")

        VStack(alignment: .leading, spacing: 6) {
            HStack {
                formFieldLabel(block)
                Spacer()
                // Show one decimal for a fractional step (matches Android + the single slider);
                // `Int()` silently dropped the half-step the user selected (2.5 rendered "2").
                Text("\(rangeSliderValueText(lowValue, stepVal))\(unitStr) - \(rangeSliderValueText(highValue, stepVal))\(unitStr)")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(fillCol)
            }

            VStack(spacing: 4) {
                HStack {
                    Text((block.field_config?["min_label"]?.value as? String) ?? "Min")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    // Custom track/fill/thumb mirroring FormInputSliderBlock so track_color +
                    // thumb_color apply; drag snaps to the step grid (min-anchored) and the
                    // VStack's .onChange clamp keeps low <= high.
                    GeometryReader { geo in
                        let w = max(geo.size.width, 1)
                        let frac = maxVal > minVal ? CGFloat((lowValue - minVal) / (maxVal - minVal)) : 0
                        let clampedFrac = max(0, min(1, frac))
                        ZStack(alignment: .leading) {
                            Capsule().fill(trackCol).frame(height: 4)
                            Capsule().fill(fillCol).frame(width: w * clampedFrac, height: 4)
                            Circle().fill(thumbColor)
                                .frame(width: 24, height: 24)
                                .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
                                .offset(x: max(0, min(w - 24, w * clampedFrac - 12)))
                        }
                        .frame(height: 24)
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { g in
                                    let f = Double(max(0, min(1, g.location.x / w)))
                                    let raw = minVal + f * (maxVal - minVal)
                                    let snapped = minVal + ((raw - minVal) / stepVal).rounded() * stepVal
                                    lowValue = max(minVal, min(maxVal, snapped))
                                }
                        )
                    }
                    .frame(height: 24)
                    .accessibilityRepresentation {
                        Slider(value: $lowValue, in: minVal...maxVal, step: stepVal)
                    }
                }
                HStack {
                    Text((block.field_config?["max_label"]?.value as? String) ?? "Max")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    GeometryReader { geo in
                        let w = max(geo.size.width, 1)
                        let frac = maxVal > minVal ? CGFloat((highValue - minVal) / (maxVal - minVal)) : 0
                        let clampedFrac = max(0, min(1, frac))
                        ZStack(alignment: .leading) {
                            Capsule().fill(trackCol).frame(height: 4)
                            Capsule().fill(fillCol).frame(width: w * clampedFrac, height: 4)
                            Circle().fill(thumbColor)
                                .frame(width: 24, height: 24)
                                .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
                                .offset(x: max(0, min(w - 24, w * clampedFrac - 12)))
                        }
                        .frame(height: 24)
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { g in
                                    let f = Double(max(0, min(1, g.location.x / w)))
                                    let raw = minVal + f * (maxVal - minVal)
                                    let snapped = minVal + ((raw - minVal) / stepVal).rounded() * stepVal
                                    highValue = max(minVal, min(maxVal, snapped))
                                }
                        )
                    }
                    .frame(height: 24)
                    .accessibilityRepresentation {
                        Slider(value: $highValue, in: minVal...maxVal, step: stepVal)
                    }
                }
            }
            .onChange(of: lowValue) { _ in
                if lowValue > highValue { highValue = lowValue }
                inputValues[fieldId] = ["min": lowValue, "max": highValue]
            }
            .onChange(of: highValue) { _ in
                if highValue < lowValue { lowValue = highValue }
                inputValues[fieldId] = ["min": lowValue, "max": highValue]
            }
        }
        .onAppear {
            if let saved = inputValues[fieldId] as? [String: Any] {
                lowValue = saved["min"] as? Double ?? block.min_value ?? cfgDouble(block.field_config?["min_value"]) ?? 0
                highValue = saved["max"] as? Double ?? block.max_value_picker ?? cfgDouble(block.field_config?["max_value"]) ?? 100
            } else {
                lowValue = block.min_value ?? cfgDouble(block.field_config?["min_value"]) ?? 0
                highValue = block.max_value_picker ?? cfgDouble(block.field_config?["max_value"]) ?? 100
                inputValues[fieldId] = ["min": lowValue, "max": highValue]
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Chips/tag input -- multi-select toggleable chips.
struct FormInputChipsBlock: View {
    let block: ContentBlock
    @Binding var inputValues: [String: Any]

    // An ordered [String] (append-on-select, acting as an ordered set) so the
    // written array preserves SELECTION order, matching Android's LinkedHashSet. A Swift Set is
    // hash-ordered and non-deterministic across runs, so `Array(Set)` produced arbitrary ordering.
    @State private var selectedValues: [String] = []

    var body: some View {
        let fieldId = block.field_id ?? block.id
        let options = block.field_options ?? []
        let fillCol = Color(hex: block.field_style?.fill_color ?? block.active_color ?? (AppDNA.brandAccentHex ?? "#6366F1"))
        // Console writes the cap as `max_chips` (Max Chips slider); `max_selections`
        // kept as a fallback for older/imported configs.
        let maxSelections = ChipsTap.maxSelections(block)

        VStack(alignment: .leading, spacing: 6) {
            formFieldLabel(block)

            ChipFlowLayout(spacing: 8) {
                ForEach(options) { option in
                    let isSelected = selectedValues.contains(option.resolvedValue)
                    Button {
                        guard let next = ChipsTap.toggle(selectedValues, value: option.resolvedValue, maxSelections: maxSelections) else {
                            return // At max selections
                        }
                        selectedValues = next
                        inputValues[fieldId] = selectedValues
                        // The picked options, so `{{responses.<step>.<field>}}` draws their labels.
                        SelectedOptionStore.shared.record(fieldId: fieldId, options: next.compactMap { v in options.first { $0.resolvedValue == v } })
                    } label: {
                        Text(option.label ?? "")
                            .font(.subheadline)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(isSelected ? fillCol : Color.gray.opacity(0.1))
                            .foregroundColor(isSelected ? .white : .primary)
                            .clipShape(Capsule())
                            .overlay(
                                Capsule().stroke(isSelected ? fillCol : Color.gray.opacity(0.3), lineWidth: 1)
                            )
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            let fieldId = block.field_id ?? block.id
            selectedValues = SelectionResync.chipsAfterExternalChange(inputValues[fieldId])
        }
        // The stored value changed from outside the view (a pruned chip, a host's `inputValuePatches`):
        // the chips draw what the field now holds, so a chip the field no longer holds is not still drawn
        // selected, and not re-written on the next tap (`inputValues[fieldId] = selectedValues`).
        .onChange(of: selectionSignature(inputValues[fieldId])) { _ in
            selectedValues = SelectionResync.chipsAfterExternalChange(inputValues[fieldId])
        }
    }
}

/// Color picker -- grid of preset color swatches.
struct FormInputColorBlock: View {
    let block: ContentBlock
    @Binding var inputValues: [String: Any]

    @State private var selectedColor: String = ""

    var body: some View {
        let fieldId = block.field_id ?? block.id
        let presetColors: [String] = {
            if let colors = block.field_config?["preset_colors"]?.value as? [String] {
                return colors
            }
            return ["#EF4444", "#F97316", "#EAB308", "#22C55E", "#3B82F6", (AppDNA.brandAccentHex ?? "#6366F1"), "#A855F7", "#EC4899", "#000000", "#6B7280"]
        }()

        VStack(alignment: .leading, spacing: 6) {
            formFieldLabel(block)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                ForEach(presetColors, id: \.self) { color in
                    Circle()
                        .fill(Color(hex: color))
                        .frame(width: 36, height: 36)
                        .overlay(
                            Circle()
                                .stroke(selectedColor == color ? Color.primary : Color.clear, lineWidth: 2)
                                .padding(2)
                        )
                        .onTapGesture {
                            selectedColor = color
                            inputValues[fieldId] = color
                        }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            let fieldId = block.field_id ?? block.id
            if let saved = inputValues[fieldId] as? String { selectedColor = saved }
        }
    }
}

/// Placeholder for complex inputs (location, image_picker, signature) -- renders icon + label.
struct FormInputPlaceholderBlock: View {
    let block: ContentBlock
    let iconName: String
    let label: String

    var body: some View {
        let borderColor = Color(hex: block.field_style?.border_color ?? "#D1D5DB")
        let cornerRadius = CGFloat(block.field_style?.corner_radius ?? 8)

        VStack(alignment: .leading, spacing: 6) {
            formFieldLabel(block)

            HStack(spacing: 8) {
                Image(systemName: iconName)
                    .foregroundColor(.secondary)
                Text(label)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(16)
            .background(Color(hex: block.field_style?.background_color ?? "transparent"))
            .cornerRadius(cornerRadius)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(borderColor, style: StrokeStyle(lineWidth: 1, dash: [6, 3]))
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - AC-046: Location Input with geocoding-proxy autocomplete

// The `LocationSearchCompleter` that used to live here (an `MKLocalSearchCompleter` wrapper)
// is gone. Apple's place index takes no country bias, no language tag and has no
// city/region/country result type, so three of the four Console settings on this block could not be
// honoured on this surface at any price — and the fourth, the character threshold, was not read
// either. The search is now `LocationAutocomplete`/`LocationSuggestionSearch`, shared with the
// form-step Location field and matching what Android already does on both
// surfaces.

/// Location input with autocomplete powered by the AppDNA geocoding proxy.
/// User types to search, selects a result, and the formatted address + coordinates are stored.
struct FormInputLocationPlaceholderBlock: View {
    let block: ContentBlock
    @Binding var inputValues: [String: Any]

    @State private var isFocused: Bool = false
    /// The ONE holder this block and the form-step Location field share: the
    /// list with its listing requests, the text, the tap → resolve and the dropdown. It replaces the
    /// view's own `text` / `showResults` and the timing-dependent `isRestoringFromSaved` flag.
    @StateObject private var searchCompleter: LocationSuggestionSearch
    /// The step's settlement: the step settles this field when it advances (a resolve in flight
    /// stores the typed text). `onDisappear` runs only after the step has handed its answers on.
    @SwiftUI.Environment(\.locationAdvanceSettlement) private var locationSettlement
    /// What is behind the field, for the Google logo kept beside a Google answer.
    @SwiftUI.Environment(\.googleAttributionBackdrop) private var attributionBackdrop
    @SwiftUI.Environment(\.colorScheme) private var inkScheme
    /// The author's search settings, handed to the holder on every edit and every composition.
    /// Honours the author's Min characters: the Console seeds `location_min_chars: 3` on every Location
    /// content block, and this surface once searched from the FIRST keystroke, so an authored threshold
    /// did nothing and every block issued two throwaway searches before the one that could match.
    /// Resolved by the same `LocationSearchSettings` the form-step sibling uses, and all four settings
    /// reach the proxy: it carries the authored Type, Bias country and Language too.
    private var search: LocationSearchSettings {
        LocationSearchSettings.from(blockConfig: block.field_config, defaultMinChars: 3)
    }

    /// `search` is a test seam: a render test hands in a holder it drives. Production builds its own.
    init(block: ContentBlock, inputValues: Binding<[String: Any]>, search: LocationSuggestionSearch? = nil) {
        self.block = block
        self._inputValues = inputValues
        _searchCompleter = StateObject(wrappedValue: search ?? LocationSuggestionSearch(
            storedAnswer: inputValues.wrappedValue[block.field_id ?? block.id],
            client: { AppDNA.geocodeClient }
        ))
    }

    var body: some View {
        let fieldId = block.field_id ?? block.id
        let borderColor = Color(hex: block.field_style?.border_color ?? "#D1D5DB")
        let cornerRadius = CGFloat(block.field_style?.corner_radius ?? 8)
        let borderWidth = CGFloat(block.field_style?.border_width ?? 1)
        // Same default background as FormInputTextBlock — location must look
        // like any other iOS text field, not a differently-styled widget.
        let bgColor = Color(hex: block.field_style?.background_color ?? "transparent")
        // Always use UIKitTextField for location — SwiftUI's TextField
        // triggers ScrollView auto-scroll-to-focus which pushes the field up
        // when the keyboard appears. UIKit fields don't participate in that.
        let keyboardAppearanceRaw = block.field_config?["keyboard_appearance"]?.value as? String
        // Show prefix location icon? (default true — user can opt out per-block)
        let showIcon = (block.field_config?["show_prefix_icon"]?.value as? Bool) ?? true

        // Inline layout — dropdown is a real VStack child, which grows the
        // location block downward (siblings BELOW get pushed; siblings ABOVE
        // stay). The parent ScrollView has .ignoresSafeArea(.keyboard) to
        // prevent keyboard auto-scroll from repositioning above siblings.
        VStack(alignment: .leading, spacing: 6) {
            formFieldLabel(block)

            HStack(spacing: 8) {
                if showIcon {
                    Image(systemName: "location.fill")
                        .foregroundColor(.secondary)
                }
                UIKitTextField(
                    text: $searchCompleter.text,
                    placeholder: block.field_placeholder ?? "Search location...",
                    keyboardAppearance: .from(keyboardAppearanceRaw),
                    autocorrection: false,
                    autocapitalization: .words,
                    returnKeyType: .search,
                    // The authored size, as the console preview and the text siblings draw it.
                    font: fieldInputFont(block),
                    textColor: block.field_style?.text_color.map { UIColor(Color(hex: $0)) } ?? UnstyledInk.input(behind: attributionBackdrop, darkAppearance: inkScheme == .dark).text,
                    placeholderColor: block.field_style?.placeholder_color.map { UIColor(Color(hex: $0)) } ?? UnstyledInk.input(behind: attributionBackdrop, darkAppearance: inkScheme == .dark).placeholder,
                    textAlignment: InputTextAlign.ns(block: block.field_config),
                    isFocused: Binding(
                        get: { isFocused },
                        set: { isFocused = $0 }
                    ),
                    // An IME composition is not an edit until it commits.
                    onCompositionChange: {
                        searchCompleter.compositionChanged($0, settings: search)
                    },
                    // Google's line, replaced by the user's own text, must not come back by an undo:
                    // the history goes with every text the holder sets, and with a first edit of the
                    // line that already left the user's own text.
                    clearsUndoOnProgrammaticSet: true,
                    undoHistoryGeneration: searchCompleter.textSets,
                    accessibilityLabel: FieldAccessibility.name(label: block.field_label, placeholder: block.field_placeholder ?? "Search location...")
                )
                .frame(height: max(24, fieldInputFontSize(block) + 6))
                .onChange(of: searchCompleter.text) { newValue in
                    // Every change, programmatic ones included, goes to the
                    // holder's one entry point. It skips the echo of its own set (a resolve, a restore,
                    // a clear) by value, stores what the user types, and searches.
                    searchCompleter.textChanged(newValue, settings: search)
                }
                if !searchCompleter.text.isEmpty {
                    Button {
                        searchCompleter.clear()
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                    }
                }
                if searchCompleter.isSearching || searchCompleter.isResolving {
                    ProgressView().scaleEffect(0.7)
                }
            }
            .padding(12)
            .frame(minHeight: fieldHeight(block))
            .background(bgColor)
            .cornerRadius(cornerRadius)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(borderColor, lineWidth: borderWidth)
            )

            if searchCompleter.isDropdownOpen && !searchCompleter.results.isEmpty {
                // Dropdown styling from field_config
                let cfg = block.field_config
                let ddBgHex = cfg?["dropdown_bg_color"]?.value as? String
                let ddTextHex = cfg?["dropdown_text_color"]?.value as? String
                let ddSubtextHex = cfg?["dropdown_subtext_color"]?.value as? String
                let ddIconHex = cfg?["dropdown_icon_color"]?.value as? String
                let ddIconBgHex = cfg?["dropdown_icon_bg_color"]?.value as? String
                let ddIconBgGrad = cfg?["dropdown_icon_bg_gradient"]?.value as? [String: Any]
                let ddOpacity = cfgDouble(cfg?["dropdown_opacity"]) ?? 1.0
                let ddFontSize = cfgDouble(cfg?["dropdown_font_size"]) ?? 14
                let ddSubFontSize = cfgDouble(cfg?["dropdown_sub_font_size"]) ?? 12
                let ddRowHeight = cfgDouble(cfg?["dropdown_row_height"])
                let ddIconSize = cfgDouble(cfg?["dropdown_icon_size"]) ?? 24

                let ddBg: Color = ddBgHex.map { Color(hex: $0) } ?? Color(.systemBackground)
                let ddText: Color = ddTextHex.map { Color(hex: $0) } ?? UnstyledInk.onFill(ddBgHex) ?? .primary
                let ddSubtext: Color = ddSubtextHex.map { Color(hex: $0) } ?? UnstyledInk.onFill(ddBgHex)?.opacity(0.6) ?? .secondary
                let ddIcon: Color = ddIconHex.map { Color(hex: $0) } ?? .white

                VStack(alignment: .leading, spacing: 0) {
                    // Google's attribution heads the Google suggestions, inside the dropdown. At the
                    // TOP, directly under the field: the system keeps a focused field above the
                    // keyboard, so the logo is on screen whenever the user is typing. Under the last
                    // row it fell behind the keyboard and the pinned buttons on an ordinary phone
                    // layout. The authored dropdown colour decides the plain variant; a translucent
                    // dropdown lets the step show through, which is a busy surface.
                    if searchCompleter.showsGoogleLogo {
                        GoogleMapsLogoView(backdrop: GoogleMapsAttribution.backdrop(
                            ofDropdownFill: ddBgHex, opacity: ddOpacity, behind: attributionBackdrop, unstyled: .plain(hex: nil)
                        ))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    let visible = Array(searchCompleter.results.prefix(5).enumerated())
                    ForEach(visible, id: \.offset) { idx, listed in
                        Button {
                            selectResult(listed)
                        } label: {
                            HStack(spacing: 8) {
                                // Icon with optional gradient background
                                ZStack {
                                    if let grad = ddIconBgGrad,
                                       let colors = grad["colors"] as? [String], colors.count >= 2 {
                                        let angle = grad["angle"] as? Double ?? 180
                                        let gradColors = colors.map { Color(hex: $0) }
                                        RoundedRectangle(cornerRadius: 6)
                                            .fill(LinearGradient(
                                                colors: gradColors,
                                                startPoint: gradientStart(angle),
                                                endPoint: gradientEnd(angle)
                                            ))
                                    } else if let iconBg = ddIconBgHex {
                                        RoundedRectangle(cornerRadius: 6)
                                            .fill(Color(hex: iconBg))
                                    }
                                    Image(systemName: "mappin")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundColor(ddIcon)
                                }
                                .frame(width: CGFloat(ddIconSize), height: CGFloat(ddIconSize))

                                // A proxy suggestion has no pre-split title/subtitle the way
                                // an `MKLocalSearchCompletion` did, so the two lines come from the
                                // one rule every surface and both platforms share.
                                let lines = LocationAnswer.displayLines(listed.data)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(lines.title)
                                        .font(.system(size: CGFloat(ddFontSize)))
                                        .foregroundColor(ddText)
                                    if !lines.subtitle.isEmpty {
                                        Text(lines.subtitle)
                                            .font(.system(size: CGFloat(ddSubFontSize)))
                                            .foregroundColor(ddSubtext)
                                    }
                                }
                                Spacer()
                            }
                            .frame(maxWidth: .infinity, minHeight: ddRowHeight.map { CGFloat($0) }, alignment: .leading)
                            .padding(.horizontal, 12)
                            .padding(.vertical, ddRowHeight != nil ? 0 : 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if idx < visible.count - 1 {
                            Divider()
                        }
                    }
                }
                .background(ddBg.opacity(ddOpacity))
                .cornerRadius(cornerRadius)
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .strokeBorder(borderColor, lineWidth: borderWidth)
                )
                .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
            } else if LocationAnswer.carriesPlaceId(inputValues[fieldId]) {
                // A Google answer keeps its attribution after the dropdown closes, and when it is
                // restored on returning to the step: the field shows Google content. It is kept in
                // view with the field.
                GoogleMapsLogoBesideField(backdrop: attributionBackdrop, fieldContainerId: "appdna.location.\(fieldId)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The container the logo beside a Google answer brings into view (label, field and logo).
        .id("appdna.location.\(fieldId)")
        .onChange(of: isFocused) { focused in
            // Hide dropdown immediately when focus is lost (tap outside), and let no pending search
            // reopen it.
            if !focused {
                searchCompleter.editingEnded()
            }
        }
        // The restore is the holder's: the answer held when the block was built
        // is restored at once (`formatted_address ?? address` for a selection, the text itself for a
        // typed answer), and one that appears later is restored reactively while the text is empty.
        // The key is the text the answer would show, which changes exactly when its presence or
        // line does.
        .onChange(of: LocationAnswer.fieldText(forStored: inputValues[fieldId])) { _ in
            searchCompleter.storedAnswerChanged(inputValues[fieldId])
        }
        .onAppear {
            let values = $inputValues
            searchCompleter.attach(store: { newValue in
                if let newValue {
                    values.wrappedValue[fieldId] = newValue
                } else {
                    // No answer — an empty field, or a resolve in flight (nothing is stored
                    // then, so a required field keeps the step's Continue gated).
                    values.wrappedValue.removeValue(forKey: fieldId)
                }
            })
            locationSettlement?.register(fieldId: fieldId, holder: searchCompleter)
            searchCompleter.storedAnswerChanged(inputValues[fieldId])
        }
        .onDisappear {
            // A resolve still in flight stores the typed text, and its late reply is dropped.
            locationSettlement?.unregister(searchCompleter)
            searchCompleter.detach()
        }
    }

    /// A tap resolves the suggestion through the holder: the pending search is
    /// cancelled, the dropdown closes, nothing is stored while the resolve is in flight, and the
    /// answer is the resolved selection (with `mapbox_id`) or, on any non-success, the typed text.
    ///
    /// What the shared search replaced here: an `MKLocalSearch` round trip and a `CLGeocoder` reverse-geocode per
    /// selection. What resolving replaces: storing the suggestion itself, which for Mapbox is a temporary
    /// result that may not be stored.
    private func selectResult(_ listed: LocationListedSuggestion) {
        isFocused = false  // dismiss keyboard + hide dropdown reliably
        searchCompleter.select(listed)
        // Never log city/state/country/coordinates. A raw `print` is unconditional and reaches
        // release builds.
        Log.debug("Location suggestion tapped")
    }
}

// MARK: - AC-048: Image Picker with PhotosPicker (iOS 16+)

/// Image picker using PhotosPicker. Stores selected image data as base64 in inputValues.
struct FormInputImagePickerPlaceholderBlock: View {
    let block: ContentBlock
    @Binding var inputValues: [String: Any]

    @State private var selectedItem: PhotosPickerItem? = nil
    @State private var selectedImageData: Data? = nil
    @State private var thumbnailImage: UIImage? = nil

    var body: some View {
        let fieldId = block.field_id ?? block.id
        let borderColor = Color(hex: block.field_style?.border_color ?? "#D1D5DB")
        let cornerRadius = CGFloat(block.field_style?.corner_radius ?? 8)
        let borderWidth = CGFloat(block.field_style?.border_width ?? 1)

        VStack(alignment: .leading, spacing: 6) {
            formFieldLabel(block)

            PhotosPicker(selection: $selectedItem, matching: .images) {
                if let thumbnailImage = thumbnailImage {
                    // Show selected image thumbnail
                    Image(uiImage: thumbnailImage)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: 120)
                        .clipped()
                        .cornerRadius(cornerRadius)
                        .overlay(
                            RoundedRectangle(cornerRadius: cornerRadius)
                                .strokeBorder(borderColor, lineWidth: borderWidth)
                        )
                        .overlay(alignment: .topTrailing) {
                            Image(systemName: "pencil.circle.fill")
                                .font(.title2)
                                .foregroundColor(.white)
                                .shadow(radius: 2)
                                .padding(8)
                        }
                } else {
                    // Empty state -- dashed border tap target
                    HStack(spacing: 8) {
                        Image(systemName: "photo.fill")
                            .foregroundColor(.secondary)
                        Text("Tap to pick image")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(16)
                    .background(Color(hex: block.field_style?.background_color ?? "transparent"))
                    .cornerRadius(cornerRadius)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .stroke(borderColor, style: StrokeStyle(lineWidth: 1, dash: [6, 3]))
                    )
                }
            }
            .buttonStyle(.plain)
            .onChange(of: selectedItem) { newItem in
                guard let newItem = newItem else { return }
                newItem.loadTransferable(type: Data.self) { result in
                    DispatchQueue.main.async {
                        switch result {
                        case .success(let data):
                            if let data = data {
                                self.selectedImageData = data
                                self.thumbnailImage = UIImage(data: data)
                                // Store base64 string and metadata in inputValues
                                let base64 = data.base64EncodedString()
                                inputValues[fieldId] = [
                                    "data": base64,
                                    "size": data.count,
                                    "mime_type": "image/jpeg",
                                ]
                            }
                        case .failure:
                            break
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - AC-051: Signature Input (interactive Canvas with touch drawing)

/// Interactive signature pad with basic touch/drag drawing.
struct FormInputSignatureBlock: View {
    let block: ContentBlock
    @Binding var inputValues: [String: Any]

    @State private var lines: [[CGPoint]] = []
    @State private var currentLine: [CGPoint] = []

    var body: some View {
        let fieldId = block.field_id ?? block.id
        let borderColor = Color(hex: block.field_style?.border_color ?? "#D1D5DB")
        let cornerRadius = CGFloat(block.field_style?.corner_radius ?? 8)
        // Honor field_config.stroke_color (editor + preview); was hardcoded .primary.
        let strokeCol: Color = (block.field_config?["stroke_color"]?.value as? String).map { Color(hex: $0) } ?? .primary
        // Honor field_config.stroke_width (editor default 2); was hardcoded 2.
        let strokeW: CGFloat = CGFloat(cfgDouble(block.field_config?["stroke_width"]) ?? 2)

        VStack(alignment: .leading, spacing: 6) {
            formFieldLabel(block)

            ZStack(alignment: .topTrailing) {
                Canvas { context, size in
                    for line in lines + [currentLine] {
                        guard line.count > 1 else { continue }
                        var path = Path()
                        path.move(to: line[0])
                        for point in line.dropFirst() {
                            path.addLine(to: point)
                        }
                        context.stroke(path, with: .color(strokeCol), lineWidth: strokeW)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 120)
                .background(Color(hex: block.field_style?.background_color ?? "transparent"))
                .cornerRadius(cornerRadius)
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .stroke(borderColor, style: StrokeStyle(lineWidth: 1, dash: [6, 3]))
                )
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            currentLine.append(value.location)
                        }
                        .onEnded { _ in
                            lines.append(currentLine)
                            currentLine = []
                            inputValues[fieldId] = "signed"
                        }
                )

                // Clear button
                if !lines.isEmpty {
                    Button {
                        lines = []
                        currentLine = []
                        inputValues.removeValue(forKey: fieldId)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                            .padding(8)
                    }
                }
            }

            if lines.isEmpty {
                Text("Draw your signature above")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Flow Layout (for chips block)

/// True content-hugging flow layout (chips wrap by their own width, left→right).
/// iOS 16 Layout protocol; mirrors Android FlowRow so the bubble/chip select matches.
struct ChipFlowLayout: Layout {
    var spacing: CGFloat = 8
    /// The width to wrap at when SwiftUI asks for a size with NO width (an ideal-size pass, as a scroll view's content
    /// measure can be): the last width this layout was placed in, else this. Nil (the default) keeps the old answer,
    /// one unwrapped row, which under-reports a wrapped layout's height, so a paywall's last chip row was cut at the
    /// end of its scroll body.
    var unknownWidthFallback: CGFloat? = nil

    struct Cache { var placedWidth: CGFloat? }
    func makeCache(subviews: Subviews) -> Cache { Cache() }

    /// A chip's natural size, narrowed only when it is wider than the whole row.
    private func chipSize(_ sv: LayoutSubview, maxWidth: CGFloat) -> CGSize {
        let natural = sv.sizeThatFits(.unspecified)
        guard natural.width > maxWidth else { return natural }
        return sv.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        let maxW = proposal.width ?? (unknownWidthFallback == nil ? nil : cache.placedWidth ?? unknownWidthFallback) ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for sv in subviews {
            let sz = chipSize(sv, maxWidth: maxW)
            if x + sz.width > maxW, x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
        }
        return CGSize(width: maxW == .infinity ? max(0, x - spacing) : maxW, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        if bounds.width > 0 { cache.placedWidth = bounds.width }
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for sv in subviews {
            let sz = chipSize(sv, maxWidth: bounds.width)
            if x + sz.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            // Place each chip at its natural content-hugging size (mirrors Android FlowRow).
            sv.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(sz))
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
        }
    }
}

// Size an image-tile by an explicit aspect ratio (width × ratio) when
// `tile_aspect_ratio` is set, else fall back to a fixed `tile_height`.
private extension View {
    @ViewBuilder
    func tileSize(aspectRatio: CGFloat?, height: CGFloat) -> some View {
        if let ar = aspectRatio {
            self.aspectRatio(ar, contentMode: .fit)
        } else {
            self.frame(height: height)
        }
    }
}

// MARK: - the option bottom sheet

/// Presents an option's `sheet_blocks` through the ordinary content-block renderer, on the engine it
/// shares with the `add_widget` how-to (`BlockSheetView`; `howto_blocks_ios` on iOS,
/// `howto_blocks_android` on Android).
///
/// One engine, two authoring presets: the console seeds a chooser set (slider / toggle /
/// preview / CTA) or a detail set (badge / heading / media / CTA), and the author edits from
/// there. That is what the reporter asked for — one mechanism, as long as they choose
/// what goes on it.
///
/// Presentation-only by design: values set inside are NOT reported to the host app. The
/// reporter confirmed only the option choice matters, which is why there is no response
/// plumbing here on any platform.
struct OptionBottomSheetView: View {
    let option: InputOption
    let onDismiss: () -> Void
    /// The option came out of the raw host-data pass: its sheet blocks are ALREADY
    /// resolved, so the sheet renderer must not re-scan them (only `sheet_step_paths` resolve here,
    /// against the sheet's own inputs).
    var rawResolved: Bool = false
    /// The block whose option opened the sheet: with the option's id, it finds the sheet's SOURCE in
    /// the step, which the sheet's Google credit is decided from.
    var blockId: String? = nil
    /// The sheet's inputs when it opens — empty in production; a render test seeds a field's answer.
    private let inputs: [String: Any]
    /// The step's credit context. The sheet is a modal above the step, so it draws its own credit.
    @SwiftUI.Environment(\.googleCreditSheetContext) private var creditContext

    /// What the sheet draws behind its content: the system sheet background (no fill of its own).
    static let backdrop: GoogleMapsAttribution.Backdrop = BlockSheetView.backdrop

    init(option: InputOption, onDismiss: @escaping () -> Void, rawResolved: Bool = false, blockId: String? = nil,
         inputs: [String: Any] = [:]) {
        self.option = option
        self.onDismiss = onDismiss
        self.rawResolved = rawResolved
        self.blockId = blockId
        self.inputs = inputs
    }

    /// The engine is `BlockSheetView`: Done (`next` / `continue`) and Close (`dismiss`) both close an
    /// option sheet — the flow continues underneath, where the option is already selected — a `link`
    /// opens its URL and keeps the sheet open (`opensLinks`), and every other action inside it does nothing.
    var body: some View {
        let context = creditContext
        let blockId = blockId
        let option = option
        let sheetBlocks = option.sheet_blocks ?? []
        BlockSheetView(
            blocks: sheetBlocks,
            loc: nil,
            onDone: onDismiss,
            onClose: onDismiss,
            rawResolved: rawResolved,
            inputs: inputs,
            // Whether the sheet's own blocks template a Google answer — their `step` root read
            // against the sheet's own inputs.
            showsGoogleCredit: { sheetInputs in
                context?.shows(
                    blockId: blockId, optionId: option.id,
                    presentedSheetBlocks: sheetBlocks, sheetInputs: sheetInputs
                ) ?? false
            },
            // An option sheet's `link` opens, as on a step and as on Android.
            opensLinks: true
        )
    }
}

// MARK: - helpers shared with the fixture runner

/// The in-memory search of an authored (or repeat-generated) option list.
/// Case-insensitive substring over label and subtitle; an empty query is not a filter.
func filterOptionsLocally(_ options: [InputOption], query: String) -> [InputOption] {
    let trimmed = query.trimmingCharacters(in: .whitespaces)
    guard !trimmed.isEmpty else { return options }
    let folded = trimmed.lowercased()
    return options.filter {
        ($0.label ?? "").lowercased().contains(folded)
            || ($0.subtitle ?? "").lowercased().contains(folded)
    }
}

/// A view's selected state, re-derived from `inputValues` after the step pruned it.
/// `nil` = the `inputValues` entry is a type the view cannot show (e.g. an interaction patch
/// `["plan": 2]`): the caller leaves its view state alone, so no "" is written back over it. Only a
/// cleared (absent) entry resyncs the view to "nothing selected".
enum SelectionResync {
    /// What a MULTI-select Select draws after its stored value changes from outside the view (a host's
    /// `inputValuePatches`, a pruned host-data selection, a restore): the stored list when every element is
    /// a String, and nothing otherwise. A single answer, a number, a list holding a number (`[1]`, or
    /// `["a", 2]`) and no value at all are none of them a multi selection. `drawn` — what the view drew before
    /// the change — never survives it: keeping it drew a pick the stored value no longer holds, and the next
    /// tap (`SelectOptionTap.apply`, which toggles the drawn list) wrote it back. Android reads the field by
    /// the same rule (`storedMultiSelection`). The fixture drivers call this to model the view.
    static func multiAfterExternalChange(_ value: Any?, drawn: [String]) -> [String] {
        (value as? [String]) ?? []
    }

    /// What a SINGLE-select Select draws after its stored value changes from outside the view: the stored
    /// String, and nothing for anything else. A number (`2`), a list and no value at all are none of them a
    /// single selection, and the view's previous pick never survives the change, so a stale row is not drawn
    /// checked over a stored answer it does not hold. Android draws the same (`storedSingleSelection`).
    /// The fixture drivers call this to model the view.
    static func singleAfterExternalChange(_ value: Any?) -> String {
        (value as? String) ?? ""
    }

    /// What a chips field draws after its stored value changes from outside the view: the stored list when
    /// every element is a String, a lone non-empty String as one chip, and nothing otherwise (`[1]`, a mixed
    /// `["a", 2]`). The previous drawing never survives the change, because a chip tap toggles the DRAWN
    /// list (`ChipsTap.toggle`). Android reads the field by the same rule (`chipSelectionOf`).
    static func chipsAfterExternalChange(_ value: Any?) -> [String] {
        if let list = value as? [String] { return list }
        if let s = value as? String, !s.isEmpty { return [s] }
        return []
    }

    static func single(_ value: Any?) -> String? {
        guard let value else { return "" }
        return value as? String
    }
    static func multi(_ value: Any?) -> [String]? {
        guard let value else { return [] }
        if let a = value as? [String] { return a }
        if let s = value as? String { return s.isEmpty ? [] : [s] }
        return nil
    }
}

/// The Segmented default-first rule: with nothing answered (absent, or "") and options present, the
/// first option is selected AND written. A host-set value of another type is an answer — left alone.
enum SegmentedDefault {
    /// A required question starts empty, so the user has to answer it: only an optional one takes the first option.
    /// The same rule `SelectDefault` applies with no author default, so the two cannot drift.
    static func pick(current: Any?, options: [InputOption], required: Bool = false) -> String? {
        SelectDefault.initial(current: current, optionValues: options.map(\.resolvedValue), defaultValue: nil,
                              multi: false, maxSelections: nil, required: required, firstOptionRule: true) as? String
    }
}

/// An author's default answer on a select question (`field_config.default_value`), on top of the first-option rule.
///
/// Returns what to WRITE as the answer when the question shows: a `String` (single), a `[String]` (multi), or nil to
/// write nothing. Only an unanswered question takes it (absent, "" or an empty list): a restored answer and a host value
/// of another type win. A default naming no option is ignored; a number reads as its string; a multi default keeps the
/// authored order, drops unknown and repeated values and is cut to `max_selections`. With no usable default, a single
/// question whose presentation has the first-option rule (the segmented control, a bubble_scroll row) takes its first
/// option unless it is required. Mirrors Android `selectDefault`; shared fixture `select_default_answer`.
enum SelectDefault {
    static func initial(current: Any?, optionValues: [String], defaultValue: Any?, multi: Bool,
                        maxSelections: Int?, required: Bool, firstOptionRule: Bool) -> Any? {
        if let current {
            let unanswered = (current as? String)?.isEmpty == true || ((current as? [Any])?.isEmpty == true)
            if !unanswered { return nil }
        }
        let raw: [Any]
        switch defaultValue {
        case nil: raw = []
        case let codables as [AnyCodable]: raw = codables.map(\.value)
        case let list as [Any]: raw = list
        case let some?: raw = [some]
        }
        var authored: [String] = []
        for v in raw {
            let item = (v as? AnyCodable)?.value ?? v
            guard let s = valueString(item), optionValues.contains(s), !authored.contains(s) else { continue }
            authored.append(s)
        }
        if multi {
            if authored.isEmpty { return nil }
            if let cap = maxSelections, cap > 0 { return Array(authored.prefix(cap)) }
            return authored
        }
        if let first = authored.first { return first }
        if !firstOptionRule || required { return nil }
        guard let first = optionValues.first, !first.isEmpty else { return nil }
        return first
    }

    /// An authored default value as an option value: a string, or a number as its string (`2`, not `2.0`).
    private static func valueString(_ v: Any) -> String? {
        if v is Bool { return nil }
        if let s = v as? String { return s.isEmpty ? nil : s }
        if let i = v as? Int { return String(i) }
        if let d = v as? Double, d.isFinite { return d == d.rounded() && abs(d) < 1e15 ? String(Int64(d)) : String(d) }
        return nil
    }
}

/// A comparable fingerprint of an `inputValues` entry (the map is `[String: Any]`).
func selectionSignature(_ value: Any?) -> String {
    switch value {
    case let s as String: return "s:" + s
    case let a as [String]: return "a:" + a.joined(separator: "\u{1F}")
    case nil: return "nil"
    default: return "o:" + String(describing: value!)
    }
}

/// One tap on a Select option — the write the view performs, extracted so the fixture runner
/// drives the SAME code (`host_data_scenario` `select_option`).
/// One chip tap, against what the chips DRAW: a drawn chip is removed; another is added unless the field is at
/// its cap (removing always works). Returns nil for a refused add. Shared by the chips view and the fixture
/// drivers. Android's `toggleChipSelection` is the same rule.
enum ChipsTap {
    /// The console writes the cap as `max_chips` (Max Chips slider); `max_selections` is kept as a fallback for
    /// older or imported configs.
    static func maxSelections(_ block: ContentBlock) -> Int? {
        cfgDouble(block.field_config?["max_chips"]).map { Int($0) } ?? cfgDouble(block.field_config?["max_selections"]).map { Int($0) }
    }

    static func toggle(_ drawn: [String], value: String, maxSelections: Int?) -> [String]? {
        if drawn.contains(value) { return drawn.filter { $0 != value } }
        if let max = maxSelections, drawn.count >= max { return nil }
        return drawn + [value]
    }
}

enum SelectOptionTap {
    static func isMultiSelect(_ block: ContentBlock) -> Bool {
        block.multi_select == true || (block.field_config?["multi_select"]?.value as? Bool) == true
    }

    /// Returns the new (multi, single) selection, or nil when the tap is refused (multi-select cap).
    static func apply(
        option: InputOption, block: ContentBlock, selectedValues: [String],
        sourcedOptions: [InputOption], inputValues: inout [String: Any],
        store: SelectedOptionStore = .shared
    ) -> (selectedValues: [String], selectedValue: String)? {
        let fieldId = block.field_id ?? block.id
        if isMultiSelect(block) {
            var values = selectedValues
            if let idx = values.firstIndex(of: option.resolvedValue) {
                values.remove(at: idx)
            } else {
                // Enforce the console-configured cap on the ADD path only;
                // removing a selection must always work.
                let maxSel = cfgDouble(block.field_config?["max_selections"]).map { Int($0) }
                if let m = maxSel, values.count >= m { return nil }
                values.append(option.resolvedValue)
            }
            inputValues[fieldId] = values
            // Record the full OPTIONS alongside the values, in selection order, so a
            // later screen can say `{{selected.<field_id>.0.label}}`. inputValues keeps carrying
            // the values alone, which is what reaches responses and therefore customer webhooks.
            let chosen = sourcedOptions.filter { values.contains($0.resolvedValue) }
                .sorted { a, b in
                    (values.firstIndex(of: a.resolvedValue) ?? 0) < (values.firstIndex(of: b.resolvedValue) ?? 0)
                }
            store.record(fieldId: fieldId, options: chosen)
            return (values, "")
        }
        inputValues[fieldId] = option.resolvedValue
        store.record(fieldId: fieldId, option: option)
        return ([], option.resolvedValue)
    }
}

/// The option whose bottom sheet a pick opens: the picked option when it owns `sheet_blocks`, else
/// nil. Every Select presentation asks this one question, so the dropdown and the list, stacked and
/// grid styles open the same sheet for the same pick.
enum SelectOptionSheet {
    static func opened(by option: InputOption) -> InputOption? {
        guard let blocks = option.sheet_blocks, !blocks.isEmpty else { return nil }
        return option
    }
}

/// One pick from the dropdown presentation (a system menu) — the write the dropdown view performs,
/// extracted so the fixture runner drives the SAME code (`host_data_scenario` `pick_dropdown`).
enum DropdownSelectPick {
    /// How long after a pick the picked option's sheet waits before presenting. The menu's selection
    /// arrives while the menu is still animating closed, and SwiftUI offers no callback for its end;
    /// this outlasts that animation, so the sheet rises after the menu, never on top of it.
    static let sheetDelay: TimeInterval = 0.35

    /// What a multi-pick dropdown's field draws: the labels of the drawn picks in pick order (a value no
    /// rendered option carries draws as itself), or the placeholder when nothing is picked. Android's
    /// `dropdownMultiLabel` draws the same text.
    static func multiLabel(drawn: [String], options: [InputOption], placeholder: String) -> (text: String, isPlaceholder: Bool) {
        if drawn.isEmpty { return (placeholder, true) }
        return (drawn.map { v in options.first(where: { $0.resolvedValue == v })?.label ?? v }.joined(separator: ", "), false)
    }

    /// Records the pick and returns the option whose sheet it opens, or nil. The choice is recorded
    /// first — the value, and the option for `{{selected.<field_id>.…}}`, as every other Select style
    /// records it — and the sheet only presents. `value` is looked up in the options the dropdown
    /// rendered, so a repeat-generated or Option Set option resolves like any other. The placeholder
    /// (`""`) clears the answer and its record and opens nothing; a resync to "nothing selected" must
    /// not write an empty answer back.
    ///
    /// With `multi_select` the pick TOGGLES that option in the list the dropdown draws (`selectedValues`),
    /// through the tap path's own write (`SelectOptionTap.apply`): the list in `inputValues`, the options
    /// in pick order in the store, and `max_selections` on the add path (a refused add records nothing
    /// and opens nothing). Android's `dropdownOptionPick` does the same through `recordOptionPick`.
    static func apply(
        value: String, options: [InputOption], block: ContentBlock,
        selectedValues: [String] = [], sourcedOptions: [InputOption]? = nil,
        inputValues: inout [String: Any], store: SelectedOptionStore = .shared
    ) -> InputOption? {
        let fieldId = block.field_id ?? block.id
        if SelectOptionTap.isMultiSelect(block) {
            guard let option = options.first(where: { $0.resolvedValue == value }),
                  SelectOptionTap.apply(
                      option: option, block: block, selectedValues: selectedValues,
                      sourcedOptions: sourcedOptions ?? options, inputValues: &inputValues, store: store
                  ) != nil
            else { return nil }
            return SelectOptionSheet.opened(by: option)
        }
        guard !value.isEmpty, let option = options.first(where: { $0.resolvedValue == value }) else {
            if value.isEmpty && inputValues[fieldId] == nil { return nil }
            inputValues[fieldId] = value
            // Nothing is chosen any more, so nothing is recorded for `{{selected.<field_id>.…}}`.
            if value.isEmpty { store.clear(fieldId: fieldId) }
            return nil
        }
        inputValues[fieldId] = option.resolvedValue
        store.record(fieldId: fieldId, option: option)
        return SelectOptionSheet.opened(by: option)
    }
}

/// Whether a dropdown Select's field draws light ink: judged by its own `field_style.background_color` when
/// one is authored (and visible), else by what is behind the block. Shared with Android
/// (`DropdownFieldInk`) and driven by the `dropdown_field_ink` fixture.
enum DropdownFieldInk {
    static func light(fieldBackground: String?, behind: GoogleMapsAttribution.Backdrop, darkAppearance: Bool) -> Bool {
        let bg = fieldBackground?.trimmingCharacters(in: .whitespaces) ?? ""
        let surface: GoogleMapsAttribution.Backdrop =
            bg.isEmpty || ["transparent", "clear"].contains(bg.lowercased()) ? behind : .plain(hex: bg)
        return GoogleMapsAttribution.needsLightInk(on: surface, darkAppearance: darkAppearance)
    }
}


/// The whole option is the tap target. An option whose title carries a link cannot be a `Button`, which would take the
/// link's tap, so the link stays tappable and the rest of the row still selects.
struct OptionTapTarget<Label: View>: View {
    let hasLinks: Bool
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    var body: some View {
        if hasLinks {
            label().contentShape(Rectangle()).onTapGesture(perform: action).accessibilityAddTraits(.isButton)
        } else {
            Button(action: action, label: label)
        }
    }
}

/**
 A consent's words toggle it as its box does (users tap the words first; the box alone is 22 pt), while a link
 inside the words opens the link and does not toggle. A link tap reaches `openURL` before the tap gesture's
 deferred decision, which then skips the toggle. Mirrors Android's label `onClick`.
 */
struct ConsentLabelTap: ViewModifier {
    let toggle: () -> Void
    @SwiftUI.Environment(\.openURL) private var outerOpenURL
    @State private var linkTapped = false

    func body(content: Content) -> some View {
        content
            .environment(\.openURL, OpenURLAction { url in
                linkTapped = true
                outerOpenURL(url)
                return .handled
            })
            .contentShape(Rectangle())
            .simultaneousGesture(TapGesture().onEnded {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                    if !linkTapped { toggle() }
                    linkTapped = false
                }
            })
    }
}

/// An `input_number` bound to a unit choice (`UnitBinding`): the ordinary field over a proxy of its own answer, with the
/// unit beside it. The field is rebuilt when the unit changes, so it shows the converted number.
/// A number input: linked to a unit choice (`field_config.unit_binding`) it converts with the unit, else a plain number field.
struct FormInputNumberBlock: View {
    let block: ContentBlock
    @Binding var inputValues: [String: Any]
    var loc: ((String, String) -> String)? = nil

    var body: some View {
        if let bound = UnitBinding.of(block) {
            BoundNumberInputBlock(block: block, bound: bound, inputValues: $inputValues, loc: loc)
        } else {
            FormInputTextBlock(block: block, inputValues: $inputValues, keyboardType: .numberPad, loc: loc)
        }
    }
}

struct BoundNumberInputBlock: View {
    let block: ContentBlock
    let bound: UnitBinding
    @Binding var inputValues: [String: Any]
    var loc: ((String, String) -> String)? = nil

    /// The typed value in the base unit; nil = the field is empty.
    @State private var base: Double? = nil
    @State private var text: String = ""
    @State private var loaded = false

    var body: some View {
        let fieldId = block.field_id ?? block.id
        let unit = bound.selected(inputValues[bound.fieldId])
        let proxy = Binding<[String: Any]>(
            get: { var v = inputValues; v[fieldId] = text; return v },
            set: { next in
                guard let t = next[fieldId] as? String, t != text else { return }
                text = t
                let u = bound.selected(inputValues[bound.fieldId])
                base = UnitBinding.number(t).map { measurementToBase($0, u) }
                write(UnitBinding.number(t), u, fieldId)
            }
        )
        HStack(alignment: .bottom, spacing: 8) {
            if loaded {
                FormInputTextBlock(block: block, inputValues: proxy, keyboardType: .decimalPad, loc: loc).id(unit.id)
            }
            Text(unit.label).font(.body.weight(.medium)).padding(.bottom, 12).accessibilityIdentifier("unit_binding.unit")
        }
        .onChange(of: unit.id) { newId in
            guard let u = bound.units.first(where: { $0.id == newId }) else { return }
            show(u, fieldId)
        }
        .onAppear {
            guard !loaded else { return }
            let saved = inputValues[fieldId], dflt = cfgDouble(block.field_config?["default_value"])
            if UnitBinding.number(saved) != nil || dflt != nil {
                base = bound.initialBase(saved: saved, savedUnit: inputValues["\(fieldId)_unit"], defaultValue: dflt)
            }
            show(unit, fieldId)
            loaded = true
        }
    }

    private func show(_ u: MeasurementUnit, _ fieldId: String) {
        let v = base.map { bound.shown($0, u) }
        text = v.map { "\(measurementScalar($0))" } ?? ""
        write(v, u, fieldId)
    }

    private func write(_ v: Double?, _ u: MeasurementUnit, _ fieldId: String) {
        if let v { UnitBinding.store(v, unit: u, fieldId: fieldId, into: &inputValues) } else {
            inputValues[fieldId] = nil
            inputValues["\(fieldId)_unit"] = nil
        }
    }
}
