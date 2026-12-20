import SwiftUI
import UIKit
import ZIPFoundation

enum TendiesExportError: LocalizedError {
    case rasterFailed
    case zipFailed
    var errorDescription: String? {
        switch self {
        case .rasterFailed: return String(localized: "Couldn't render the layer.")
        case .zipFailed: return String(localized: "Couldn't package the .tendies.")
        }
    }
}

enum TendiesExporter {

    static let docW: Double = 390
    static let docH: Double = 844
    static let assetScale: CGFloat = 3
    static let screenClass = "390w-844h@3x~iphone"
    static let baseName = "7400.Custom"
    static let identifier = "7400"

    private enum F {
        static let role = "com.apple.posterkit.role.identifier"
        static let descriptorID = "com.apple.posterkit.provider.descriptor.identifier"
        static let providerInfo = "providerInfo.plist"
        static let suggestion = "com.apple.posterkit.provider.identifierURL.suggestionMetadata.plist"
        static let complication = "com.apple.posterkit.provider.instance.complicationLayout.plist"
        static let titleStyle = "com.apple.posterkit.provider.instance.titleStyleConfiguration.plist"
        static let otherMetadata = "com.apple.posterkit.provider.contents.otherMetadata.plist"
        static let configurable = ".com.apple.posterkit.provider.contents.configurableOptions.plist"
        static let userInfo = "com.apple.posterkit.provider.contents.userInfo"
        static let homescreen = "com.apple.posterkit.provider.supplementURL.homescreenConfiguration.plist"
    }

    @MainActor
    static func export(_ project: WallpaperProject, fileName: String? = nil) throws -> URL {
        let fm = FileManager.default
        let work = fm.temporaryDirectory.appendingPathComponent("tendies-\(UUID().uuidString)", isDirectory: true)
        let descriptors = work.appendingPathComponent("descriptors", isDirectory: true)
        let desc = descriptors.appendingPathComponent(UUID().uuidString.uppercased(), isDirectory: true)
        let version = desc.appendingPathComponent("versions/1", isDirectory: true)
        let contents = version.appendingPathComponent("contents", isDirectory: true)
        let supplements = version.appendingPathComponent("supplements/0", isDirectory: true)
        try fm.createDirectory(at: contents, withIntermediateDirectories: true)
        try fm.createDirectory(at: supplements, withIntermediateDirectories: true)

        try project.role.rawValue.write(to: desc.appendingPathComponent(F.role), atomically: true, encoding: .utf8)
        try identifier.write(to: desc.appendingPathComponent(F.descriptorID), atomically: true, encoding: .utf8)
        try PosterPlists.providerInfo().write(to: desc.appendingPathComponent(F.providerInfo))
        try TendiesTemplate.suggestionMetadata.write(to: desc.appendingPathComponent(F.suggestion))

        try TendiesTemplate.complicationLayout.write(to: version.appendingPathComponent(F.complication))
        try PosterPlists.titleStyleConfiguration(project.clock).write(to: version.appendingPathComponent(F.titleStyle))

        let wallpaperDirName = "\(baseName)-\(screenClass).wallpaper"
        try PosterPlists.otherMetadata(displayName: project.name).write(to: contents.appendingPathComponent(F.otherMetadata))
        try TendiesTemplate.configurableOptions.write(to: contents.appendingPathComponent(F.configurable))
        try PosterPlists.userInfo(wallpaperFileName: wallpaperDirName, identifier: identifier)
            .write(to: contents.appendingPathComponent(F.userInfo))

        try TendiesTemplate.homescreenConfiguration.write(to: supplements.appendingPathComponent(F.homescreen))

        try buildWallpaper(project, into: contents.appendingPathComponent(wallpaperDirName, isDirectory: true))

        try writeEmbeddedProject(project, into: work.appendingPathComponent("snowflake", isDirectory: true))

        let outName = (fileName?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? project.name
        return try zip(root: work, outName: outName)
    }

    static func writeEmbeddedProject(_ project: WallpaperProject, into dir: URL) throws {
        let fm = FileManager.default
        let imgDir = dir.appendingPathComponent("img", isDirectory: true)
        try fm.createDirectory(at: imgDir, withIntermediateDirectories: true)

        let ids = project.imageIDs
        for id in ids {
            if let data = ImageStore.shared.rawData(id) {
                try? data.write(to: imgDir.appendingPathComponent(id.uuidString).appendingPathExtension("png"))
            }
        }
        let json = try JSONEncoder().encode(project)
        try json.write(to: dir.appendingPathComponent("project.json"))
    }

    @MainActor
    private static func buildWallpaper(_ project: WallpaperProject, into dir: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)

        let wallpaperPlist: [String: Any] = [
            "appearanceAware": false,
            "assets": ["lockAndHome": ["default": [
                "assetFileName": "wallpaper.ca",
                "identifier": 7920,
                "name": "Lavender",
                "type": "ParameterizedCA",
            ]]],
            "contentVersion": 1.07,
            "family": "Marble",
            "identifier": 7920,
            "logicalScreenClass": "any",
            "name": "Lavender",
            "preferredProminentColor": ["default": "#FFFFFF"],
            "preferredTitleColor": ["#FFFFFF02"],
            "productTypes": ["iPhone18,3"],
            "version": 6,
            "wantsDeviceMotion": true,
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: wallpaperPlist, format: .binary, options: 0)
        try data.write(to: dir.appendingPathComponent("Wallpaper.plist"))

        let caDir = dir.appendingPathComponent("wallpaper.ca", isDirectory: true)
        let assets = caDir.appendingPathComponent("assets", isDirectory: true)
        try fm.createDirectory(at: assets, withIntermediateDirectories: true)

        var backgroundItems: [CAMLItem] = []
        var floatingItems: [CAMLItem] = []
        var properties: [WallpaperProperty] = []
        var index = 0

        if let png = renderBackground(project).pngData() {
            let file = "background.png"
            try png.write(to: assets.appendingPathComponent(file))
            backgroundItems.append(CAMLItem(id: "bgimg", name: "BG", assetFile: file,
                                            boundsW: docW, boundsH: docH,
                                            centerX: docW / 2, centerY: docH / 2,
                                            rotationZ: 0, opacity: 1, blend: .normal))
        }

        let visible = project.layers.filter { !$0.isHidden }
        for layer in visible {

            let toFloating = layer.depth != .background
            let view = toFloating ? "Floating" : "Background"
            if let item = try makeLayerItem(layer, index: index, view: view, assets: assets,
                                            reveal: project.reveal, properties: &properties) {
                if toFloating { floatingItems.append(item) } else { backgroundItems.append(item) }
            }
            index += 1
        }

        let (particleItems, particleSprites) = particleContent(project.particles)
        for (file, image) in particleSprites {
            if let png = image.pngData() { try png.write(to: assets.appendingPathComponent(file)) }
        }
        floatingItems.append(contentsOf: particleItems)

        try CAML.assetManifest.write(to: caDir.appendingPathComponent("assetManifest.caml"), atomically: true, encoding: .utf8)
        try CAML.indexXMLMinimal.write(to: caDir.appendingPathComponent("index.xml"), atomically: true, encoding: .utf8)
        try CAML.parameterizedMain(docW: docW, docH: docH, background: backgroundItems,
                                   floating: floatingItems, properties: properties)
            .write(to: caDir.appendingPathComponent("main.caml"), atomically: true, encoding: .utf8)
    }

