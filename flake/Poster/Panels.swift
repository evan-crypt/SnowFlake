import SwiftUI
import UIKit
import PhotosUI

struct SliderRow: View {
    let title: String
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    var format: String = "%.2f"
    var onCommit: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title.loc).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.textSecondary)
                Spacer()
                Text(String(format: format, value)).font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(Theme.textSecondary)
            }
            Slider(value: $value, in: range) { editing in if editing { onCommit() } }
                .tint(Theme.accent)
        }
    }
}

struct SectionCardPublic<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title.loc.uppercased()).font(.system(size: 11, weight: .bold)).tracking(0.6)
                .foregroundStyle(Theme.textSecondary)
            content
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).panelCard()
    }
}

struct LabeledRow<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        HStack {
            Text(title.loc).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.textSecondary)
            Spacer()
            content
        }
    }
}

struct LayerListPanel: View {
    @Bindable var editor: EditorState
    var onSelect: () -> Void = {}
    @State private var renaming: Layer?
    @State private var newName = ""

    var body: some View {
        Group {
            if editor.project.layers.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "square.3.layers.3d").font(.title2).foregroundStyle(Theme.textSecondary)
                    Text("No layers yet. Tap Add.")
                        .font(.system(size: 14)).foregroundStyle(Theme.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(editor.project.layers.reversed()) { layer in
                        row(layer)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: 3, leading: 12, bottom: 3, trailing: 12))
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    editor.selectedLayerID = layer.id
                                    editor.deleteSelected()
                                } label: { Label("Delete", systemImage: "trash") }
                            }
                            .contextMenu {
                                Button("Rename", systemImage: "pencil") { newName = layer.name; renaming = layer }
                                Button(layer.locked ? "Unlock" : "Lock", systemImage: layer.locked ? "lock.open" : "lock") {
                                    editor.update(layer.id) { $0.locked.toggle() }
                                }
                                Button("Duplicate", systemImage: "plus.square.on.square") {
                                    editor.selectedLayerID = layer.id
                                    editor.duplicateSelected()
                                }
                                Button("Delete", systemImage: "trash", role: .destructive) {
                                    editor.selectedLayerID = layer.id
                                    editor.deleteSelected()
                                }
                            }
                    }
                    .onMove { editor.moveLayers(from: $0, to: $1) }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .alert("Rename Layer", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Save") {
                if let l = renaming { editor.update(l.id) { $0.name = newName } }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
    }

    private func row(_ layer: Layer) -> some View {
        let selected = layer.id == editor.selectedLayerID
        return HStack(spacing: 12) {
            Image(systemName: layer.symbolName)
                .font(.system(size: 14, weight: .semibold))
                .frame(width: 30, height: 30)
                .background(Theme.surfaceHigh, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(layer.name).font(.system(size: 14, weight: .medium)).lineLimit(1)
                HStack(spacing: 5) {
                    Text(layer.depth.label)
                    if layer.gyro.isActive { Image(systemName: "gyroscope") }
                    if layer.motion.isActive { Image(systemName: "film") }
                }
                .font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Button { editor.update(layer.id) { $0.locked.toggle() } } label: {
                Image(systemName: layer.locked ? "lock.fill" : "lock.open")
                    .foregroundStyle(layer.locked ? Theme.accent2 : Theme.textSecondary.opacity(0.6))
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.borderless)
            Button { editor.update(layer.id) { $0.isHidden.toggle() } } label: {
                Image(systemName: layer.isHidden ? "eye.slash" : "eye")
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.borderless)
        }
        .foregroundStyle(Theme.textPrimary)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(selected ? Theme.surfaceHigh : Theme.surface,
                    in: RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
            .strokeBorder(selected ? Theme.accent : .clear, lineWidth: 1.5))
        .opacity(layer.isHidden ? 0.55 : 1)
        .contentShape(Rectangle())
        .onTapGesture {
            editor.selectedLayerID = layer.id
            onSelect()
        }
    }
}

struct GradientEditor: View {
    @Binding var spec: GradientSpec
    var onCommit: () -> Void = {}

