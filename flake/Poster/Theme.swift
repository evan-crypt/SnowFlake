import SwiftUI

enum Palette: String, CaseIterable, Identifiable {
    case evergreen, midnight, frost

    var id: String { rawValue }

    static var current: Palette {
        Palette(rawValue: UserDefaults.standard.string(forKey: "palette") ?? "") ?? .evergreen
    }

    var label: String {
        switch self {
        case .evergreen: return "Evergreen"
        case .midnight: return "Midnight"
        case .frost: return "Frost"
        }
    }

    var top: Color {
        switch self {
        case .evergreen: return Color(hex: 0x0E211B)
        case .midnight: return Color(hex: 0x0D1528)
        case .frost: return Color(hex: 0x142230)
        }
    }

    var bottom: Color {
        switch self {
        case .evergreen: return Color(hex: 0x060E0B)
        case .midnight: return Color(hex: 0x05080F)
        case .frost: return Color(hex: 0x080F16)
        }
    }

    var surface: Color {
        switch self {
        case .evergreen: return Color(hex: 0x16291F)
        case .midnight: return Color(hex: 0x141D33)
        case .frost: return Color(hex: 0x1A2A38)
        }
    }

    var surfaceHigh: Color {
        switch self {
        case .evergreen: return Color(hex: 0x1F382B)
        case .midnight: return Color(hex: 0x1D2843)
        case .frost: return Color(hex: 0x243749)
        }
    }

    var accent: Color {
        switch self {
        case .evergreen: return Color(hex: 0xC9444F)
        case .midnight: return Color(hex: 0xD6B26A)
        case .frost: return Color(hex: 0x8DB9E2)
        }
    }

    var accent2: Color {
        switch self {
        case .evergreen: return Color(hex: 0xD9B46A)
        case .midnight: return Color(hex: 0xEDD9A6)
        case .frost: return Color(hex: 0xC9E0F2)
        }
    }

    var glow: Color {
        switch self {
        case .evergreen: return Color(hex: 0xD9B46A)
        case .midnight: return Color(hex: 0x6E8CD0)
        case .frost: return Color(hex: 0x9CC7EA)
        }
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

enum Theme {
    static var p: Palette { .current }

    static var bg: Color { p.bottom }
    static var surface: Color { p.surface }
    static var surfaceHigh: Color { p.surfaceHigh }
    static let stroke = Color.white.opacity(0.08)
    static let textPrimary = Color(.sRGB, red: 0.96, green: 0.96, blue: 0.95)
    static let textSecondary = Color.white.opacity(0.56)

    static var accent: Color { p.accent }
    static var accent2: Color { p.accent2 }
    static var accentSoft: Color { p.accent.opacity(0.16) }

    static var accentGradient: LinearGradient {
        LinearGradient(colors: [p.accent, p.accent.opacity(0.78)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static var backdrop: LinearGradient {
        LinearGradient(colors: [p.top, p.bottom], startPoint: .top, endPoint: .bottom)
    }

    static let glassStroke = LinearGradient(
        colors: [Color.white.opacity(0.2), Color.white.opacity(0.05)],
        startPoint: .top, endPoint: .bottom)

    static let corner: CGFloat = 20
    static let cornerSmall: CGFloat = 14

    static let s1: CGFloat = 4
    static let s2: CGFloat = 8
    static let s3: CGFloat = 16
    static let s4: CGFloat = 24
    static let s5: CGFloat = 32

    static func display(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }
}

extension View {

    func panelCard() -> some View {
        self
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                .strokeBorder(Theme.stroke, lineWidth: 1))
    }

    func rowStyle() -> some View {
        listRowBackground(Theme.surface.opacity(0.82))
    }
}

struct ToolButton: View {
    let systemName: String
    var label: String? = nil
    var tint: Color = Theme.textPrimary
    var isDisabled: Bool = false
    var isOn: Bool = false
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            VStack(spacing: 4) {
                Image(systemName: systemName).font(.system(size: 17, weight: .semibold))
                if let label { Text(label).font(.system(size: 10, weight: .medium)) }
            }
            .foregroundStyle(isDisabled ? Theme.textSecondary.opacity(0.4) : (isOn ? Theme.accent : tint))
            .frame(minWidth: 40, minHeight: 40)
            .contentShape(Rectangle())
        }
        .disabled(isDisabled)
    }
}
