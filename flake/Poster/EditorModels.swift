import SwiftUI
import UIKit

struct RGBAColor: Codable, Hashable {
    var r: Double
    var g: Double
    var b: Double
    var a: Double

    init(r: Double, g: Double, b: Double, a: Double = 1) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }

    init(_ color: Color) {
        let ui = UIColor(color)
        var rr: CGFloat = 0, gg: CGFloat = 0, bb: CGFloat = 0, aa: CGFloat = 0
        ui.getRed(&rr, green: &gg, blue: &bb, alpha: &aa)
        r = Double(rr); g = Double(gg); b = Double(bb); a = Double(aa)
    }

    var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: a) }

    func alpha(_ v: Double) -> RGBAColor { RGBAColor(r: r, g: g, b: b, a: v) }

    static func hex(_ h: UInt32, _ a: Double = 1) -> RGBAColor {
        RGBAColor(r: Double((h >> 16) & 0xFF) / 255, g: Double((h >> 8) & 0xFF) / 255,
                  b: Double(h & 0xFF) / 255, a: a)
    }

    static let white = RGBAColor(r: 1, g: 1, b: 1)
    static let black = RGBAColor(r: 0, g: 0, b: 0)
    static let accent = RGBAColor(r: 0.36, g: 0.45, b: 0.98)
}

struct GradientSpec: Codable, Hashable {
    enum Kind: Int, Codable, CaseIterable { case linear, radial, angular }

    struct Stop: Codable, Hashable, Identifiable {
        var id = UUID()
        var color: RGBAColor
        var location: Double
    }

    var kind: Kind = .linear
    var stops: [Stop]
    var angle: Double = 90

    var gradient: Gradient {
        Gradient(stops: stops
            .sorted { $0.location < $1.location }
            .map { .init(color: $0.color.color, location: $0.location) })
    }

    static let sunset = GradientSpec(
        kind: .linear,
        stops: [.init(color: RGBAColor(r: 0.98, g: 0.36, b: 0.45), location: 0),
                .init(color: RGBAColor(r: 0.36, g: 0.24, b: 0.62), location: 1)],
        angle: 120)

    static let midnight = GradientSpec(
        kind: .linear,
        stops: [.init(color: RGBAColor(r: 0.05, g: 0.06, b: 0.12), location: 0),
                .init(color: RGBAColor(r: 0.16, g: 0.20, b: 0.42), location: 1)],
        angle: 135)

    static func make(_ colors: [UInt32], angle: Double = 90, kind: Kind = .linear) -> GradientSpec {
        let n = max(1, colors.count - 1)
        return GradientSpec(kind: kind,
                            stops: colors.enumerated().map { .init(color: .hex($0.element), location: Double($0.offset) / Double(n)) },
                            angle: angle)
    }

    static let presets: [(String, GradientSpec)] = [
        ("Silent Night", make([0x0B1430, 0x1B2A55, 0x3B4F86], angle: 90)),
        ("Evergreen", make([0x06140F, 0x0F2E22, 0x1E4A36], angle: 100)),
        ("Cranberry", make([0x2A0509, 0x6E1220, 0xB3323F], angle: 110)),
        ("Gold Leaf", make([0x1A1206, 0x5A4318, 0xC9A253], angle: 120)),
        ("Frost", make([0xDDEBF6, 0x9EC3E2, 0x4F7BA8], angle: 90)),
        ("Aurora", make([0x041018, 0x0F4C4A, 0x3FA37C, 0x9AD3B0], angle: 70)),
        ("Candlelight", make([0x140804, 0x5E2408, 0xE08A3C], angle: 90, kind: .radial)),
        ("Mulled", make([0x1B0610, 0x4A1230, 0x8C3550], angle: 135)),
        ("Sunset", sunset),
        ("Midnight", midnight),
        ("Dusk", make([0x1D1A3A, 0x5B3F7A, 0xE0918A], angle: 90)),
        ("Mono", make([0x0A0A0A, 0x2B2B2B], angle: 90)),
    ]
}

