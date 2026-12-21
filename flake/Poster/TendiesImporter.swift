import SwiftUI
import UIKit
import ZIPFoundation

enum TendiesImporter {

    static func project(from file: URL) -> WallpaperProject? {
        let access = file.startAccessingSecurityScopedResource()
        defer { if access { file.stopAccessingSecurityScopedResource() } }
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("import-" + UUID().uuidString, isDirectory: true)
        defer { try? fm.removeItem(at: temp) }
        do {
            try fm.createDirectory(at: temp, withIntermediateDirectories: true)
            try fm.unzipItem(at: file, to: temp)
        } catch {
            print("[MK] can't unzip \(file.lastPathComponent): \(error.localizedDescription)")
            return nil
        }
        let name = file.deletingPathExtension().lastPathComponent
        if let embedded = loadEmbedded(temp) { return embedded }
        if let p = loadCAML(temp, name: name) { return p }
        if let p = loadPhoto(temp, name: name) { return p }
        print("[MK] nothing editable found in \(name)")
        return nil
    }

    private static func loadEmbedded(_ root: URL) -> WallpaperProject? {
        guard let jsonURL = find(root, { $0.lastPathComponent == "project.json" }).first,
              let data = try? Data(contentsOf: jsonURL),
              var project = try? JSONDecoder().decode(WallpaperProject.self, from: data) else { return nil }

        let imgDir = jsonURL.deletingLastPathComponent().appendingPathComponent("img", isDirectory: true)
        if let files = try? FileManager.default.contentsOfDirectory(at: imgDir, includingPropertiesForKeys: nil) {
            for f in files where f.pathExtension.lowercased() == "png" {
                if let id = UUID(uuidString: f.deletingPathExtension().lastPathComponent),
                   let d = try? Data(contentsOf: f) {
                    ImageStore.shared.restore(id, data: d)
                }
            }
        }
        project.id = UUID()
        project.modifiedAt = Date()
        return project
    }

    private static func loadCAML(_ root: URL, name: String) -> WallpaperProject? {
        let camls = find(root, { $0.lastPathComponent.lowercased() == "main.caml" && !$0.lastPathComponent.hasPrefix("._") })
            .sorted { $0.path < $1.path }
        guard !camls.isEmpty else { return nil }

        var project = WallpaperProject(name: name, background: .solid(.black), layers: [])
        var gotBackground = false
        var bgIsColor = false
        var seen = Set<String>()

        for caml in camls {
            guard let data = try? Data(contentsOf: caml) else { continue }
            let parser = CAMLReader(data: data, base: caml.deletingLastPathComponent())
            guard parser.run() else { continue }
            let path = caml.path.lowercased()
            let fileDepth: DepthPlane? = path.contains("floating") ? .floating
                : (path.contains("foreground") ? .foreground : nil)

            for node in parser.nodes {
                if node.name == "particle" { continue }
                let key = "\(node.kind.tag)-\(node.src ?? "")-\(Int(node.cx))-\(Int(node.cy))"
                if seen.contains(key) { continue }
                seen.insert(key)

                let docW = parser.docW, docH = parser.docH
                let fullSize = node.w >= docW * 0.95 && node.h >= docH * 0.95
                let still = node.anims.isEmpty && parser.states[node.id ?? ""] == nil
                    && !node.chain.contains { parser.drifts[$0] != nil }
                if case let .image(img) = node.kind, !gotBackground || bgIsColor, fullSize, still,
                   node.depth != .floating {
                    project.background = .photo(imageID: ImageStore.shared.save(img))
                    gotBackground = true
                    bgIsColor = false
                    let moves = gyroLinks(node, parser).filter { !$0.prop.isAngle }
                    if let peak = moves.map({ max(abs($0.min), abs($0.max)) }).max(), peak > 0 {
                        project.bgParallax = min(40, peak.rounded())
                    }
                    continue
                }
                if case let .color(c) = node.kind, !gotBackground, fullSize, still {
                    project.background = .solid(c)
                    gotBackground = true
                    bgIsColor = true
                    continue
                }
                if let layer = makeLayer(node, reader: parser, depth: fileDepth ?? node.depth) {
                    project.layers.append(layer)
                }
            }
        }

        guard gotBackground || !project.layers.isEmpty else { return nil }
        if !gotBackground, let bg = biggestImage(root) {
            project.background = .photo(imageID: ImageStore.shared.save(bg))
        }
        print("[MK] read \(name): \(project.layers.count) layers")
        return project
    }

