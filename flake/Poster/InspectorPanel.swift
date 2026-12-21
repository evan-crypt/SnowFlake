import SwiftUI

struct InspectorPanel: View {
    @Bindable var editor: EditorState
    @State private var showEffects = false
    @State private var showAddAnimation = false
    @State private var editingAnimation: IDBox? = nil

    var body: some View {
        ScrollView {
            if editor.selectedLayer == nil {
                VStack(spacing: 8) {
                    Image(systemName: "hand.tap").font(.title2).foregroundStyle(Theme.textSecondary)
                    Text("Tap a layer on the canvas to edit it.")
                        .font(.system(size: 14)).foregroundStyle(Theme.textSecondary)
                }
                .padding(.top, 50)
                .frame(maxWidth: .infinity)
            } else {
                VStack(spacing: 12) {
                    actions
                    contentControls
                    transform
                    styleSection
                    depthAndBlend
                    spinSection
                    animationsSection
                    statesSection
                }
                .padding(14)
            }
        }
        .sheet(isPresented: $showEffects) {
            EffectsSheet(editor: editor)
                .presentationDetents([.medium, .large])
        }
        .sheet(item: $editingAnimation) { anim in
            CustomAnimationEditor(editor: editor, animationID: anim.id)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showAddAnimation) {
            KeyPathPicker { kp in
                guard let layer = editor.selectedLayer else { return }
                editor.checkpoint()
                var anim = CustomAnimation.starter(for: kp)
                if kp == .positionX || kp == .positionY {
                    let base = kp == .positionX ? Double(layer.position.x) * TendiesExporter.docW
                                                : Double(layer.position.y) * TendiesExporter.docH
                    anim.keyframes = [AnimKeyframe(time: 0, value: base), AnimKeyframe(time: 1, value: base - 30)]
                }
                var updated = layer
                updated.animations.append(anim)
                editor.selectedLayer = updated
                showAddAnimation = false
                editingAnimation = IDBox(id: anim.id)
            }
            .presentationDetents([.medium])
        }
    }

    private var sel: Layer? { editor.selectedLayer }

    private func bind<T>(_ get: @escaping (Layer) -> T, _ set: @escaping (inout Layer, T) -> Void, _ fallback: T) -> Binding<T> {
        Binding(get: { sel.map(get) ?? fallback },
                set: { v in editor.updateSelected { set(&$0, v) } })
    }

    private func bindC<T>(_ get: @escaping (Layer) -> T, _ set: @escaping (inout Layer, T) -> Void, _ fallback: T) -> Binding<T> {
        Binding(get: { sel.map(get) ?? fallback },
                set: { v in editor.checkpoint(); editor.updateSelected { set(&$0, v) } })
    }

    private var actions: some View {
        HStack(spacing: 8) {
            actionButton("Effects", "wand.and.stars", tint: Theme.accent2) { showEffects = true }
            actionButton("Copy", "plus.square.on.square") { editor.duplicateSelected() }
            actionButton("Forward", "square.2.layers.3d.top.filled") { editor.moveSelected(by: 1) }
            actionButton("Back", "square.2.layers.3d.bottom.filled") { editor.moveSelected(by: -1) }
            actionButton(sel?.locked == true ? "Unlock" : "Lock", sel?.locked == true ? "lock.fill" : "lock.open") {
                editor.checkpoint(); editor.updateSelected { $0.locked.toggle() }
            }
            actionButton("Delete", "trash", tint: .red) { editor.deleteSelected() }
        }
    }

