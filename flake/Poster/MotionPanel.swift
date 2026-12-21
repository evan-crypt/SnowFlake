import SwiftUI

struct MotionPanel: View {
    @Bindable var editor: EditorState
    @Binding var playhead: Double
    @Binding var playing: Bool

    private var layer: Layer? { editor.selectedLayer }
    private var motion: Motion { layer?.motion ?? Motion() }
    private var dur: Double { max(0.05, motion.duration) }
    private var progress: Double { min(max(playhead / dur, 0), 1) }
    private var keyHere: MotionKey? { motion.keys.first { abs($0.t - progress) < 0.012 } }

    var body: some View {
        ScrollView {
            if let layer {
                VStack(spacing: 12) {
                    transport
                    timeline
                    keyButtons
                    if let k = keyHere { keyEditor(k) } else { hint }
                    settings
                    presets(layer)
                }
                .padding(12)
            } else {
                Text("Select a layer to animate it.")
                    .font(.system(size: 13)).foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 200)
            }
        }
        .onChange(of: editor.selectedLayerID) { _, _ in playhead = 0 }
    }

    private func edit(_ f: (inout Motion) -> Void) {
        editor.updateSelected { f(&$0.motion) }
    }

    private var transport: some View {
        HStack(spacing: 10) {
            Button {
                Haptics.tap()
                playing.toggle()
            } label: {
                Image(systemName: playing ? "pause.fill" : "play.fill")
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 40, height: 34)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .foregroundStyle(.white)
            }
            .disabled(!motion.isActive)
            Text(String(format: "%.1f s / %.1f s", playhead, dur))
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
            Spacer()
            Picker("", selection: Binding(get: { motion.loop }, set: { v in editor.checkpoint(); edit { $0.loop = v } })) {
                ForEach(MotionLoop.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(width: 190)
        }
    }

    private var timeline: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width - 16)
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.surfaceHigh)
                ForEach(ticks, id: \.self) { s in
                    Rectangle().fill(Theme.textSecondary.opacity(0.25))
                        .frame(width: 1, height: s.truncatingRemainder(dividingBy: 1) == 0 ? 14 : 7)
                        .offset(x: 8 + w * s / dur, y: 16)
                }
                if motion.keys.count >= 2 {
                    let ts = motion.keys.map(\.t)
                    let a = ts.min() ?? 0, b = ts.max() ?? 0
                    Capsule().fill(Theme.accent.opacity(0.35))
                        .frame(width: max(2, w * (b - a)), height: 4)
                        .offset(x: 8 + w * a)
                }
                ForEach(motion.keys) { k in
                    let on = abs(k.t - progress) < 0.012
                    Rectangle()
                        .fill(on ? Theme.accent2 : Color.white)
                        .frame(width: 11, height: 11)
                        .rotationEffect(.degrees(45))
                        .offset(x: 8 + w * k.t - 5.5)
                }
                Rectangle().fill(Theme.accent2)
                    .frame(width: 2)
                    .padding(.vertical, 4)
                    .offset(x: 8 + w * progress - 1)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                playing = false
                var p = min(max((v.location.x - 8) / w, 0), 1)
                if let near = motion.keys.min(by: { abs($0.t - p) < abs($1.t - p) }),
                   abs(near.t - p) * w < 10 {
                    if abs(near.t - progress) > 0.001 { Haptics.pick() }
                    p = near.t
                }
                playhead = p * dur
            })
        }
        .frame(height: 52)
    }

    private var ticks: [Double] {
        let step = dur > 8 ? 1.0 : 0.5
        return Array(stride(from: 0, through: dur, by: step))
    }

    private var keyButtons: some View {
        HStack(spacing: 8) {
            small(keyHere == nil ? "Add key" : "Key set", "plus.diamond", disabled: keyHere != nil) {
                editor.checkpoint()
                edit { $0.upsert(at: progress) { _ in } }
                Haptics.thud()
            }
            small("Delete key", "minus.diamond", disabled: keyHere == nil) {
                guard let k = keyHere else { return }
                editor.checkpoint()
                edit { $0.keys.removeAll { $0.id == k.id } }
                Haptics.warn()
            }
            small("Clear", "trash", disabled: motion.keys.isEmpty) {
                editor.checkpoint()
                edit { $0.keys.removeAll() }
                playing = false
                Haptics.warn()
            }
        }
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

    private var hint: some View {
        Text("Move the playhead, then drag, pinch or rotate the layer on the canvas. A keyframe is set for you at that time.")
            .font(.system(size: 12)).foregroundStyle(Theme.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func keyEditor(_ k: MotionKey) -> some View {
        func bind(_ get: @escaping (MotionKey) -> Double, _ set: @escaping (inout MotionKey, Double) -> Void) -> Binding<Double> {
            Binding(get: { get(k) }, set: { v in
                edit { m in
                    if let i = m.keys.firstIndex(where: { $0.id == k.id }) { set(&m.keys[i], v) }
                }
            })
        }
        return SectionCardPublic(title: "Keyframe at \(String(format: "%.1f", k.t * dur)) s") {
            SliderRow(title: "Move X", value: bind({ $0.dx }, { $0.dx = $1 }), range: -1.5...1.5, format: "%.2f") { editor.checkpoint() }
            SliderRow(title: "Move Y", value: bind({ $0.dy }, { $0.dy = $1 }), range: -1.5...1.5, format: "%.2f") { editor.checkpoint() }
            SliderRow(title: "Scale", value: bind({ $0.scale }, { $0.scale = $1 }), range: 0.05...4, format: "%.2fx") { editor.checkpoint() }
            SliderRow(title: "Rotation", value: bind({ $0.rot * 180 / .pi }, { $0.rot = $1 * .pi / 180 }),
                      range: -720...720, format: "%.0f°") { editor.checkpoint() }
            SliderRow(title: "Opacity", value: bind({ $0.alpha }, { $0.alpha = $1 }), range: 0...1, format: "%.2f") { editor.checkpoint() }
        }
    }

    private var settings: some View {
        SectionCardPublic(title: "Timing") {
            SliderRow(title: "Length", value: Binding(get: { motion.duration }, set: { v in
                let old = dur
                edit { $0.duration = v }
                playhead = playhead / old * max(0.05, v)
            }), range: 0.3...30, format: "%.1f s") { editor.checkpoint() }
            LabeledRow(title: "Easing") {
                Picker("", selection: Binding(get: { motion.easing }, set: { v in editor.checkpoint(); edit { $0.easing = v } })) {
                    ForEach(AnimTimingFunction.allCases) { Text($0.label.loc).tag($0) }
                }
                .pickerStyle(.menu).tint(Theme.accent)
            }
        }
    }

    private func presets(_ layer: Layer) -> some View {
        SectionCardPublic(title: "Quick start") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 8)], spacing: 8) {
                ForEach(Motion.Preset.allCases) { p in
                    Button {
                        editor.checkpoint()
                        edit { $0 = p.motion }
                        playhead = 0
                        playing = true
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
            Text("Presets replace this layer's keyframes. You can tweak every key afterwards.")
                .font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
        }
    }
}