    private static func makeLayer(_ n: CAMLReader.Node, reader: CAMLReader, depth: DepthPlane) -> Layer? {
        let docW = reader.docW, docH = reader.docH
        let k = docW / 1000
        let pos = CGPoint(x: n.cx / docW, y: n.cy / docH)
        var layer: Layer
        switch n.kind {
        case let .image(img):
            let id = ImageStore.shared.save(img)
            layer = Layer(name: n.name ?? "Image", content: .photo(imageID: id, cornerRadius: n.corner / k),
                          position: pos, scale: max(0.02, n.w / (600 * k)))
        case let .color(c):
            guard n.w > 0, n.h > 0 else { return nil }
            let spec = ShapeSpec(kind: n.corner > 0 ? .rounded : .rect, width: n.w / k, height: n.h / k,
                                 corner: n.corner / k, color: c)
            layer = Layer(name: n.name ?? "Shape", content: .shape(spec), position: pos)
        case let .text(s, size, c):
            let spec = TextSpec(string: s, fontSize: max(8, size / k), weight: 4, color: c)
            layer = Layer(name: n.name ?? "Text", content: .text(spec), position: pos)
        case let .media(frames, duration, bounce):
            let ids = frames.map { ImageStore.shared.save($0, maxDimension: 1200) }
            var spec = MediaSpec(frames: ids, fps: Double(ids.count) / max(0.05, duration))
            spec.bounce = bounce
            spec.cornerRadius = n.corner / k
            layer = Layer(name: n.name ?? "Animation", content: .media(spec),
                          position: pos, scale: max(0.02, n.w / (600 * k)))
        }
        layer.rotation = n.rotation
        layer.opacity = min(max(n.opacity, 0), 1)
        layer.isHidden = n.hidden
        layer.blend = n.blend
        layer.depth = depth
        applyStates(&layer, n, reader)
        applyDrift(&layer, n, reader)
        layer.gyro.links = Array(gyroLinks(n, reader).prefix(10))
        if let d = n.chain.compactMap({ reader.perspectives[$0] }).last { layer.gyro.depth = d }

        for a in n.anims {
            guard let kp = AnimKeyPath(rawValue: a.keyPath), a.values.count >= 2 else { continue }
            var values = a.values
            if kp == .positionX { values = values.map { $0 + n.offsetX } }
            if kp == .positionY { values = values.map { reader.flipped ? $0 + n.offsetY : docH - ($0 + n.offsetY) } }
            if kp == .rotationZ, !reader.flipped { values = values.map { -$0 } }
            let times = a.keyTimes.count == values.count
                ? a.keyTimes
                : values.indices.map { Double($0) / Double(values.count - 1) }
            let frames = zip(times, values).map { AnimKeyframe(time: $0, value: $1) }
            layer.animations.append(CustomAnimation(keyPath: kp, keyframes: frames,
                                                    duration: max(0.1, a.duration),
                                                    repeatForever: a.repeats, autoreverses: a.autoreverses,
                                                    timing: a.timing, timeOffset: a.timeOffset))
        }
        return layer
    }