    private func edit(_ id: UUID, _ f: (inout GradientSpec.Stop) -> Void) {
        guard let i = spec.stops.firstIndex(where: { $0.id == id }) else { return }
        f(&spec.stops[i])
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(spec.fill)
                .frame(height: 44)
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.stroke))

            Picker("Type", selection: $spec.kind) {
                Text("Linear").tag(GradientSpec.Kind.linear)
                Text("Radial").tag(GradientSpec.Kind.radial)
                Text("Angular").tag(GradientSpec.Kind.angular)
            }
            .pickerStyle(.segmented)

            if spec.kind != .radial {
                SliderRow(title: "Angle", value: $spec.angle, range: 0...360, format: "%.0f°", onCommit: onCommit)
            }

            ForEach(spec.stops) { stop in
                HStack(spacing: 10) {
                    ColorPicker("", selection: Binding(
                        get: { stop.color.color },
                        set: { v in edit(stop.id) { $0.color = RGBAColor(v) } }))
                        .labelsHidden()
                    Slider(value: Binding(
                        get: { stop.location },
                        set: { v in edit(stop.id) { $0.location = v } }), in: 0...1) { if $0 { onCommit() } }
                        .tint(Theme.accent)
                    if spec.stops.count > 2 {
                        Button {
                            onCommit()
                            spec.stops.removeAll { $0.id == stop.id }
                        } label: {
                            Image(systemName: "minus.circle.fill").foregroundStyle(Theme.textSecondary)
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }

            if spec.stops.count < 6 {
                Button {
                    onCommit()
                    let c = spec.stops.last?.color ?? .white
                    spec.stops.append(.init(color: c, location: 1))
                } label: {
                    Label("Add color", systemImage: "plus")
                        .font(.system(size: 13, weight: .semibold))
                }
                .buttonStyle(.borderless)
                .tint(Theme.accent)
            }
        }
    }
}