enum BackgroundStyle: Codable, Hashable {
    case solid(RGBAColor)
    case gradient(GradientSpec)
    case photo(imageID: UUID)
}

struct TextSpec: Codable, Hashable {
    var string: String = "Text"
    var fontName: String = ""
    var fontSize: Double = 96
    var weight: Int = 5
    var color: RGBAColor = .white
    var tracking: Double = 0
    var lineSpacing: Double = 0
    var alignment: Int = 1
    var design: Int = 0
    var gradient: GradientSpec? = nil
    var caps: Bool = false

    var fontDesign: Font.Design {
        switch design { case 1: return .rounded; case 2: return .serif; case 3: return .monospaced; default: return .default }
    }

    static let fonts: [String] = [
        "Didot", "Bodoni 72", "Baskerville", "Georgia", "Hoefler Text", "Cochin",
        "Avenir Next", "Futura", "Gill Sans", "Optima", "Helvetica Neue", "Copperplate",
        "American Typewriter", "Snell Roundhand", "Zapfino", "Savoye LET", "Party LET",
        "Noteworthy", "Marker Felt", "Chalkduster", "Bradley Hand",
    ]

    static let weights: [Font.Weight] = [
        .ultraLight, .thin, .light, .regular, .medium,
        .semibold, .bold, .heavy, .black,
    ]
    var fontWeight: Font.Weight { TextSpec.weights[min(max(weight, 0), TextSpec.weights.count - 1)] }
    var textAlignment: TextAlignment {
        switch alignment { case 0: return .leading; case 2: return .trailing; default: return .center }
    }
    var frameAlignment: Alignment {
        switch alignment { case 0: return .leading; case 2: return .trailing; default: return .center }
    }
}

extension TextSpec {
    enum CodingKeys: String, CodingKey {
        case string, fontName, fontSize, weight, color, tracking, lineSpacing, alignment, design, gradient, caps
    }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        string = try c.decodeIfPresent(String.self, forKey: .string) ?? "Text"
        fontName = try c.decodeIfPresent(String.self, forKey: .fontName) ?? ""
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize) ?? 96
        weight = try c.decodeIfPresent(Int.self, forKey: .weight) ?? 5
        color = try c.decodeIfPresent(RGBAColor.self, forKey: .color) ?? .white
        tracking = try c.decodeIfPresent(Double.self, forKey: .tracking) ?? 0
        lineSpacing = try c.decodeIfPresent(Double.self, forKey: .lineSpacing) ?? 0
        alignment = try c.decodeIfPresent(Int.self, forKey: .alignment) ?? 1
        design = try c.decodeIfPresent(Int.self, forKey: .design) ?? 0
        gradient = try c.decodeIfPresent(GradientSpec.self, forKey: .gradient)
        caps = try c.decodeIfPresent(Bool.self, forKey: .caps) ?? false
    }
}

struct ShapeSpec: Codable, Hashable {
    enum Kind: Int, Codable, CaseIterable {
        case rect, rounded, circle, capsule, star, heart, line

        var label: String {
            switch self {
            case .rect: return "Rectangle"
            case .rounded: return "Rounded"
            case .circle: return "Ellipse"
            case .capsule: return "Capsule"
            case .star: return "Star"
            case .heart: return "Heart"
            case .line: return "Line"
            }
        }
        var symbol: String {
            switch self {
            case .rect: return "rectangle.fill"
            case .rounded: return "app.fill"
            case .circle: return "circle.fill"
            case .capsule: return "capsule.fill"
            case .star: return "star.fill"
            case .heart: return "heart.fill"
            case .line: return "line.diagonal"
            }
        }
    }

    var kind: Kind = .rounded
    var width: Double = 520
    var height: Double = 520
    var corner: Double = 80
    var color: RGBAColor = .white
    var gradient: GradientSpec? = nil
    var outline: Double = 0
    var points: Int = 5
}