    private static func applyStates(_ layer: inout Layer, _ n: CAMLReader.Node, _ r: CAMLReader) {
        guard let st = n.id.flatMap({ r.states[$0] }) ?? n.name.flatMap({ r.props[$0] }) else { return }
        let lock = st["Locked"] ?? [:], home = st["Unlock"] ?? [:]
        func pos(_ d: [String: [Double]]) -> (Double, Double) {
            var x = n.modelX, y = n.modelY
            if let p = d["position"], p.count >= 2 { x = p[0]; y = p[1] }
            if let v = d["position.x"]?.first { x = v }
            if let v = d["position.y"]?.first { y = v }
            let ay = n.offsetY + y
            return ((n.offsetX + x) / r.docW, (r.flipped ? ay : r.docH - ay) / r.docH)
        }
        let (lx, ly) = pos(lock), (hx, hy) = pos(home)
        layer.states.homeDX = hx - lx
        layer.states.homeDY = hy - ly
        func alpha(_ d: [String: [Double]]) -> Double {
            if let h = d["hidden"]?.first, h != 0 { return 0 }
            return d["opacity"]?.first ?? 1
        }
        if alpha(home) < 0.01 { layer.states.onHome = false }
        if alpha(lock) < 0.01 { layer.states.onLock = false }
        let lw = lock["bounds.size.width"]?.first ?? n.w
        if let hw = home["bounds.size.width"]?.first, lw > 0, abs(hw / lw - 1) > 0.001 {
            layer.states.homeScale = hw / lw
        }
        if let hr = home["transform.rotation.z"]?.first {
            let lr = lock["transform.rotation.z"]?.first ?? 0
            layer.states.homeRot = r.flipped ? hr - lr : -(hr - lr)
        }
    }

    static func gyroLinks(_ n: CAMLReader.Node, _ r: CAMLReader) -> [GyroLink] {
        let deg = 180 / Double.pi
        var out: [GyroLink] = []
        for g in r.parallax {
            guard let name = g["layerName"], let uid = r.nameUID[name], n.chain.contains(uid),
                  let kp = g["keyPath"], let lo = g["mapMinTo"].flatMap(Double.init),
                  let hi = g["mapMaxTo"].flatMap(Double.init) else { continue }
            let axis: GyroAxis = g["axis"] == "y" ? .y : .x
            let b = r.bases[uid] ?? (0, 0)
            let ys: Double = r.flipped ? 1 : -1
            let zs: Double = r.flipped ? 1 : -1
            switch kp {
            case "position.x":
                out.append(GyroLink(axis: axis, prop: .moveX, min: lo - b.0, max: hi - b.0))
            case "transform.translation.x":
                out.append(GyroLink(axis: axis, prop: .moveX, min: lo, max: hi))
            case "position.y":
                out.append(GyroLink(axis: axis, prop: .moveY, min: ys * (lo - b.1), max: ys * (hi - b.1)))
            case "transform.translation.y":
                out.append(GyroLink(axis: axis, prop: .moveY, min: ys * lo, max: ys * hi))
            case "transform.rotation.z":
                out.append(GyroLink(axis: axis, prop: .spin, min: zs * lo * deg, max: zs * hi * deg))
            case "transform.rotation.x":
                out.append(GyroLink(axis: axis, prop: .tiltX, min: -lo * deg, max: -hi * deg))
            case "transform.rotation.y":
                out.append(GyroLink(axis: axis, prop: .tiltY, min: lo * deg, max: hi * deg))
            default:
                continue
            }
        }
        return out
    }

    private static func applyDrift(_ layer: inout Layer, _ n: CAMLReader.Node, _ r: CAMLReader) {
        guard let d = n.chain.reversed().compactMap({ r.drifts[$0] }).first else { return }
        let a = d.anim
        let pts = a.points
        guard pts.count >= 2 else { return }
        let times = a.keyTimes.count == pts.count
            ? a.keyTimes
            : pts.indices.map { Double($0) / Double(pts.count - 1) }
        var m = Motion()
        m.duration = max(0.05, a.duration)
        m.loop = a.autoreverses ? .bounce : (a.repeats ? .loop : .once)
        m.easing = a.timing
        m.keys = zip(times, pts).map { t, p in
            let dy = (p.y - d.originY) / r.docH
            return MotionKey(t: t, dx: (p.x - d.originX) / r.docW, dy: r.flipped ? dy : -dy)
        }
        layer.motion = m
    }

