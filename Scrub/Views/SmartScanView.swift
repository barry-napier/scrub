import ScrubCore
import SwiftUI

/// One button scans for junk and large files, and shows what can be freed (F1.1).
///
/// Motion: the intro steps aside fast; the total (the lead) rises in first,
/// then the two cards just behind it, in one short wave under 300 ms. The
/// numbers roll as scans finish. Scanning again changes nothing but numbers.
struct SmartScanView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var preferences: Preferences
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var showsResults: Bool {
        model.junk != nil || model.largeFiles != nil || model.isScanning(.smartScan)
    }

    var body: some View {
        VStack(spacing: 0) {
            ModuleHeader(title: "Smart Scan", subtitle: "Finds junk and big files in one go. Nothing is removed until you check it.") {
                if showsResults {
                    ScanButton(section: .smartScan, hasResults: true) { model.smartScan() }
                }
            }
            ScrollView {
                VStack(spacing: 14) {
                    if showsResults {
                        totals
                            .transition(.rise(10, reduce: reduceMotion))
                        SummaryCard(
                            title: "Junk", symbol: "trash",
                            scanning: model.isScanning(.junk),
                            found: model.junk?.totalSize,
                            ticked: model.selectedJunk.totalSize,
                            note: "Caches, logs, build files and more. Safe kinds are ticked for you.",
                            open: { model.section = .junk })
                            .transition(.rise(6, delay: 0.05, reduce: reduceMotion))
                        SummaryCard(
                            title: "Large & old files", symbol: "doc.text.magnifyingglass",
                            scanning: model.isScanning(.largeFiles),
                            found: largeFiles.totalSize,
                            ticked: nil,
                            note: model.isScanning(.largeFiles)
                                ? "Looked at \(model.largeFilesLooked.counted("file"))…"
                                : "\(largeFiles.count.counted("file")) of your own. Nothing is ticked: check each one.",
                            open: { model.section = .largeFiles })
                            .transition(.rise(6, delay: 0.08, reduce: reduceMotion))
                    } else {
                        intro
                            .transition(.opacity.animation(Motion.exit))
                    }
                }
                .padding(20)
            }
            if model.junk != nil {
                CleanBar(items: model.selectedJunk, buttonTitle: "Clean Ticked Junk…") {
                    model.requestClean(model.selectedJunk, title: "Clean junk")
                }
                .transition(.opacity)
            }
        }
    }

    private var largeFiles: [CleanItem] {
        (model.largeFiles ?? []).filter { preferences.largeFileFilter.includes($0) }
    }

    private var foundTotal: Int64 { (model.junk?.totalSize ?? 0) + largeFiles.totalSize }

    private var intro: some View {
        VStack(spacing: 12) {
            Image(systemName: "sparkles")
                .font(.system(size: 48))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("See what is filling your disk").font(.title2.bold())
            Text("Scrub looks through caches, logs, downloads and your files. You see every item, with its size and place, before anything goes. Removed items go to the Bin, so you can put them back.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 460)
            Button("Start Smart Scan") { model.smartScan() }
                .buttonStyle(.pressable)
                .controlSize(.large)
                .keyboardShortcut("r", modifiers: .command)
                .padding(.top, 8)
        }
        .padding(.top, 60)
    }

    private var totals: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(foundTotal > 0 ? foundTotal.formattedSize : "Scanning…")
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .tracking(-0.8)
                .monospacedDigit()
                .rollingNumbers()
                .animation(Motion.easeOut(0.3), value: foundTotal)
            if foundTotal > 0 {
                Text("found that could be freed").foregroundStyle(.secondary)
            }
            Spacer()
        }
        .accessibilityElement(children: .combine)
    }
}

/// A summary of one scan. The whole card opens that section; on hover it
/// lightens a little (colour only, no movement, as it is seen often).
struct SummaryCard: View {
    let title: String
    let symbol: String
    let scanning: Bool
    let found: Int64?
    let ticked: Int64?
    let note: String
    let open: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: open) {
            HStack(spacing: 16) {
                Image(systemName: symbol)
                    .font(.title)
                    .frame(width: 40)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline)
                    Text(note).font(.callout).foregroundStyle(.secondary).monospacedDigit()
                }
                Spacer()
                ZStack(alignment: .trailing) {
                    if scanning {
                        ProgressView().controlSize(.small)
                            .transition(.opacity)
                    } else {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(found?.formattedSize ?? "—").font(.title3.bold()).monospacedDigit()
                            if let ticked {
                                Text("\(ticked.formattedSize) ticked").font(.caption).foregroundStyle(.secondary)
                                    .monospacedDigit().rollingNumbers()
                            }
                        }
                        .transition(.opacity)
                    }
                }
                .animation(Motion.easeOut(0.2), value: scanning)
                .animation(Motion.easeOut(0.2), value: ticked)
                Image(systemName: "chevron.right")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(16)
            .background(
                Color.primary.opacity(hovering ? 0.08 : 0.05),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(CardPressStyle())
        .onHover { hovering = $0 }
        .animation(Motion.easeOut(0.15), value: hovering)
        .accessibilityHint("Opens \(title)")
    }
}

/// Cards give way a little more gently than buttons: they are bigger.
struct CardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(configuration.isPressed ? Motion.pressIn : Motion.pressOut, value: configuration.isPressed)
    }
}
