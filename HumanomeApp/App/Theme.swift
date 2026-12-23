import SwiftUI
import UIKit

extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

/// The app's colours, from the site's own: one crimson for what can be pressed, neutral ink for everything read.
enum Theme {
    static let brand = Color(light: 0xD42A40, dark: 0xFF6171)
    /// Behind white text, the same in light and dark.
    static let brandFill = Color(light: 0xD42A40, dark: 0xD42A40)
    static let right = Color(light: 0x16835A, dark: 0x37C98B)
    static let wrong = Color(light: 0xC22A3D, dark: 0xFF6171)
    static let target = Color(light: 0x0B7F98, dark: 0x3FD0EE)
    static let stage = Color(light: 0xECEFF4, dark: 0x12161D)
    static let page = Color(light: 0xF5F6F8, dark: 0x12161D)
    static let card = Color(light: 0xFFFFFF, dark: 0x1C222C)
    static let line = Color(light: 0xDDE1E8, dark: 0x2D3542)
    static let quiet = Color(light: 0x5A6474, dark: 0xA5AFBF)
    static let radius: CGFloat = 20
}

/// The one filled button a screen has.
struct PrimaryButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, 16)
            .background(Theme.brandFill, in: .rect(cornerRadius: 15))
            .opacity(!enabled ? 0.4 : configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct QuietButton: ButtonStyle {
    var wide = true
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(wide ? .headline : .subheadline.weight(.medium))
            .foregroundStyle(Color.primary)
            .frame(maxWidth: wide ? .infinity : nil, minHeight: wide ? 50 : 40)
            .padding(.horizontal, wide ? 16 : 14)
            .background(Color.primary.opacity(configuration.isPressed ? 0.14 : 0.07), in: .rect(cornerRadius: wide ? 15 : 12))
            .opacity(enabled ? 1 : 0.4)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// A round control that floats over the body.
struct FloatingButton: View {
    let title: String
    let icon: String
    var on = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(on ? Theme.brand : .primary)
                .frame(width: 46, height: 46)
                .floating(in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

extension View {
    /// The surface of everything that floats over the body.
    func floating(in shape: some Shape) -> some View {
        background(.regularMaterial, in: shape)
            .overlay { shape.stroke(Color.primary.opacity(0.07), lineWidth: 1) }
            .shadow(color: .black.opacity(0.10), radius: 14, y: 5)
    }

    func card(padding: CGFloat = 16) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: .rect(cornerRadius: Theme.radius))
    }
}

/// The small Pro mark beside what Pro opens.
struct ProMark: View {
    var body: some View {
        Text("Pro")
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.brand)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Theme.brand.opacity(0.12), in: .capsule)
    }
}

/// A share of a whole as a ring.
struct Ring: View {
    let value: Double
    var width: CGFloat = 4
    var tint: Color = Theme.brand
    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.10), lineWidth: width)
            if value > 0 {
                Circle().trim(from: 0, to: min(1, value))
                    .stroke(tint, style: StrokeStyle(lineWidth: width, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Lays children out in rows, wrapping where the width ends.
struct Wrap: Layout {
    var gap: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let r = place(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? r.width, height: r.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let r = place(subviews, width: bounds.width)
        for (i, p) in r.points.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: ProposedViewSize(width: min(bounds.width, r.sizes[i].width), height: nil))
        }
    }

    private func place(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], sizes: [CGSize], width: CGFloat, height: CGFloat) {
        var points: [CGPoint] = [], sizes: [CGSize] = []
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, wide: CGFloat = 0
        for v in subviews {
            var s = v.sizeThatFits(.unspecified)
            if s.width > width { s = v.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if x > 0, x + s.width > width { x = 0; y += row + gap; row = 0 }
            points.append(CGPoint(x: x, y: y))
            sizes.append(s)
            x += s.width + gap
            row = max(row, s.height)
            wide = max(wide, x - gap)
        }
        return (points, sizes, wide, y + row)
    }
}
