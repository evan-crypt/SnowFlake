import SwiftUI
import UIKit

extension GradientSpec {
    var fill: AnyShapeStyle {
        switch kind {
        case .linear:
            let r = angle * .pi / 180
            let dx = cos(r) * 0.5, dy = sin(r) * 0.5
            return AnyShapeStyle(LinearGradient(gradient: gradient,
                                                startPoint: UnitPoint(x: 0.5 - dx, y: 0.5 - dy),
                                                endPoint: UnitPoint(x: 0.5 + dx, y: 0.5 + dy)))
        case .radial:
            return AnyShapeStyle(EllipticalGradient(gradient: gradient, center: .center,
                                                    startRadiusFraction: 0, endRadiusFraction: 0.5))
        case .angular:
            return AnyShapeStyle(AngularGradient(gradient: gradient, center: .center,
                                                 angle: .degrees(angle)))
        }
    }
}

struct StarShape: Shape {
    var points: Int = 5
    var inner: CGFloat = 0.45

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let n = max(3, points)
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let rx = rect.width / 2, ry = rect.height / 2
        for i in 0..<(n * 2) {
            let f = i % 2 == 0 ? 1 : inner
            let a = Double(i) * .pi / Double(n) - .pi / 2
            let pt = CGPoint(x: c.x + CGFloat(cos(a)) * rx * f, y: c.y + CGFloat(sin(a)) * ry * f)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

struct HeartShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height
        p.move(to: CGPoint(x: r.midX, y: r.minY + h * 0.98))
        p.addCurve(to: CGPoint(x: r.minX, y: r.minY + h * 0.32),
                   control1: CGPoint(x: r.minX + w * 0.32, y: r.minY + h * 0.78),
                   control2: CGPoint(x: r.minX, y: r.minY + h * 0.58))
        p.addArc(center: CGPoint(x: r.minX + w * 0.25, y: r.minY + h * 0.27), radius: w * 0.25,
                 startAngle: .degrees(168), endAngle: .degrees(0), clockwise: false)
        p.addArc(center: CGPoint(x: r.minX + w * 0.75, y: r.minY + h * 0.27), radius: w * 0.25,
                 startAngle: .degrees(180), endAngle: .degrees(12), clockwise: false)
        p.addCurve(to: CGPoint(x: r.midX, y: r.minY + h * 0.98),
                   control1: CGPoint(x: r.maxX, y: r.minY + h * 0.58),
                   control2: CGPoint(x: r.minX + w * 0.68, y: r.minY + h * 0.78))
        p.closeSubpath()
        return p
    }
}

struct LayerBody: View {
    let layer: Layer
    let k: CGFloat
    var time: Double = 0
    var frame: Int? = nil

    var body: some View {
        styled(content)
    }

    private func styled<V: View>(_ v: V) -> some View {
        let a = layer.adjust
        let s = layer.shadow
        return v
            .scaleEffect(x: layer.flipX ? -1 : 1, y: 1)
            .brightness(a.brightness)
            .contrast(a.contrast)
            .saturation(a.saturation)
            .blur(radius: CGFloat(a.blur) * k)
            .shadow(color: s.enabled ? s.color.color : .clear,
                    radius: s.enabled ? CGFloat(s.radius) * k : 0,
                    x: s.enabled ? CGFloat(s.x) * k : 0,
                    y: s.enabled ? CGFloat(s.y) * k : 0)
    }

    var bleed: CGFloat {
        var b = CGFloat(layer.adjust.blur) * 2.2
        if layer.shadow.enabled {
            b = max(b, CGFloat(layer.shadow.radius * 2.2 + max(abs(layer.shadow.x), abs(layer.shadow.y))))
        }
        return b * k
    }

