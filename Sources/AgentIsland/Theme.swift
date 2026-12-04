import AppKit
import SwiftUI

enum Theme {
    static let green = Color(red: 0.38, green: 0.86, blue: 0.58)
    static let greenDeep = Color(red: 0.16, green: 0.55, blue: 0.34)
    static let amber = Color(red: 1.0, green: 0.74, blue: 0.32)
    static let red = Color(red: 1.0, green: 0.45, blue: 0.42)
    static let secondary = Color.white.opacity(0.64)
    static let tertiary = Color.white.opacity(0.42)
    static let stroke = Color.white.opacity(0.12)
    static let card = Color.white.opacity(0.06)
    static let ink = Color(red: 0.02, green: 0.02, blue: 0.02)
    static let islandCornerCompact: CGFloat = 26
    static let islandCornerExpanded: CGFloat = 32
    static let cardCorner: CGFloat = 16
}

struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.isEmphasized = false
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

struct PulseDot: View {
    var active: Bool
    @State private var pulse = false

    var body: some View {
        ZStack {
            if active {
                Circle()
                    .stroke(Theme.green.opacity(0.85), lineWidth: 1.5)
                    .frame(width: 8, height: 8)
                    .scaleEffect(pulse ? 2.15 : 1)
                    .opacity(pulse ? 0 : 0.75)
            }
            Circle()
                .fill(active ? Theme.green : Color.white.opacity(0.32))
                .frame(width: 8, height: 8)
        }
        .frame(width: 16, height: 16)
        .accessibilityHidden(true)
        .onAppear {
            guard active else { return }
            withAnimation(.easeOut(duration: 1.45).repeatForever(autoreverses: false)) {
                pulse = true
            }
        }
    }
}

struct MetricTile: View {
    var value: Int
    var label: String
    var emphasize: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(value)")
                .font(.system(size: 22, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(emphasize ? Theme.amber : Color.white)
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous)
                .fill(Theme.card)
        )
    }
}

struct EmptyState: View {
    var title: String
    var message: String

    var body: some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.headline)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, 8)
    }
}

struct IslandCard<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous)
                    .fill(Theme.card)
            )
    }
}