    private static func loadPhoto(_ root: URL, name: String) -> WallpaperProject? {
        guard let img = biggestImage(root) else { return nil }
        return WallpaperProject(name: name, background: .photo(imageID: ImageStore.shared.save(img)), layers: [])
    }

    private static func biggestImage(_ root: URL) -> UIImage? {
        let exts: Set<String> = ["png", "jpg", "jpeg", "heic"]
        let files = find(root) { exts.contains($0.pathExtension.lowercased()) && !$0.lastPathComponent.hasPrefix("._") }
        let best = files.max { size($0) < size($1) }
        return best.flatMap { UIImage(contentsOfFile: $0.path) }
    }

    private static func size(_ u: URL) -> Int {
        (try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
    }

    private static func find(_ root: URL, _ match: (URL) -> Bool) -> [URL] {
        guard let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.fileSizeKey]) else { return [] }
        var out: [URL] = []
        for case let u as URL in e {
            if u.lastPathComponent == "__MACOSX" { e.skipDescendants(); continue }
            if match(u) { out.append(u) }
        }
        return out
    }
}

final class CAMLReader: NSObject, XMLParserDelegate {

    enum Kind {
        case image(UIImage)
        case color(RGBAColor)
        case text(String, Double, RGBAColor)
        case media([UIImage], Double, Bool)

        var tag: String {
            switch self {
            case .image: return "img"
            case .color: return "col"
            case .text: return "txt"
            case .media: return "mov"
            }
        }
    }

    struct Anim {
        var keyPath: String
        var values: [Double] = []
        var keyTimes: [Double] = []
        var duration: Double = 1
        var autoreverses = false
        var repeats = true
        var timeOffset: Double = 0
        var timing: AnimTimingFunction = .linear
        var images: [String] = []
        var points: [CGPoint] = []
    }

    struct Drift {
        var anim: Anim
        var originX: Double
        var originY: Double
    }

    struct Node {
        var kind: Kind
        var name: String?
        var src: String?
        var cx: Double, cy: Double, w: Double, h: Double
        var offsetX: Double, offsetY: Double
        var rotation: Double
        var opacity: Double
        var corner: Double
        var hidden: Bool
        var blend: BlendMode
        var depth: DepthPlane
        var anims: [Anim]
        var id: String? = nil
        var chain: [Int] = []
        var modelX: Double = 0
        var modelY: Double = 0
    }

    private struct Frame {
        var attrs: [String: String]
        var originX: Double, originY: Double
        var cx: Double, cy: Double, w: Double, h: Double
        var opacity: Double
        var hidden: Bool
        var depth: DepthPlane
        var src: String?
        var blend: BlendMode = .normal
        var anims: [Anim] = []
        var isText: Bool
        var start: Int
        var uid: Int = 0
        var chain: [Int] = []
        var px: Double = 0
        var py: Double = 0
    }

    private let parser: XMLParser
    private let base: URL
    private var stack: [Frame] = []
    private var anim: Anim?
    private var animIsP = false
    private var inValues = false
    private var inKeyTimes = false
    private(set) var nodes: [Node] = []
    private(set) var docW: Double = TendiesExporter.docW
    private(set) var docH: Double = TendiesExporter.docH
    private(set) var flipped = false
    private(set) var drifts: [Int: Drift] = [:]
    private(set) var states: [String: [String: [String: [Double]]]] = [:]
    private(set) var parallax: [[String: String]] = []
    private(set) var props: [String: [String: [String: [Double]]]] = [:]
    private(set) var nameUID: [String: Int] = [:]
    private(set) var bases: [Int: (Double, Double)] = [:]
    private(set) var perspectives: [Int: Double] = [:]
    private var section = 0
    private var dict: [String: String]?
    private var nextUID = 0
    private var stateName: String?
    private var stateTarget: (String, String)?

