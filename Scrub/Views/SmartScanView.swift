import ScrubCore
import SwiftUI

/// One button scans for junk and large files, and shows what can be freed (F1.1).
struct SmartScanView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var preferences: Preferences

    private var hasResults: Bool { model.junk != nil || model.largeFiles != nil }

    var body: some View {
        VStack(spacing: 0) {
            ModuleHeader(title: "Smart Scan", subtitle: "Finds junk and big files in one go. Nothing is removed until you check it.") {
                ScanButton(section: .smartScan, hasResults: hasResults) { model.smartScan() }
            }
            ScrollView {
                VStack(spacing: 16) {
                    if !hasResults && !model.isScanning(.smartScan) {
                        intro
                    } else {
                        totals
                        SummaryCard(
                            title: "Junk", symbol: "trash",
                            scanning: model.isScanning(.junk),
                            found: model.junk?.totalSize,
                            ticked: model.selectedJunk.totalSize,
                            note: "Caches, logs, build files and more. Safe kinds are ticked for you.",
                            review: { model.section = .junk })
                        SummaryCard(
                            title: "Large & old files", symbol: "doc.text.magnifyingglass",
                            scanning: model.isScanning(.largeFiles),
                            found: largeFiles.totalSize,
                            ticked: nil,
                            note: "\(largeFiles.count) of your own files. Nothing is ticked: check each one yourself.",
                            review: { model.section = .largeFiles },
                            progress: model.isScanning(.largeFiles) ? "Looked at \(model.largeFilesLooked.formatted()) files" : nil)
                    }
                }
                .padding(20)
            }
            if model.junk != nil {
                CleanBar(items: model.selectedJunk, buttonTitle: "Clean Ticked Junk…") {
                    model.requestClean(model.selectedJunk, title: "Clean junk")
                }
            }
        }
    }

    private var largeFiles: [CleanItem] {
        (model.largeFiles ?? []).filter { preferences.largeFileFilter.includes($0) }
    }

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
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.top, 8)
        }
        .padding(.top, 60)
    }

    private var totals: some View {
        HStack(alignment: .firstTextBaseline) {
            Text((model.junk?.totalSize ?? 0) + largeFiles.totalSize > 0
                 ? ((model.junk?.totalSize ?? 0) + largeFiles.totalSize).formattedSize : "—")
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .monospacedDigit()
            Text("found that could be freed").foregroundStyle(.secondary)
            Spacer()
        }
        .accessibilityElement(children: .combine)
    }
}

struct SummaryCard: View {
    let title: String
    let symbol: String
    let scanning: Bool
    let found: Int64?
    let ticked: Int64?
    let note: String
    let review: () -> Void
    var progress: String?

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: symbol)
                .font(.title)
                .frame(width: 40)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(note).font(.callout).foregroundStyle(.secondary)
                if let progress { Text(progress).font(.caption).foregroundStyle(.secondary).monospacedDigit() }
            }
            Spacer()
            if scanning {
                ProgressView().controlSize(.small)
            } else {
                VStack(alignment: .trailing) {
                    Text(found?.formattedSize ?? "—").font(.title3.bold()).monospacedDigit()
                    if let ticked { Text("\(ticked.formattedSize) ticked").font(.caption).foregroundStyle(.secondary) }
                }
                Button("Review", action: review)
            }
        }
        .padding(16)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .contain)
    }
}
