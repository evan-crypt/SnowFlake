import SwiftUI
import UIKit

struct WallpaperCanvas: View {
    let project: WallpaperProject
    let size: CGSize
    var animated: Bool = true

    var stateProgress: Double? = nil
    var playAnims: Bool = false
    var showClock: Bool = false
    var onSize: ((UUID, CGSize) -> Void)? = nil
    var motionClock: Double? = nil
    var epoch: Double = 0
    var tilt: CGPoint? = nil
    var liveTilt = false

    private var tiltNow: CGPoint? { liveTilt ? Tilt.shared.current : tilt }

    private var k: CGFloat { size.width / 1000 }

    private var needsClock: Bool {
        animated && project.layers.contains {
            !$0.isHidden && ($0.spin.enabled || $0.isMoving
                || (playAnims && motionClock == nil && (!$0.animations.isEmpty || $0.motion.isActive)))
        }
    }

    var body: some View {
        TimelineView(.animation(paused: !needsClock)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                background
                ForEach(project.layers.filter { $0.depth != .foreground }) { layer in
                    if !layer.isHidden { placed(layer, t) }
                }
                if showClock {
                    ClockOverlay(clock: project.clock, size: size)
                        .allowsHitTesting(false)
                }
                ForEach(project.layers.filter { $0.depth == .foreground }) { layer in
                    if !layer.isHidden { placed(layer, t) }
                }
                if animated, project.particles.kind != .none {
                    ParticleOverlay(effect: project.particles, size: size)
                }
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        }
    }

    private func placed(_ layer: Layer, _ t: TimeInterval) -> some View {
        let st = stateEffect(layer)
        let an = animEffect(layer, t)
        let mo = motionPose(layer, t)
        let gy = gyroPose(layer)
        let x = (an.x ?? (layer.position.x + st.dx)) + CGFloat(mo.dx) + CGFloat(gy.dx / TendiesExporter.docW)
        let y = (an.y ?? (layer.position.y + st.dy)) + CGFloat(mo.dy) + CGFloat(gy.dy / TendiesExporter.docH)
        let rot = (an.rot ?? (layer.rotation + st.rot + spinAngle(layer, t))) + mo.rot + gy.rz
        let ms = CGFloat(mo.scale)
        let persp = CGFloat(min(2, max(0.15, 450 / max(50, layer.gyro.depth))))
        return LayerBody(layer: layer, k: k, time: animated ? t : 0)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { s in
                onSize?(layer.id, s)
            }
            .scaleEffect(x: CGFloat(layer.scale) * st.scale * an.sx * ms, y: CGFloat(layer.scale) * st.scale * an.sy * ms)
            .rotationEffect(.radians(rot))
            .rotation3DEffect(.radians(gy.rx), axis: (x: 1, y: 0, z: 0), perspective: persp)
            .rotation3DEffect(.radians(gy.ry), axis: (x: 0, y: 1, z: 0), perspective: persp)
            .opacity(layer.opacity * st.opacity * an.opacity * min(max(mo.alpha, 0), 1))
            .blendMode(layer.blend.swiftUI)
            .position(x: x * size.width, y: y * size.height)
    }

    private func gyroPose(_ layer: Layer) -> GyroPose {
        guard let t = tiltNow, layer.gyro.isActive else { return GyroPose() }
        return layer.gyro.pose(t)
    }

    private var bgScale: CGFloat {
        CGFloat(1 + 2.2 * max(0, project.bgParallax) / TendiesExporter.docW)
    }

    private var bgShift: CGSize {
        guard let t = tiltNow, project.bgParallax > 0 else { return .zero }
        let s = project.bgParallax * Double(size.width) / TendiesExporter.docW
        return CGSize(width: -s * Double(max(-1, min(1, t.x))), height: -s * Double(max(-1, min(1, t.y))))
    }

    private func spinAngle(_ layer: Layer, _ t: TimeInterval) -> Double {
        guard animated, layer.spin.enabled, layer.spin.duration > 0 else { return 0 }
        let dir = layer.spin.clockwise ? 1.0 : -1.0
        let turns = (t / layer.spin.duration) * layer.spin.turns
        return dir * turns.truncatingRemainder(dividingBy: 1) * 2 * .pi
    }

    private struct Anim {
        var x: CGFloat?, y: CGFloat?, rot: Double?
        var sx: CGFloat = 1, sy: CGFloat = 1, opacity: Double = 1
    }

    private func animEffect(_ layer: Layer, _ t: TimeInterval) -> Anim {
        var r = Anim()
        guard animated, playAnims else { return r }
        for a in layer.animations {
            guard let v = AnimEval.value(a, at: t) else { continue }
            switch a.keyPath {
            case .positionX: r.x = CGFloat(v / TendiesExporter.docW)
            case .positionY: r.y = CGFloat(v / TendiesExporter.docH)
            case .opacity: r.opacity = min(max(v, 0), 1) / max(layer.opacity, 0.001)
            case .rotationZ: r.rot = v
            case .scale: r.sx *= CGFloat(v); r.sy *= CGFloat(v)
            case .scaleX: r.sx *= CGFloat(v)
            case .scaleY: r.sy *= CGFloat(v)
            default: break
            }
        }
        return r
    }

