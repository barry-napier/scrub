import ScrubCore
import SwiftUI

// Charts follow one idea: highlight the one thing that matters in the
// accent, and draw the rest in the muted mark. Every value is also printed
// as text (in a legend, beside the bar, or in the History table), so
// nothing is read from colour or hover alone. Stripes appear only when
// "Differentiate without colour" is on.

// MARK: - Disk gauge

/// A half-circle meter of the disk. Muted: what is used by other things.
/// Accent: what Scrub can free, at the tip of the used part, with a small
/// marker so even a thin slice is easy to find. Track: free space.
/// The number in the middle is the view's one hero figure.
struct DiskGauge: View {
    let total: Int64
    let used: Int64
    let freeable: Int64

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    private var usedFraction: Double { total > 0 ? min(Double(used) / Double(total), 1) : 0 }
    private var freeableFraction: Double { total > 0 ? min(Double(freeable) / Double(total), usedFraction) : 0 }
    private var otherFraction: Double { max(usedFraction - freeableFraction, 0) }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let line = max(width * 0.085, 16)
            let radius = (width - line) / 2
            // A 2-point gap between the two filled parts.
            let gap = freeableFraction > 0 ? 2 / (Double.pi * radius) : 0
            let progress = shown ? 1.0 : 0.0

            ZStack {
                arc(0, 1).stroke(Theme.track, style: StrokeStyle(lineWidth: line, lineCap: .round))
                arc(0, max(otherFraction - gap, 0) * progress)
                    .stroke(Theme.muted, style: StrokeStyle(lineWidth: line, lineCap: .butt))
                arc(otherFraction, otherFraction + freeableFraction * progress)
                    .stroke(
                        AngularGradient(colors: [Theme.pink, Theme.peach], center: .center,
                                        startAngle: .degrees(180), endAngle: .degrees(360)),
                        style: StrokeStyle(lineWidth: line, lineCap: .butt))
                    .shadow(color: Theme.pink.opacity(0.45), radius: 10)
                marker(at: otherFraction + freeableFraction / 2, radius: radius + line / 2 + 7)
                    .opacity(freeable > 0 ? progress : 0)
            }
            .padding(line / 2)
            .frame(width: width, height: width)
        }
        .aspectRatio(2, contentMode: .fit)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .onAppear {
            withAnimation(reduceMotion ? nil : Motion.easeOut(0.6).delay(0.05)) { shown = true }
        }
        .accessibilityElement()
        .accessibilityLabel("Disk")
        .accessibilityValue("\(used.formattedSize) of \(total.formattedSize) used. Scrub can free \(freeable.formattedSize).")
    }

    /// Part of the top half-circle, from `start` to `end` (0 = left, 1 = right).
    private func arc(_ start: Double, _ end: Double) -> some Shape {
        Circle().trim(from: 0.5 + 0.5 * min(start, end), to: 0.5 + 0.5 * max(start, end))
    }

    /// A small triangle outside the arc, pointing at the accent slice.
    private func marker(at fraction: Double, radius: CGFloat) -> some View {
        let angle = Angle.degrees(180 + 180 * fraction)
        return Triangle()
            .fill(Theme.text)
            .frame(width: 9, height: 7)
            .rotationEffect(angle + .degrees(-90))
            .offset(x: cos(angle.radians) * radius, y: sin(angle.radians) * radius)
    }
}

nonisolated private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

/// One legend entry: a swatch, a name, and its amount.
struct LegendItem: View {
    enum Swatch { case accent, muted, track }
    let swatch: Swatch
    let name: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Group {
                    switch swatch {
                    case .accent: Circle().fill(Theme.accent)
                    case .muted: Circle().fill(Theme.muted)
                    case .track: Circle().fill(Theme.track).overlay(Circle().strokeBorder(Theme.pink.opacity(0.35)))
                    }
                }
                .frame(width: 8, height: 8)
                Text(name).foregroundStyle(Theme.textSecondary).lineLimit(1)
            }
            Text(value)
                .foregroundStyle(Theme.text)
                .fontWeight(.semibold)
                .lineLimit(1)
                .padding(.leading, 14)
        }
        .font(.caption)
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Ranked bars

/// One row of a ranked bar list.
struct MeterRow: Identifiable {
    let id: String
    let symbol: String
    let name: String
    let value: Int64
}

/// Ranked horizontal bars: a name, a bar and a figure per row, largest
/// first. The largest is highlighted; the rest are muted.
struct MeterList: View {
    let rows: [MeterRow]
    var onSelect: ((MeterRow) -> Void)?

    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var hovered: String?

    private var sorted: [MeterRow] { rows.filter { $0.value > 0 }.sorted { $0.value > $1.value } }
    private var largest: Int64 { sorted.first?.value ?? 1 }

