import SwiftUI
import UIKit

struct EditorView: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss

    @State private var editor: EditorState
    @State private var panel: Panel = .layers
    @State private var exportState: ExportState = .idle
    @State private var shareURL: IdentifiableURL?
    @State private var showPreview = false
    @State private var stateView = 0
    @State private var showExportName = false
    @State private var exportName = ""
    @State private var exportTarget: ExportTarget = .share
    @State private var sizes: [UUID: CGSize] = [:]
    @State private var showClock = true
    @State private var playAnims = false
    @State private var guideX = false
    @State private var guideY = false
    @State private var showAddSheet = false
    @State private var toast: String?
    @State private var saveTask: Task<Void, Never>?

    @State private var dragStart: CGPoint?
    @State private var scaleStart: Double?
    @State private var rotationStart: Double?
    @State private var rotationSnap = false
    @State private var playhead: Double = 0
    @State private var epoch: Double = 0

    enum Panel: String, CaseIterable, Identifiable {
        case layers = "Layers"
        case background = "Canvas"
        case inspect = "Layer"
        case motion = "Motion"
        case gyro = "Gyro"
        case add = "Add"
        var id: String { rawValue }
        var icon: String {
            switch self {
            case .layers: return "square.3.layers.3d"
            case .background: return "paintpalette"
            case .inspect: return "slider.horizontal.3"
            case .motion: return "film"
            case .gyro: return "gyroscope"
            case .add: return "plus"
            }
        }
    }

    enum ExportState: Equatable { case idle, rendering, saved, failed(String) }
    enum ExportTarget { case share, home }

    init(project: WallpaperProject) {
        _editor = State(initialValue: EditorState(project: project))
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            canvasArea
            stateToggle
            panelBar
            panelContent
                .frame(height: 300)
        }
        .background(Theme.bg.ignoresSafeArea())
        .sheet(item: $shareURL) { ShareSheet(items: [$0.url]) }
        .fullScreenCover(isPresented: $showPreview) {
            PosterPreview(project: editor.project)
        }
        .alert("File name", isPresented: $showExportName) {
            TextField("Name", text: $exportName)
            Button("Export") { performTendiesExport(name: exportName) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Name for the .tendies file")
        }
        .sheet(isPresented: $showAddSheet) {
            AddLayerSheet(editor: editor) { panel = .inspect }
                .presentationDetents([.medium, .large])
        }
        .onChange(of: editor.project) { _, _ in scheduleSave() }
        .onChange(of: playAnims) { _, on in if on { epoch = Date().timeIntervalSinceReferenceDate } }
        .toast($toast)
        .preferredColorScheme(.dark)
    }

    private var topBar: some View {
        HStack(spacing: 4) {
            Button {
                saveTask?.cancel()
                library.upsert(editor.project)
                dismiss()
            } label: {
                Image(systemName: "chevron.left").font(.headline)
                    .frame(width: 36, height: 40)
            }

            TextField("Name", text: Binding(
                get: { editor.project.name },
                set: { editor.project.name = $0 }))
                .font(.headline)
                .textFieldStyle(.plain)
                .frame(maxWidth: .infinity)

            ToolButton(systemName: "arrow.uturn.backward", isDisabled: !editor.canUndo) { editor.undo() }
            ToolButton(systemName: "arrow.uturn.forward", isDisabled: !editor.canRedo) { editor.redo() }
            ToolButton(systemName: stateView == 1 ? "square.grid.2x2" : "clock", isOn: showClock) {
                withAnimation(.easeInOut(duration: 0.2)) { showClock.toggle() }
            }
            ToolButton(systemName: playAnims ? "pause.fill" : "play.fill", isOn: playAnims) { playAnims.toggle() }

            Menu {
                Button { showPreview = true } label: { Label("Preview Lock Screen", systemImage: "iphone") }
                Divider()
                Button { exportTarget = .home; performTendiesExport(name: editor.project.name) } label: {
                    Label("Add to Home", systemImage: "tray.and.arrow.down")
                }
                Button { exportTarget = .share; exportName = editor.project.name; showExportName = true } label: {
                    Label("Share .tendies", systemImage: "square.and.arrow.up")
                }
                Button { exportImage() } label: { Label("Save as Image", systemImage: "photo") }
            } label: {
                Group {
                    switch exportState {
                    case .rendering: ProgressView().tint(.white)
                    case .saved: Image(systemName: "checkmark")
                    case .failed: Image(systemName: "exclamationmark.triangle")
                    default: Image(systemName: "square.and.arrow.up")
                    }
                }
                .font(.headline)
                .frame(width: 40, height: 34)
                .background(Theme.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .foregroundStyle(.white)
            }
            .padding(.leading, 4)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    private var canvasArea: some View {
        GeometryReader { geo in
            if stateView == 2 {
                bothView(geo.size)
            } else {
                editCanvas(fittedSize(in: geo.size))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.horizontal, stateView == 2 ? 12 : 24)
        .padding(.vertical, 8)
    }

    private func screen(_ size: CGSize, home: Bool, interactive: Bool) -> some View {
        ZStack {
            WallpaperCanvas(project: editor.project, size: size,
                            stateProgress: home ? 1 : 0, playAnims: playAnims,
                            showClock: showClock && !home,
                            onSize: interactive ? { id, s in
                                let unit = CGSize(width: s.width / size.width, height: s.height / size.height)
                                if sizes[id] != unit { sizes[id] = unit }
                            } : nil,
                            motionClock: scrubbing ? playhead : nil,
                            epoch: epoch,
                            tilt: editor.project.usesGyro ? .zero : nil,
                            liveTilt: editor.project.usesGyro && panel == .gyro)
            if home && showClock {
                HomeOverlay(size: size).transition(.opacity)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: size.width * 0.09, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: size.width * 0.09, style: .continuous)
            .strokeBorder(Theme.stroke, lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 24, y: 12)
    }

    private func editCanvas(_ canvasSize: CGSize) -> some View {
        ZStack {
            screen(canvasSize, home: stateView == 1, interactive: true)

            guides(canvasSize)

            if let note = editNote {
                Text(note)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(.black.opacity(0.55), in: Capsule())
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 10)
                    .allowsHitTesting(false)
            }

            if let sel = editor.selectedLayer, isShown(sel), !playAnims {
                selectionBox(for: sel, canvasSize: canvasSize)
            }
        }
        .frame(width: canvasSize.width, height: canvasSize.height)
        .contentShape(Rectangle())
        .highPriorityGesture(moveGesture(canvasSize: canvasSize))
        .simultaneousGesture(magnifyGesture())
        .simultaneousGesture(rotateGesture())
        .onTapGesture { location in tapSelect(at: location, canvasSize: canvasSize) }
    }

    private func bothView(_ avail: CGSize) -> some View {
        let half = CGSize(width: (avail.width - 14) / 2, height: avail.height - 22)
        let size = fittedSize(in: half)
        return HStack(spacing: 14) {
            ForEach([0, 1], id: \.self) { mode in
                VStack(spacing: 6) {
                    screen(size, home: mode == 1, interactive: false)
                        .onTapGesture {
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.82)) { stateView = mode }
                        }
                    Text(mode == 0 ? "Lock Screen" : "Home Screen")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func fittedSize(in available: CGSize) -> CGSize {
        let aspect = editor.project.device.aspect
        var w = available.width
        var h = w / aspect
        if h > available.height {
            h = available.height
            w = h * aspect
        }
        return CGSize(width: max(1, w), height: max(1, h))
    }

    @ViewBuilder
    private func guides(_ size: CGSize) -> some View {
        ZStack {
            if guideX {
                Rectangle().fill(Theme.accent2).frame(width: 1, height: size.height)
            }
            if guideY {
                Rectangle().fill(Theme.accent2).frame(width: size.width, height: 1)
            }
        }
        .allowsHitTesting(false)
    }

    private enum Target { case base, home, motion }

    private var scrubbing: Bool { panel == .motion && !playAnims }

    private var target: Target {
        if scrubbing && editor.selectedLayer != nil { return .motion }
        return stateView == 1 ? .home : .base
    }

    private var editNote: String? {
        switch target {
        case .motion: return "Editing keyframe at \(String(format: "%.1f", playhead)) s"
        case .home: return "Editing the Home Screen layout"
        case .base: return nil
        }
    }

    private func pose(_ layer: Layer) -> MotionKey {
        guard scrubbing, !layer.motion.keys.isEmpty else { return .at(0) }
        return layer.motion.pose(at: min(max(playhead / max(0.05, layer.motion.duration), 0), 1))
    }

    private func unitSize(_ layer: Layer) -> CGSize {
        let s = sizes[layer.id] ?? CGSize(width: 0.3, height: 0.15)
        let m = (stateView == 1 ? layer.states.homeScale : 1) * pose(layer).scale
        return CGSize(width: s.width * layer.scale * m, height: s.height * layer.scale * m)
    }

    private func shownPosition(_ layer: Layer) -> CGPoint {
        let p = layer.states.positions(base: layer.position)
        let k = pose(layer)
        let b = stateView == 1 ? p.home : p.lock
        return CGPoint(x: b.x + k.dx, y: b.y + k.dy)
    }

    private func shownRotation(_ layer: Layer) -> Double {
        layer.rotation + (stateView == 1 ? layer.states.homeRot : 0) + pose(layer).rot
    }

    private var keyProgress: Double {
        guard let m = editor.selectedLayer?.motion else { return 0 }
        return min(max(playhead / max(0.05, m.duration), 0), 1)
    }

    private func isShown(_ layer: Layer) -> Bool {
        guard !layer.isHidden else { return false }
        return stateView == 1 ? layer.states.onHome : layer.states.onLock
    }

    private func selectionBox(for layer: Layer, canvasSize: CGSize) -> some View {
        let u = unitSize(layer)
        let w = max(28, u.width * canvasSize.width + 12)
        let h = max(28, u.height * canvasSize.height + 12)
        let pos = shownPosition(layer)
        let center = CGPoint(x: pos.x * canvasSize.width, y: pos.y * canvasSize.height)
        let tint = layer.locked ? Theme.textSecondary : Theme.accent2
        return ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(tint, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            if layer.locked {
                Image(systemName: "lock.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(4)
                    .background(Theme.surfaceHigh, in: Circle())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .offset(x: 8, y: -8)
            }
        }
        .frame(width: w, height: h)
        .rotationEffect(.radians(shownRotation(layer)))
        .position(center)
        .allowsHitTesting(false)
    }

    private func hit(_ location: CGPoint, canvasSize: CGSize, includeLocked: Bool) -> Layer? {
        let p = CGPoint(x: location.x / canvasSize.width, y: location.y / canvasSize.height)
        let fg = editor.project.layers.filter { $0.depth == .foreground }
        let rest = editor.project.layers.filter { $0.depth != .foreground }
        let aspect = canvasSize.width / canvasSize.height
        for layer in (rest + fg).reversed() where isShown(layer) && (includeLocked || !layer.locked) {
            let u = unitSize(layer)
            let pos = shownPosition(layer)
            let dx = Double(p.x - pos.x)
            let dy = Double(p.y - pos.y) / Double(aspect)
            let r = shownRotation(layer)
            let c = cos(-r), s = sin(-r)
            let rx = dx * c - dy * s
            let ry = (dx * s + dy * c) * Double(aspect)
            let hw = max(Double(u.width) / 2, 0.04), hh = max(Double(u.height) / 2, 0.025)
            if abs(rx) <= hw && abs(ry) <= hh { return layer }
        }
        return nil
    }

    private func tapSelect(at location: CGPoint, canvasSize: CGSize) {
        if let layer = hit(location, canvasSize: canvasSize, includeLocked: true) {
            editor.selectedLayerID = layer.id
            if panel != .inspect && panel != .motion && panel != .gyro { panel = .inspect }
        } else {
            editor.selectedLayerID = nil
        }
    }

    private func moveGesture(canvasSize: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                if dragStart == nil {
                    if let layer = hit(value.startLocation, canvasSize: canvasSize, includeLocked: false) {
                        editor.selectedLayerID = layer.id
                    }
                    guard let sel = editor.selectedLayer, !sel.locked else { return }
                    switch target {
                    case .base: dragStart = sel.position
                    case .home: dragStart = CGPoint(x: sel.states.homeDX, y: sel.states.homeDY)
                    case .motion:
                        let k = pose(sel)
                        dragStart = CGPoint(x: k.dx, y: k.dy)
                    }
                    editor.checkpoint()
                }
                guard let start = dragStart else { return }
                let tx = value.translation.width / canvasSize.width
                let ty = value.translation.height / canvasSize.height
                if target == .home {
                    editor.updateSelected { $0.states.homeDX = start.x + tx; $0.states.homeDY = start.y + ty }
                    return
                }
                if target == .motion {
                    let p = keyProgress
                    editor.updateSelected { l in
                        l.motion.upsert(at: p) { $0.dx = start.x + tx; $0.dy = start.y + ty }
                    }
                    return
                }
                var x = min(max(start.x + value.translation.width / canvasSize.width, -0.2), 1.2)
                var y = min(max(start.y + value.translation.height / canvasSize.height, -0.2), 1.2)
                let snapX = abs(x - 0.5) < 0.012
                let snapY = abs(y - 0.5) < 0.008
                if snapX { x = 0.5 }
                if snapY { y = 0.5 }
                if snapX != guideX || snapY != guideY {
                    if snapX || snapY { Haptics.soft() }
                }
                guideX = snapX
                guideY = snapY
                editor.updateSelected { $0.position = CGPoint(x: x, y: y) }
            }
            .onEnded { _ in
                dragStart = nil
                guideX = false
                guideY = false
            }
    }

    private func magnifyGesture() -> some Gesture {
        MagnifyGesture()
            .onChanged { value in
                guard let sel = editor.selectedLayer, !sel.locked else { return }
                if scaleStart == nil {
                    switch target {
                    case .base: scaleStart = sel.scale
                    case .home: scaleStart = sel.states.homeScale
                    case .motion: scaleStart = pose(sel).scale
                    }
                    editor.checkpoint()
                }
                guard let start = scaleStart else { return }
                let v = min(max(start * value.magnification, 0.05), 10)
                switch target {
                case .base: editor.updateSelected { $0.scale = v }
                case .home: editor.updateSelected { $0.states.homeScale = v }
                case .motion:
                    let p = keyProgress
                    editor.updateSelected { l in l.motion.upsert(at: p) { $0.scale = v } }
                }
            }
            .onEnded { _ in scaleStart = nil }
    }

    private func rotateGesture() -> some Gesture {
        RotateGesture()
            .onChanged { value in
                guard let sel = editor.selectedLayer, !sel.locked else { return }
                if rotationStart == nil {
                    switch target {
                    case .base: rotationStart = sel.rotation
                    case .home: rotationStart = sel.states.homeRot
                    case .motion: rotationStart = pose(sel).rot
                    }
                    editor.checkpoint()
                }
                guard let start = rotationStart else { return }
                var r = start + value.rotation.radians
                let quarter = Double.pi / 2
                let nearest = (r / quarter).rounded() * quarter
                let snapped = abs(r - nearest) < 0.06
                if snapped { r = nearest }
                if snapped != rotationSnap {
                    rotationSnap = snapped
                    if snapped { Haptics.soft() }
                }
                switch target {
                case .base: editor.updateSelected { $0.rotation = r }
                case .home: editor.updateSelected { $0.states.homeRot = r }
                case .motion:
                    let p = keyProgress
                    editor.updateSelected { l in l.motion.upsert(at: p) { $0.rot = r } }
                }
            }
            .onEnded { _ in rotationStart = nil; rotationSnap = false }
    }

    private var stateToggle: some View {
        Picker("", selection: $stateView.animation(.spring(response: 0.4, dampingFraction: 0.82))) {
            Text("Lock Screen").tag(0)
            Text("Home Screen").tag(1)
            Text("Both").tag(2)
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
        .onChange(of: stateView) { _, _ in Haptics.pick() }
    }

    private var panelBar: some View {
        HStack(spacing: 6) {
            ForEach(Panel.allCases) { p in
                let selected = panel == p
                Button {
                    Haptics.pick()
                    if p == .add { showAddSheet = true }
                    else { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { panel = p } }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: p.icon).font(.system(size: 16, weight: .semibold))
                        Text(p.rawValue.loc).font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(selected ? .white : Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Theme.accentGradient)
                        }
                    }
                }
                .contentShape(Rectangle())
            }
        }
        .padding(6)
        .background(Theme.surface)
    }

    @ViewBuilder
    private var panelContent: some View {
        Group {
            switch panel {
            case .layers: LayerListPanel(editor: editor) { panel = .inspect }
            case .background: BackgroundPanel(editor: editor)
            case .inspect: InspectorPanel(editor: editor)
            case .motion: MotionPanel(editor: editor, playhead: $playhead, playing: $playAnims)
            case .gyro: GyroPanel(editor: editor)
            case .add: LayerListPanel(editor: editor) { panel = .inspect }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
    }

    private func scheduleSave() {
        saveTask?.cancel()
        let snapshot = editor.project
        saveTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { library.upsert(snapshot) }
        }
    }

    private func exportImage() {
        exportState = .rendering
        Task { @MainActor in
            if let img = WallpaperRenderer.render(editor.project), let data = img.pngData() {
                let url = FileManager.default.temporaryDirectory
                    .appendingPathComponent(editor.project.name.isEmpty ? "Wallpaper" : editor.project.name.replacingOccurrences(of: "/", with: "-"))
                    .appendingPathExtension("png")
                try? data.write(to: url)
                exportState = .idle
                Haptics.ok()
                shareURL = IdentifiableURL(url: url)
            } else {
                exportState = .failed("render")
                try? await Task.sleep(for: .seconds(1.5))
                exportState = .idle
            }
        }
    }

    private func performTendiesExport(name: String) {
        exportState = .rendering
        let target = exportTarget
        Task { @MainActor in
            do {
                let url = try TendiesExporter.export(editor.project, fileName: name)
                library.upsert(editor.project)
                if target == .home {
                    let n = PosterFuncs.shared.importwall(.success(url))
                    n > 0 ? Haptics.ok() : Haptics.fail()
                    toast = n > 0 ? "Added to Home" : "Couldn't add it. See logs."
                } else {
                    Haptics.ok()
                    shareURL = IdentifiableURL(url: url)
                }
                exportState = .saved
                try? await Task.sleep(for: .seconds(1.5))
                exportState = .idle
            } catch {
                exportState = .failed(error.localizedDescription)
                Haptics.fail()
                toast = error.localizedDescription
                try? await Task.sleep(for: .seconds(2))
                exportState = .idle
            }
        }
    }
}

struct IdentifiableURL: Identifiable {
    let id = UUID()
    let url: URL
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