    private func motionPose(_ layer: Layer, _ t: TimeInterval) -> MotionKey {
        let m = layer.motion
        if let c = motionClock {
            guard !m.keys.isEmpty else { return .at(0) }
            return m.pose(at: min(max(c / max(0.05, m.duration), 0), 1))
        }
        guard m.isActive, animated, playAnims else { return .at(0) }
        return m.pose(at: m.progress(at: t - epoch))
    }

    private func stateEffect(_ layer: Layer) -> (dx: CGFloat, dy: CGFloat, opacity: Double, scale: CGFloat, rot: Double) {
        guard let p = stateProgress else { return (0, 0, 1, 1, 0) }
        let s = layer.states
        let (lockP, homeP) = s.positions(base: layer.position)
        let curX = lockP.x + (homeP.x - lockP.x) * p
        let curY = lockP.y + (homeP.y - lockP.y) * p
        let lockO = s.onLock ? 1.0 : 0.0
        let homeO = s.onHome ? 1.0 : 0.0
        let opacity = lockO + (homeO - lockO) * p
        let scale = 1 + (s.homeScale - 1) * p
        return (CGFloat(curX - layer.position.x), CGFloat(curY - layer.position.y), opacity, CGFloat(scale),
                s.homeRot * p)
    }

    private var background: some View {
        let a = project.bgAdjust
        return ZStack {
            ZStack {
                backgroundFill(project.background)
                if let home = project.homeBackground, let p = stateProgress, p > 0 {
                    backgroundFill(home).opacity(min(1, p))
                }
            }
                .scaleEffect(bgScale)
                .offset(bgShift)
                .brightness(a.brightness)
                .contrast(a.contrast)
                .saturation(a.saturation)
                .blur(radius: CGFloat(a.blur) * k, opaque: true)
            if project.vignette > 0 {
                RadialGradient(colors: [.clear, .black.opacity(min(1, project.vignette))],
                               center: .center, startRadius: size.width * 0.25,
                               endRadius: max(size.width, size.height) * 0.75)
            }
            if project.grain > 0 {
                Image(uiImage: Grain.texture)
                    .resizable(resizingMode: .tile)
                    .blendMode(.overlay)
                    .opacity(project.grain * 0.6)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }

    @ViewBuilder
    private func backgroundFill(_ style: BackgroundStyle) -> some View {
        switch style {
        case let .solid(color):
            color.color
        case let .gradient(spec):
            gradientView(spec)
        case let .photo(imageID):
            if let img = ImageStore.shared.load(imageID) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size.width, height: size.height)
                    .clipped()
            } else {
                Color.black
            }
        }
    }

    @ViewBuilder
    private func gradientView(_ spec: GradientSpec) -> some View {
        switch spec.kind {
        case .linear:
            let a = Angle(degrees: spec.angle)
            LinearGradient(gradient: spec.gradient,
                           startPoint: unitPoint(for: a, start: true),
                           endPoint: unitPoint(for: a, start: false))
        case .radial:
            RadialGradient(gradient: spec.gradient, center: .center,
                           startRadius: 0, endRadius: max(size.width, size.height) * 0.7)
        case .angular:
            AngularGradient(gradient: spec.gradient, center: .center,
                            angle: Angle(degrees: spec.angle))
        }
    }

    private func unitPoint(for angle: Angle, start: Bool) -> UnitPoint {
        let rad = angle.radians
        let dx = cos(rad) * 0.5, dy = sin(rad) * 0.5
        return start ? UnitPoint(x: 0.5 - dx, y: 0.5 - dy)
                     : UnitPoint(x: 0.5 + dx, y: 0.5 + dy)
    }
}

extension Layer {
    var isMoving: Bool {
        if case let .media(m) = content { return m.frames.count > 1 }
        return false
    }
}

enum Grain {
    static let texture: UIImage = {
        let side = 160
        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.scale = 1
        fmt.opaque = true
        var g = SystemRandomNumberGenerator()
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: fmt).image { ctx in
            for y in 0..<side {
                for x in 0..<side {
                    let v = CGFloat.random(in: 0.3...0.7, using: &g)
                    ctx.cgContext.setFillColor(gray: v, alpha: 1)
                    ctx.cgContext.fill(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
    }()
}

struct ClockOverlay: View {
    let clock: ClockStyle
    let size: CGSize
    var date = Date()

    var body: some View {
        VStack(spacing: size.width * 0.005) {
            Text(date, format: .dateTime.weekday(.wide).day().month(.wide))
                .font(.system(size: size.width * 0.045, weight: .semibold))
                .foregroundStyle(color.opacity(0.92))
            Text(date, format: .dateTime.hour().minute())
                .font(font(size.width * 0.235))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
        .position(x: size.width / 2, y: size.height * 0.2)
    }

    private var color: Color { clock.tintColor?.color ?? .white }

    private func font(_ s: CGFloat) -> Font {
        switch clock.font {
        case .serif: return .system(size: s, weight: .semibold, design: .serif)
        case .mono: return .system(size: s, weight: .semibold, design: .monospaced)
        case .rounded: return .system(size: s, weight: .semibold, design: .rounded)
        case .soft: return .system(size: s, weight: .medium, design: .rounded)
        case .chubby: return .system(size: s, weight: .heavy, design: .rounded)
        case .system: return .system(size: s, weight: .semibold)
        }
    }
}
