import SwiftUI

/// Form step: renders native input controls for each FormField.
struct FormStepView: View {
    let config: StepConfig
    let onNext: ([String: Any]?) -> Void
    var apiClient: APIClient?
    /// Previously saved responses for this step (for back-navigation restoration)
    var savedValues: [String: Any]? = nil

    @State private var values: [String: Any] = [:]
    @State private var errors: [String: String] = [:]

    /// Which field has the keyboard, so `focus_border_color` has a state to apply to.
    @FocusState private var focusedFieldId: String?
    @State private var showValidationToast = false
    /// The step's Location fields register here, so Continue can settle a field whose resolve is
    /// still in flight (it stores the typed text) before the answers are submitted.
    @State private var locationSettlement = LocationAdvanceSettlement()

    private var fields: [FormField] { config.fields ?? [] }
    /// Keeps a Location field holding a Google answer in view with its logo (see the coordinator).
    @State private var stepScroll = AppDNAStepScrollCoordinator()

    var body: some View {
        VStack(spacing: 0) {
            // The reader publishes "bring this into view" to the fields (a Location field holding a
            // Google answer uses it to keep its logo on screen above the pinned Continue).
            ScrollViewReader { scrollProxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Header
                    if let imageUrl = config.image_url, let url = URL(string: imageUrl) {
                        BundledAsyncPhaseImage(url: url) { phase in
                            if case .success(let image) = phase {
                                image
                                    .resizable()
                                    .scaledToFit()
                                    .frame(maxHeight: 120)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    }

                    if let title = config.title {
                        Text(title.interpolated())
                            .font(.title2.bold())
                    }

                    if let subtitle = config.subtitle {
                        Text(subtitle.interpolated())
                            .font(.body)
                            .foregroundColor(.secondary)
                    }

                    // Fields
                    ForEach(visibleFields) { field in
                        VStack(alignment: .leading, spacing: 6) {
                            if field.type != .toggle {
                                fieldLabel(field)
                            }
                            fieldControl(field)
                            if let error = errors[field.id] {
                                Text(error)
                                    .font(.caption)
                                    .foregroundColor(.red)
                            }
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)
                .padding(.bottom, 24)
                .appdnaStepScrollContent(stepScroll)
            }
            .appdnaStepScroll(stepScroll, scrollProxy)
            }
            .scrollDismissesKeyboardCompat()
            // Prevent keyboard auto-scroll from repositioning siblings above
            // the focused field — critical for location field's inline
            // dropdown so Partner's name / other fields don't get pushed up.
            .ignoresSafeArea(.keyboard, edges: .bottom)

            // CTA — configurable styling via element_style
            let ctaBg = config.element_style?.background?.color ?? (AppDNA.brandAccentHex ?? "#6366F1")
            let ctaDisabledBg = config.element_style?.opacity != nil
                ? ctaBg // Use main color with reduced opacity
                : nil as String?
            let ctaRadius = config.element_style?.corner_radius ?? 14

            Button(action: {
                if canSubmit {
                    handleSubmit()
                } else {
                    withAnimation { showValidationToast = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                        withAnimation { showValidationToast = false }
                    }
                }
            }) {
                Text((config.cta_text ?? "Continue").interpolated())
                    .font(.headline)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(canSubmit ? Color(hex: ctaBg) : Color(hex: ctaDisabledBg ?? ctaBg).opacity(0.4))
                    .cornerRadius(CGFloat(ctaRadius))
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
        }
        .overlay(alignment: .bottom) {
            if showValidationToast {
                let missingField = visibleFields.first(where: { f in
                    guard f.required else { return false }
                    let v = values[f.id]
                    return v == nil || (v as? String)?.isEmpty == true
                })
                Text("Please fill in \(missingField?.label ?? "required fields")")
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
        .simultaneousGesture(TapGesture().onEnded {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        })
        .onAppear {
            restoreSavedValues()
            initializeDefaults()
        }
        .environment(\.locationAdvanceSettlement, locationSettlement)
    }

    // MARK: - Field visibility

    private var visibleFields: [FormField] {
        fields.filter { field in
            guard let dep = field.depends_on, let depFieldId = dep.field_id else { return true }
            let depValue = values[depFieldId]
            switch dep.operator_type ?? "" {
            case "not_empty", "is_set":
                guard let val = depValue else { return false }
                return "\(val)" != ""
            case "empty":
                guard let val = depValue else { return true }
                return "\(val)" == ""
            case "equals":
                guard let expected = dep.value?.value else { return false }
                return ConditionEvaluator.valuesEqual(depValue ?? "", expected)
            case "not_equals":
                guard let expected = dep.value?.value else { return true }
                return !ConditionEvaluator.valuesEqual(depValue ?? "", expected)
            case "contains":
                guard let expected = dep.value?.value else { return false }
                return "\(depValue ?? "")".contains("\(expected)")
            case "gt":
                guard let expected = ConditionEvaluator.toDouble(dep.value?.value),
                      let actual = ConditionEvaluator.toDouble(depValue) else { return false }
                return actual > expected
            case "lt":
                guard let expected = ConditionEvaluator.toDouble(dep.value?.value),
                      let actual = ConditionEvaluator.toDouble(depValue) else { return false }
                return actual < expected
            default:
                return true
            }
        }
    }

    private var canSubmit: Bool {
        for field in visibleFields where field.required {
            let value = values[field.id]
            if value == nil { return false }
            if let str = value as? String, str.isEmpty { return false }
        }
        return true
    }

    // MARK: - Restore saved values (back navigation)

    private func restoreSavedValues() {
        guard let saved = savedValues else { return }
        // Restore each field value from previously saved step responses
        for field in fields {
            if let val = saved[field.id], values[field.id] == nil {
                values[field.id] = val
            }
        }
    }

    // MARK: - Default values

    private func initializeDefaults() {
        // Apply fieldDefaults from StepConfigOverride first
        if let fieldDefaults = config.field_defaults {
            for (fieldId, val) in fieldDefaults {
                if values[fieldId] == nil {
                    values[fieldId] = val.value
                }
            }
        }
        // Then apply per-field default_value (doesn't override hook-injected defaults)
        for field in fields {
            if let defaultVal = field.config?.default_value?.value {
                if values[field.id] == nil {
                    values[field.id] = defaultVal
                }
            }
        }
    }

    // MARK: - Label

    private func fieldLabel(_ field: FormField) -> some View {
        // One Text, so the asterisk trails the last word when the label wraps.
        let label = Text((field.label ?? "").interpolated()).font(.subheadline.weight(.medium))
        return field.required ? label + Text(" *").font(.subheadline.weight(.medium)).foregroundColor(.red) : label
    }

    // MARK: - Field control dispatcher

    @ViewBuilder
    private func fieldControl(_ field: FormField) -> some View {
        switch field.type {
        case .text, .email, .phone:
            textField(field)
        case .url:
            UrlFieldView(field: field, value: bindingFor(field))
        case .password:
            PasswordFieldView(field: field, value: bindingFor(field))
        case .textarea:
            textArea(field)
        case .number:
            numberField(field)
        case .date:
            datePicker(field)
        case .time:
            timePicker(field)
        case .datetime:
            dateTimePicker(field)
        case .select:
            selectField(field)
        case .slider:
            sliderField(field)
        case .toggle:
            toggleField(field)
        case .stepper:
            stepperField(field)
        case .segmented:
            segmentedField(field)
        case .location:
            LocationFieldView(
                field: field,
                value: Binding(
                    get: { values[field.id] },
                    set: { values[field.id] = $0; errors[field.id] = nil }
                ),
                apiClient: apiClient
            )
        case .rating:
            RatingFieldView(field: field, value: bindingFor(field))
        case .range_slider:
            RangeSliderFieldView(field: field, value: bindingFor(field))
        case .image_picker:
            ImagePickerFieldView(field: field, value: bindingFor(field))
        case .color:
            ColorFieldView(field: field, value: bindingFor(field))
        case .multiline_chips:
            MultilineChipsFieldView(field: field, value: bindingFor(field))
        case .signature:
            SignatureFieldView(field: field, value: bindingFor(field))
        }
    }

    /// Generic binding helper that drops the per-field error on any change.
    /// Used by the renderer views which all need this same pattern.
    private func bindingFor(_ field: FormField) -> Binding<Any?> {
        Binding(
            get: { values[field.id] },
            set: { values[field.id] = $0; errors[field.id] = nil }
        )
    }

    // MARK: - Text

    private func textField(_ field: FormField) -> some View {
        let binding = Binding<String>(
            get: { values[field.id] as? String ?? "" },
            set: { values[field.id] = $0; errors[field.id] = nil }
        )
        return TextField((field.placeholder ?? "").interpolated(), text: binding)
            .appdnaTextInputName(FieldAccessibility.name(label: field.label.interpolated(), placeholder: field.placeholder?.interpolated()))
            .appdnaFieldChrome(field, focused: focusedFieldId == field.id, hasError: errors[field.id] != nil)
            .focused($focusedFieldId, equals: field.id)
            .keyboardType(keyboardType(for: field))
            .autocapitalization(autocap(for: field))
    }

    private func textArea(_ field: FormField) -> some View {
        let binding = Binding<String>(
            get: { values[field.id] as? String ?? "" },
            set: { values[field.id] = $0; errors[field.id] = nil }
        )
        return TextEditor(text: binding)
            .appdnaTextInputName(FieldAccessibility.name(label: field.label.interpolated(), placeholder: field.placeholder?.interpolated()))
            // The editor's own system-background layer would cover the field chrome's fill.
            .scrollContentBackground(.hidden)
            .frame(minHeight: 80, maxHeight: 150)
            .appdnaFieldChrome(
                field,
                focused: focusedFieldId == field.id,
                hasError: errors[field.id] != nil,
                fallbackBorder: Color.gray.opacity(0.3)
            )
            .focused($focusedFieldId, equals: field.id)
    }

    private func numberField(_ field: FormField) -> some View {
        let binding = Binding<String>(
            get: {
                if let num = values[field.id] as? Double {
                    let places = field.config?.decimal_places ?? 0
                    return places > 0 ? String(format: "%.\(places)f", num) : String(Int(num))
                }
                return values[field.id] as? String ?? ""
            },
            set: {
                values[field.id] = Double($0)
                errors[field.id] = nil
            }
        )
        return HStack {
            TextField((field.placeholder ?? "0").interpolated(), text: binding)
                .appdnaTextInputName(FieldAccessibility.name(label: field.label.interpolated(), placeholder: field.placeholder?.interpolated()))
                .textFieldStyle(.roundedBorder)
                .keyboardType(.decimalPad)
            if let unit = field.config?.unit {
                Text(unit)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
        }
    }

    // MARK: - Date/Time

    /// What a form step stores for a picked date, time or date-and-time: the date wheel's shapes in `zone`
    /// (`DateWheelAnswer` / `AnswerTime`). An unknown type stores a date-and-time. Android `formStepDateAnswer`.
    static func formStepAnswer(_ date: Date, type: FormFieldType?, zone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        switch type {
        case .date: return DateWheelAnswer.string(for: date, mode: "date", calendar: calendar)
        case .time: return AnswerTime.timeString(date, in: zone)
        default: return AnswerTime.dateTimeString(date, in: zone)
        }
    }

    /// Parse min/max date config (ISO `yyyy-MM-dd`)
    /// into a `ClosedRange<Date>` and apply via SwiftUI's `in:` parameter.
    /// Mirrors Android `DatePickerDialog.datePicker.minDate/maxDate`.
    ///
    /// Each bound is a `yyyy-MM-dd` date at midnight in `zone`, the zone the picker draws its days in: the app's
    /// (`AnswerTime.zone`), so the bound is that calendar day on the picker. A value that does not parse is no
    /// bound. A descending pair is no range at all. Android's `formDateBounds` (IsoInstant.parseDateOnlyLocalMs)
    /// reproduces this for its system dialog, which draws days in the phone's zone; the shared fixture
    /// `dto_parsing/form_date_bounds_parsing` pins both in one zone.
    private func dateRange(for field: FormField) -> ClosedRange<Date>? {
        Self.dateRange(minDate: field.config?.min_date, maxDate: field.config?.max_date, zone: AnswerTime.zone)
    }

    /// Internal for the shared fixture.
    static func dateRange(minDate: String?, maxDate: String?, zone: TimeZone) -> ClosedRange<Date>? {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        fmt.timeZone = zone
        fmt.locale = Locale(identifier: "en_US_POSIX")
        guard let min = minDate.flatMap({ fmt.date(from: $0) })
                ?? maxDate.flatMap({ fmt.date(from: $0) }) else { return nil }
        let lower = minDate.flatMap { fmt.date(from: $0) } ?? Date.distantPast
        let upper = maxDate.flatMap { fmt.date(from: $0) } ?? Date.distantFuture
        guard lower <= upper else { return nil }
        _ = min // silence unused
        return lower...upper
    }

    @ViewBuilder
    private func datePicker(_ field: FormField) -> some View {
        let binding = Binding<Date>(
            get: { values[field.id] as? Date ?? Date() },
            set: { values[field.id] = $0; errors[field.id] = nil }
        )
        // The day is picked on the app's calendar (`AnswerTime.zone`), so today and the bounds are the app's.
        if let range = dateRange(for: field) {
            DatePicker("", selection: binding, in: range, displayedComponents: .date)
                .datePickerStyle(.compact).labelsHidden()
                .environment(\.timeZone, AnswerTime.zone)
        } else {
            DatePicker("", selection: binding, displayedComponents: .date)
                .datePickerStyle(.compact).labelsHidden()
                .environment(\.timeZone, AnswerTime.zone)
        }
    }

    private func timePicker(_ field: FormField) -> some View {
        let binding = Binding<Date>(
            get: { values[field.id] as? Date ?? Date() },
            set: { values[field.id] = $0; errors[field.id] = nil }
        )
        return DatePicker(
            "",
            selection: binding,
            displayedComponents: .hourAndMinute
        )
        .datePickerStyle(.compact)
        .labelsHidden()
        // The wall time is picked in the app's zone, the zone it is stored in.
        .environment(\.timeZone, AnswerTime.zone)
    }

    @ViewBuilder
    private func dateTimePicker(_ field: FormField) -> some View {
        let binding = Binding<Date>(
            get: { values[field.id] as? Date ?? Date() },
            set: { values[field.id] = $0; errors[field.id] = nil }
        )
        if let range = dateRange(for: field) {
            DatePicker("", selection: binding, in: range, displayedComponents: [.date, .hourAndMinute])
                .datePickerStyle(.compact).labelsHidden()
                .environment(\.timeZone, AnswerTime.zone)
        } else {
            DatePicker("", selection: binding, displayedComponents: [.date, .hourAndMinute])
                .datePickerStyle(.compact).labelsHidden()
                .environment(\.timeZone, AnswerTime.zone)
        }
    }

    // MARK: - Select

    /// A form Select renders through the SAME engine the `input_select` CONTENT block uses
    /// whenever the author picked a layout other than the dropdown.
    ///
    /// The console offers six display styles on a form Select. iOS honoured NONE of them: this
    /// always produced a `.menu` Picker, which on device is "a small list, only visible when
    /// press-and-holding the label" — exactly the report. Android's form renderer never read
    /// `display_style` either, so the control was dead on both platforms while the console preview
    /// drew the tiles it promised.
    ///
    /// Delegating rather than reimplementing is the point. Six layouts, category chips, option
    /// sets, bottom sheets and twenty styling keys already exist in `FormInputSelectBlock`; a
    /// second copy here would diverge from it by the next release.
    ///
    /// `dropdown` (the default, and every flow that never touched the setting) keeps the native
    /// Picker, so nothing that renders correctly today changes.
    @ViewBuilder
    private func selectField(_ field: FormField) -> some View {
        let style = (field.config_raw?["display_style"]?.value as? String) ?? "dropdown"
        if style != "dropdown", let block = Self.selectBlock(from: field) {
            FormInputSelectBlock(block: block, inputValues: $values)
        } else if field.config?.multi_select == true {
            multiSelectField(field)
        } else {
            singleSelectField(field)
        }
    }

    /// A synthetic `input_select` ContentBlock carrying this field's options and raw config.
    ///
    /// Built by round-tripping through the REAL `ContentBlock` decoder rather than a hand-written
    /// initializer: the type has ~245 properties and a custom `init(from:)`, so any by-hand
    /// construction would be a second parser to keep in step with the first.
    private static func selectBlock(from field: FormField) -> ContentBlock? {
        var dict: [String: Any] = [
            "id": field.id,
            "type": "input_select",
            "field_id": field.id,
            "field_label": field.label,
            "field_required": field.required,
        ]
        if let placeholder = field.placeholder { dict["field_placeholder"] = placeholder }
        if let raw = field.config_raw {
            dict["field_config"] = raw.mapValues { $0.value }
        }
        if let opts = field.options {
            dict["field_options"] = opts.map { opt -> [String: Any] in
                var o: [String: Any] = ["id": opt.id ?? (opt.label ?? "")]
                if let label = opt.label { o["label"] = label }
                if let icon = opt.icon { o["icon"] = icon }
                if let value = opt.value?.value { o["value"] = value }
                return o
            }
        }
        guard JSONSerialization.isValidJSONObject(dict),
              let data = try? JSONSerialization.data(withJSONObject: dict),
              let block = try? JSONDecoder().decode(ContentBlock.self, from: data)
        else { return nil }
        return block
    }

    private func singleSelectField(_ field: FormField) -> some View {
        let options = field.options ?? []
        let binding = Binding<String>(
            get: { values[field.id] as? String ?? "" },
            set: { values[field.id] = $0; errors[field.id] = nil }
        )
        return Picker((field.placeholder ?? "Select").interpolated(), selection: binding) {
            Text((field.placeholder ?? "Select...").interpolated()).tag("")
            ForEach(options) { opt in
                Text((opt.label ?? "").interpolated()).tag(opt.id)
            }
        }
        .pickerStyle(.menu)
    }

    // multi_select mirrors Android FormStepComposable.SelectField:
    // value shape is [String] (List<String>), additions capped by max_selections.
    private func multiSelectField(_ field: FormField) -> some View {
        let options = field.options ?? []
        let maxSelections = field.config?.max_selections
        let selected: [String] = {
            if let arr = values[field.id] as? [String] { return arr }
            if let str = values[field.id] as? String {
                return str.split(separator: ",").map(String.init).filter { !$0.isEmpty }
            }
            return []
        }()
        return VStack(alignment: .leading, spacing: 8) {
            ForEach(options) { opt in
                let optId = opt.id ?? ""
                let checked = selected.contains(optId)
                Button(action: {
                    var updated = selected
                    if checked {
                        updated.removeAll { $0 == optId }
                    } else if maxSelections == nil || updated.count < maxSelections! {
                        updated.append(optId)
                    }
                    values[field.id] = updated
                    errors[field.id] = nil
                }) {
                    HStack {
                        Image(systemName: checked ? "checkmark.square.fill" : "square")
                            .foregroundColor(checked ? .accentColor : .secondary)
                        Text((opt.label ?? "").interpolated())
                            .foregroundColor(.primary)
                        Spacer()
                    }
                }
                .buttonStyle(.plain)
            }
            if !selected.isEmpty {
                Text(maxSelections != nil ? "\(selected.count) / \(maxSelections!) selected" : "\(selected.count) selected")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }

    // MARK: - Slider

    private func sliderField(_ field: FormField) -> some View {
        // Clamp the ClosedRange (min<max, step>0); an inverted/degenerate config would trap Slider(in:).
        let step = { let s = field.config?.step ?? 1; return s > 0 ? s : 1 }()
        let minVal = min(field.config?.min_value ?? 0, field.config?.max_value ?? 100)
        let maxVal = max(field.config?.max_value ?? 100, minVal + step)
        let unit = field.config?.unit ?? ""

        let binding = Binding<Double>(
            get: { values[field.id] as? Double ?? minVal },
            set: { values[field.id] = $0 }
        )

        return VStack(spacing: 4) {
            HStack {
                Text("\(Int(binding.wrappedValue))\(unit.isEmpty ? "" : " \(unit)")")
                    .font(.headline)
                Spacer()
            }
            Slider(value: binding, in: minVal...maxVal, step: step)
            HStack {
                Text("\(Int(minVal))")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Text("\(Int(maxVal))")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }

    // MARK: - Toggle

    private func toggleField(_ field: FormField) -> some View {
        let binding = Binding<Bool>(
            get: { values[field.id] as? Bool ?? false },
            set: { values[field.id] = $0 }
        )
        // `field.style.background_color` (or input_style.fill_color
        // sub-key) tints the Toggle's on-track. Mirrors the Android Switch's
        // `checkedTrackColor`. Falls back to system tint if no style set.
        let inputStyle = field.style?.input_style?.value as? [String: Any]
        let trackHex = field.style?.background_color
            ?? (inputStyle?["fill_color"] as? String)
            ?? (inputStyle?["background_color"] as? String)
        return Toggle((field.label ?? "").interpolated(), isOn: binding)
            .tint(trackHex.map { Color(hex: $0) } ?? .accentColor)
    }

    // MARK: - Stepper

    private func stepperField(_ field: FormField) -> some View {
        // Clamp the ClosedRange (min<max, step>0); an inverted/degenerate config would trap Stepper(in:).
        let step = max(Int(field.config?.step ?? 1), 1)
        let minVal = min(Int(field.config?.min_value ?? 0), Int(field.config?.max_value ?? 100))
        let maxVal = max(Int(field.config?.max_value ?? 100), minVal + step)

        let binding = Binding<Int>(
            get: { values[field.id] as? Int ?? minVal },
            set: { values[field.id] = $0 }
        )

        return Stepper(value: binding, in: minVal...maxVal, step: step) {
            HStack {
                Text("\(binding.wrappedValue)")
                    .font(.headline)
                if let unit = field.config?.unit {
                    Text(unit)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    // MARK: - Segmented

    private func segmentedField(_ field: FormField) -> some View {
        let options = field.options ?? []
        let binding = Binding<String>(
            get: { values[field.id] as? String ?? options.first?.id ?? "" },
            set: { values[field.id] = $0 }
        )
        return Picker("", selection: binding) {
            ForEach(options) { opt in
                Text((opt.label ?? "").interpolated()).tag(opt.id)
            }
        }
        .pickerStyle(.segmented)
    }

    // MARK: - Validation & Submit

    private func handleSubmit() {
        errors.removeAll()

        for field in visibleFields {
            if field.required {
                let val = values[field.id]
                if val == nil || (val as? String)?.isEmpty == true {
                    errors[field.id] = "\(field.label) is required"
                }
            }

            if let pattern = field.validation?.pattern,
               let val = values[field.id] as? String,
               !val.isEmpty {
                let regex = try? NSRegularExpression(pattern: pattern)
                let range = NSRange(val.startIndex..., in: val)
                if regex?.firstMatch(in: val, range: range) == nil {
                    errors[field.id] = field.validation?.pattern_message ?? "Invalid format"
                }
            }

            /*
             * `min_length` and `validate_format` were DECODED BY BOTH PLATFORMS AND READ BY
             * NEITHER, so neither ever rejected anything.
             *
             * `max_length` has always truncated in `FormFieldRendererExtras`, which is what made
             * the pair look symmetric in the DTO when only one half existed. `validate_format` is
             * worse than absent: the console shows a "Validate URL Format" switch that reads
             * `!== false`, so it is ON for every URL field ever authored and did nothing.
             *
             * Both messages are shared verbatim with Android and pinned by
             * `scripts/__tests__/default-user-copy-parity.test.ts`.
             */
            if let minLength = field.config?.min_length,
               minLength > 0,
               let val = values[field.id] as? String,
               !val.isEmpty,
               val.count < minLength,
               errors[field.id] == nil {
                let unit = minLength == 1 ? "character" : "characters"
                errors[field.id] = "Enter at least \(minLength) \(unit)"
            }

            if field.type == .url,
               field.config?.validate_format != false,
               let val = values[field.id] as? String,
               !val.isEmpty,
               errors[field.id] == nil,
               !FormFieldFormats.looksLikeURL(val) {
                errors[field.id] = "Enter a valid URL"
            }
        }

        if errors.isEmpty {
            // Each date/time field is stored in the shapes every date answer uses (the date wheel's and the
            // input_date / input_time / input_datetime blocks'), in the app's zone (`AnswerTime.zone`):
            //   date     → "yyyy-MM-dd"
            //   time     → "HH:mm:00+09:00"            (the wall time picked, with the zone's offset; UTC as Z)
            //   datetime → "yyyy-MM-dd'T'HH:mm:00+09:00"
            // `formStepAnswer` is that rule, shared with Android's form step.
            let fieldTypeById = Dictionary(fields.map { ($0.id, $0.type) }, uniquingKeysWith: { first, _ in first })
            var response: [String: Any] = [:]
            for (key, val) in values {
                if let date = val as? Date {
                    response[key] = Self.formStepAnswer(date, type: fieldTypeById[key], zone: AnswerTime.zone)
                } else {
                    response[key] = val
                }
            }
            // The step advances: a Location field whose resolve is still in flight stores the text
            // the user typed (into `values`, through its holder), and its late reply is dropped. Only
            // here, after validation: a REQUIRED field with a resolve in flight has no answer, so
            // `canSubmit` is false and Continue stays gated. `response` was built from `values`
            // above, so the settled answers are added to it directly.
            onNext(locationSettlement.settleInto(response))
        }
    }

    // MARK: - Helpers

    private func keyboardType(for field: FormField) -> UIKeyboardType {
        switch field.type {
        case .email: return .emailAddress
        case .phone: return .phonePad
        case .number: return .decimalPad
        default:
            switch field.config?.keyboard_type {
            case "email": return .emailAddress
            case "number": return .numberPad
            case "phone": return .phonePad
            case "url": return .URL
            default: return .default
            }
        }
    }

    private func autocap(for field: FormField) -> UITextAutocapitalizationType {
        switch field.config?.autocapitalize {
        case "none": return .none
        case "words": return .words
        case "sentences": return .sentences
        case "characters": return .allCharacters
        default:
            return field.type == .email ? .none : .sentences
        }
    }
}

// MARK: - iOS 15 compatibility

extension View {
    @ViewBuilder
    func scrollDismissesKeyboardCompat() -> some View {
        if #available(iOS 16.0, *) {
            self.scrollDismissesKeyboard(.interactively)
        } else {
            self
        }
    }
}