    private func actionButton(_ title: String, _ icon: String, tint: Color = Theme.textPrimary,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 15, weight: .semibold))
                Text(title.loc).font(.system(size: 9, weight: .medium)).lineLimit(1)
            }
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var transform: some View {
        card("Position and size") {
            SliderRow(title: "X", value: bind({ Double($0.position.x) * 100 }, { $0.position.x = CGFloat($1 / 100) }, 50),
                      range: -20...120, format: "%.0f%%") { editor.checkpoint() }
            SliderRow(title: "Y", value: bind({ Double($0.position.y) * 100 }, { $0.position.y = CGFloat($1 / 100) }, 50),
                      range: -20...120, format: "%.0f%%") { editor.checkpoint() }
            SliderRow(title: "Scale", value: bind({ $0.scale }, { $0.scale = $1 }, 1), range: 0.05...6, format: "%.2fx") { editor.checkpoint() }
            SliderRow(title: "Rotation", value: bind({ $0.rotation * 180 / .pi }, { $0.rotation = $1 * .pi / 180 }, 0),
                      range: -180...180, format: "%.0f°") { editor.checkpoint() }
            SliderRow(title: "Opacity", value: bind({ $0.opacity }, { $0.opacity = $1 }, 1), range: 0...1) { editor.checkpoint() }
            HStack(spacing: 8) {
                chip("Center X", "arrow.left.and.right") { editor.checkpoint(); editor.updateSelected { $0.position.x = 0.5 } }
                chip("Center Y", "arrow.up.and.down") { editor.checkpoint(); editor.updateSelected { $0.position.y = 0.5 } }
                chip("Flip", "arrow.left.and.right.righttriangle.left.righttriangle.right") {
                    editor.checkpoint(); editor.updateSelected { $0.flipX.toggle() }
                }
                chip("Straighten", "level") { editor.checkpoint(); editor.updateSelected { $0.rotation = 0 } }
            }
        }
    }

    private func chip(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                Text(title.loc).font(.system(size: 9, weight: .medium)).lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 40)
            .foregroundStyle(Theme.textPrimary)
            .background(Theme.surfaceHigh, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var styleSection: some View {
        card("Style") {
            Toggle(isOn: bindC({ $0.shadow.enabled }, { $0.shadow.enabled = $1 }, false)) {
                Text("Shadow or glow").font(.system(size: 13, weight: .medium))
            }.tint(Theme.accent)
            if sel?.shadow.enabled == true {
                LabeledRow(title: "Color") {
                    ColorPicker("", selection: bind({ $0.shadow.color.color }, { $0.shadow.color = RGBAColor($1) }, .black))
                        .labelsHidden()
                }
                SliderRow(title: "Softness", value: bind({ $0.shadow.radius }, { $0.shadow.radius = $1 }, 24), range: 0...120, format: "%.0f") { editor.checkpoint() }
                SliderRow(title: "Offset X", value: bind({ $0.shadow.x }, { $0.shadow.x = $1 }, 0), range: -80...80, format: "%.0f") { editor.checkpoint() }
                SliderRow(title: "Offset Y", value: bind({ $0.shadow.y }, { $0.shadow.y = $1 }, 12), range: -80...80, format: "%.0f") { editor.checkpoint() }
            }
            SliderRow(title: "Blur", value: bind({ $0.adjust.blur }, { $0.adjust.blur = $1 }, 0), range: 0...60, format: "%.0f") { editor.checkpoint() }
            SliderRow(title: "Brightness", value: bind({ $0.adjust.brightness }, { $0.adjust.brightness = $1 }, 0), range: -0.5...0.5) { editor.checkpoint() }
            SliderRow(title: "Contrast", value: bind({ $0.adjust.contrast }, { $0.adjust.contrast = $1 }, 1), range: 0.5...1.8) { editor.checkpoint() }
            SliderRow(title: "Saturation", value: bind({ $0.adjust.saturation }, { $0.adjust.saturation = $1 }, 1), range: 0...2) { editor.checkpoint() }
        }
    }

    private var depthAndBlend: some View {
        card("Depth and blending") {
            Picker("", selection: bindC({ $0.depth }, { $0.depth = $1 }, .background)) {
                ForEach(DepthPlane.allCases, id: \.self) { Text($0.label).tag($0) }
            }.pickerStyle(.segmented)
            LabeledRow(title: "Blend") {
                Picker("", selection: bindC({ $0.blend }, { $0.blend = $1 }, .normal)) {
                    ForEach(BlendMode.allCases, id: \.self) { Text($0.label).tag($0) }
                }.pickerStyle(.menu).tint(Theme.accent)
            }
            Text("In front of clock puts the layer over the time, for the depth effect.")
                .font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
        }
    }

    private var spinSection: some View {
        card("Spin") {
            Toggle(isOn: bindC({ $0.spin.enabled }, { $0.spin.enabled = $1 }, false)) {
                Text("Spin forever").font(.system(size: 13, weight: .medium))
            }.tint(Theme.accent)
            if sel?.spin.enabled == true {
                SliderRow(title: "Seconds per loop", value: bind({ $0.spin.duration }, { $0.spin.duration = $1 }, 30), range: 2...120, format: "%.0f") { editor.checkpoint() }
                SliderRow(title: "Turns", value: bind({ $0.spin.turns }, { $0.spin.turns = $1 }, 1), range: 0.25...5, format: "%.2f") { editor.checkpoint() }
                Toggle(isOn: bind({ $0.spin.clockwise }, { $0.spin.clockwise = $1 }, true)) {
                    Text("Clockwise").font(.system(size: 13, weight: .medium))
                }.tint(Theme.accent)
            }
        }
    }

    private var animationsSection: some View {
        card("Animations") {
            if let layer = sel, !layer.animations.isEmpty {
                ForEach(layer.animations) { anim in
                    animationRow(anim)
                }
            } else {
                Text("Add keyframe animations, or pick one from Effects. Use the play button above to preview.")
                    .font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
            }
            Button {
                showAddAnimation = true
            } label: {
                Label("Add animation", systemImage: "plus")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .foregroundStyle(Theme.accent2)
                    .background(Theme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private func animationRow(_ anim: CustomAnimation) -> some View {
        Button {
            editingAnimation = IDBox(id: anim.id)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: anim.keyPath.icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.accent2)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(anim.keyPath.label)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(animSummary(anim))
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Button(role: .destructive) {
                    guard var layer = editor.selectedLayer else { return }
                    editor.checkpoint()
                    layer.animations.removeAll { $0.id == anim.id }
                    editor.selectedLayer = layer
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.textSecondary)
                }
                .buttonStyle(.borderless)
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(10)
            .background(Theme.surfaceHigh, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func animSummary(_ a: CustomAnimation) -> String {
        var parts = ["\(a.keyframes.count) keyframes", String(format: "%.1fs", a.duration)]
        if a.repeatForever { parts.append("loops") }
        if a.autoreverses { parts.append("reverses") }
        return parts.joined(separator: ", ")
    }

    private var statesSection: some View {
        card("Lock to Home transition") {
            LabeledRow(title: "Movement") {
                Picker("", selection: bindC({ $0.states.move }, { $0.states.move = $1 }, .none)) {
                    ForEach(HomeMove.allCases, id: \.self) { Text($0.label).tag($0) }
                }.pickerStyle(.menu).tint(Theme.accent)
            }
            Toggle(isOn: bindC({ $0.states.onLock }, { $0.states.onLock = $1 }, true)) {
                Text("Visible on Lock Screen").font(.system(size: 13, weight: .medium))
            }.tint(Theme.accent)
            Toggle(isOn: bindC({ $0.states.onHome }, { $0.states.onHome = $1 }, true)) {
                Text("Visible on Home Screen").font(.system(size: 13, weight: .medium))
            }.tint(Theme.accent)
            SliderRow(title: "Scale on Home Screen", value: bind({ $0.states.homeScale }, { $0.states.homeScale = $1 }, 1),
                      range: 0.2...2.5, format: "%.2fx") { editor.checkpoint() }
            Text("Switch the editor to Home Screen and drag, pinch or rotate this layer to give it its own Home Screen spot.")
                .font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
            if let l = sel, l.states.homeDX != 0 || l.states.homeDY != 0 || l.states.homeRot != 0 {
                Button("Reset Home Screen spot") {
                    editor.checkpoint()
                    editor.updateSelected { $0.states.homeDX = 0; $0.states.homeDY = 0; $0.states.homeRot = 0 }
                    Haptics.tap()
                }
                .font(.system(size: 13, weight: .semibold))
                .tint(Theme.accent)
            }
        }
    }

    @ViewBuilder
    private var contentControls: some View {
        if let layer = sel {
            switch layer.content {
            case let .text(spec): TextControls(editor: editor, spec: spec)
            case let .photo(_, radius): photoControls(radius)
            case let .sticker(symbol, color): stickerControls(symbol, color)
            case let .shape(spec): ShapeControls(editor: editor, spec: spec)
            case let .media(m): mediaControls(m)
            }
        }
    }

    private func photoControls(_ radius: Double) -> some View {
        card("Photo") {
            SliderRow(title: "Corner radius", value: Binding(
                get: { radius },
                set: { v in editor.updateSelected { if case let .photo(pid, _) = $0.content { $0.content = .photo(imageID: pid, cornerRadius: v) } } }),
                      range: 0...300, format: "%.0f") { editor.checkpoint() }
        }
    }

    private func editMedia(_ f: @escaping (inout MediaSpec) -> Void) {
        editor.updateSelected {
            if case var .media(m) = $0.content { f(&m); $0.content = .media(m) }
        }
    }

    private func mediaControls(_ m: MediaSpec) -> some View {
        card(m.isVideo ? "Video" : "GIF") {
            Text("\(m.frames.count) frames, \(String(format: "%.1f", m.duration)) s loop")
                .font(.system(size: 12)).foregroundStyle(Theme.textSecondary)
            SliderRow(title: "Speed", value: Binding(get: { m.speed }, set: { v in editMedia { $0.speed = v } }),
                      range: 0.25...3, format: "%.2fx") { editor.checkpoint() }
            Toggle(isOn: Binding(get: { m.bounce }, set: { v in editor.checkpoint(); editMedia { $0.bounce = v } })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Bounce").font(.system(size: 13, weight: .medium))
                    Text("Plays forward then backward for a seamless loop")
                        .font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
                }
            }.tint(Theme.accent)
            SliderRow(title: "Corner radius", value: Binding(get: { m.cornerRadius }, set: { v in editMedia { $0.cornerRadius = v } }),
                      range: 0...300, format: "%.0f") { editor.checkpoint() }
            Button {
                editor.checkpoint()
                let img = m.frames.first.flatMap { ImageStore.shared.load($0) }
                let scale = MediaSpec.fillScale(img, deviceAspect: editor.project.device.aspect)
                editor.updateSelected {
                    $0.position = CGPoint(x: 0.5, y: 0.5)
                    $0.rotation = 0
                    $0.scale = scale
                }
                Haptics.tap()
            } label: {
                Label("Fill the screen", systemImage: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .background(Theme.surfaceHigh, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private func stickerControls(_ symbol: String, _ color: RGBAColor) -> some View {
        card("Symbol") {
            HStack {
                Image(systemName: symbol).font(.title2).foregroundStyle(color.color).frame(width: 40)
                TextField("SF Symbol name", text: Binding(
                    get: { symbol },
                    set: { v in
                        let name = v.trimmingCharacters(in: .whitespaces).lowercased()
                        guard UIImage(systemName: name) != nil else { return }
                        editor.updateSelected { if case let .sticker(_, c) = $0.content { $0.content = .sticker(symbol: name, color: c) } }
                    }))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 13, design: .monospaced))
                    .padding(8)
                    .background(Theme.surfaceHigh, in: RoundedRectangle(cornerRadius: 8))
            }
            LabeledRow(title: "Color") {
                ColorPicker("", selection: Binding(
                    get: { color.color },
                    set: { v in editor.updateSelected { if case let .sticker(sym, _) = $0.content { $0.content = .sticker(symbol: sym, color: RGBAColor(v)) } } }))
                    .labelsHidden()
            }
        }
    }

    private func card<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title.loc.uppercased()).font(.system(size: 11, weight: .bold)).tracking(0.6)
                .foregroundStyle(Theme.textSecondary)
            content()
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).panelCard()
    }
}

struct TextControls: View {
    @Bindable var editor: EditorState
    let spec: TextSpec

    private func set(_ f: @escaping (inout TextSpec) -> Void) {
        editor.updateSelected { if case var .text(s) = $0.content { f(&s); $0.content = .text(s) } }
    }

    private func b<T>(_ kp: WritableKeyPath<TextSpec, T>) -> Binding<T> {
        Binding(get: { spec[keyPath: kp] }, set: { v in set { $0[keyPath: kp] = v } })
    }

    private var fontLabel: String {
        if !spec.fontName.isEmpty { return spec.fontName }
        return ["System", "Rounded", "Serif", "Mono"][min(max(spec.design, 0), 3)]
    }

    var body: some View {
        SectionCardPublic(title: "Text") {
            TextField("Text", text: b(\.string), axis: .vertical)
                .lineLimit(1...4)
                .padding(10)
                .background(Theme.surfaceHigh, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            LabeledRow(title: "Font") {
                Menu {
                    Section("System") {
                        ForEach(Array(["System", "Rounded", "Serif", "Mono"].enumerated()), id: \.offset) { i, name in
                            Button(name) { editor.checkpoint(); set { $0.fontName = ""; $0.design = i } }
                        }
                    }
                    Section("Fonts") {
                        ForEach(TextSpec.fonts, id: \.self) { f in
                            Button(f) { editor.checkpoint(); set { $0.fontName = f } }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(fontLabel).font(.system(size: 13, weight: .semibold))
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 10))
                    }
                    .foregroundStyle(Theme.accent2)
                }
            }

            SliderRow(title: "Size", value: b(\.fontSize), range: 16...400, format: "%.0f") { editor.checkpoint() }
            if spec.fontName.isEmpty {
                SliderRow(title: "Weight", value: Binding(get: { Double(spec.weight) }, set: { v in set { $0.weight = Int(v.rounded()) } }),
                          range: 0...8, format: "%.0f") { editor.checkpoint() }
            }
            SliderRow(title: "Letter spacing", value: b(\.tracking), range: -10...60, format: "%.0f") { editor.checkpoint() }
            SliderRow(title: "Line spacing", value: b(\.lineSpacing), range: -20...80, format: "%.0f") { editor.checkpoint() }

            Picker("", selection: Binding(get: { spec.alignment }, set: { v in editor.checkpoint(); set { $0.alignment = v } })) {
                Image(systemName: "text.alignleft").tag(0)
                Image(systemName: "text.aligncenter").tag(1)
                Image(systemName: "text.alignright").tag(2)
            }
            .pickerStyle(.segmented)

            Toggle(isOn: Binding(get: { spec.caps }, set: { v in editor.checkpoint(); set { $0.caps = v } })) {
                Text("All caps").font(.system(size: 13, weight: .medium))
            }.tint(Theme.accent)

            Toggle(isOn: Binding(get: { spec.gradient != nil },
                                 set: { v in editor.checkpoint(); set { $0.gradient = v ? GradientSpec.make([0xFFF3D1, 0xD9B46A], angle: 90) : nil } })) {
                Text("Gradient fill").font(.system(size: 13, weight: .medium))
            }.tint(Theme.accent)

            if let g = spec.gradient {
                GradientSwatches(selected: g) { p in editor.checkpoint(); set { $0.gradient = p } }
                GradientEditor(spec: Binding(get: { g }, set: { v in set { $0.gradient = v } })) { editor.checkpoint() }
            } else {
                LabeledRow(title: "Color") {
                    ColorPicker("", selection: Binding(get: { spec.color.color }, set: { v in set { $0.color = RGBAColor(v) } }))
                        .labelsHidden()
                }
            }
        }
    }
}

struct ShapeControls: View {
    @Bindable var editor: EditorState
    let spec: ShapeSpec

    private func set(_ f: @escaping (inout ShapeSpec) -> Void) {
        editor.updateSelected { if case var .shape(s) = $0.content { f(&s); $0.content = .shape(s) } }
    }

    private func b<T>(_ kp: WritableKeyPath<ShapeSpec, T>) -> Binding<T> {
        Binding(get: { spec[keyPath: kp] }, set: { v in set { $0[keyPath: kp] = v } })
    }

    var body: some View {
        SectionCardPublic(title: "Shape") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ShapeSpec.Kind.allCases, id: \.self) { k in
                        let on = spec.kind == k
                        Button { editor.checkpoint(); set { $0.kind = k } } label: {
                            Image(systemName: k.symbol)
                                .font(.system(size: 16, weight: .semibold))
                                .frame(width: 44, height: 40)
                                .foregroundStyle(on ? Theme.accent2 : Theme.textPrimary)
                                .background(on ? Theme.accent.opacity(0.22) : Theme.surfaceHigh,
                                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            SliderRow(title: "Width", value: b(\.width), range: 10...1600, format: "%.0f") { editor.checkpoint() }
            if spec.kind != .line {
                SliderRow(title: "Height", value: b(\.height), range: 10...2400, format: "%.0f") { editor.checkpoint() }
            }
            if spec.kind == .rounded {
                SliderRow(title: "Corner radius", value: b(\.corner), range: 0...600, format: "%.0f") { editor.checkpoint() }
            }
            if spec.kind == .star {
                SliderRow(title: "Points", value: Binding(get: { Double(spec.points) }, set: { v in set { $0.points = Int(v.rounded()) } }),
                          range: 3...12, format: "%.0f") { editor.checkpoint() }
            }
            SliderRow(title: spec.kind == .line ? "Thickness" : "Outline (0 is filled)", value: b(\.outline), range: 0...80, format: "%.0f") { editor.checkpoint() }

            Toggle(isOn: Binding(get: { spec.gradient != nil },
                                 set: { v in editor.checkpoint(); set { $0.gradient = v ? GradientSpec.presets[3].1 : nil } })) {
                Text("Gradient fill").font(.system(size: 13, weight: .medium))
            }.tint(Theme.accent)

            if let g = spec.gradient {
                GradientSwatches(selected: g) { p in editor.checkpoint(); set { $0.gradient = p } }
                GradientEditor(spec: Binding(get: { g }, set: { v in set { $0.gradient = v } })) { editor.checkpoint() }
            } else {
                LabeledRow(title: "Color") {
                    ColorPicker("", selection: Binding(get: { spec.color.color }, set: { v in set { $0.color = RGBAColor(v) } }))
                        .labelsHidden()
                }
            }
        }
    }
}

struct EffectsSheet: View {
    @Bindable var editor: EditorState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                    ForEach(Effects.catalog) { preset in
                        Button { preset.apply(editor); dismiss() } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                Image(systemName: preset.symbol).font(.system(size: 22, weight: .semibold))
                                    .foregroundStyle(Theme.accent)
                                Text(preset.title).font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text(preset.subtitle).font(.system(size: 11))
                                    .foregroundStyle(Theme.textSecondary).lineLimit(2)
                            }
                            .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
                            .padding(14)
                            .panelCard()
                        }
                    }
                }
                .padding(16)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Effects")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }
        .preferredColorScheme(.dark)
    }
}

struct IDBox: Identifiable {
    var id: UUID
}

struct KeyPathPicker: View {
    var onPick: (AnimKeyPath) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                    ForEach(AnimKeyPath.allCases) { kp in
                        Button {
                            onPick(kp)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Image(systemName: kp.icon)
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(Theme.accent)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundStyle(Theme.textSecondary)
                                }
                                Text(kp.label)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text(kp.rawValue)
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(Theme.surfaceHigh, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
            .background(Theme.bg)
            .navigationTitle("Pick property")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct CustomAnimationEditor: View {
    @Bindable var editor: EditorState
    let animationID: UUID
    @Environment(\.dismiss) private var dismiss

    private var binding: Binding<CustomAnimation>? {
        guard let layer = editor.selectedLayer,
              let idx = layer.animations.firstIndex(where: { $0.id == animationID }) else { return nil }
        return Binding(
            get: {
                editor.selectedLayer?.animations[idx] ?? CustomAnimation(keyPath: .opacity, keyframes: [])
            },
            set: { newVal in
                guard var l = editor.selectedLayer,
                      let i = l.animations.firstIndex(where: { $0.id == animationID }) else { return }
                l.animations[i] = newVal
                editor.selectedLayer = l
            }
        )
    }

    var body: some View {
        NavigationStack {
            if let bind = binding {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        header(bind.wrappedValue)

                        timingCard(bind)

                        keyframesCard(bind)

                        Spacer(minLength: 20)
                    }
                    .padding(14)
                }
                .background(Theme.bg)
                .navigationTitle(bind.wrappedValue.keyPath.label)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
            } else {
                Text("Animation not found")
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func header(_ a: CustomAnimation) -> some View {
        HStack(spacing: 10) {
            Image(systemName: a.keyPath.icon)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 40, height: 40)
                .background(Theme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(a.keyPath.label).font(.headline)
                Text(a.keyPath.rawValue).font(.caption.monospaced()).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
        }
    }

    private func timingCard(_ bind: Binding<CustomAnimation>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Timing").font(.caption.bold()).foregroundStyle(Theme.textSecondary)
            SliderRow(title: "Duration, s", value: bind.duration, range: 0.1...60, format: "%.2f") { editor.checkpoint() }
            SliderRow(title: "Delay offset, s", value: bind.timeOffset, range: 0...30, format: "%.2f") { editor.checkpoint() }
            HStack {
                Text("Easing").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.textSecondary)
                Spacer()
                Picker("", selection: bind.timing) {
                    ForEach(AnimTimingFunction.allCases) { t in Text(t.label).tag(t) }
                }.pickerStyle(.menu).tint(Theme.accent)
            }
            Toggle(isOn: bind.repeatForever) { Text("Repeat forever").font(.system(size: 13, weight: .medium)) }.tint(Theme.accent)
            Toggle(isOn: bind.autoreverses) { Text("Autoreverse (play back and forth)").font(.system(size: 13, weight: .medium)) }.tint(Theme.accent)
        }
        .padding(12)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func keyframesCard(_ bind: Binding<CustomAnimation>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Keyframes (\(bind.wrappedValue.keyframes.count))").font(.caption.bold()).foregroundStyle(Theme.textSecondary)
                Spacer()
                Button {
                    editor.checkpoint()
                    let kp = bind.wrappedValue.keyPath
                    let last = bind.wrappedValue.keyframes.last?.value ?? kp.defaultEnd
                    let lastT = bind.wrappedValue.keyframes.last?.time ?? 0
                    let t = min(1, lastT + 0.25)
                    bind.wrappedValue.keyframes.append(AnimKeyframe(time: t, value: last))
                    bind.wrappedValue.keyframes.sort { $0.time < $1.time }
                } label: {
                    Label("Add keyframe", systemImage: "plus")
                        .font(.caption.bold())
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Theme.accent.opacity(0.14), in: Capsule())
                        .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
            }

            ForEach(bind.wrappedValue.keyframes) { kf in
                keyframeRow(bind, kf.id)
            }

            Text("Time runs from 0 (start) to 1 (end). Values use Core Animation units: points for position, radians for rotation.")
                .font(.system(size: 10))
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(12)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func keyframeRow(_ bind: Binding<CustomAnimation>, _ kfID: UUID) -> some View {
        let kp = bind.wrappedValue.keyPath
        let idx = bind.wrappedValue.keyframes.firstIndex(where: { $0.id == kfID })

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                if let i = idx {
                    Text("#\(i + 1)")
                        .font(.caption2.monospaced().bold())
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                if bind.wrappedValue.keyframes.count > 2 {
                    Button(role: .destructive) {
                        editor.checkpoint()
                        bind.wrappedValue.keyframes.removeAll { $0.id == kfID }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.red.opacity(0.75))
                    }
                    .buttonStyle(.borderless)
                }
            }

            SliderRow(title: "Time", value: Binding(
                get: { bind.wrappedValue.keyframes.first { $0.id == kfID }?.time ?? 0 },
                set: { v in
                    if let i = bind.wrappedValue.keyframes.firstIndex(where: { $0.id == kfID }) {
                        bind.wrappedValue.keyframes[i].time = v
                    }
                }
            ), range: 0...1, format: "%.2f") { editor.checkpoint() }

            SliderRow(title: "Value", value: Binding(
                get: { bind.wrappedValue.keyframes.first { $0.id == kfID }?.value ?? 0 },
                set: { v in
                    if let i = bind.wrappedValue.keyframes.firstIndex(where: { $0.id == kfID }) {
                        bind.wrappedValue.keyframes[i].value = v
                    }
                }
            ), range: kp.defaultRange, format: valueFormat(for: kp)) { editor.checkpoint() }
        }
        .padding(10)
        .background(Theme.surfaceHigh, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func valueFormat(for kp: AnimKeyPath) -> String {
        switch kp {
        case .rotationZ: return "%.2f rad"
        case .opacity, .scale, .scaleX, .scaleY: return "%.2f"
        default: return "%.0f"
        }
    }
}
