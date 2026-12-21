import SwiftUI

struct GyroPanel: View {
    @Bindable var editor: EditorState
    @AppStorage("gyroLive") private var liveOn = true
    @State private var strength: Double = 24
    @State private var held = false
    private var tilt: Tilt { Tilt.shared }

    private var layer: Layer? { editor.selectedLayer }
    private var gyro: Gyro { layer?.gyro ?? Gyro() }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                previewCard
                sceneCard
                if let layer {
                    presets(layer)
                    linksCard
                    if gyro.has3D { depthCard }
                } else {
                    Text("Select a layer to give it gyro effects.")
                        .font(.system(size: 13)).foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 60)
                }
                note
            }
            .padding(12)
        }
        .onAppear { setLive(liveOn) }
        .onDisappear { setLive(false); tilt.manual = nil }
    }

    private func setLive(_ on: Bool) {
        if on && !held { tilt.hold(); held = true }
        if !on && held { tilt.release(); held = false }
    }

    private func edit(_ f: (inout Gyro) -> Void) {
        editor.updateSelected { f(&$0.gyro) }
    }

    private var previewCard: some View {
        SectionCardPublic(title: "Preview") {
            HStack(alignment: .top, spacing: 14) {
                pad
                VStack(alignment: .leading, spacing: 10) {
                    Toggle(isOn: Binding(get: { liveOn }, set: { v in
                        liveOn = v
                        setLive(v)
                        Haptics.pick()
                    })) {
                        Text("Move with phone").font(.system(size: 13, weight: .medium))
                    }
                    .tint(Theme.accent)
                    .disabled(!tilt.available)
                    Button {
                        tilt.recenter()
                    } label: {
                        Label("Recenter", systemImage: "scope")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 32)
                            .background(Theme.surfaceHigh, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(!tilt.live)
                    Text(tilt.available ? "Drag the pad to tilt by hand." : "No motion sensor here. Drag the pad to tilt.")
                        .font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
                }
            }
        }
    }

    private var pad: some View {
        let side: CGFloat = 104
        let t = tilt.current
        return ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surfaceHigh)
            Rectangle().fill(Theme.textSecondary.opacity(0.25)).frame(width: 1, height: side - 16)
            Rectangle().fill(Theme.textSecondary.opacity(0.25)).frame(width: side - 16, height: 1)
            Circle().strokeBorder(Theme.textSecondary.opacity(0.3), lineWidth: 1).frame(width: side * 0.55)
            Circle()
                .fill(Theme.accentGradient)
                .frame(width: 22, height: 22)
                .shadow(color: Theme.accent.opacity(0.6), radius: 6)
                .offset(x: t.x * (side / 2 - 14), y: t.y * (side / 2 - 14))
        }
        .frame(width: side, height: side)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { v in
                let r = side / 2 - 14
                let x = max(-1, min(1, (v.location.x - side / 2) / r))
                let y = max(-1, min(1, (v.location.y - side / 2) / r))
                if tilt.manual == nil { Haptics.soft() }
                tilt.manual = CGPoint(x: x, y: y)
            }
            .onEnded { _ in
                withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { tilt.manual = nil }
            })
    }

    private var sceneCard: some View {
        SectionCardPublic(title: "Whole wallpaper") {
            HStack(spacing: 8) {
                small("Auto depth", "square.3.layers.3d.down.right") {
                    editor.checkpoint()
                    editor.project.autoDepth()
                    Haptics.thud()
                }
                small("Clear all", "xmark.circle", disabled: !editor.project.usesGyro) {
                    editor.checkpoint()
                    for i in editor.project.layers.indices { editor.project.layers[i].gyro.links.removeAll() }
                    editor.project.bgParallax = 0
                    Haptics.warn()
                }
            }
            SliderRow(title: "Background drift", value: Binding(get: { editor.project.bgParallax },
                                                                 set: { editor.project.bgParallax = $0.rounded() }),
                      range: 0...40, format: "%.0f pt") { editor.checkpoint() }
            Text("Auto depth makes layers further forward move more, like the Apple depth wallpapers.")
                .font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
        }
    }

    private func presets(_ layer: Layer) -> some View {
        SectionCardPublic(title: "Quick effects for \(layer.name)") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 8)], spacing: 8) {
                ForEach(Gyro.Preset.allCases) { p in
                    Button {
                        editor.checkpoint()
                        edit { $0.links = p.links(strength.rounded()) }
                        Haptics.thud()
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: p.symbol).font(.system(size: 16, weight: .semibold))
                            Text(p.label).font(.system(size: 10, weight: .medium))
                        }
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(Theme.surfaceHigh, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .foregroundStyle(Theme.textPrimary)
                    }
                    .buttonStyle(.plain)
                }
            }
            SliderRow(title: "Strength", value: $strength, range: 4...80, format: "%.0f")
            if gyro.isActive {
                HStack(spacing: 8) {
                    small("Reverse all", "arrow.left.arrow.right") {
                        editor.checkpoint()
                        edit { g in for i in g.links.indices { (g.links[i].min, g.links[i].max) = (g.links[i].max, g.links[i].min) } }
                        Haptics.tap()
                    }
                    small("Scale to strength", "dial.medium") {
                        editor.checkpoint()
                        edit { g in
                            let peak = g.links.filter { !$0.prop.isAngle }.map { max(abs($0.min), abs($0.max)) }.max() ?? 0
                            guard peak > 0 else { return }
                            let f = strength / peak
                            for i in g.links.indices where !g.links[i].prop.isAngle {
                                g.links[i].min = (g.links[i].min * f).rounded()
                                g.links[i].max = (g.links[i].max * f).rounded()
                            }
                        }
                        Haptics.tap()
                    }
                }
            }
        }
    }

    private var linksCard: some View {
        SectionCardPublic(title: "Effects (\(gyro.links.count)/10)") {
            if gyro.links.isEmpty {
                Text("No effects yet. Pick a quick effect or add one.")
                    .font(.system(size: 12)).foregroundStyle(Theme.textSecondary)
            }
            ForEach(gyro.links) { l in linkRow(l) }
            small("Add effect", "plus.circle", disabled: gyro.links.count >= 10) {
                editor.checkpoint()
                let used = Set(gyro.links.map { "\($0.axis.rawValue)\($0.prop.rawValue)" })
                let next = [GyroLink(axis: .x, prop: .moveX), GyroLink(axis: .y, prop: .moveY),
                            GyroLink(axis: .x, prop: .tiltY, min: -20, max: 20),
                            GyroLink(axis: .y, prop: .tiltX, min: 20, max: -20),
                            GyroLink(axis: .x, prop: .spin, min: -10, max: 10)]
                    .first { !used.contains("\($0.axis.rawValue)\($0.prop.rawValue)") } ?? GyroLink()
                edit { $0.links.append(next) }
                Haptics.thud()
            }
        }
    }

    private func linkRow(_ l: GyroLink) -> some View {
        func bind<T>(_ kp: WritableKeyPath<GyroLink, T>) -> Binding<T> {
            Binding(get: { (gyro.links.first { $0.id == l.id } ?? l)[keyPath: kp] }, set: { v in
                edit { g in
                    if let i = g.links.firstIndex(where: { $0.id == l.id }) { g.links[i][keyPath: kp] = v }
                }
            })
        }
        let live = l.value(tilt.current)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Menu {
                    Picker("", selection: Binding(get: { l.prop }, set: { v in
                        editor.checkpoint()
                        edit { g in
                            guard let i = g.links.firstIndex(where: { $0.id == l.id }) else { return }
                            if g.links[i].prop.isAngle != v.isAngle {
                                g.links[i].min = v.isAngle ? -15 : -20
                                g.links[i].max = v.isAngle ? 15 : 20
                            }
                            g.links[i].prop = v
                        }
                    })) {
                        ForEach(GyroProp.allCases, id: \.self) { Label($0.label, systemImage: $0.symbol).tag($0) }
                    }
                } label: {
                    Label(l.prop.label, systemImage: l.prop.symbol)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                }
                Spacer()
                Text(String(format: l.prop.unit, live))
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(Theme.accent2)
                Button {
                    editor.checkpoint()
                    edit { g in
                        if let i = g.links.firstIndex(where: { $0.id == l.id }) { (g.links[i].min, g.links[i].max) = (g.links[i].max, g.links[i].min) }
                    }
                    Haptics.tap()
                } label: { Image(systemName: "arrow.left.arrow.right").font(.system(size: 12, weight: .bold)) }
                .buttonStyle(.plain)
                .padding(.horizontal, 4)
                Button {
                    editor.checkpoint()
                    edit { $0.links.removeAll { $0.id == l.id } }
                    Haptics.warn()
                } label: { Image(systemName: "trash").font(.system(size: 12, weight: .bold)) }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.textSecondary)
            }
            Picker("", selection: Binding(get: { l.axis }, set: { v in editor.checkpoint(); bind(\.axis).wrappedValue = v })) {
                ForEach(GyroAxis.allCases, id: \.self) { Text($0.short).tag($0) }
            }
            .pickerStyle(.segmented)
            SliderRow(title: l.axis == .x ? "Tilted left" : "Tilted forward",
                      value: Binding(get: { bind(\.min).wrappedValue }, set: { bind(\.min).wrappedValue = $0.rounded() }),
                      range: l.prop.range, format: l.prop.unit) { editor.checkpoint() }
            SliderRow(title: l.axis == .x ? "Tilted right" : "Tilted back",
                      value: Binding(get: { bind(\.max).wrappedValue }, set: { bind(\.max).wrappedValue = $0.rounded() }),
                      range: l.prop.range, format: l.prop.unit) { editor.checkpoint() }
        }
        .padding(10)
        .background(Theme.surfaceHigh.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var depthCard: some View {
        SectionCardPublic(title: "3D") {
            SliderRow(title: "Camera distance", value: Binding(get: { gyro.depth }, set: { v in edit { $0.depth = v.rounded() } }),
                      range: 150...2000, format: "%.0f") { editor.checkpoint() }
            Text("Closer means stronger 3D. 3D tilt needs the perspective support in iOS, so it can look flatter on some versions.")
                .font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
        }
    }

    private var note: some View {
        Text("Gyro wallpapers export as one motion wallpaper. Background and Middle layers go behind the clock, In front of clock layers float above it. Lock and Home Screen layouts still work.")
            .font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func small(_ title: String, _ icon: String, disabled: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title.loc, systemImage: icon)
                .font(.system(size: 12, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 34)
                .background(Theme.surfaceHigh, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .foregroundStyle(disabled ? Theme.textSecondary.opacity(0.5) : Theme.textPrimary)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}