    @ViewBuilder
    private var content: some View {
        switch layer.content {
        case let .text(spec):
            TextBody(spec: spec, k: k)
        case let .photo(imageID, cornerRadius):
            if let img = ImageStore.shared.load(imageID) {
                let aspect = img.size.height > 0 ? img.size.width / img.size.height : 1
                let w = 600 * k
                let h = w / max(0.25, min(4, aspect))
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(width: w, height: h)
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius * k, style: .continuous))
            } else {
                Color.clear.frame(width: 1, height: 1)
            }
        case let .sticker(symbol, color):
            Image(systemName: symbol)
                .font(.system(size: 240 * k, weight: .semibold))
                .foregroundStyle(color.color)
        case let .shape(spec):
            ShapeBody(spec: spec, k: k)
        case let .media(m):
            let i = min(max(frame ?? m.index(at: time), 0), max(0, m.frames.count - 1))
            let img = m.frames.isEmpty ? nil : ImageStore.shared.load(m.frames[i])
            let first = i == 0 ? img : m.frames.first.flatMap { ImageStore.shared.load($0) }
            let sz = MediaSpec.size(first ?? img, k: k)
            Group {
                if let img {
                    Image(uiImage: img).resizable().scaledToFill()
                } else {
                    Color.black.opacity(0.4)
                }
            }
            .frame(width: sz.width, height: sz.height)
            .clipShape(RoundedRectangle(cornerRadius: m.cornerRadius * k, style: .continuous))
        }
    }
}

struct TextBody: View {
    let spec: TextSpec
    let k: CGFloat

    var body: some View {
        let font: Font = spec.fontName.isEmpty
            ? .system(size: spec.fontSize * k, weight: spec.fontWeight, design: spec.fontDesign)
            : .custom(spec.fontName, size: spec.fontSize * k)
        let str = spec.string.isEmpty ? " " : (spec.caps ? spec.string.uppercased() : spec.string)
        Text(str)
            .font(font)
            .fontWeight(spec.fontName.isEmpty ? spec.fontWeight : nil)
            .tracking(spec.tracking * k)
            .lineSpacing(spec.lineSpacing * k)
            .multilineTextAlignment(spec.textAlignment)
            .foregroundStyle(spec.gradient?.fill ?? AnyShapeStyle(spec.color.color))
            .frame(maxWidth: 880 * k, alignment: spec.frameAlignment)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct ShapeBody: View {
    let spec: ShapeSpec
    let k: CGFloat

    var body: some View {
        let w = max(1, spec.width * k), h = max(1, spec.height * k)
        let style = spec.gradient?.fill ?? AnyShapeStyle(spec.color.color)
        let line = spec.outline * k
        Group {
            switch spec.kind {
            case .rect: draw(Rectangle(), style, line)
            case .rounded: draw(RoundedRectangle(cornerRadius: min(spec.corner * k, min(w, h) / 2), style: .continuous), style, line)
            case .circle: draw(Ellipse(), style, line)
            case .capsule: draw(Capsule(style: .continuous), style, line)
            case .star: draw(StarShape(points: spec.points), style, line)
            case .heart: draw(HeartShape(), style, line)
            case .line: Capsule().fill(style).frame(height: max(1, spec.outline > 0 ? line : 6 * k))
            }
        }
        .frame(width: w, height: spec.kind == .line ? max(1, spec.outline > 0 ? line : 6 * k) : h)
    }

    @ViewBuilder
    private func draw<S: Shape>(_ s: S, _ style: AnyShapeStyle, _ line: CGFloat) -> some View {
        if line > 0 {
            s.stroke(style, lineWidth: line)
        } else {
            s.fill(style)
        }
    }
}

enum AnimEval {
    static func value(_ a: CustomAnimation, at t: Double) -> Double? {
        let kf = a.keyframes.sorted { $0.time < $1.time }
        guard kf.count >= 2, a.duration > 0 else { return nil }
        var local = (t + a.timeOffset) / a.duration
        let cycle = a.autoreverses ? 2.0 : 1.0
        if a.repeatForever {
            local = local.truncatingRemainder(dividingBy: cycle)
        } else {
            local = min(local, cycle)
        }
        if local > 1 { local = cycle - local }
        let p = ease(min(max(local, 0), 1), a.timing)
        if p <= kf[0].time { return kf[0].value }
        for i in 1..<kf.count where p <= kf[i].time {
            let a0 = kf[i - 1], a1 = kf[i]
            let span = max(0.0001, a1.time - a0.time)
            return a0.value + (a1.value - a0.value) * (p - a0.time) / span
        }
        return kf[kf.count - 1].value
    }

    private static func ease(_ x: Double, _ f: AnimTimingFunction) -> Double {
        switch f {
        case .linear: return x
        case .easeIn: return x * x
        case .easeOut: return 1 - (1 - x) * (1 - x)
        case .easeInOut: return x < 0.5 ? 2 * x * x : 1 - pow(-2 * x + 2, 2) / 2
        }
    }
}