    var body: some View {
        VStack(spacing: 4) {
            ForEach(Array(sorted.enumerated()), id: \.element.id) { index, row in
                let lead = index == 0
                Button { onSelect?(row) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: row.symbol)
                            .frame(width: 18)
                            .foregroundStyle(lead ? Theme.accentInk : Theme.textTertiary)
                            .accessibilityHidden(true)
                        Text(row.name)
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                            .frame(minWidth: 90, idealWidth: 190, maxWidth: 190, alignment: .leading)
                        GeometryReader { proxy in
                            let fraction = CGFloat(Double(row.value) / Double(largest))
                            ZStack(alignment: .leading) {
                                Capsule().fill(Theme.track.opacity(0.5))
                                bar(lead: lead)
                                    .frame(width: max(proxy.size.width * fraction * (shown ? 1 : 0), 6))
                            }
                        }
                        .frame(minWidth: 70)
                        .frame(height: 8)
                        .layoutPriority(1)
                        Text(row.value.formattedSize)
                            .monospacedDigit()
                            .foregroundStyle(lead ? Theme.text : Theme.textSecondary)
                            .fontWeight(lead ? .semibold : .regular)
                            .frame(width: 72, alignment: .trailing)
                    }
                    .font(.callout)
                    .padding(.vertical, 7)
                    .padding(.horizontal, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(hovered == row.id && onSelect != nil ? Theme.panelRaised : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { hovered = $0 ? row.id : (hovered == row.id ? nil : hovered) }
                .accessibilityElement(children: .combine)
                .accessibilityHint(onSelect == nil ? "" : "Shows these items")
            }
        }
        .animation(Motion.easeOut(0.15), value: hovered)
        .onAppear {
            withAnimation(reduceMotion ? nil : Motion.easeOut(0.5).delay(0.1)) { shown = true }
        }
    }

    @ViewBuilder
    private func bar(lead: Bool) -> some View {
        if lead {
            Capsule().fill(Theme.accent)
                .shadow(color: Theme.pink.opacity(0.4), radius: 6)
        } else if differentiate {
            Capsule().fill(Theme.muted.opacity(0.35))
                .overlay(Hatch(spacing: 5).stroke(Theme.muted, lineWidth: 1.2).clipShape(Capsule()))
        } else {
            Capsule().fill(Theme.muted)
        }
    }
}

// MARK: - Columns over time

/// One column: a label under it and its value.
struct ColumnPoint: Identifiable {
    let id: Date
    let label: String
    let value: Int64
}

/// Columns over time. The newest column is highlighted and labelled; the
/// rest are muted, and show their value when the pointer is over them.
struct ColumnChart: View {
    let points: [ColumnPoint]
    var height: CGFloat = 130

    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered: Date?
    @State private var shown = false

    private var maxValue: Int64 { max(points.map(\.value).max() ?? 1, 1) }

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(points) { point in
                let lead = point.id == points.last?.id
                let showsValue = (lead || hovered == point.id) && point.value > 0
                VStack(spacing: 6) {
                    Text(point.value.formattedSize)
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text)
                        .fixedSize()
                        .opacity(showsValue ? 1 : 0)
                    column(point: point, lead: lead)
                    Text(point.label)
                        .font(.caption2)
                        .foregroundStyle(lead ? Theme.textSecondary : Theme.textTertiary)
                        .fixedSize()
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .onHover { hovered = $0 ? point.id : (hovered == point.id ? nil : hovered) }
                .accessibilityElement()
                .accessibilityLabel(point.label)
                .accessibilityValue("\(point.value.formattedSize) freed")
            }
        }
        .overlay(alignment: .bottom) {
            // The baseline: one solid hairline.
            Rectangle().fill(Theme.edgeStrong).frame(height: 1).padding(.bottom, 20)
        }
        .animation(Motion.easeOut(0.12), value: hovered)
        .onAppear {
            withAnimation(reduceMotion ? nil : Motion.easeOut(0.5).delay(0.1)) { shown = true }
        }
    }

    private func column(point: ColumnPoint, lead: Bool) -> some View {
        let fraction = CGFloat(Double(point.value) / Double(maxValue))
        let barHeight = point.value > 0 ? max(height * fraction, 3) : 0
        return ZStack(alignment: .bottom) {
            Color.clear.frame(width: 22, height: height)
            Group {
                if lead {
                    TopRounded(radius: 4).fill(Theme.accentRising)
                        .shadow(color: Theme.pink.opacity(0.45), radius: 10)
                } else if differentiate {
                    TopRounded(radius: 4).fill(Theme.muted.opacity(0.35))
                        .overlay(Hatch(spacing: 5).stroke(Theme.muted, lineWidth: 1.2).clipShape(TopRounded(radius: 4)))
                } else {
                    TopRounded(radius: 4).fill(hovered == point.id ? Theme.muted.opacity(1) : Theme.muted.opacity(0.8))
                }
            }
            .frame(width: 22, height: barHeight * (shown ? 1 : 0.02))
        }
    }
}

/// A column: rounded at the top, square on the baseline.
nonisolated struct TopRounded: Shape {
    let radius: CGFloat

    func path(in rect: CGRect) -> Path {
        let r = min(radius, rect.width / 2, rect.height)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        path.addArc(center: CGPoint(x: rect.minX + r, y: rect.minY + r), radius: r,
                    startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        path.addArc(center: CGPoint(x: rect.maxX - r, y: rect.minY + r), radius: r,
                    startAngle: .degrees(270), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

// MARK: - Split bar

/// A thin bar split into parts, for one whole read beside its figures
/// (the figures are in the list next to it, so the bar carries no text).
struct SplitBar: View {
    let parts: [(value: Int64, lead: Bool)]

    var body: some View {
        GeometryReader { proxy in
            let total = max(parts.reduce(0) { $0 + $1.value }, 1)
            let gaps = CGFloat(max(parts.filter { $0.value > 0 }.count - 1, 0)) * 2
            HStack(spacing: 2) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                    if part.value > 0 {
                        Capsule()
                            .fill(part.lead ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.muted))
                            .frame(width: max((proxy.size.width - gaps) * CGFloat(Double(part.value) / Double(total)), 4))
                    }
                }
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}