    init(data: Data, base: URL) {
        parser = XMLParser(data: data)
        self.base = base
        super.init()
        parser.delegate = self
    }

    func run() -> Bool { parser.parse() || !nodes.isEmpty }

    private static let layerTags: Set<String> = ["CALayer", "CATextLayer", "CAShapeLayer", "CATransformLayer",
                                                  "CAGradientLayer", "CAReplicatorLayer"]

    func parser(_ parser: XMLParser, didStartElement el: String, namespaceURI: String?,
                qualifiedName: String?, attributes a: [String: String] = [:]) {
        if CAMLReader.layerTags.contains(el) {
            pushLayer(el, a)
            return
        }
        guard !stack.isEmpty else { return }
        if dict != nil {
            if let v = a["value"] { dict?[el] = v }
            return
        }
        switch el {
        case "wallpaperParallaxGroups": section = 1
        case "wallpaperPropertyGroups": section = 2
        case "NSDictionary" where section != 0: dict = [:]
        case "contents":
            if anim == nil, let src = a["src"] { stack[stack.count - 1].src = src }
        case "CGImage":
            guard let src = a["src"] else { return }
            if inValues { anim?.images.append(src) } else if anim == nil { stack[stack.count - 1].src = src }
        case "CAMediaTimingFunction":
            if anim != nil { anim?.timing = timing(a["value"]) }
        case "p" where (a["type"] ?? "").hasSuffix("Animation"):
            startAnim(a)
            animIsP = anim != nil
        case "compositingFilter":
            if let f = a["filter"] ?? a["type"], let b = BlendMode(rawValue: f) { stack[stack.count - 1].blend = b }
        case "animation":
            startAnim(a)
            animIsP = false
        case "values": inValues = anim != nil
        case "keyTimes": inKeyTimes = anim != nil
        case "real", "integer", "NSNumber":
            guard let v = a["value"].flatMap(Double.init) else { return }
            if inValues { anim?.values.append(v) } else if inKeyTimes { anim?.keyTimes.append(v) }
        case "CGPoint":
            let v = nums(a["value"])
            if inValues, v.count >= 2 { anim?.points.append(CGPoint(x: v[0], y: v[1])) }
        case "LKState":
            stateName = a["name"]
        case "LKStateSetValue":
            if let t = a["targetId"], let k = a["keyPath"] { stateTarget = (t, k) }
        case "value":
            guard let st = stateName, let (t, k) = stateTarget else { return }
            let v = nums(a["value"])
            if !v.isEmpty { states[t, default: [:]][st, default: [:]][k] = v }
        default: break
        }
    }

    func parser(_ parser: XMLParser, didEndElement el: String, namespaceURI: String?, qualifiedName: String?) {
        switch el {
        case "NSDictionary" where dict != nil:
            if let d = dict { store(d) }
            dict = nil
        case "wallpaperParallaxGroups", "wallpaperPropertyGroups": section = 0
        case "values": inValues = false
        case "LKState": stateName = nil
        case "LKStateSetValue": stateTarget = nil
        case "keyTimes": inKeyTimes = false
        case "animation":
            endAnim()
        case "p" where animIsP:
            endAnim()
        default:
            if CAMLReader.layerTags.contains(el) { popLayer() }
        }
    }

    private func store(_ d: [String: String]) {
        if section == 1 { parallax.append(d); return }
        guard let name = d["layerName"], let kp = d["keyPath"] else { return }
        if let v = d["v_lock"].flatMap(Double.init) { props[name, default: [:]]["Locked", default: [:]][kp] = [v] }
        if let v = d["v_home"].flatMap(Double.init) { props[name, default: [:]]["Unlock", default: [:]][kp] = [v] }
    }

