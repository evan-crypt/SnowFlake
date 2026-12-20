import SwiftUI

struct EffectPreset: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let symbol: String
    let apply: (EditorState) -> Void
}

enum Effects {

    static let catalog: [EffectPreset] = [
        EffectPreset(title: "Soft glow", subtitle: "Light halo in the layer's own color", symbol: "sun.max") { e in
            e.checkpoint()
            e.updateSelected { l in
                l.shadow = ShadowSpec(enabled: true, color: tint(of: l).alpha(0.85), radius: 40, x: 0, y: 0)
            }
        },
        EffectPreset(title: "Drop shadow", subtitle: "Lifts the layer off the background", symbol: "shadow") { e in
            e.checkpoint()
            e.updateSelected { $0.shadow = ShadowSpec(enabled: true, color: RGBAColor(r: 0, g: 0, b: 0, a: 0.5), radius: 28, x: 0, y: 18) }
        },
        EffectPreset(title: "In front of clock", subtitle: "Floats above the time", symbol: "person.crop.rectangle.stack") { e in
            e.checkpoint(); e.updateSelected { $0.depth = .foreground }
        },
        EffectPreset(title: "Behind clock", subtitle: "Sits under the time", symbol: "square.3.layers.3d.bottom.filled") { e in
            e.checkpoint(); e.updateSelected { $0.depth = .background }
        },
        EffectPreset(title: "Light bloom", subtitle: "Screen blend with a soft blur", symbol: "sparkles") { e in
            e.checkpoint(); e.updateSelected { $0.blend = .screenBlendMode; $0.adjust.blur = 18; $0.opacity = 0.85 }
        },
        EffectPreset(title: "Float", subtitle: "Drifts gently up and down", symbol: "arrow.up.and.down") { e in
            addAnim(e, .positionY, duration: 4, timing: .easeInOut) { l in
                let y = Double(l.position.y) * TendiesExporter.docH
                return [y, y - 14]
            }
        },
        EffectPreset(title: "Pulse", subtitle: "Breathes in and out", symbol: "circle.circle") { e in
            addAnim(e, .scale, duration: 2.6, timing: .easeInOut) { _ in [1, 1.08] }
        },
        EffectPreset(title: "Twinkle", subtitle: "Fades softly like a star", symbol: "sparkle") { e in
            addAnim(e, .opacity, duration: 1.8, timing: .easeInOut) { l in [l.opacity, l.opacity * 0.25] }
        },
        EffectPreset(title: "Sway", subtitle: "Rocks like an ornament", symbol: "metronome") { e in
            addAnim(e, .rotationZ, duration: 3.2, timing: .easeInOut) { l in [l.rotation - 0.12, l.rotation + 0.12] }
        },
        EffectPreset(title: "Slow spin", subtitle: "One turn every 30 seconds", symbol: "arrow.clockwise") { e in
            e.checkpoint(); e.updateSelected { $0.spin = SpinSpec(enabled: true, turns: 1, duration: 30, clockwise: true) }
        },
        EffectPreset(title: "Ring of copies", subtitle: "Six spinning copies in a circle", symbol: "circle.grid.hex") { e in
            ring(e, count: 6, radius: 0.28)
        },
        EffectPreset(title: "Reset", subtitle: "Removes effects and motion", symbol: "arrow.uturn.backward") { e in
            e.checkpoint()
            e.updateSelected {
                $0.blend = .normal; $0.spin = SpinSpec(); $0.opacity = 1
                $0.shadow = ShadowSpec(); $0.adjust = Adjust(); $0.animations = []
            }
        },
    ]

    private static func tint(of l: Layer) -> RGBAColor {
        switch l.content {
        case let .text(s): return s.gradient?.stops.first?.color ?? s.color
        case let .sticker(_, c): return c
        case let .shape(s): return s.gradient?.stops.first?.color ?? s.color
        case .photo, .media: return .white
        }
    }

    private static func addAnim(_ e: EditorState, _ kp: AnimKeyPath, duration: Double,
                                timing: AnimTimingFunction, values: (Layer) -> [Double]) {
        guard let l = e.selectedLayer else { return }
        let v = values(l)
        guard v.count >= 2 else { return }
        e.checkpoint()
        let frames = v.enumerated().map { AnimKeyframe(time: Double($0.offset) / Double(v.count - 1), value: $0.element) }
        e.updateSelected { l in
            l.animations.removeAll { $0.keyPath == kp }
            l.animations.append(CustomAnimation(keyPath: kp, keyframes: frames, duration: duration,
                                                 repeatForever: true, autoreverses: true, timing: timing))
        }
    }

    private static func ring(_ e: EditorState, count: Int, radius: Double) {
        guard let base = e.selectedLayer else { return }
        e.checkpoint()
        let center = base.position
        for i in 0..<count {
            let angle = Double(i) / Double(count) * 2 * .pi
            var copy = base
            copy.id = UUID()
            copy.name = "\(base.name) \(i + 1)"
            copy.position = CGPoint(x: min(max(center.x + cos(angle) * radius, 0.02), 0.98),
                                    y: min(max(center.y + sin(angle) * radius, 0.02), 0.98))
            copy.spin = SpinSpec(enabled: true, turns: 1,
                                 duration: 20 + Double(i) * 6, clockwise: i % 2 == 0)
            e.project.layers.append(copy)
        }
    }
}
