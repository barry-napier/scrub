import AppKit
import ScrubCore
import SwiftUI

/// Scrub's look: deep purple glass, one warm peach-to-pink accent, quiet
/// panels with hairline edges, and small spaced capitals for labels.
///
/// Scrub is dark only. Every colour below is chosen for the purple
/// background and checked for contrast (the numbers are WCAG ratios against
/// the window, #1C1233):
/// - Accent pink 6.0, accent peach 9.2. Text on the accent is near-black
///   (6.0 and up); white on it would be 2.9, too faint.
/// - Muted chart marks #7E6EA6: 3.9 on the window, 3.5 on a panel (3:1 floor).
/// - Secondary text 8.4, tertiary text 5.0.
enum Theme {
    // Window
    static let backgroundTop = Color(hex: 0x2A1A4D)
    static let backgroundBottom = Color(hex: 0x140C29)
    static let surface = Color(hex: 0x1C1233)

    // Panels
    static let panel = Color.white.opacity(0.045)
    static let panelRaised = Color.white.opacity(0.07)
    static let edge = Color.white.opacity(0.09)
    static let edgeStrong = Color.white.opacity(0.16)

    // Text
    static let text = Color(hex: 0xF5F2FA)
    static let textSecondary = Color(hex: 0xB8AECB)
    static let textTertiary = Color(hex: 0x8D82A6)
    /// Text that sits on the accent.
    static let onAccent = Color(hex: 0x2A1020)

    // Accent: the one warm colour in the app.
    static let peach = Color(hex: 0xFFA65C)
    static let pink = Color(hex: 0xFF5C8A)
    /// Accent-coloured text and symbols on the dark window.
    static let accentInk = Color(hex: 0xFF8FB0)
    static var accent: LinearGradient {
        LinearGradient(colors: [peach, pink], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    /// Vertical version, for bars and gauges.
    static var accentRising: LinearGradient {
        LinearGradient(colors: [pink, peach], startPoint: .bottom, endPoint: .top)
    }

    // Charts
    /// The de-emphasised mark: "the rest" when one thing is highlighted.
    static let muted = Color(hex: 0x7E6EA6)
    /// The unfilled part of a meter: a quiet step of the accent ramp.
    static let track = Color(hex: 0xFF5C8A).opacity(0.13)

    // States (always shown with a symbol and words, never colour alone)
    static let success = Color(hex: 0x4ADE9B)
    static let warning = Color(hex: 0xFBBF24)
    static let danger = Color(hex: 0xF87171)
    static var dangerFill: LinearGradient {
        LinearGradient(colors: [Color(hex: 0xEF4444), Color(hex: 0xB91C1C)], startPoint: .top, endPoint: .bottom)
    }

    static let radius: CGFloat = 16
}

// MARK: - Background

/// The window: the desktop shows faintly through, under a deep purple wash
/// with two soft glows, so the panels have something to sit on.
struct ThemeBackground: View {
    var body: some View {
        ZStack {
            VisualEffectBlur()
            LinearGradient(colors: [Theme.backgroundTop, Theme.backgroundBottom], startPoint: .top, endPoint: .bottom)
                .opacity(0.88)
            GeometryReader { proxy in
                let size = proxy.size
                Circle()
                    .fill(Color(hex: 0x7C3AED).opacity(0.35))
                    .frame(width: size.width * 0.7)
                    .blur(radius: 120)
                    .offset(x: size.width * 0.45, y: -size.height * 0.35)
                Circle()
                    .fill(Theme.pink.opacity(0.16))
                    .frame(width: size.width * 0.5)
                    .blur(radius: 140)
                    .offset(x: -size.width * 0.1, y: size.height * 0.6)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// Blurs whatever is behind the window.
struct VisualEffectBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

// MARK: - Pieces

/// A quiet glass panel with a hairline edge.
struct Panel<Content: View>: View {
    var padding: CGFloat = 18
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.edge))
    }
}

/// Small spaced capitals, for labels above things ("OVERALL", "META DATA").
struct Eyebrow: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10.5, weight: .semibold))
            .tracking(1.3)
            .foregroundStyle(Theme.textTertiary)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A rounded chip, outlined, or filled with the accent when chosen.
struct Chip: View {
    let title: String
    var detail: String?
    var symbol: String?
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol {
                    Image(systemName: symbol).font(.caption.weight(.semibold))
                        .foregroundStyle(isOn ? Theme.onAccent.opacity(0.7) : Theme.textTertiary)
                }
                Text(title).fontWeight(.medium)
                if let detail {
                    Text("·").foregroundStyle(isOn ? Theme.onAccent.opacity(0.5) : Theme.textTertiary)
                    Text(detail).foregroundStyle(isOn ? Theme.onAccent.opacity(0.75) : Theme.textSecondary)
                }
            }
            .font(.callout)
            .padding(.horizontal, 13)
            .padding(.vertical, 6)
            .foregroundStyle(isOn ? Theme.onAccent : Theme.text)
            .background {
                if isOn {
                    Capsule().fill(Theme.accent)
                        .shadow(color: Theme.pink.opacity(0.35), radius: 10, y: 2)
                } else {
                    Capsule().fill(Theme.panel)
                }
            }
            .overlay(Capsule().strokeBorder(isOn ? .clear : Theme.edgeStrong))
            .contentShape(Capsule())
        }
        .buttonStyle(CardPressStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// A short coloured state label, with its own symbol so colour is never alone.
struct Pill: View {
    let text: String
    var symbol: String?
    var color: Color = Theme.accentInk

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol) }
            Text(text)
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .foregroundStyle(color)
        .background(color.opacity(0.12), in: Capsule())
        .overlay(Capsule().strokeBorder(color.opacity(0.3)))
    }
}

/// A square outlined icon, like the row icons in the design.
struct IconSquare: View {
    let symbol: String
    var size: CGFloat = 34
    var lit = false

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(lit ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.panelRaised))
            .overlay(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).strokeBorder(lit ? .clear : Theme.edge))
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.44, weight: .medium))
                    .foregroundStyle(lit ? Theme.onAccent : Theme.textSecondary)
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Thin diagonal stripes. Off by default; used for chart marks when
/// "Differentiate without colour" is on, so marks differ by more than colour.
nonisolated struct Hatch: Shape {
    var spacing: CGFloat = 6

    func path(in rect: CGRect) -> Path {
        var path = Path()
        var x = -rect.height
        while x < rect.width {
            path.move(to: CGPoint(x: x, y: rect.maxY))
            path.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            x += spacing
        }
        return path
    }
}

extension ItemKind {
    var symbol: String {
        switch self {
        case .caches: "shippingbox"
        case .logs: "doc.plaintext"
        case .xcodeDerivedData: "hammer"
        case .iosBackups: "iphone"
        case .bin: "trash"
        case .incompleteDownloads: "arrow.down.circle"
        case .largeFile: "doc"
        case .app: "app"
        case .appLeftover: "folder"
        case .appLeftoverByName: "questionmark.folder"
        }
    }
}

extension View {
    /// A table or list on the glass: no white backing, inside a panel.
    func onGlass() -> some View {
        self
            .scrollContentBackground(.hidden)
            .plainRows()
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.edge))
    }
}

extension View {
    /// Tables without alternating stripes, which read as solid black on the glass (macOS 14 and later).
    @ViewBuilder
    func plainRows() -> some View {
        if #available(macOS 14.0, *) {
            alternatingRowBackgrounds(.disabled)
        } else {
            self
        }
    }
}

// MARK: - Colour from numbers

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity)
    }
}