    private func startAnim(_ a: [String: String]) {
        guard anim == nil, let kp = a["keyPath"] else { return }
        var an = Anim(keyPath: kp)
        an.duration = Double(a["duration"] ?? "") ?? 1
        an.autoreverses = a["autoreverses"] == "1" || a["autoreverses"] == "true"
        let rc = (a["repeatCount"] ?? "").lowercased()
        let rd = (a["repeatDuration"] ?? "").lowercased()
        an.repeats = rc == "inf" || rc == "infinity" || (Double(rc) ?? 1) > 1000
            || rd == "inf" || rd == "infinity" || (Double(rd) ?? 0) > 10000
        an.timeOffset = Double(a["timeOffset"] ?? "") ?? 0
        let speed = Double(a["speed"] ?? "") ?? 1
        if speed > 0.001 { an.duration /= speed; an.timeOffset /= speed }
        an.timing = timing(a["timingFunction"])
        if let from = a["fromValue"].flatMap(Double.init), let to = a["toValue"].flatMap(Double.init) {
            an.values = [from, to]
        }
        anim = an
    }

    private func endAnim() {
        if let an = anim, !stack.isEmpty { stack[stack.count - 1].anims.append(an) }
        anim = nil
        animIsP = false
        inValues = false
        inKeyTimes = false
    }

    private func timing(_ s: String?) -> AnimTimingFunction {
        switch s ?? "" {
        case "easeIn": return .easeIn
        case "easeOut": return .easeOut
        case "easeInEaseOut", "default": return .easeInOut
        default: return .linear
        }
    }

    private func scale(_ a: [String: String]) -> (Double, Double) {
        guard let t = a["transform"], let r = t.range(of: "scale("),
              let end = t[r.upperBound...].firstIndex(of: ")") else { return (1, 1) }
        let v = nums(String(t[r.upperBound..<end]))
        guard let sx = v.first else { return (1, 1) }
        return (sx, v.count > 1 ? v[1] : sx)
    }

    private func pushLayer(_ tag: String, _ a: [String: String]) {
        let b = nums(a["bounds"])
        let p = nums(a["position"])
        let (sx, sy) = scale(a)
        let w = (b.count >= 4 ? b[2] : 0) * abs(sx)
        let h = (b.count >= 4 ? b[3] : 0) * abs(sy)
        let anchor = nums(a["anchorPoint"])
        let ax = anchor.count >= 2 ? anchor[0] : 0.5
        let ay = anchor.count >= 2 ? anchor[1] : 0.5
        let parent = stack.last
        let ox = parent.map { $0.cx - $0.w / 2 } ?? 0
        let oy = parent.map { $0.cy - $0.h / 2 } ?? 0
        let px = p.count >= 2 ? p[0] : w / 2
        let py = p.count >= 2 ? p[1] : h / 2
        let cx = ox + px + (0.5 - ax) * w
        let cy = oy + py + (0.5 - ay) * h

        if stack.isEmpty, w > 0, h > 0 {
            docW = w
            docH = h
            flipped = a["geometryFlipped"] == "1"
        }

        let name = (a["name"] ?? "").lowercased()
        var depth = parent?.depth ?? .background
        if name == "floating" { depth = .floating }
        if name == "background" { depth = .background }
        if name == "foreground" { depth = .foreground }

        let op = Double(a["opacity"] ?? "") ?? 1
        let hidden = a["hidden"] == "1" || a["hidden"] == "true"

        nextUID += 1
        if let n = a["name"], nameUID[n] == nil { nameUID[n] = nextUID }
        bases[nextUID] = (px, py)
        if let t = a["sublayerTransform"], let r = t.range(of: "perspective("),
           let end = t[r.upperBound...].firstIndex(of: ")"), let d = Double(t[r.upperBound..<end]) {
            perspectives[nextUID] = d
        }
        stack.append(Frame(attrs: a, originX: ox, originY: oy, cx: cx, cy: cy, w: w, h: h,
                           opacity: (parent?.opacity ?? 1) * op,
                           hidden: (parent?.hidden ?? false) || hidden,
                           depth: depth, isText: tag == "CATextLayer", start: nodes.count,
                           uid: nextUID, chain: (parent.map { $0.chain + [$0.uid] }) ?? [],
                           px: px, py: py))
    }