extension ShapeSpec {
    enum CodingKeys: String, CodingKey { case kind, width, height, corner, color, gradient, outline, points }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        kind = try c.decodeIfPresent(Kind.self, forKey: .kind) ?? .rounded
        width = try c.decodeIfPresent(Double.self, forKey: .width) ?? 520
        height = try c.decodeIfPresent(Double.self, forKey: .height) ?? 520
        corner = try c.decodeIfPresent(Double.self, forKey: .corner) ?? 80
        color = try c.decodeIfPresent(RGBAColor.self, forKey: .color) ?? .white
        gradient = try c.decodeIfPresent(GradientSpec.self, forKey: .gradient)
        outline = try c.decodeIfPresent(Double.self, forKey: .outline) ?? 0
        points = try c.decodeIfPresent(Int.self, forKey: .points) ?? 5
    }
}

struct ShadowSpec: Codable, Hashable {
    var enabled: Bool = false
    var color: RGBAColor = RGBAColor(r: 0, g: 0, b: 0, a: 0.55)
    var radius: Double = 24
    var x: Double = 0
    var y: Double = 12
}

struct Adjust: Codable, Hashable {
    var brightness: Double = 0
    var contrast: Double = 1
    var saturation: Double = 1
    var blur: Double = 0

    var isDefault: Bool { brightness == 0 && contrast == 1 && saturation == 1 && blur == 0 }
}

enum LayerContent: Codable, Hashable {
    case text(TextSpec)
    case photo(imageID: UUID, cornerRadius: Double)
    case sticker(symbol: String, color: RGBAColor)
    case shape(ShapeSpec)
    case media(MediaSpec)
}

enum BlendMode: String, Codable, CaseIterable, Hashable {
    case normal
    case screenBlendMode
    case multiplyBlendMode
    case overlayBlendMode
    case exclusionBlendMode
    case lightenBlendMode
    case darkenBlendMode
    case linearDodgeBlendMode
    case colorDodgeBlendMode

    var label: String {
        switch self {
        case .normal: return String(localized: "Normal")
        case .screenBlendMode: return String(localized: "Screen")
        case .multiplyBlendMode: return String(localized: "Multiply")
        case .overlayBlendMode: return String(localized: "Overlay")
        case .exclusionBlendMode: return String(localized: "Exclusion")
        case .lightenBlendMode: return String(localized: "Lighten")
        case .darkenBlendMode: return String(localized: "Darken")
        case .linearDodgeBlendMode: return String(localized: "Linear Dodge")
        case .colorDodgeBlendMode: return String(localized: "Color Dodge")
        }
    }

    var swiftUI: SwiftUI.BlendMode {
        switch self {
        case .normal: return .normal
        case .screenBlendMode: return .screen
        case .multiplyBlendMode: return .multiply
        case .overlayBlendMode: return .overlay
        case .exclusionBlendMode: return .exclusion
        case .lightenBlendMode: return .lighten
        case .darkenBlendMode: return .darken
        case .linearDodgeBlendMode: return .plusLighter
        case .colorDodgeBlendMode: return .colorDodge
        }
    }
}

enum DepthPlane: Int, Codable, CaseIterable, Hashable {
    case background = 0
    case floating = 1
    case foreground = 2

    var label: String {
        switch self {
        case .background: return String(localized: "Background")
        case .floating: return String(localized: "Middle")
        case .foreground: return String(localized: "In front of clock")
        }
    }
    var systemImage: String {
        switch self {
        case .background: return "square.3.layers.3d.bottom.filled"
        case .floating: return "square.3.layers.3d.middle.filled"
        case .foreground: return "square.3.layers.3d.top.filled"
        }
    }
}

struct SpinSpec: Codable, Hashable {
    var enabled: Bool = false
    var turns: Double = 1
    var duration: Double = 30
    var clockwise: Bool = true
}

enum HomeMove: String, Codable, CaseIterable, Hashable {
    case none
    case exitLeft, exitRight, exitUp, exitDown
    case enterLeft, enterRight, enterUp, enterDown

