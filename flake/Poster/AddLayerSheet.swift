import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers

struct AddLayerSheet: View {
    @Bindable var editor: EditorState
    var onAdd: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var photoItem: PhotosPickerItem?
    @State private var cutoutBackground = false
    @State private var busy = false
    @State private var errorText: String?
    @State private var category = 0
    @State private var symbolQuery = ""
    @State private var mediaItem: PhotosPickerItem?
    @State private var mediaFill = true
    @State private var pickingFile = false
    @State private var busyText = ""

    private struct TextStyle {
        let title: String
        let spec: TextSpec
        var shadow = false
    }

    private let textStyles: [TextStyle] = [
        TextStyle(title: "Elegant", spec: TextSpec(string: "Merry Christmas", fontName: "Didot", fontSize: 120)),
        TextStyle(title: "Script", spec: TextSpec(string: "Season's Greetings", fontName: "Snell Roundhand", fontSize: 110, weight: 6)),
        TextStyle(title: "Bold", spec: TextSpec(string: "HELLO", fontSize: 160, weight: 8)),
        TextStyle(title: "Spaced", spec: TextSpec(string: "WINTER", fontSize: 70, weight: 4, tracking: 30, caps: true)),
        TextStyle(title: "Gold", spec: TextSpec(string: "Noel", fontName: "Bodoni 72", fontSize: 200,
                                                gradient: GradientSpec.make([0xFFF3D1, 0xD9B46A, 0x9C7A3C], angle: 90)), shadow: true),
        TextStyle(title: "Rounded", spec: TextSpec(string: "Let it snow", fontSize: 110, weight: 6, design: 1)),
        TextStyle(title: "Mono", spec: TextSpec(string: "12.25", fontSize: 90, weight: 3, design: 3)),
        TextStyle(title: "Body", spec: TextSpec(string: "Your words here", fontSize: 54, weight: 3)),
    ]

    private let categories: [(String, [String])] = [
        ("Holiday", ["snowflake", "gift.fill", "tree.fill", "star.fill", "sparkles", "bell.fill",
                     "moon.stars.fill", "cloud.snow.fill", "flame.fill", "heart.fill", "sparkle", "wand.and.stars",
                     "laurel.leading", "laurel.trailing", "cup.and.saucer.fill", "house.fill", "music.note",
                     "figure.skiing.downhill", "figure.snowboarding", "thermometer.snowflake"]),
        ("Nature", ["leaf.fill", "mountain.2.fill", "sun.max.fill", "moon.fill", "cloud.fill", "bolt.fill",
                    "drop.fill", "wind", "tornado", "sunrise.fill", "sunset.fill", "rainbow",
                    "pawprint.fill", "bird.fill", "fish.fill", "ladybug.fill", "tortoise.fill", "hare.fill"]),
        ("Shapes", ["circle.fill", "square.fill", "triangle.fill", "diamond.fill", "hexagon.fill", "octagon.fill",
                    "seal.fill", "shield.fill", "capsule.fill", "rhombus.fill", "pentagon.fill", "rays",
                    "circle.hexagongrid.fill", "staroflife.fill", "infinity", "atom", "suit.heart.fill", "suit.spade.fill"]),
        ("Fun", ["crown.fill", "gamecontroller.fill", "headphones", "guitars.fill", "camera.fill", "airplane",
                 "car.fill", "sailboat.fill", "globe.americas.fill", "eye.fill", "hand.wave.fill", "flag.fill",
                 "party.popper.fill", "balloon.2.fill", "birthday.cake.fill", "trophy.fill", "paintbrush.fill", "book.fill"]),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    textSection
                    shapeSection
                    mediaSection
                    photoSection
                    stickerSection
                    if let errorText {
                        Text(errorText).font(.system(size: 12)).foregroundStyle(.red)
                    }
                }
                .padding(16)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Add Layer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .overlay {
                if busy {
                    ProgressView(busyText.isEmpty ? (cutoutBackground ? "Cutting out subject" : "Loading photo") : busyText)
                        .padding(24)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: photoItem) { _, item in handlePhoto(item) }
        .onChange(of: mediaItem) { _, item in handleMedia(item) }
        .fileImporter(isPresented: $pickingFile, allowedContentTypes: [.gif, .movie, .png, .webP]) { result in
            if case let .success(url) = result { handleFile(url) }
        }
    }

    private func header(_ s: String) -> some View {
        Text(s.uppercased()).font(.system(size: 11, weight: .bold)).tracking(0.6).foregroundStyle(Theme.textSecondary)
    }

