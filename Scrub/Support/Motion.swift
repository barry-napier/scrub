import SwiftUI

/// Scrub's motion tokens. Every animation in the app uses one of these, so
/// the app moves as one thing.
///
/// The rules behind them:
/// - Only animate with a purpose: feedback, showing where something went,
///   or bridging a change that would otherwise jump.
/// - Never animate keyboard actions or things seen many times a minute
///   (sidebar, ticks, menus). They change instantly.
/// - Entrances use a strong ease-out; anything that can be interrupted uses
///   a critically damped spring, which carries on from where it is.
/// - Reduce Motion keeps the fades and drops the movement.
enum Motion {
    /// Strong ease-out, cubic-bezier(0.23, 1, 0.32, 1): starts fast, so it feels instant.
    static func easeOut(_ duration: Double) -> Animation {
        .timingCurve(0.23, 1, 0.32, 1, duration: duration)
    }

    /// The default spring: no overshoot, settles in about a third of a second.
    static let spring = Animation.spring(response: 0.35, dampingFraction: 1)

    /// Press feedback: in fast, out a touch slower.
    static let pressIn = easeOut(0.1)
    static let pressOut = easeOut(0.2)

    /// Entrances of occasional content (results, panels).
    static let enter = easeOut(0.25)
    /// Exits are faster than entrances: the person has already decided.
    static let exit = easeOut(0.15)

    /// Toasts: a little slower, so they feel calm.
    static let toast = Animation.spring(response: 0.42, dampingFraction: 1)

    /// The one bounce in the app, for the rare "space freed" moment.
    static let celebrate = Animation.spring(response: 0.45, dampingFraction: 0.62)
}

extension AnyTransition {
    /// Fades in while rising a few points. Fade only with Reduce Motion.
    static func rise(_ distance: CGFloat = 8, delay: Double = 0, reduce: Bool) -> AnyTransition {
        let insertion: AnyTransition = reduce ? .opacity : .opacity.combined(with: .offset(y: distance))
        return .asymmetric(
            insertion: insertion.animation(reduce ? Motion.enter : Motion.enter.delay(delay)),
            removal: .opacity.animation(Motion.exit))
    }

    /// For a surface arriving: scale, fade and blur together, so it reads
    /// as a material arriving rather than a plain fade.
    static func materialize(reduce: Bool) -> AnyTransition {
        reduce ? .opacity : .modifier(active: Materialize(progress: 0), identity: Materialize(progress: 1))
    }
}

private struct Materialize: ViewModifier {
    let progress: Double

    func body(content: Content) -> some View {
        content
            .opacity(progress)
            .scaleEffect(0.96 + 0.04 * progress)
            .blur(radius: (1 - progress) * 6)
    }
}

extension View {
    /// Numbers roll to their new value instead of jumping (macOS 14 and later).
    @ViewBuilder
    func rollingNumbers() -> some View {
        if #available(macOS 14.0, *) {
            contentTransition(.numericText())
        } else {
            self
        }
    }
}

// MARK: - Buttons