    var label: String {
        switch self {
        case .none: return String(localized: "Stays in place")
        case .exitLeft: return String(localized: "Exits left")
        case .exitRight: return String(localized: "Exits right")
        case .exitUp: return String(localized: "Exits up")
        case .exitDown: return String(localized: "Exits down")
        case .enterLeft: return String(localized: "Flies in from left")
        case .enterRight: return String(localized: "Flies in from right")
        case .enterUp: return String(localized: "Flies in from top")
        case .enterDown: return String(localized: "Flies in from bottom")
        }
    }

    var isEnter: Bool {
        switch self { case .enterLeft, .enterRight, .enterUp, .enterDown: return true; default: return false }
    }

    var offset: (dx: Double, dy: Double) {
        let a = 1.3
        switch self {
        case .exitLeft, .enterLeft: return (-a, 0)
        case .exitRight, .enterRight: return (a, 0)
        case .exitUp, .enterUp: return (0, -a)
        case .exitDown, .enterDown: return (0, a)
        case .none: return (0, 0)
        }
    }
}

struct StateBehavior: Codable, Hashable {
    var onLock: Bool = true
    var onHome: Bool = true
    var move: HomeMove = .none
    var homeScale: Double = 1
    var homeDX: Double = 0
    var homeDY: Double = 0
    var homeRot: Double = 0

    var isDefault: Bool {
        onLock && onHome && move == .none && homeScale == 1 && homeDX == 0 && homeDY == 0 && homeRot == 0
    }

    func positions(base: CGPoint) -> (lock: CGPoint, home: CGPoint) {
        let o = move.offset
        let custom = CGPoint(x: base.x + homeDX, y: base.y + homeDY)
        if move.isEnter {
            return (CGPoint(x: base.x + o.dx, y: base.y + o.dy), custom)
        } else {
            return (base, CGPoint(x: custom.x + o.dx, y: custom.y + o.dy))
        }
    }

    enum CodingKeys: String, CodingKey { case onLock, onHome, move, homeScale, homeDX, homeDY, homeRot }
    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        onLock = try c.decodeIfPresent(Bool.self, forKey: .onLock) ?? true
        onHome = try c.decodeIfPresent(Bool.self, forKey: .onHome) ?? true
        move = try c.decodeIfPresent(HomeMove.self, forKey: .move) ?? .none
        homeScale = try c.decodeIfPresent(Double.self, forKey: .homeScale) ?? 1
        homeDX = try c.decodeIfPresent(Double.self, forKey: .homeDX) ?? 0
        homeDY = try c.decodeIfPresent(Double.self, forKey: .homeDY) ?? 0
        homeRot = try c.decodeIfPresent(Double.self, forKey: .homeRot) ?? 0
    }
}