    private var textSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            header("Text")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                ForEach(textStyles, id: \.title) { style in
                    Button { addText(style) } label: {
                        VStack(spacing: 4) {
                            TextBody(spec: style.spec, k: 0.16)
                                .lineLimit(1)
                                .frame(height: 34)
                            Text(style.title).font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.textSecondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .padding(6)
                        .background(Theme.surfaceHigh, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .clipped()
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14).panelCard()
    }

    private var shapeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            header("Shapes")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 56), spacing: 8)], spacing: 8) {
                ForEach(ShapeSpec.Kind.allCases, id: \.self) { k in
                    tile(k.symbol) { addShape(k) }
                }
                tile("circle.lefthalf.filled") { addGlow() }
            }
            Text("The last one adds a soft glow orb, handy for depth and light.")
                .font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
        }
        .padding(14).panelCard()
    }

    private var mediaSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            header("GIF or Video")
            Toggle(isOn: $mediaFill) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Fill the screen").font(.system(size: 14, weight: .medium))
                    Text("Use it as a moving background instead of a small layer")
                        .font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
                }
            }.tint(Theme.accent)
            HStack(spacing: 8) {
                PhotosPicker(selection: $mediaItem, matching: .any(of: [.videos, .images])) {
                    pill("From Photos", "play.rectangle.on.rectangle")
                }
                Button { pickingFile = true } label: { pill("From Files", "folder") }
                    .buttonStyle(.plain)
            }
            Text("GIFs and videos loop on the wallpaper. Long videos use the first few seconds.")
                .font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
        }
        .padding(14).panelCard()
    }

    private func pill(_ title: String, _ icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.system(size: 14, weight: .semibold))
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(Theme.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .foregroundStyle(.white)
    }

    private var photoSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            header("Photo")
            Toggle(isOn: $cutoutBackground) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Cut out subject").font(.system(size: 14, weight: .medium))
                    Text("Removes the background and puts the subject in front of the clock")
                        .font(.system(size: 11)).foregroundStyle(Theme.textSecondary)
                }
            }.tint(Theme.accent)
            PhotosPicker(selection: $photoItem, matching: .images) {
                Label("Choose photo", systemImage: "photo.badge.plus")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .foregroundStyle(.white)
            }
        }
        .padding(14).panelCard()
    }

    private var stickerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            header("Symbols")
            Picker("", selection: $category) {
                ForEach(Array(categories.enumerated()), id: \.offset) { i, c in Text(c.0).tag(i) }
            }
            .pickerStyle(.segmented)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 52), spacing: 8)], spacing: 8) {
                ForEach(categories[category].1.filter { UIImage(systemName: $0) != nil }, id: \.self) { symbol in
                    tile(symbol) { addSticker(symbol) }
                }
            }
            HStack {
                TextField("Any SF Symbol name", text: $symbolQuery)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 13, design: .monospaced))
                    .padding(10)
                    .background(Theme.surfaceHigh, in: RoundedRectangle(cornerRadius: 10))
                let name = symbolQuery.trimmingCharacters(in: .whitespaces).lowercased()
                Button {
                    addSticker(name)
                } label: {
                    Image(systemName: UIImage(systemName: name) != nil ? name : "questionmark")
                        .frame(width: 40, height: 40)
                        .background(Theme.surfaceHigh, in: RoundedRectangle(cornerRadius: 10))
                }
                .disabled(name.isEmpty || UIImage(systemName: name) == nil)
            }
        }
        .padding(14).panelCard()
    }

    private func tile(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 22))
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Theme.surfaceHigh, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .foregroundStyle(Theme.textPrimary)
        }
        .buttonStyle(.plain)
    }

    private func addText(_ style: TextStyle) {
        var layer = Layer(name: style.title, content: .text(style.spec), position: CGPoint(x: 0.5, y: 0.5))
        if style.shadow {
            layer.shadow = ShadowSpec(enabled: true, color: .hex(0xD9B46A, 0.6), radius: 30, x: 0, y: 0)
        }
        editor.addLayer(layer)
        finish()
    }

    private func addShape(_ k: ShapeSpec.Kind) {
        var spec = ShapeSpec(kind: k)
        switch k {
        case .line: spec.width = 600; spec.outline = 6
        case .capsule: spec.width = 700; spec.height = 220
        case .rect: spec.width = 700; spec.height = 900
        default: break
        }
        editor.addLayer(Layer(name: k.label, content: .shape(spec), position: CGPoint(x: 0.5, y: 0.5)))
        finish()
    }

    private func addGlow() {
        let spec = ShapeSpec(kind: .circle, width: 700, height: 700, color: .hex(0xD9B46A, 0.7))
        var layer = Layer(name: "Glow", content: .shape(spec), position: CGPoint(x: 0.5, y: 0.45))
        layer.adjust.blur = 60
        layer.blend = .screenBlendMode
        layer.opacity = 0.8
        editor.addLayer(layer)
        finish()
    }

    private func addSticker(_ symbol: String) {
        guard UIImage(systemName: symbol) != nil else { return }
        let layer = Layer(name: symbol.components(separatedBy: ".").first?.capitalized ?? "Symbol",
                          content: .sticker(symbol: symbol, color: .white),
                          position: CGPoint(x: 0.5, y: 0.5), depth: .floating)
        editor.addLayer(layer)
        finish()
    }

    private func handlePhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        busy = true; errorText = nil
        Task {
            defer { Task { @MainActor in busy = false; photoItem = nil } }
            guard let data = try? await item.loadTransferable(type: Data.self),
                  var img = UIImage(data: data) else {
                await MainActor.run { errorText = "Couldn't load the photo." }
                return
            }
            var depth: DepthPlane = .background
            var cut = false
            if cutoutBackground {
                do { img = try await SubjectCutout.cutout(img); depth = .foreground; cut = true }
                catch { await MainActor.run { errorText = error.localizedDescription } }
            }
            let final = img
            await MainActor.run {
                let id = ImageStore.shared.save(final)
                let layer = Layer(name: cut ? "Subject" : "Photo",
                                  content: .photo(imageID: id, cornerRadius: 0),
                                  position: CGPoint(x: 0.5, y: cut ? 0.62 : 0.5), depth: depth)
                editor.addLayer(layer)
                finish()
            }
        }
    }

    private func handleMedia(_ item: PhotosPickerItem?) {
        guard let item else { return }
        let isVideo = item.supportedContentTypes.contains { $0.conforms(to: .movie) }
        start(isVideo ? "Reading video" : "Reading GIF")
        Task {
            var out: DecodedMedia?
            if isVideo {
                if let movie = try? await item.loadTransferable(type: PickedMovie.self) {
                    let u = movie.url
                    out = await Task.detached { await MediaDecoder.video(u) }.value
                    try? FileManager.default.removeItem(at: movie.url)
                }
            } else if let data = try? await item.loadTransferable(type: Data.self) {
                out = await Task.detached { MediaDecoder.gif(data) }.value
            }
            mediaItem = nil
            addMedia(out, wasVideo: isVideo)
        }
    }

    private func handleFile(_ url: URL) {
        let isVideo = UTType(filenameExtension: url.pathExtension)?.conforms(to: .movie) ?? false
        start(isVideo ? "Reading video" : "Reading GIF")
        Task {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            var out: DecodedMedia?
            if isVideo {
                out = await Task.detached { await MediaDecoder.video(url) }.value
            } else if let data = try? Data(contentsOf: url) {
                out = await Task.detached { MediaDecoder.gif(data) }.value
            }
            addMedia(out, wasVideo: isVideo)
        }
    }

    private func start(_ text: String) {
        busyText = text
        busy = true
        errorText = nil
    }

    private func addMedia(_ media: DecodedMedia?, wasVideo: Bool) {
        busy = false
        busyText = ""
        guard let media else {
            Haptics.fail()
            errorText = wasVideo ? "Couldn't read that video." : "That image isn't animated. Add it as a photo instead."
            return
        }
        let ids = media.frames.map { ImageStore.shared.save(UIImage(cgImage: $0)) }
        let first = ids.first.flatMap { ImageStore.shared.load($0) }
        let spec = MediaSpec(frames: ids, fps: media.fps, isVideo: media.isVideo)
        var layer = Layer(name: media.isVideo ? "Video" : "GIF", content: .media(spec),
                          position: CGPoint(x: 0.5, y: mediaFill ? 0.5 : 0.62),
                          depth: mediaFill ? .background : .floating)
        if mediaFill {
            layer.scale = MediaSpec.fillScale(first, deviceAspect: editor.project.device.aspect)
        }
        if media.trimmed { print("[MK] media trimmed to \(ids.count) frames") }
        editor.addLayer(layer)
        finish()
    }

    private func finish() { onAdd(); dismiss() }
}