    private func popLayer() {
        guard let f = stack.popLast() else { return }
        let a = f.attrs
        var anims = f.anims
        if let i = anims.firstIndex(where: { $0.keyPath == "position" && $0.points.count >= 2 }) {
            drifts[f.uid] = Drift(anim: anims.remove(at: i), originX: f.px, originY: f.py)
        }
        var kind: Kind? = frames(&anims)
        if kind == nil, let src = f.src, let img = image(src) {
            kind = .image(img)
        } else if kind == nil, f.isText, let s = a["string"], !s.isEmpty {
            let size = Double(a["fontSize"] ?? "") ?? 36
            kind = .text(s, size, color(a["foregroundColor"]) ?? .white)
        } else if kind == nil, !stack.isEmpty, let c = color(a["backgroundColor"]), c.a > 0.01, f.w > 0, f.h > 0 {
            kind = .color(c)
        }
        guard let kind else { return }
        let node = Node(kind: kind, name: a["name"], src: f.src ?? kind.tag,
                        cx: f.cx, cy: flipped ? f.cy : docH - f.cy, w: f.w, h: f.h,
                        offsetX: f.originX, offsetY: f.originY,
                        rotation: flipped ? rotation(a) : -rotation(a), opacity: f.opacity,
                        corner: Double(a["cornerRadius"] ?? "") ?? 0,
                        hidden: f.hidden, blend: f.blend, depth: f.depth, anims: anims,
                        id: a["id"], chain: f.chain + [f.uid], modelX: f.px, modelY: f.py)
        nodes.insert(node, at: min(f.start, nodes.count))
    }

    private func frames(_ anims: inout [Anim]) -> Kind? {
        guard let i = anims.firstIndex(where: { $0.keyPath == "contents" && $0.images.count > 1 }) else { return nil }
        let an = anims.remove(at: i)
        let imgs = an.images.prefix(90).compactMap { image($0) }
        return imgs.count > 1 ? .media(imgs, an.duration, an.autoreverses) : nil
    }

    private func image(_ src: String) -> UIImage? {
        let clean = src.removingPercentEncoding ?? src
        let candidates = [base.appendingPathComponent(clean),
                          base.appendingPathComponent("assets").appendingPathComponent((clean as NSString).lastPathComponent)]
        for u in candidates {
            if let img = UIImage(contentsOfFile: u.path) { return img }
        }
        return nil
    }

    private func rotation(_ a: [String: String]) -> Double {
        if let r = a["transform.rotation.z"].flatMap(Double.init) { return r }
        guard let t = a["transform"],
              let r = t.range(of: "rotate("),
              let end = t[r.upperBound...].firstIndex(of: ")") else { return 0 }
        let inner = String(t[r.upperBound..<end])
        if inner.hasSuffix("deg") {
            return (Double(inner.dropLast(3)) ?? 0) * .pi / 180
        }
        return Double(inner.replacingOccurrences(of: "rad", with: "")) ?? 0
    }

    private func color(_ s: String?) -> RGBAColor? {
        let v = nums(s)
        guard v.count >= 3 else { return nil }
        return RGBAColor(r: v[0], g: v[1], b: v[2], a: v.count >= 4 ? v[3] : 1)
    }

    private func nums(_ s: String?) -> [Double] {
        (s ?? "").split(whereSeparator: { $0 == " " || $0 == "," }).compactMap { Double($0) }
    }
}
