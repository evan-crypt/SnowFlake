import SwiftUI

struct HomeOverlay: View {
    let size: CGSize

    private let apps = ["phone.fill", "message.fill", "safari.fill", "music.note",
                        "camera.fill", "photo.fill", "calendar", "map.fill",
                        "envelope.fill", "cloud.sun.fill", "clock.fill", "note.text",
                        "gearshape.fill", "app.gift.fill", "heart.fill", "book.fill",
                        "gamecontroller.fill", "wallet.pass.fill", "tv.fill", "headphones"]
    private let dock = ["phone.fill", "safari.fill", "message.fill", "music.note"]

    var body: some View {
        let w = size.width
        let icon = w * 0.155
        let gapX = (w - icon * 4) / 5
        let rowH = icon * 1.42
        VStack(spacing: 0) {
            Spacer().frame(height: size.height * 0.085)
            VStack(spacing: rowH - icon) {
                ForEach(0..<5, id: \.self) { r in
                    HStack(spacing: gapX) {
                        ForEach(0..<4, id: \.self) { c in
                            tile(apps[(r * 4 + c) % apps.count], icon, label: true)
                        }
                    }
                }
            }
            Spacer()
            HStack(spacing: w * 0.012) {
                Image(systemName: "magnifyingglass").font(.system(size: w * 0.028, weight: .semibold))
                Capsule().frame(width: w * 0.09, height: w * 0.012).opacity(0.8)
            }
            .foregroundStyle(.white.opacity(0.9))
            .padding(.horizontal, w * 0.035)
            .padding(.vertical, w * 0.017)
            .background(.white.opacity(0.16), in: Capsule())
            .padding(.bottom, w * 0.035)
            HStack(spacing: gapX) {
                ForEach(dock, id: \.self) { tile($0, icon, label: false) }
            }
            .padding(.horizontal, gapX * 0.55)
            .padding(.vertical, w * 0.04)
            .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: w * 0.1, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: w * 0.1, style: .continuous)
                .strokeBorder(.white.opacity(0.18), lineWidth: 0.6))
            .padding(.horizontal, w * 0.025)
            .padding(.bottom, w * 0.025)
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
    }

    private func tile(_ symbol: String, _ s: CGFloat, label: Bool) -> some View {
        VStack(spacing: s * 0.14) {
            RoundedRectangle(cornerRadius: s * 0.27, style: .continuous)
                .fill(.white.opacity(0.2))
                .overlay(RoundedRectangle(cornerRadius: s * 0.27, style: .continuous)
                    .strokeBorder(.white.opacity(0.28), lineWidth: 0.6))
                .overlay(Image(systemName: symbol)
                    .font(.system(size: s * 0.42, weight: .medium))
                    .foregroundStyle(.white.opacity(0.92)))
                .frame(width: s, height: s)
                .shadow(color: .black.opacity(0.12), radius: s * 0.08, y: s * 0.03)
            if label {
                Capsule().fill(.white.opacity(0.7)).frame(width: s * 0.62, height: max(1.5, s * 0.07))
            }
        }
    }
}
