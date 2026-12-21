import SwiftUI
import CoreMotion
import Observation

enum GyroAxis: String, Codable, CaseIterable, Hashable {
    case x, y

    var label: String {
        self == .x ? String(localized: "Tilt left / right") : String(localized: "Tilt forward / back")
    }
    var short: String { self == .x ? String(localized: "Side tilt") : String(localized: "Forward tilt") }
}

enum GyroProp: String, Codable, CaseIterable, Hashable {
    case moveX, moveY, spin, tiltX, tiltY

    var label: String {
        switch self {
        case .moveX: return String(localized: "Slide sideways")
        case .moveY: return String(localized: "Slide up / down")
        case .spin: return String(localized: "Rotate")
        case .tiltX: return String(localized: "3D tip forward")
        case .tiltY: return String(localized: "3D turn sideways")
        }
    }
    var symbol: String {
        switch self {
        case .moveX: return "arrow.left.and.right"
        case .moveY: return "arrow.up.and.down"
        case .spin: return "arrow.clockwise"
        case .tiltX: return "rotate.3d"
        case .tiltY: return "rotate.3d.fill"
        }
    }
    var isAngle: Bool { self != .moveX && self != .moveY }
    var range: ClosedRange<Double> { isAngle ? -75...75 : -160...160 }
    var unit: String { isAngle ? "%.0f°" : "%.0f pt" }
    var keyPath: String {
        switch self {
        case .moveX: return "position.x"
        case .moveY: return "position.y"
        case .spin: return "transform.rotation.z"
        case .tiltX: return "transform.rotation.x"
        case .tiltY: return "transform.rotation.y"
        }
    }
}

struct GyroLink: Codable, Hashable, Identifiable {
    var id = UUID()
    var axis: GyroAxis = .x
    var prop: GyroProp = .moveX
    var min: Double = -20
    var max: Double = 20

    func value(_ t: CGPoint) -> Double {
        let v = Swift.min(Swift.max(Double(axis == .x ? t.x : t.y), -1), 1)
        return min + (max - min) * (v + 1) / 2
    }
}

struct GyroPose {
    var dx = 0.0, dy = 0.0, rz = 0.0, rx = 0.0, ry = 0.0
    var is3D: Bool { rx != 0 || ry != 0 }
}

struct Gyro: Codable, Hashable {
    var links: [GyroLink] = []
    var depth: Double = 700

    var isActive: Bool { !links.isEmpty }
    var has3D: Bool { links.contains { $0.prop == .tiltX || $0.prop == .tiltY } }

    func pose(_ t: CGPoint) -> GyroPose {
        var p = GyroPose()
        for l in links {
            let v = l.value(t)
            switch l.prop {
            case .moveX: p.dx += v
            case .moveY: p.dy += v
            case .spin: p.rz += v * .pi / 180
            case .tiltX: p.rx += v * .pi / 180
            case .tiltY: p.ry += v * .pi / 180
            }
        }
        return p
    }

    enum Preset: String, CaseIterable, Identifiable {
        case depth, reverse, slide, float, card, swing, orbit, hologram
        var id: String { rawValue }

        var label: String {
            switch self {
            case .depth: return String(localized: "Depth")
            case .reverse: return String(localized: "Reverse")
            case .slide: return String(localized: "Slide")
            case .float: return String(localized: "Float")
            case .card: return String(localized: "3D Card")
            case .swing: return String(localized: "Swing")
            case .orbit: return String(localized: "Orbit")
            case .hologram: return String(localized: "Hologram")
            }
        }
        var symbol: String {
            switch self {
            case .depth: return "square.3.layers.3d"
            case .reverse: return "arrow.left.arrow.right"
            case .slide: return "arrow.left.and.right"
            case .float: return "arrow.up.and.down"
            case .card: return "rectangle.portrait.rotate"
            case .swing: return "metronome"
            case .orbit: return "circle.dashed"
            case .hologram: return "cube.transparent"
            }
        }