struct GradientSwatches: View {
    var selected: GradientSpec?
    let onPick: (GradientSpec) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(GradientSpec.presets, id: \.0) { name, g in
                    Button { onPick(g) } label: {
                        VStack(spacing: 5) {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(g.fill)
                                .frame(width: 54, height: 78)
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(selected?.stops.map(\.color) == g.stops.map(\.color) ? Theme.accent2 : Theme.stroke,
                                                  lineWidth: selected?.stops.map(\.color) == g.stops.map(\.color) ? 2 : 1))
                            Text(name).font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                        }
                        .frame(width: 62)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct BackgroundPanel: View {
    @Bindable var editor: EditorState
    @State private var photoItem: PhotosPickerItem?
    @State private var homeItem: PhotosPickerItem?

    private enum Kind: Int { case color, gradient, photo }

    private var kind: Kind {
        switch editor.project.background {
        case .solid: return .color
        case .gradient: return .gradient
        case .photo: return .photo
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                SectionCardPublic(title: "Background") {
                    Picker("", selection: Binding(get: { kind.rawValue }, set: { setKind(Kind(rawValue: $0) ?? .color) })) {
                        Text("Color").tag(0)
                        Text("Gradient").tag(1)
                        Text("Photo").tag(2)
                    }
                    .pickerStyle(.segmented)

                    switch editor.project.background {
                    case let .solid(c):
                        ColorPicker("Color", selection: Binding(
                            get: { c.color },
                            set: { editor.project.background = .solid(RGBAColor($0)) }))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Theme.textSecondary)
                    case let .gradient(g):
                        GradientSwatches(selected: g) { p in
                            editor.checkpoint(); editor.project.background = .gradient(p)
                        }
                        GradientEditor(spec: Binding(
                            get: { g },
                            set: { editor.project.background = .gradient($0) })) { editor.checkpoint() }
                    case .photo:
                        photoButton("Replace photo")
                    }
                    if kind != .photo {
                        photoButton("Use a photo")
                    }
                }

                homeSection

                SectionCardPublic(title: "Adjust") {
                    SliderRow(title: "Blur", value: $editor.project.bgAdjust.blur, range: 0...60, format: "%.0f") { editor.checkpoint() }
                    SliderRow(title: "Brightness", value: $editor.project.bgAdjust.brightness, range: -0.5...0.5) { editor.checkpoint() }
                    SliderRow(title: "Contrast", value: $editor.project.bgAdjust.contrast, range: 0.5...1.8) { editor.checkpoint() }
                    SliderRow(title: "Saturation", value: $editor.project.bgAdjust.saturation, range: 0...2) { editor.checkpoint() }
                    SliderRow(title: "Vignette", value: $editor.project.vignette, range: 0...1) { editor.checkpoint() }
                    SliderRow(title: "Grain", value: $editor.project.grain, range: 0...1) { editor.checkpoint() }
                    if !editor.project.bgAdjust.isDefault || editor.project.vignette > 0 || editor.project.grain > 0 {
                        Button("Reset adjustments") {
                            editor.checkpoint()
                            editor.project.bgAdjust = Adjust()
                            editor.project.vignette = 0
                            editor.project.grain = 0
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .tint(Theme.accent)
                    }
                }

                ParticleControls(editor: editor)
                RevealControls(editor: editor)
                ClockControls(editor: editor)
            }
            .padding(14)
        }
        .onChange(of: photoItem) { _, item in loadPhoto(item) }
        .onChange(of: homeItem) { _, item in loadPhoto(item, home: true) }
    }

    private var homeSection: some View {
        SectionCardPublic(title: "Home Screen") {
            Toggle(isOn: Binding(
                get: { editor.project.homeBackground != nil },
                set: { on in
                    editor.checkpoint()
                    editor.project.homeBackground = on ? editor.project.background : nil
                })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Different background").font(.system(size: 14, weight: .medium))
                    Text("Fades to this one when you unlock. Switch the editor to Home Screen to see it.")
                        .font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
                }
            }
            .tint(Theme.accent)
            if let home = editor.project.homeBackground {
                switch home {
                case let .solid(c):
                    ColorPicker("Color", selection: Binding(
                        get: { c.color },
                        set: { editor.project.homeBackground = .solid(RGBAColor($0)) }))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                case let .gradient(g):
                    GradientEditor(spec: Binding(
                        get: { g },
                        set: { editor.project.homeBackground = .gradient($0) })) { editor.checkpoint() }
                case .photo:
                    EmptyView()
                }
                GradientSwatches(selected: nil) { p in
                    editor.checkpoint(); editor.project.homeBackground = .gradient(p)
                }
                PhotosPicker(selection: $homeItem, matching: .images) {
                    Label("Home Screen photo", systemImage: "photo.badge.plus")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .background(Theme.surfaceHigh, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .foregroundStyle(Theme.textPrimary)
                }
            }
        }
    }

    private func photoButton(_ title: String) -> some View {
        PhotosPicker(selection: $photoItem, matching: .images) {
            Label(title, systemImage: "photo.badge.plus")
                .font(.system(size: 14, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 42)
                .background(Theme.surfaceHigh, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .foregroundStyle(Theme.textPrimary)
        }
    }

    private func setKind(_ k: Kind) {
        guard k != kind else { return }
        switch k {
        case .color:
            editor.checkpoint()
            if case let .gradient(g) = editor.project.background, let first = g.stops.first {
                editor.project.background = .solid(first.color)
            } else {
                editor.project.background = .solid(.hex(0x0E211B))
            }
        case .gradient:
            editor.checkpoint()
            editor.project.background = .gradient(GradientSpec.presets[0].1)
        case .photo:
            break
        }
    }

    private func loadPhoto(_ item: PhotosPickerItem?, home: Bool = false) {
        guard let item else { return }
        Task {
            if let data = try? await item.loadTransferable(type: Data.self),
               let img = UIImage(data: data) {
                await MainActor.run {
                    let id = ImageStore.shared.save(img)
                    editor.checkpoint()
                    if home {
                        editor.project.homeBackground = .photo(imageID: id)
                        homeItem = nil
                    } else {
                        editor.project.background = .photo(imageID: id)
                        photoItem = nil
                    }
                }
            }
        }
    }
}

struct ClockControls: View {
    @Bindable var editor: EditorState

    var body: some View {
        SectionCardPublic(title: "Clock and device") {
            picker("Font", selection: $editor.project.clock.font, cases: ClockFont.allCases) { $0.label }
            picker("Digits", selection: $editor.project.clock.numbering, cases: ClockNumbering.allCases) { $0.label }
            HStack {
                Text("Tint").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.textSecondary)
                Spacer()
                if editor.project.clock.tintColor != nil {
                    Button("Clear") { editor.project.clock.tintColor = nil }
                        .font(.system(size: 12, weight: .semibold))
                        .buttonStyle(.borderless)
                }
                ColorPicker("", selection: Binding(
                    get: { editor.project.clock.tintColor?.color ?? .white },
                    set: { editor.project.clock.tintColor = RGBAColor($0) }))
                    .labelsHidden()
            }
            picker("Screen", selection: $editor.project.role, cases: PosterRole.allCases) { $0.label }
            picker("Preview device", selection: $editor.project.device, cases: DevicePreset.all) { $0.name }
        }
    }

    private func picker<T: Hashable>(_ title: String, selection: Binding<T>,
                                     cases: [T], label: @escaping (T) -> String) -> some View {
        HStack {
            Text(title.loc).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.textSecondary)
            Spacer()
            Picker(title, selection: selection) {
                ForEach(cases, id: \.self) { Text(label($0)).tag($0) }
            }
            .pickerStyle(.menu).tint(Theme.accent)
        }
    }
}

struct ParticleControls: View {
    @Bindable var editor: EditorState

