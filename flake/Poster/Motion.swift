import Foundation

struct MotionKey: Codable, Hashable, Identifiable {
    var id = UUID()
    var t: Double
    var dx: Double = 0
    var dy: Double = 0
    var scale: Double = 1
    var rot: Double = 0
    var alpha: Double = 1

    static func at(_ t: Double) -> MotionKey { MotionKey(t: t) }

    func lerp(_ o: MotionKey, _ u: Double) -> MotionKey {
        MotionKey(id: id, t: t + (o.t - t) * u,
                  dx: dx + (o.dx - dx) * u, dy: dy + (o.dy - dy) * u,
                  scale: scale + (o.scale - scale) * u, rot: rot + (o.rot - rot) * u,
                  alpha: alpha + (o.alpha - alpha) * u)
    }
}

enum MotionLoop: String, Codable, CaseIterable, Hashable {
    case loop, bounce, once

    var label: String {
        switch self {
        case .loop: return String(localized: "Loop")
        case .bounce: return String(localized: "Bounce")
        case .once: return String(localized: "Once")
        }
    }
}

struct Motion: Codable, Hashable {
    var duration: Double = 3
    var keys: [MotionKey] = []
    var loop: MotionLoop = .loop
    var easing: AnimTimingFunction = .easeInOut

    var isActive: Bool { keys.count >= 2 }

    var sorted: [MotionKey] {
        var k = keys.sorted { $0.t < $1.t }
        guard let first = k.first, let last = k.last else { return k }
        if first.t > 0.0001 { var c = first; c.t = 0; k.insert(c, at: 0) }
        if last.t < 0.9999 { var c = last; c.t = 1; k.append(c) }
        return k
    }

    func progress(at time: Double) -> Double {
        let d = max(0.05, duration)
        let x = max(0, time) / d
        switch loop {
        case .loop: return x.truncatingRemainder(dividingBy: 1)
        case .bounce:
            let m = x.truncatingRemainder(dividingBy: 2)
            return m > 1 ? 2 - m : m
        case .once: return min(x, 1)
        }
    }

    func pose(at p: Double) -> MotionKey {
        let k = sorted
        guard let first = k.first else { return .at(p) }
        if k.count == 1 || p <= first.t { return first }
        for i in 1..<k.count where p <= k[i].t {
            let a = k[i - 1], b = k[i]
            let span = max(0.0001, b.t - a.t)
            return a.lerp(b, Motion.ease((p - a.t) / span, easing))
        }
        return k[k.count - 1]
    }

    static func ease(_ x: Double, _ f: AnimTimingFunction) -> Double {
        let x = min(max(x, 0), 1)
        switch f {
        case .linear: return x
        case .easeIn: return x * x * x
        case .easeOut: return 1 - pow(1 - x, 3)
        case .easeInOut: return x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2
        }
    }

    @discardableResult
    mutating func upsert(at p: Double, _ edit: (inout MotionKey) -> Void) -> UUID {
        if let i = keys.firstIndex(where: { abs($0.t - p) < 0.012 }) {
            edit(&keys[i])
            return keys[i].id
        }
        if keys.isEmpty && p > 0.012 { keys.append(.at(0)) }
        var k = isActive || keys.count == 1 ? pose(at: p) : .at(p)
        k.id = UUID()
        k.t = p
        edit(&k)
        keys.append(k)
        return k.id
    }

    enum Preset: String, CaseIterable, Identifiable {
        case float, pulse, sway, drift, spin, blink, slideIn, pop
        var id: String { rawValue }
        var label: String {
            switch self {
            case .float: return String(localized: "Float")
            case .pulse: return String(localized: "Pulse")
            case .sway: return String(localized: "Sway")
            case .drift: return String(localized: "Drift")
            case .spin: return String(localized: "Spin")
            case .blink: return String(localized: "Blink")
            case .slideIn: return String(localized: "Slide in")
            case .pop: return String(localized: "Pop")
            }
        }
        var symbol: String {
            switch self {
            case .float: return "arrow.up.and.down"
            case .pulse: return "circle.circle"
            case .sway: return "metronome"
            case .drift: return "wind"
            case .spin: return "arrow.clockwise"
            case .blink: return "eye"
            case .slideIn: return "arrow.right.to.line"
            case .pop: return "sparkle"
            }
        }

        var motion: Motion {
            func k(_ t: Double, dx: Double = 0, dy: Double = 0, s: Double = 1, r: Double = 0, a: Double = 1) -> MotionKey {
                MotionKey(t: t, dx: dx, dy: dy, scale: s, rot: r, alpha: a)
            }
            switch self {
            case .float:
                return Motion(duration: 4, keys: [k(0), k(0.5, dy: -0.02), k(1)], loop: .loop, easing: .easeInOut)
            case .pulse:
                return Motion(duration: 2.4, keys: [k(0), k(0.5, s: 1.08), k(1)], loop: .loop, easing: .easeInOut)
            case .sway:
                return Motion(duration: 3, keys: [k(0, r: -0.08), k(1, r: 0.08)], loop: .bounce, easing: .easeInOut)
            case .drift:
                return Motion(duration: 12, keys: [k(0, dx: -0.6, dy: -0.4), k(1, dx: 0.6, dy: 0.4)], loop: .loop, easing: .linear)
            case .spin:
                return Motion(duration: 8, keys: [k(0), k(1, r: 2 * .pi)], loop: .loop, easing: .linear)
            case .blink:
                return Motion(duration: 2, keys: [k(0), k(0.45), k(0.5, a: 0.15), k(0.55), k(1)], loop: .loop, easing: .linear)
            case .slideIn:
                return Motion(duration: 1.2, keys: [k(0, dx: -0.6, a: 0), k(1)], loop: .once, easing: .easeOut)
            case .pop:
                return Motion(duration: 0.9, keys: [k(0, s: 0.3, a: 0), k(0.7, s: 1.08), k(1)], loop: .once, easing: .easeOut)
            }
        }
    }
}