    @MainActor
    private static func makeLayerItem(_ layer: Layer, index: Int, view: String, assets: URL,
                                      reveal: RevealConfig, properties: inout [WallpaperProperty]) throws -> CAMLItem? {
        let solid = isSolid(layer)
        guard let (img, ptSize, rs) = renderLayer(layer, opaque: solid),
              let data = encode(img, solid) else { return nil }
        let ext = solid ? "jpg" : "png"
        let file = "layer_\(index).\(ext)"
        try data.write(to: assets.appendingPathComponent(file))
        let w = ptSize.width * layer.scale
        let h = ptSize.height * layer.scale
        let name = "\(layer.name) \(index)"
        let s = layer.states

        let (lockN, homeN) = s.positions(base: layer.position)

        let lockX = lockN.x * docW, lockY = (1.0 - lockN.y) * docH
        let homeX = homeN.x * docW, homeY = (1.0 - homeN.y) * docH
        let lockO = s.onLock ? layer.opacity : 0
        let homeO = s.onHome ? layer.opacity : 0

        var anims: [CAMLAnim] = []
        if case let .media(m) = layer.content, m.frames.count > 1 {
            var files: [String] = []
            for i in m.frames.indices {
                if i == 0 { files.append(file); continue }
                guard let (fi, _, _) = renderLayer(layer, frame: i, scale: rs, opaque: solid),
                      let d = encode(fi, solid) else { continue }
                let f = "layer_\(index)_f\(i).\(ext)"
                try d.write(to: assets.appendingPathComponent(f))
                files.append(f)
            }
            if files.count > 1 {
                let dur = Double(files.count) / m.rate
                anims.append(.frames(files, duration: dur, autoreverses: m.bounce))
            }
        }
        if layer.spin.enabled {
            let end = (layer.spin.clockwise ? 1.0 : -1.0) * layer.spin.turns * 2 * .pi
            anims.append(CAMLAnim(keyPath: "transform.rotation.z", values: [-layer.rotation, -(layer.rotation + end)],
                                  duration: layer.spin.duration, repeatForever: true))
        }
        let applyReveal = reveal.anim != .none && (reveal.target == .all || view == "Floating")
        if applyReveal, let r = revealAnim(reveal, centerY: lockY) { anims.append(r) }

        for ca in layer.animations where ca.keyframes.count >= 2 {
            let sorted = ca.keyframes.sorted { $0.time < $1.time }
            anims.append(CAMLAnim(
                keyPath: ca.keyPath.rawValue,
                values: sorted.map { camlValue(ca.keyPath, $0.value) },
                keyTimes: sorted.map { max(0, min(1, $0.time)) },
                duration: max(0.1, ca.duration),
                timeOffset: ca.timeOffset,
                autoreverses: ca.autoreverses,
                repeatForever: ca.repeatForever,
                timingFunction: ca.timing.camlName
            ))
        }

        properties.append(WallpaperProperty(keyPath: "position.x", layerName: name, view: view,
            vLock: lockX, vHome: homeX, vSleep: lockX))
        properties.append(WallpaperProperty(keyPath: "position.y", layerName: name, view: view,
            vLock: lockY, vHome: homeY, vSleep: lockY))
        if lockO != 1 || homeO != 1 {
            properties.append(WallpaperProperty(keyPath: "opacity", layerName: name, view: view,
                vLock: lockO, vHome: homeO, vSleep: lockO))
        }
        if s.homeScale != 1 {
            properties.append(WallpaperProperty(keyPath: "bounds.size.width", layerName: name, view: view,
                vLock: w, vHome: w * s.homeScale, vSleep: w))
            properties.append(WallpaperProperty(keyPath: "bounds.size.height", layerName: name, view: view,
                vLock: h, vHome: h * s.homeScale, vSleep: h))
        }

        return CAMLItem(id: "l\(index)\(abs(layer.id.hashValue % 100000))",
                        name: name, assetFile: file, boundsW: w, boundsH: h,
                        centerX: lockX, centerY: lockY,
                        rotationZ: -layer.rotation, opacity: lockO, blend: layer.blend, anims: anims)
    }