struct Layer: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var content: LayerContent
    var position: CGPoint = CGPoint(x: 0.5, y: 0.5)
    var scale: Double = 1
    var rotation: Double = 0
    var opacity: Double = 1
    var isHidden: Bool = false

    var blend: BlendMode = .normal
    var depth: DepthPlane = .background
    var spin: SpinSpec = SpinSpec()
    var states: StateBehavior = StateBehavior()
    var animations: [CustomAnimation] = []
    var shadow: ShadowSpec = ShadowSpec()
    var adjust: Adjust = Adjust()
    var locked: Bool = false
    var flipX: Bool = false
    var motion: Motion = Motion()
    var gyro: Gyro = Gyro()

    var symbolName: String {
        switch content {
        case .text: return "textformat"
        case .photo: return "photo"
        case .sticker: return "star"
        case let .shape(s): return s.kind.symbol
        case .media: return "play.rectangle"
        }
    }

    enum CodingKeys: String, CodingKey {
        case id, name, content, position, scale, rotation, opacity, isHidden
        case blend, depth, spin, states, animations
        case shadow, adjust, locked, flipX, motion, gyro
    }

    init(id: UUID = UUID(), name: String, content: LayerContent,
         position: CGPoint = CGPoint(x: 0.5, y: 0.5), scale: Double = 1,
         rotation: Double = 0, opacity: Double = 1, isHidden: Bool = false,
         blend: BlendMode = .normal, depth: DepthPlane = .background,
         spin: SpinSpec = SpinSpec(), states: StateBehavior = StateBehavior(),
         animations: [CustomAnimation] = []) {
        self.id = id; self.name = name; self.content = content
        self.position = position; self.scale = scale; self.rotation = rotation
        self.opacity = opacity; self.isHidden = isHidden
        self.blend = blend; self.depth = depth; self.spin = spin; self.states = states
        self.animations = animations
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        content = try c.decode(LayerContent.self, forKey: .content)
        position = try c.decodeIfPresent(CGPoint.self, forKey: .position) ?? CGPoint(x: 0.5, y: 0.5)
        scale = try c.decodeIfPresent(Double.self, forKey: .scale) ?? 1
        rotation = try c.decodeIfPresent(Double.self, forKey: .rotation) ?? 0
        opacity = try c.decodeIfPresent(Double.self, forKey: .opacity) ?? 1
        isHidden = try c.decodeIfPresent(Bool.self, forKey: .isHidden) ?? false
        blend = try c.decodeIfPresent(BlendMode.self, forKey: .blend) ?? .normal
        depth = try c.decodeIfPresent(DepthPlane.self, forKey: .depth) ?? .background
        spin = try c.decodeIfPresent(SpinSpec.self, forKey: .spin) ?? SpinSpec()
        states = try c.decodeIfPresent(StateBehavior.self, forKey: .states) ?? StateBehavior()
        animations = try c.decodeIfPresent([CustomAnimation].self, forKey: .animations) ?? []
        shadow = try c.decodeIfPresent(ShadowSpec.self, forKey: .shadow) ?? ShadowSpec()
        adjust = try c.decodeIfPresent(Adjust.self, forKey: .adjust) ?? Adjust()
        locked = try c.decodeIfPresent(Bool.self, forKey: .locked) ?? false
        flipX = try c.decodeIfPresent(Bool.self, forKey: .flipX) ?? false
        motion = try c.decodeIfPresent(Motion.self, forKey: .motion) ?? Motion()
        gyro = try c.decodeIfPresent(Gyro.self, forKey: .gyro) ?? Gyro()
    }
}

enum AnimKeyPath: String, Codable, CaseIterable, Hashable, Identifiable {
    case positionX = "position.x"
    case positionY = "position.y"
    case opacity
    case rotationZ = "transform.rotation.z"
    case scale = "transform.scale"
    case scaleX = "transform.scale.x"
    case scaleY = "transform.scale.y"
    case boundsWidth = "bounds.size.width"
    case boundsHeight = "bounds.size.height"
    case cornerRadius

    var id: String { rawValue }

    var label: String {
        switch self {
        case .positionX: return "X position"
        case .positionY: return "Y position"
        case .opacity: return "Opacity"
        case .rotationZ: return "Rotation Z"
        case .scale: return "Scale"
        case .scaleX: return "Scale X"
        case .scaleY: return "Scale Y"
        case .boundsWidth: return "Width"
        case .boundsHeight: return "Height"
        case .cornerRadius: return "Corner radius"
        }
    }

    var icon: String {
        switch self {
        case .positionX, .positionY: return "arrow.up.and.down.and.arrow.left.and.right"
        case .opacity: return "circle.lefthalf.filled"
        case .rotationZ: return "arrow.triangle.2.circlepath"
        case .scale, .scaleX, .scaleY: return "arrow.up.left.and.arrow.down.right"
        case .boundsWidth, .boundsHeight: return "rectangle.expand.vertical"
        case .cornerRadius: return "squareshape.dashed.squareshape"
        }
    }

