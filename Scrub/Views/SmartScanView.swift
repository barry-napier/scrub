import ScrubCore
import SwiftUI

/// One button scans for junk and large files, and shows what can be freed (F1.1).
///
/// Layout follows the reading order: the disk gauge with the one hero
/// figure (what can be freed), then what Scrub found, ranked. Motion: the
/// intro steps aside fast; the two panels rise in as one short wave.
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
                if showsResults {
                    VStack(spacing: 16) {
                        HStack(alignment: .top, spacing: 16) {
                            overall
                                .frame(minWidth: 280, idealWidth: 340, maxWidth: 340)
                                .transition(.rise(10, reduce: reduceMotion))
                            found
                                .transition(.rise(8, delay: 0.06, reduce: reduceMotion))
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
                } else {
                    intro
                        .transition(.opacity.animation(Motion.exit))
                }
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

    private var freeable: Int64 { (model.junk?.totalSize ?? 0) + largeFiles.totalSize }

    // MARK: Overall

    private var overall: some View {
        Panel {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Eyebrow("Overall")
                    Spacer()
                    if let disk = model.disk, disk.total > 0 {
                        Pill(text: "Disk \(Int((Double(disk.used) / Double(disk.total) * 100).rounded()))% full")
                    }
                }
                ZStack(alignment: .bottom) {
                    if let disk = model.disk {
                        DiskGauge(total: disk.total, used: disk.used, freeable: freeable)
                    }
                    VStack(spacing: 2) {
                        Text(freeable > 0 ? freeable.formattedSize : "—")
                            .font(.system(size: 40, weight: .bold))
                            .tracking(-0.8)
                            .rollingNumbers()
                            .animation(Motion.easeOut(0.3), value: freeable)
                        Eyebrow(model.isScanning(.smartScan) ? "Scanning" : "Can be freed")
                    }
                    .padding(.bottom, 6)
                }
                if let disk = model.disk {
                    HStack(alignment: .top) {
                        LegendItem(swatch: .accent, name: "Can be freed", value: freeable.formattedSize)
                        Spacer(minLength: 8)
                        LegendItem(swatch: .muted, name: "Other files", value: max(disk.used - freeable, 0).formattedSize)
                        Spacer(minLength: 8)
                        LegendItem(swatch: .track, name: "Free", value: disk.available.formattedSize)
                    }
                    .padding(.top, 8)
                }
            }
        }
    }

    // MARK: Found

    private var rows: [MeterRow] {
        var rows: [MeterRow] = []
        let junk = model.junk ?? []
        for kind in ItemKind.allCases {
            let total = junk.filter { $0.kind == kind }.totalSize
            if total > 0 {
                rows.append(MeterRow(id: kind.rawValue, symbol: kind.symbol, name: kind.title, value: total))
            }
        }
        if largeFiles.totalSize > 0 {
            rows.append(MeterRow(id: "large", symbol: ItemKind.largeFile.symbol, name: "Large & old files", value: largeFiles.totalSize))
        }
        return rows
    }

    private var found: some View {
        Panel {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Eyebrow("What Scrub found")
                    Spacer()
                    if model.isScanning(.largeFiles) {
                        Text("Looked at \(model.largeFilesLooked.counted("file"))…")
                            .font(.caption).monospacedDigit()
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
                if rows.isEmpty {
                    HStack(spacing: 10) {
                        if model.isScanning(.smartScan) { ProgressView().controlSize(.small) }
                        Text(model.isScanning(.smartScan) ? "Looking…" : "Nothing to clean. Your Mac is tidy.")
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 160)
                } else {
                    MeterList(rows: rows) { row in
                        if row.id == "large" {
                            model.section = .largeFiles
                        } else {
                            model.junkFilter = ItemKind(rawValue: row.id)
                            model.section = .junk
                        }
                    }
                    Text("Safe kinds are ticked for you. Large files are your own, so nothing there is ticked.")
                        .font(.caption)
                        .foregroundStyle(Theme.textTertiary)
                        .padding(.horizontal, 8)
                }
            }
        }
    }

    // MARK: Intro

    private var intro: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle().fill(Theme.pink.opacity(0.25)).frame(width: 150).blur(radius: 50)
                Image(nsImage: NSImage(named: "AppIcon") ?? NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 112, height: 112)
                    .shadow(color: .black.opacity(0.35), radius: 20, y: 10)
            }
            .accessibilityHidden(true)
            Text("See what is filling your disk")
                .font(.system(size: 24, weight: .bold))
                .tracking(-0.3)
            Text("Scrub looks through caches, logs, downloads and your files. You see every item, with its size and place, before anything goes. Removed items go to the Bin, so you can put them back.")
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: 460)
            Button("Start Smart Scan") { model.smartScan() }
                .buttonStyle(.pressable)
                .controlSize(.large)
                .keyboardShortcut("r", modifiers: .command)
                .padding(.top, 8)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 50)
    }
}

/// Cards and chips give way a little more gently than buttons: they are bigger.
struct CardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(configuration.isPressed ? Motion.pressIn : Motion.pressOut, value: configuration.isPressed)
    }
}
