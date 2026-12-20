import UIKit

enum Haptics {
    private static var on: Bool {
        UserDefaults.standard.object(forKey: "haptics") as? Bool ?? true
    }

    static func tap() {
        guard on else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func soft() {
        guard on else { return }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.7)
    }

    static func thud() {
        guard on else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    static func pick() {
        guard on else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func ok() {
        guard on else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warn() {
        guard on else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    static func fail() {
        guard on else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}