        func links(_ s: Double) -> [GyroLink] {
            let a = Swift.min(s * 0.9, 40)
            switch self {
            case .depth:
                return [GyroLink(axis: .x, prop: .moveX, min: -s, max: s),
                        GyroLink(axis: .y, prop: .moveY, min: -s, max: s)]
            case .reverse:
                return [GyroLink(axis: .x, prop: .moveX, min: s, max: -s),
                        GyroLink(axis: .y, prop: .moveY, min: s, max: -s)]
            case .slide:
                return [GyroLink(axis: .x, prop: .moveX, min: -s, max: s)]
            case .float:
                return [GyroLink(axis: .y, prop: .moveY, min: -s, max: s)]
            case .card:
                return [GyroLink(axis: .x, prop: .tiltY, min: -a, max: a),
                        GyroLink(axis: .y, prop: .tiltX, min: a, max: -a)]
            case .swing:
                return [GyroLink(axis: .x, prop: .spin, min: -a / 2, max: a / 2)]
            case .orbit:
                return [GyroLink(axis: .x, prop: .moveX, min: -s, max: s),
                        GyroLink(axis: .y, prop: .moveY, min: -s, max: s),
                        GyroLink(axis: .x, prop: .spin, min: -a / 3, max: a / 3)]
            case .hologram:
                return [GyroLink(axis: .x, prop: .tiltY, min: -a, max: a),
                        GyroLink(axis: .y, prop: .tiltX, min: a, max: -a),
                        GyroLink(axis: .x, prop: .moveX, min: -s / 2, max: s / 2),
                        GyroLink(axis: .y, prop: .moveY, min: -s / 2, max: s / 2)]
            }
        }
    }

    static func autoStrength(_ plane: DepthPlane, order: Double) -> Double {
        switch plane {
        case .background: return 8 + 10 * order
        case .floating: return 18 + 14 * order
        case .foreground: return 34 + 14 * order
        }
    }
}

extension WallpaperProject {
    var usesGyro: Bool { bgParallax > 0 || layers.contains { !$0.isHidden && $0.gyro.isActive } }

    mutating func autoDepth() {
        let n = max(1, layers.count - 1)
        for i in layers.indices {
            let s = Gyro.autoStrength(layers[i].depth, order: Double(i) / Double(n))
            layers[i].gyro.links = Gyro.Preset.depth.links(s.rounded())
        }
        if bgParallax == 0 { bgParallax = 10 }
    }
}

@MainActor
@Observable
final class Tilt {
    static let shared = Tilt()

    var value: CGPoint = .zero
    var manual: CGPoint?
    private(set) var live = false

    var current: CGPoint { manual ?? value }
    var available: Bool { mm.isDeviceMotionAvailable }

    @ObservationIgnored private let mm = CMMotionManager()
    @ObservationIgnored private var base: (Double, Double)?
    @ObservationIgnored private var holds = 0

    func hold() {
        holds += 1
        guard !live, mm.isDeviceMotionAvailable else { return }
        base = nil
        mm.deviceMotionUpdateInterval = 1.0 / 60
        mm.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let g = m?.gravity else { return }
            let gx = g.x, gy = g.y, gz = g.z
            MainActor.assumeIsolated { self?.feed(gx, gy, gz) }
        }
        live = true
    }

    func release() {
        holds = max(0, holds - 1)
        guard holds == 0, live else { return }
        mm.stopDeviceMotionUpdates()
        live = false
        value = .zero
    }

    func recenter() {
        base = nil
        Haptics.soft()
    }

    private func feed(_ gx: Double, _ gy: Double, _ gz: Double) {
        let pitch = atan2(-gz, -gy)
        if base == nil { base = (gx, pitch) }
        guard let b = base else { return }
        let x = max(-1, min(1, (gx - b.0) / 0.7))
        let y = max(-1, min(1, (pitch - b.1) / (.pi / 4)))
        value = CGPoint(x: value.x * 0.75 + x * 0.25, y: value.y * 0.75 + y * 0.25)
    }
}
