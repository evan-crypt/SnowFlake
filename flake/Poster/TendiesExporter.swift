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
    static let baseName = "7400.WWDC_2022"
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

    private static func caName(_ kind: String) -> String {
        "\(baseName)_\(kind)-\(screenClass).ca"
    }

    @MainActor
    private static func buildWallpaper(_ project: WallpaperProject, into dir: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        if project.usesGyro {
            try buildGyro(project, into: dir)
            return
        }

        let wallpaperPlist: [String: Any] = [
            "assets": ["lockAndHome": ["default": [
                "backgroundAnimationFileName": caName("Background"),
                "floatingAnimationFileNameKey": caName("Floating"),
                "foregroundAnimationFileName": caName("Foreground"),
                "identifier": 7400,
                "name": "WWDC 2022",
                "type": "LayeredAnimation",
            ]]],
            "appearanceAware": false,
            "family": "WWDC22",
            "identifier": 7400,
            "logicalScreenClass": screenClass,
            "name": "WWDC 2022",
            "version": 1,
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: wallpaperPlist, format: .binary, options: 0)
        try data.write(to: dir.appendingPathComponent("Wallpaper.plist"))

        let planes: [DepthPlane] = [.background, .floating, .foreground]
        var assets: [DepthPlane: URL] = [:]
        var items: [DepthPlane: [CAMLItem]] = [:]
        for p in planes {
            let ca = dir.appendingPathComponent(caName(caKind(p)), isDirectory: true)
            let a = ca.appendingPathComponent("assets", isDirectory: true)
            try fm.createDirectory(at: a, withIntermediateDirectories: true)
            assets[p] = a
            items[p] = []
        }
        let bgAssets = assets[.background] ?? dir

        if let jpg = renderBackground(project, project.background).jpegData(compressionQuality: 0.92) {
            try jpg.write(to: bgAssets.appendingPathComponent("background.jpg"))
            items[.background]?.append(CAMLItem(id: "bgimg", name: "Background", assetFile: "background.jpg",
                                                boundsW: docW, boundsH: docH, centerX: docW / 2, centerY: docH / 2,
                                                rotationZ: 0, opacity: 1, blend: .normal))
        }
        if let home = project.homeBackground,
           let jpg = renderBackground(project, home).jpegData(compressionQuality: 0.92) {
            try jpg.write(to: bgAssets.appendingPathComponent("background_home.jpg"))
            var it = CAMLItem(id: "bghome", name: "Home Background", assetFile: "background_home.jpg",
                              boundsW: docW, boundsH: docH, centerX: docW / 2, centerY: docH / 2,
                              rotationZ: 0, opacity: 0, blend: .normal)
            var pose = it.lock
            pose.opacity = 1
            it.home = pose
            items[.background]?.append(it)
        }

        for (index, layer) in project.layers.enumerated() where !layer.isHidden {
            let plane = layer.depth
            if let item = try makeLayerItem(layer, index: index, assets: assets[plane] ?? bgAssets,
                                            reveal: project.reveal, floating: plane != .background) {
                items[plane]?.append(item)
            }
        }

        let (particleItems, particleSprites) = particleContent(project.particles)
        if let a = assets[.floating] {
            for (file, image) in particleSprites {
                if let png = image.pngData() { try png.write(to: a.appendingPathComponent(file)) }
            }
        }
        items[.floating]?.append(contentsOf: particleItems)

        for p in planes {
            let ca = dir.appendingPathComponent(caName(caKind(p)), isDirectory: true)
            try CAML.assetManifest.write(to: ca.appendingPathComponent("assetManifest.caml"), atomically: true, encoding: .utf8)
            try CAML.indexXML(docW: docW, docH: docH).write(to: ca.appendingPathComponent("index.xml"), atomically: true, encoding: .utf8)
            try CAML.layeredMain(docW: docW, docH: docH, items: items[p] ?? [], opaque: p == .background)
                .write(to: ca.appendingPathComponent("main.caml"), atomically: true, encoding: .utf8)
        }
    }

    @MainActor
    private static func buildGyro(_ project: WallpaperProject, into dir: URL) throws {
        let plist: [String: Any] = [
            "preferredProminentColor": ["default": "#FFFFFF"],
            "contentVersion": 1.07,
            "assets": ["lockAndHome": ["default": [
                "assetFileName": "wallpaper.ca",
                "identifier": 7920,
                "name": "Lavender",
                "type": "ParameterizedCA",
            ]]],
            "version": 6,
            "family": "Marble",
            "preferredTitleColor": ["#FFFFFF02"],
            "logicalScreenClass": "any",
            "appearanceAware": false,
            "identifier": 7920,
            "productTypes": ["iPhone18,3"],
            "wantsDeviceMotion": true,
            "name": "Lavender",
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
        try data.write(to: dir.appendingPathComponent("Wallpaper.plist"))

        let ca = dir.appendingPathComponent("wallpaper.ca", isDirectory: true)
        let assets = ca.appendingPathComponent("assets", isDirectory: true)
        try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)

        var back: [CAMLItem] = [], front: [CAMLItem] = []
        var groups: [ParallaxGroup] = []
        var props: [WallpaperProperty] = []

        let drift = max(0, project.bgParallax)
        let bgGyro = Gyro(links: [GyroLink(axis: .x, prop: .moveX, min: drift, max: -drift),
                                  GyroLink(axis: .y, prop: .moveY, min: drift, max: -drift)])
        let grow = 1 + 2.2 * drift / docW
        func bgItem(_ id: String, _ name: String, _ file: String, opacity: Double) -> CAMLItem {
            CAMLItem(id: id, name: name, assetFile: file, boundsW: docW * grow, boundsH: docH * grow,
                     centerX: docW / 2, centerY: docH / 2, rotationZ: 0, opacity: opacity, blend: .normal)
        }

        if let jpg = renderBackground(project, project.background).jpegData(compressionQuality: 0.92) {
            try jpg.write(to: assets.appendingPathComponent("background.jpg"))
            var it = bgItem("bgimg", "Background", "background.jpg", opacity: 1)
            if drift > 0 { wrap(&it, tag: "gyro_bg", gyro: bgGyro, view: "Background", groups: &groups) }
            back.append(it)
        }
        if let home = project.homeBackground,
           let jpg = renderBackground(project, home).jpegData(compressionQuality: 0.92) {
            try jpg.write(to: assets.appendingPathComponent("background_home.jpg"))
            var it = bgItem("bghome", "Home Background", "background_home.jpg", opacity: 0)
            var pose = it.lock
            pose.opacity = 1
            it.home = pose
            if drift > 0 { wrap(&it, tag: "gyro_bghome", gyro: bgGyro, view: "Background", groups: &groups) }
            props += homeProps(it, view: "Background")
            back.append(it)
        }

        for (index, layer) in project.layers.enumerated() where !layer.isHidden {
            let up = layer.depth == .foreground
            guard var it = try makeLayerItem(layer, index: index, assets: assets, reveal: project.reveal,
                                             floating: layer.depth != .background) else { continue }
            it.name = "\(layer.name) #\(index)"
            let view = up ? "Floating" : "Background"
            if layer.gyro.isActive {
                wrap(&it, tag: "gyro_\(index)", gyro: layer.gyro, view: view, groups: &groups)
            }
            props += homeProps(it, view: view)
            if up { front.append(it) } else { back.append(it) }
        }

        let (particleItems, sprites) = particleContent(project.particles)
        for (file, image) in sprites {
            if let png = image.pngData() { try png.write(to: assets.appendingPathComponent(file)) }
        }
        front.append(contentsOf: particleItems)

        try CAML.assetManifest.write(to: ca.appendingPathComponent("assetManifest.caml"), atomically: true, encoding: .utf8)
        try CAML.indexXML(docW: docW, docH: docH).write(to: ca.appendingPathComponent("index.xml"), atomically: true, encoding: .utf8)
        try CAML.parameterizedMain(docW: docW, docH: docH, background: back, floating: front,
                                   properties: props, parallax: groups)
            .write(to: ca.appendingPathComponent("main.caml"), atomically: true, encoding: .utf8)
        print("[MK] gyro export: \(groups.count) gyro links, \(props.count) lock/home values")
    }

    private static func wrap(_ it: inout CAMLItem, tag: String, gyro: Gyro, view: String,
                             groups: inout [ParallaxGroup]) {
        let cx = it.centerX, cy = it.centerY
        it.centerX = 0
        it.centerY = 0
        if var h = it.home {
            h.x -= cx
            h.y -= cy
            it.home = h
        }
        for i in it.anims.indices where !it.anims[i].additive {
            switch it.anims[i].keyPath {
            case "position.x": it.anims[i].values = it.anims[i].values.map { $0 - cx }
            case "position.y": it.anims[i].values = it.anims[i].values.map { $0 - cy }
            default: break
            }
        }
        it.gyro = CAMLGyro(name: tag, x: cx, y: cy, perspective: gyro.has3D ? gyro.depth : nil)
        for l in gyro.links.prefix(10) {
            let (a, b) = caRange(l)
            groups.append(ParallaxGroup(axis: l.axis.rawValue, keyPath: l.prop.keyPath, layerName: tag,
                                        min: a, max: b, title: l.prop.rawValue, view: view))
        }
    }

    static func caRange(_ l: GyroLink) -> (Double, Double) {
        let r = Double.pi / 180
        switch l.prop {
        case .moveX: return (l.min, l.max)
        case .moveY: return (-l.min, -l.max)
        case .spin, .tiltX: return ((-l.min * r * 1e5).rounded() / 1e5, (-l.max * r * 1e5).rounded() / 1e5)
        case .tiltY: return ((l.min * r * 1e5).rounded() / 1e5, (l.max * r * 1e5).rounded() / 1e5)
        }
    }

    private static func homeProps(_ it: CAMLItem, view: String) -> [WallpaperProperty] {
        guard let h = it.home else { return [] }
        let l = it.lock
        let pairs: [(String, Double, Double)] = [
            ("position.x", l.x, h.x), ("position.y", l.y, h.y), ("opacity", l.opacity, h.opacity),
            ("bounds.size.width", l.w, h.w), ("bounds.size.height", l.h, h.h),
            ("transform.rotation.z", l.rot, h.rot),
        ]
        return pairs.filter { abs($0.1 - $0.2) > 0.0001 }.map {
            WallpaperProperty(keyPath: $0.0, layerName: it.name, view: view, vLock: $0.1, vHome: $0.2, vSleep: $0.1)
        }
    }

    private static func caKind(_ p: DepthPlane) -> String {
        switch p {
        case .background: return "Background"
        case .floating: return "Floating"
        case .foreground: return "Foreground"
        }
    }

    @MainActor
    private static func makeLayerItem(_ layer: Layer, index: Int, assets: URL,
                                      reveal: RevealConfig, floating: Bool) throws -> CAMLItem? {
        let solid = isSolid(layer)
        guard let (img, ptSize, rs) = renderLayer(layer, opaque: solid),
              let data = encode(img, solid) else { return nil }
        let ext = solid ? "jpg" : "png"
        let file = "layer_\(index).\(ext)"
        try data.write(to: assets.appendingPathComponent(file))
        let w = ptSize.width * layer.scale
        let h = ptSize.height * layer.scale
        let s = layer.states

        let (lockN, homeN) = s.positions(base: layer.position)
        let lockX = lockN.x * docW, lockY = (1.0 - lockN.y) * docH
        let homeX = homeN.x * docW, homeY = (1.0 - homeN.y) * docH
        let lockO = s.onLock ? layer.opacity : 0
        let homeO = s.onHome ? layer.opacity : 0

        var anims: [CAMLAnim] = []
        if case let .media(m) = layer.content, m.frames.count > 1 {
            var files: [String] = [file]
            for i in m.frames.indices.dropFirst() {
                guard let (fi, _, _) = renderLayer(layer, frame: i, scale: rs, opaque: solid),
                      let d = encode(fi, solid) else { continue }
                let f = "layer_\(index)_f\(i).\(ext)"
                try d.write(to: assets.appendingPathComponent(f))
                files.append(f)
            }
            if files.count > 1 {
                anims.append(.frames(files, duration: Double(files.count) / m.rate, autoreverses: m.bounce))
            }
        }
        if layer.spin.enabled {
            let end = (layer.spin.clockwise ? 1.0 : -1.0) * layer.spin.turns * 2 * .pi
            var a = CAMLAnim(keyPath: "transform.rotation.z", values: [0, -end],
                             duration: layer.spin.duration, repeatForever: true)
            a.additive = true
            anims.append(a)
        }
        if reveal.anim != .none && (reveal.target == .all || floating), let r = revealAnim(reveal, centerY: lockY) {
            anims.append(r)
        }
        anims += motionAnims(layer.motion, opacity: layer.opacity)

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

        var item = CAMLItem(id: "layer\(index)", name: "\(layer.name) \(index)", assetFile: file,
                            boundsW: w, boundsH: h, centerX: lockX, centerY: lockY,
                            rotationZ: -layer.rotation, opacity: lockO, blend: layer.blend, anims: anims)
        if !s.isDefault {
            item.home = CAMLPose(x: homeX, y: homeY, w: w * s.homeScale, h: h * s.homeScale,
                                 opacity: homeO, rot: -(layer.rotation + s.homeRot))
        }
        return item
    }

    static func camlValue(_ kp: AnimKeyPath, _ v: Double) -> Double {
        switch kp {
        case .positionY: return docH - v
        case .rotationZ: return -v
        default: return v
        }
    }

    private static func motionAnims(_ m: Motion, opacity: Double) -> [CAMLAnim] {
        guard m.isActive else { return [] }
        let k = m.sorted
        let times = k.map { $0.t }
        func varies(_ f: (MotionKey) -> Double, _ rest: Double) -> Bool {
            k.contains { abs(f($0) - rest) > 0.0001 }
        }
        func make(_ path: String, _ values: [Double], additive: Bool) -> CAMLAnim {
            var a = CAMLAnim(keyPath: path, values: values, keyTimes: times, duration: max(0.05, m.duration),
                             autoreverses: m.loop == .bounce, repeatForever: m.loop != .once,
                             timingFunction: m.easing.camlName)
            a.additive = additive
            return a
        }
        var out: [CAMLAnim] = []
        if varies({ $0.dx }, 0) { out.append(make("position.x", k.map { $0.dx * docW }, additive: true)) }
        if varies({ $0.dy }, 0) { out.append(make("position.y", k.map { -$0.dy * docH }, additive: true)) }
        if varies({ $0.rot }, 0) { out.append(make("transform.rotation.z", k.map { -$0.rot }, additive: true)) }
        if varies({ $0.scale }, 1) { out.append(make("transform.scale", k.map { $0.scale }, additive: false)) }
        if varies({ $0.alpha }, 1) {
            out.append(make("opacity", k.map { opacity * (min(max($0.alpha, 0), 1) - 1) }, additive: true))
        }
        return out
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
    private static func renderBackground(_ project: WallpaperProject, _ style: BackgroundStyle) -> UIImage {
        var bgOnly = project
        bgOnly.layers = []
        bgOnly.particles = ParticleEffect()
        bgOnly.background = style
        bgOnly.homeBackground = nil
        bgOnly.bgParallax = 0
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