    var body: some View {
        SectionCardPublic(title: "Full-screen effect") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 8)], spacing: 8) {
                ForEach(ParticleKind.allCases, id: \.self) { kind in
                    let on = editor.project.particles.kind == kind
                    Button {
                        editor.checkpoint(); editor.project.particles.kind = kind
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: kind.symbol).font(.system(size: 18, weight: .semibold))
                            Text(kind.label).font(.system(size: 10, weight: .medium)).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, minHeight: 58)
                        .background(on ? Theme.accent.opacity(0.22) : Theme.surfaceHigh,
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(on ? Theme.accent : .clear, lineWidth: 1.5))
                        .foregroundStyle(on ? Theme.accent2 : Theme.textPrimary)
                    }
                    .buttonStyle(.plain)
                }
            }
            if editor.project.particles.kind != .none {
                SliderRow(title: "Density", value: $editor.project.particles.intensity, range: 0...1) { editor.checkpoint() }
                SliderRow(title: "Speed", value: $editor.project.particles.speed, range: 0...1) { editor.checkpoint() }
                SliderRow(title: "Wind", value: $editor.project.particles.angle, range: -35...35, format: "%.0f°") { editor.checkpoint() }
                SliderRow(title: "Size", value: $editor.project.particles.fluffy, range: 0...1) { editor.checkpoint() }
            }
        }
    }
}

struct RevealControls: View {
    @Bindable var editor: EditorState

    var body: some View {
        SectionCardPublic(title: "Reveal animation") {
            LabeledRow(title: "Effect") {
                Picker("", selection: Binding(
                    get: { editor.project.reveal.anim },
                    set: { editor.checkpoint(); editor.project.reveal.anim = $0 })) {
                    ForEach(RevealAnim.allCases, id: \.self) { Text($0.label).tag($0) }
                }.pickerStyle(.menu).tint(Theme.accent)
            }
            if editor.project.reveal.anim != .none {
                LabeledRow(title: "Apply to") {
                    Picker("", selection: $editor.project.reveal.target) {
                        ForEach(RevealTarget.allCases, id: \.self) { Text($0.label).tag($0) }
                    }.pickerStyle(.menu).tint(Theme.accent)
                }
                SliderRow(title: "Duration, s", value: $editor.project.reveal.duration, range: 0.2...2.5, format: "%.1f") { editor.checkpoint() }
                Text("Plays when the Lock Screen wakes and when the Home Screen appears.")
                    .font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
            }
        }
    }
}
