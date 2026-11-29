import ScrubCore
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        NavigationSplitView {
            List(AppModel.Section.allCases, selection: $model.section) { section in
                Label(section.title, systemImage: section.symbol)
                    .tag(section)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200)
        } detail: {
            VStack(spacing: 0) {
                if !model.hasFullDiskAccess {
                    AccessBanner()
                }
                switch model.section ?? .smartScan {
                case .smartScan: SmartScanView()
                case .junk: JunkView()
                case .largeFiles: LargeFilesView()
                case .uninstaller: UninstallerView()
                case .history: HistoryView()
                }
            }
        }
        .sheet(item: $model.pendingClean) { request in
            CleanPreviewSheet(request: request)
        }
        .sheet(isPresented: Binding(get: { model.lastReport != nil }, set: { if !$0 { model.lastReport = nil } })) {
            if let report = model.lastReport { CleanReportSheet(report: report) }
        }
        .overlay {
            if model.isCleaning {
                ProgressView("Cleaning…")
                    .padding(24)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }
}

/// Shown while Scrub works without Full Disk Access (reduced mode).
struct AccessBanner: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.shield")
                .font(.title2)
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Scrub can only see some folders")
                    .font(.headline)
                Text("Without Full Disk Access, Scrub cannot read the Bin or some app folders. Everything else still works.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Open Settings") { SystemAccess.openFullDiskAccessSettings() }
            Button("Check Again") { model.refreshAccess() }
        }
        .padding(12)
        .background(Color.orange.opacity(0.1))
    }
}

/// Header shared by every module: a title, a line of explanation, and actions.
struct ModuleHeader<Actions: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let actions: Actions

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.largeTitle.bold())
                Text(subtitle).foregroundStyle(.secondary)
            }
            Spacer()
            actions
        }
        .padding(20)
    }
}

/// A button that scans, or stops the scan while it runs.
struct ScanButton: View {
    @EnvironmentObject private var model: AppModel
    let section: AppModel.Section
    let hasResults: Bool
    let start: () -> Void

    var body: some View {
        if model.isScanning(section) {
            HStack {
                ProgressView().controlSize(.small)
                Button("Stop") { model.stop(section) }
                    .keyboardShortcut(.cancelAction)
            }
        } else {
            Button(hasResults ? "Scan Again" : "Scan", action: start)
                .keyboardShortcut("r", modifiers: .command)
                .buttonStyle(.borderedProminent)
        }
    }
}

/// One file or folder with its tick box, size and path.
struct ItemRow: View {
    @EnvironmentObject private var model: AppModel
    let item: CleanItem
    var detail: String?

    var body: some View {
        HStack(spacing: 10) {
            Toggle(isOn: model.binding(for: item)) { EmptyView() }
                .labelsHidden()
                .accessibilityLabel(Text("Remove \(item.name)"))
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                .resizable()
                .frame(width: 20, height: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.name).lineLimit(1).truncationMode(.middle)
                Text(detail ?? item.url.deletingLastPathComponent().path.abbreviatingHome)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            Text(item.size.formattedSize)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .contextMenu {
            Button("Show in Finder") { SystemAccess.reveal(item.url) }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The bar at the bottom of a list: how much is ticked, and the clean button.
struct CleanBar: View {
    let items: [CleanItem]
    let buttonTitle: String
    let action: () -> Void

    var body: some View {
        HStack {
            Text("\(items.count) ticked · \(items.totalSize.formattedSize)")
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Spacer()
            Button(buttonTitle, action: action)
                .buttonStyle(.borderedProminent)
                .disabled(items.isEmpty)
        }
        .padding(12)
        .background(.bar)
    }
}

extension String {
    /// "/Users/sam/Downloads" becomes "~/Downloads".
    var abbreviatingHome: String { (self as NSString).abbreviatingWithTildeInPath }
}