    var defaultRange: ClosedRange<Double> {
        switch self {
        case .positionX: return 0...390
        case .positionY: return 0...844
        case .opacity: return 0...1
        case .rotationZ: return -(.pi * 4)...(.pi * 4)
        case .scale, .scaleX, .scaleY: return 0...4
        case .boundsWidth: return 0...780
        case .boundsHeight: return 0...1600
        case .cornerRadius: return 0...200
        }
    }

    var defaultStart: Double {
        switch self {
        case .positionX: return 195
        case .positionY: return 422
        case .opacity: return 0
        case .rotationZ: return 0
        case .scale, .scaleX, .scaleY: return 1
        case .boundsWidth: return 200
        case .boundsHeight: return 200
        case .cornerRadius: return 0
        }
    }

    var defaultEnd: Double {
        switch self {
        case .positionX: return 195
        case .positionY: return 422
        case .opacity: return 1
        case .rotationZ: return .pi * 2
        case .scale, .scaleX, .scaleY: return 1.2
        case .boundsWidth: return 300
        case .boundsHeight: return 300
        case .cornerRadius: return 40
        }
    }
}

enum AnimTimingFunction: String, Codable, CaseIterable, Hashable, Identifiable {
    case linear, easeIn, easeOut, easeInOut
    var id: String { rawValue }
    var label: String {
        switch self {
        case .linear: return "Linear"
        case .easeIn: return "Ease In"
        case .easeOut: return "Ease Out"
        case .easeInOut: return "Ease In-Out"
        }
    }
    var camlName: String {
        switch self {
        case .linear: return "linear"
        case .easeIn: return "easeIn"
        case .easeOut: return "easeOut"
        case .easeInOut: return "easeInEaseOut"
        }
    }
}

struct AnimKeyframe: Identifiable, Codable, Hashable {
    var id = UUID()
    var time: Double
    var value: Double
}

struct CustomAnimation: Identifiable, Codable, Hashable {
    var id = UUID()
    var keyPath: AnimKeyPath
    var keyframes: [AnimKeyframe]
    var duration: Double = 2.0
    var repeatForever: Bool = true
    var autoreverses: Bool = false
    var timing: AnimTimingFunction = .linear
    var timeOffset: Double = 0

    static func starter(for keyPath: AnimKeyPath) -> CustomAnimation {
        CustomAnimation(
            keyPath: keyPath,
            keyframes: [
                AnimKeyframe(time: 0, value: keyPath.defaultStart),
                AnimKeyframe(time: 1, value: keyPath.defaultEnd),
            ],
            duration: 2.0,
            repeatForever: true,
            autoreverses: true
        )
    }
}

enum ParticleKind: String, Codable, CaseIterable, Hashable {
    case none, snow, flakes, glitter, rain, sakura, embers, stars, confetti, bubbles

    var label: String {
        switch self {
        case .none: return String(localized: "None")
        case .snow: return String(localized: "Snow")
        case .flakes: return String(localized: "Snowflakes")
        case .glitter: return String(localized: "Gold dust")
        case .rain: return String(localized: "Rain")
        case .sakura: return String(localized: "Petals")
        case .embers: return String(localized: "Embers")
        case .stars: return String(localized: "Stars")
        case .confetti: return String(localized: "Confetti")
        case .bubbles: return String(localized: "Bubbles")
        }
    }
    var symbol: String {
        switch self {
        case .none: return "nosign"
        case .snow: return "cloud.snow"
        case .flakes: return "snowflake"
        case .glitter: return "sparkle"
        case .rain: return "cloud.rain"
        case .sakura: return "leaf"
        case .embers: return "flame"
        case .stars: return "sparkles"
        case .confetti: return "party.popper"
        case .bubbles: return "circle.circle"
        }
    }
}

struct ParticleEffect: Codable, Hashable {
    var kind: ParticleKind = .none
    var intensity: Double = 0.5
    var speed: Double = 0.5
    var angle: Double = 0
    var fluffy: Double = 0.6