    static func camlValue(_ kp: AnimKeyPath, _ v: Double) -> Double {
        switch kp {
        case .positionY: return docH - v
        case .rotationZ: return -v
        default: return v
        }
    }

    private static func revealAnim(_ r: RevealConfig, centerY: Double) -> CAMLAnim? {
        switch r.anim {
        case .none: return nil
        case .fadeIn:
            return CAMLAnim(keyPath: "opacity", values: [0, 1], duration: r.duration, repeatForever: false)
        case .slideUp:

            return CAMLAnim(keyPath: "position.y", values: [centerY - 160, centerY], duration: r.duration, repeatForever: false)
        case .slideDown:

            return CAMLAnim(keyPath: "position.y", values: [centerY + 160, centerY], duration: r.duration, repeatForever: false)
        case .zoomIn:
            return CAMLAnim(keyPath: "transform.scale", values: [0.6, 1], duration: r.duration, repeatForever: false)
        case .spinIn:
            return CAMLAnim(keyPath: "transform.rotation.z", values: [2 * .pi, 0], duration: r.duration, repeatForever: false)
        }
    }

    static func particleContent(_ effect: ParticleEffect) -> ([CAMLItem], [String: UIImage]) {
        guard let style = ParticleSystem.style(for: effect.kind) else { return ([], [:]) }
        let particles = ParticleSystem.particles(for: effect)
        var sprites: [String: UIImage] = [:]
        var spriteFiles: [String] = []
        for (ci, color) in style.colors.enumerated() {
            let file = "particle_\(effect.kind.rawValue)_\(ci).png"
            sprites[file] = ParticleSystem.sprite(shape: style.shape, color: color)
            spriteFiles.append(file)
        }
        guard !spriteFiles.isEmpty else { return ([], [:]) }

        var items: [CAMLItem] = []
        for (idx, p) in particles.enumerated() {
            let file = spriteFiles[min(p.colorIndex, spriteFiles.count - 1)]
            let w = p.size
            let h = style.shape == .streak ? p.size * 3 : p.size
            let cx = p.x * docW

            let yBelowScreen = -h, yAboveScreen = docH + h
            let vertical = style.rises ? [yBelowScreen, yAboveScreen] : [yAboveScreen, yBelowScreen]
            let phaseOffset = p.phase * p.cross
            let yInitial = vertical[0] + p.phase * (vertical[1] - vertical[0])
            var anims: [CAMLAnim] = [
                CAMLAnim(keyPath: "position.y", values: vertical, duration: p.cross,
                         timeOffset: phaseOffset, autoreverses: false, repeatForever: true)
            ]

            let dx = tan(effect.angle * .pi / 180) * (docH + 2 * h)
            if abs(dx) > 0.5 || p.sway > 0 {
                let x0 = cx - dx / 2, x1 = cx + dx / 2
                let xValues: [Double] = p.sway > 0
                    ? [x0, x0 + dx * 0.33 + p.sway, x0 + dx * 0.66 - p.sway, x1]
                    : [x0, x1]
                anims.append(CAMLAnim(keyPath: "position.x", values: xValues, duration: p.cross,
                                      timeOffset: phaseOffset, autoreverses: false, repeatForever: true))
            }
            if p.spinTurns > 0 {
                anims.append(CAMLAnim(keyPath: "transform.rotation.z", values: [0, p.spinTurns * 2 * .pi],
                                      duration: p.cross, timeOffset: phaseOffset, repeatForever: true))
            }
            if style.flickers {
                anims.append(CAMLAnim(keyPath: "opacity", values: [p.opacity * 0.15, p.opacity],
                                      duration: max(0.6, p.cross * 0.12), timeOffset: phaseOffset,
                                      autoreverses: true, repeatForever: true))
            }
            items.append(CAMLItem(id: "p\(idx)", name: "particle", assetFile: file,
                                  boundsW: w, boundsH: h, centerX: cx, centerY: yInitial,
                                  rotationZ: 0, opacity: p.opacity, blend: .normal, anims: anims))
        }
        return (items, sprites)
    }

