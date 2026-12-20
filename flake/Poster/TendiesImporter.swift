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
                if case let .image(img) = node.kind, !gotBackground, fullSize, node.depth != .floating {
                    project.background = .photo(imageID: ImageStore.shared.save(img))
                    gotBackground = true
                    continue
                }
                if case let .color(c) = node.kind, !gotBackground, fullSize {
                    project.background = .solid(c)
                    gotBackground = true
                    continue
                }
                if let layer = makeLayer(node, docW: docW, docH: docH, depth: fileDepth ?? node.depth) {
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

    private static func makeLayer(_ n: CAMLReader.Node, docW: Double, docH: Double, depth: DepthPlane) -> Layer? {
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

        for a in n.anims {
            guard let kp = AnimKeyPath(rawValue: a.keyPath), a.values.count >= 2 else { continue }
            var values = a.values
            if kp == .positionX { values = values.map { $0 + n.offsetX } }
            if kp == .positionY { values = values.map { docH - ($0 + n.offsetY) } }
            if kp == .rotationZ { values = values.map { -$0 } }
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
        switch el {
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
        default: break
        }
    }

    func parser(_ parser: XMLParser, didEndElement el: String, namespaceURI: String?, qualifiedName: String?) {
        switch el {
        case "values": inValues = false
        case "keyTimes": inKeyTimes = false
        case "animation":
            endAnim()
        case "p" where animIsP:
            endAnim()
        default:
            if CAMLReader.layerTags.contains(el) { popLayer() }
        }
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
        }

        let name = (a["name"] ?? "").lowercased()
        var depth = parent?.depth ?? .background
        if name == "floating" { depth = .floating }
        if name == "background" { depth = .background }
        if name == "foreground" { depth = .foreground }

        let op = Double(a["opacity"] ?? "") ?? 1
        let hidden = a["hidden"] == "1" || a["hidden"] == "true"

        stack.append(Frame(attrs: a, originX: ox, originY: oy, cx: cx, cy: cy, w: w, h: h,
                           opacity: (parent?.opacity ?? 1) * op,
                           hidden: (parent?.hidden ?? false) || hidden,
                           depth: depth, isText: tag == "CATextLayer", start: nodes.count))
    }

    private func popLayer() {
        guard let f = stack.popLast() else { return }
        let a = f.attrs
        var anims = f.anims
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
                        cx: f.cx, cy: docH - f.cy, w: f.w, h: f.h,
                        offsetX: f.originX, offsetY: f.originY,
                        rotation: -rotation(a), opacity: f.opacity,
                        corner: Double(a["cornerRadius"] ?? "") ?? 0,
                        hidden: f.hidden, blend: f.blend, depth: f.depth, anims: anims)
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