    enum CodingKeys: String, CodingKey { case kind, intensity, speed, angle, fluffy }
    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decodeIfPresent(ParticleKind.self, forKey: .kind) ?? .none
        intensity = try c.decodeIfPresent(Double.self, forKey: .intensity) ?? 0.5
        speed = try c.decodeIfPresent(Double.self, forKey: .speed) ?? 0.5
        angle = try c.decodeIfPresent(Double.self, forKey: .angle) ?? 0
        fluffy = try c.decodeIfPresent(Double.self, forKey: .fluffy) ?? 0.6
    }
}

enum RevealAnim: String, Codable, CaseIterable, Hashable {
    case none, fadeIn, slideUp, slideDown, zoomIn, spinIn

    var label: String {
        switch self {
        case .none: return String(localized: "None")
        case .fadeIn: return String(localized: "Fade in")
        case .slideUp: return String(localized: "Bottom to top")
        case .slideDown: return String(localized: "Top to bottom")
        case .zoomIn: return String(localized: "Zoom in")
        case .spinIn: return String(localized: "With spin")
        }
    }
}

enum RevealTarget: String, Codable, CaseIterable, Hashable {
    case foreground, all
    var label: String { self == .foreground ? String(localized: "Subject (in front of clock)") : String(localized: "All layers") }
}

struct RevealConfig: Codable, Hashable {
    var anim: RevealAnim = .none
    var target: RevealTarget = .foreground
    var duration: Double = 0.8
}

struct DevicePreset: Codable, Hashable, Identifiable {
    var id: String { name }
    var name: String
    var pixelWidth: Int
    var pixelHeight: Int

    var aspect: CGFloat { CGFloat(pixelWidth) / CGFloat(pixelHeight) }
    var pixelSize: CGSize { CGSize(width: pixelWidth, height: pixelHeight) }

    static let all: [DevicePreset] = [
        .init(name: "iPhone 17 Pro Max", pixelWidth: 1320, pixelHeight: 2868),
        .init(name: "iPhone 17 / 17 Pro", pixelWidth: 1206, pixelHeight: 2622),
        .init(name: "iPhone Air", pixelWidth: 1260, pixelHeight: 2736),
        .init(name: "iPhone 15/16 Pro Max", pixelWidth: 1290, pixelHeight: 2796),
        .init(name: "iPhone 15/16 Pro", pixelWidth: 1179, pixelHeight: 2556),
        .init(name: "iPhone 14/13 / mini", pixelWidth: 1170, pixelHeight: 2532),
        .init(name: "iPhone SE", pixelWidth: 750, pixelHeight: 1334),
    ]
    static let `default` = all[1]
}

enum ClockFont: String, Codable, CaseIterable, Hashable {
    case system = "PRTimeFontIdentifierSystem"
    case soft   = "PRTimeFontIdentifierSoft"
    case serif  = "PRTimeFontIdentifierSerif"
    case rounded = "PRTimeFontIdentifierRounded"
    case chubby = "PRTimeFontIdentifierChubby"
    case mono   = "PRTimeFontIdentifierMono"

    var label: String {
        switch self {
        case .system: return String(localized: "System")
        case .soft: return String(localized: "Soft")
        case .serif: return String(localized: "Serif")
        case .rounded: return String(localized: "Rounded")
        case .chubby: return String(localized: "Bold")
        case .mono: return String(localized: "Monospaced")
        }
    }
}

enum ClockNumbering: String, Codable, CaseIterable, Hashable {
    case arabic = ""
    case arabicIndic = "arab"
    case devanagari = "deva"
    case roman = "roman"

    var label: String {
        switch self {
        case .arabic: return String(localized: "Regular (1234)")
        case .arabicIndic: return String(localized: "Arabic-Indic")
        case .devanagari: return String(localized: "Devanagari")
        case .roman: return String(localized: "Roman")
        }
    }
}

struct ClockStyle: Codable, Hashable {
    var font: ClockFont = .soft
    var numbering: ClockNumbering = .arabic
    var tintColor: RGBAColor? = nil
    var weight: Double = 0.5
}