/// Scrub's own button: it gives way slightly the moment it is pressed, so
/// the app feels like it is listening.
struct PressableButtonStyle: ButtonStyle {
    var prominent = true
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.controlSize) private var controlSize

    func makeBody(configuration: Configuration) -> some View {
        let large = controlSize == .large
        configuration.label
            .font(.system(size: large ? 14 : 13, weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, large ? 20 : 15)
            .padding(.vertical, large ? 9 : 6)
            .foregroundStyle(prominent ? Theme.onAccent : Theme.text)
            .background {
                if prominent {
                    Capsule().fill(Theme.accent)
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.25), lineWidth: 0.5))
                        .shadow(color: Theme.pink.opacity(isEnabled ? 0.35 : 0), radius: 12, y: 3)
                } else {
                    Capsule().fill(Theme.panelRaised)
                        .overlay(Capsule().strokeBorder(Theme.edgeStrong))
                }
            }
            .contentShape(Capsule())
            .opacity(isEnabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(configuration.isPressed ? Motion.pressIn : Motion.pressOut, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressableButtonStyle {
    static var pressable: PressableButtonStyle { PressableButtonStyle() }
    static var pressableQuiet: PressableButtonStyle { PressableButtonStyle(prominent: false) }
}

/// For actions that cannot be undone: hold the button down until it fills.
/// Letting go early snaps it back. Slow while the person decides, fast when
/// they let go. VoiceOver users activate it directly.
struct HoldToConfirmButton: View {
    let title: String
    var duration: Double = 1.2
    let action: () -> Void

    @State private var progress: CGFloat = 0
    @State private var holding = false
    @State private var pending: Task<Void, Never>?

    var body: some View {
        Text(title)
            .font(.body.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 16)
            .padding(.vertical, 7)
            .foregroundStyle(.white)
            .background {
                ZStack {
                    Color(hex: 0x7F1D1D)
                    Rectangle().fill(Theme.dangerFill)
                        .scaleEffect(x: max(progress, 0.0001), y: 1, anchor: .leading)
                }
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(Theme.danger.opacity(0.5)))
                .shadow(color: Theme.danger.opacity(holding ? 0.45 : 0.2), radius: 12, y: 3)
            }
            .contentShape(Capsule())
            .scaleEffect(holding ? 0.97 : 1)
            .animation(holding ? Motion.pressIn : Motion.pressOut, value: holding)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in if !holding { begin() } }
                    .onEnded { _ in release() })
            .accessibilityElement()
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(title)
            .accessibilityHint("Hold to confirm")
            .accessibilityAction { action() }
            .help("Hold to confirm")
    }

    private func begin() {
        holding = true
        withAnimation(.linear(duration: duration)) { progress = 1 }
        pending = Task {
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled, holding else { return }
            holding = false
            action()
        }
    }

    private func release() {
        pending?.cancel()
        holding = false
        withAnimation(Motion.easeOut(0.2)) { progress = 0 }
    }
}

// MARK: - Toast

/// A short message at the bottom of the window, with an optional action
/// such as Put Back.
struct Toast: Identifiable, Equatable {
    let id = UUID()
    var symbol = "checkmark.circle.fill"
    var tint: Color = Theme.success
    let title: String
    var detail: String?
    var actionTitle: String?
    var action: (() -> Void)?

    static func == (a: Toast, b: Toast) -> Bool { a.id == b.id }
}

/// Shows one toast. It leaves after a few seconds, but waits while the
/// pointer is over it, so it never vanishes while being read.
struct ToastView: View {
    let toast: Toast
    let dismiss: () -> Void
    @State private var hovering = false
    @State private var popped = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: toast.symbol)
                .font(.title2)
                .foregroundStyle(toast.tint)
                .scaleEffect(popped || reduceMotion ? 1 : 0.6)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(toast.title).font(.headline)
                if let detail = toast.detail {
                    Text(detail).font(.callout).foregroundStyle(Theme.textSecondary)
                }
            }
            if let actionTitle = toast.actionTitle, let action = toast.action {
                Button(actionTitle) {
                    action()
                    dismiss()
                }
                .buttonStyle(.pressableQuiet)
            }
            Button(action: dismiss) {
                Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(Theme.textTertiary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.vertical, 12)
        .background(Theme.surface.opacity(0.94), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.edgeStrong))
        .shadow(color: .black.opacity(0.4), radius: 24, y: 10)
        .onHover { hovering = $0 }
        .task(id: hovering) {
            guard !hovering else { return }
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { dismiss() }
        }
        .onAppear {
            withAnimation(Motion.celebrate.delay(0.08)) { popped = true }
        }
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Words

extension Int {
    /// "1 item", "1,284 items".
    func counted(_ singular: String, _ plural: String? = nil) -> String {
        "\(formatted()) \(self == 1 ? singular : plural ?? singular + "s")"
    }
}