    @MainActor
    private static func renderBackground(_ project: WallpaperProject) -> UIImage {
        var bgOnly = project
        bgOnly.layers = []
        bgOnly.particles = ParticleEffect()
        let view = WallpaperCanvas(project: bgOnly, size: CGSize(width: docW, height: docH), animated: false)
        let renderer = ImageRenderer(content: view)
        renderer.scale = assetScale
        renderer.isOpaque = true
        return renderer.uiImage ?? UIImage()
    }

    @MainActor
    private static func encode(_ img: UIImage, _ solid: Bool) -> Data? {
        solid ? img.jpegData(compressionQuality: 0.85) : img.pngData()
    }

    @MainActor
    private static func isSolid(_ layer: Layer) -> Bool {
        guard case let .media(m) = layer.content, m.cornerRadius == 0, !layer.shadow.enabled,
              layer.adjust.blur == 0, let id = m.frames.first,
              let info = ImageStore.shared.load(id)?.cgImage?.alphaInfo else { return false }
        switch info {
        case .none, .noneSkipFirst, .noneSkipLast: return true
        default: return false
        }
    }

    @MainActor
    private static func renderLayer(_ layer: Layer, frame: Int? = nil, scale: CGFloat? = nil,
                                    opaque: Bool = false) -> (UIImage, CGSize, CGFloat)? {
        let k = docW / 1000.0
        let body = LayerBody(layer: layer, k: k, frame: frame ?? 0)
        let renderer = ImageRenderer(content: body.padding(body.bleed))
        let rs = scale ?? renderScale(layer, k: k)
        renderer.scale = rs
        renderer.isOpaque = opaque
        guard let img = renderer.uiImage, img.size.width >= 1, img.size.height >= 1 else { return nil }
        return (img, img.size, rs)
    }

    @MainActor
    private static func renderScale(_ layer: Layer, k: CGFloat) -> CGFloat {
        let want = assetScale * min(max(CGFloat(layer.scale), 1), 3)
        switch layer.content {
        case let .media(m):
            guard let id = m.frames.first, let img = ImageStore.shared.load(id) else { return assetScale }
            let px = img.size.width * img.scale
            let pt = MediaSpec.size(img, k: k).width
            return min(want, max(1, px / max(1, pt)))
        case let .photo(id, _):
            guard let img = ImageStore.shared.load(id) else { return assetScale }
            let px = img.size.width * img.scale
            return min(want, max(assetScale, px / max(1, 600 * k)))
        default:
            return want
        }
    }

    private static func zip(root: URL, outName: String) throws -> URL {
        let dest = FileManager.default.temporaryDirectory
            .appendingPathComponent(safeName(outName))
            .appendingPathExtension("tendies")
        try? FileManager.default.removeItem(at: dest)
        try FileManager.default.zipItem(at: root, to: dest,
                                        shouldKeepParent: false, compressionMethod: .deflate)
        return dest
    }

    private static func safeName(_ s: String) -> String {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleaned = trimmed.isEmpty ? "Wallpaper" : trimmed
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_ "))
        let out = String(cleaned.unicodeScalars.filter { allowed.contains($0) })
        return out.isEmpty ? "Wallpaper" : out
    }
}