enum PosterRole: String, Codable, CaseIterable, Hashable {
    case lockScreen = "PRPosterRoleLockScreen"
    case home = "PRPosterRoleHomeScreen"

    var label: String { self == .lockScreen ? String(localized: "Lock Screen") : String(localized: "Home Screen") }
}

struct WallpaperProject: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String = "Untitled"
    var background: BackgroundStyle = .gradient(.sunset)
    var layers: [Layer] = []
    var device: DevicePreset = .default
    var clock: ClockStyle = ClockStyle()
    var role: PosterRole = .lockScreen
    var particles: ParticleEffect = ParticleEffect()
    var reveal: RevealConfig = RevealConfig()
    var bgAdjust: Adjust = Adjust()
    var vignette: Double = 0
    var grain: Double = 0
    var homeBackground: BackgroundStyle? = nil
    var bgParallax: Double = 0
    var createdAt = Date()
    var modifiedAt = Date()

    enum CodingKeys: String, CodingKey {
        case id, name, background, layers, device, clock, role, particles, reveal, createdAt, modifiedAt
        case bgAdjust, vignette, grain, homeBackground, bgParallax
    }

    init(id: UUID = UUID(), name: String = "Untitled",
         background: BackgroundStyle = .gradient(.sunset), layers: [Layer] = [],
         device: DevicePreset = .default, clock: ClockStyle = ClockStyle(),
         role: PosterRole = .lockScreen, particles: ParticleEffect = ParticleEffect(),
         reveal: RevealConfig = RevealConfig(),
         createdAt: Date = Date(), modifiedAt: Date = Date()) {
        self.id = id; self.name = name; self.background = background
        self.layers = layers; self.device = device; self.clock = clock
        self.role = role; self.particles = particles; self.reveal = reveal
        self.createdAt = createdAt; self.modifiedAt = modifiedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Untitled"
        background = try c.decodeIfPresent(BackgroundStyle.self, forKey: .background) ?? .gradient(.sunset)
        layers = try c.decodeIfPresent([Layer].self, forKey: .layers) ?? []
        device = try c.decodeIfPresent(DevicePreset.self, forKey: .device) ?? .default
        clock = try c.decodeIfPresent(ClockStyle.self, forKey: .clock) ?? ClockStyle()
        role = try c.decodeIfPresent(PosterRole.self, forKey: .role) ?? .lockScreen
        particles = try c.decodeIfPresent(ParticleEffect.self, forKey: .particles) ?? ParticleEffect()
        reveal = try c.decodeIfPresent(RevealConfig.self, forKey: .reveal) ?? RevealConfig()
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        modifiedAt = try c.decodeIfPresent(Date.self, forKey: .modifiedAt) ?? Date()
        bgAdjust = try c.decodeIfPresent(Adjust.self, forKey: .bgAdjust) ?? Adjust()
        vignette = try c.decodeIfPresent(Double.self, forKey: .vignette) ?? 0
        grain = try c.decodeIfPresent(Double.self, forKey: .grain) ?? 0
        homeBackground = try c.decodeIfPresent(BackgroundStyle.self, forKey: .homeBackground)
        bgParallax = try c.decodeIfPresent(Double.self, forKey: .bgParallax) ?? 0
    }

    var imageIDs: Set<UUID> {
        var ids: Set<UUID> = []
        for layer in layers {
            switch layer.content {
            case let .photo(id, _): ids.insert(id)
            case let .media(m): ids.formUnion(m.frames)
            default: break
            }
        }
        if case let .photo(id) = background { ids.insert(id) }
        if case let .photo(id)? = homeBackground { ids.insert(id) }
        return ids
    }

    static func starter() -> WallpaperProject {
        var p = WallpaperProject(name: String(localized: "New wallpaper"), background: .gradient(.sunset))
        var title = Layer(name: String(localized: "Title"), content: .text(TextSpec(string: "Merry Christmas", fontSize: 110, weight: 6, design: 2)))
        title.position = CGPoint(x: 0.5, y: 0.42)
        p.layers = [title]
        return p
    }
}
