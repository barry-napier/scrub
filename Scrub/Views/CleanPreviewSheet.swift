import ScrubCore
import SwiftUI

/// Every clean stops here first: each item with its size and place (S2).
/// Items go to the Bin unless the person turns on Delete Permanently (S1).
/// Open apps whose files are listed must be quit first (S5).
struct CleanPreviewSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let request: CleanRequest
    @State private var permanently = false
    @State private var runningApps: [NSRunningApplication] = []

    private var binItems: [CleanItem] { request.items.filter { $0.kind.mustDeletePermanently } }
    private var runningIDs: Set<String> { Set(runningApps.compactMap(\.bundleIdentifier)) }
    private var blockedByRunning: [CleanItem] {
        request.items.filter { $0.ownerBundleID.map(runningIDs.contains) ?? false }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(request.title).font(.title2.bold())
                Text("\(request.items.count.counted("item")) · \(request.items.totalSize.formattedSize). Check the list, then confirm.")
                    .foregroundStyle(.secondary)
            }
            .padding(20)

            if !runningApps.isEmpty {
                RunningAppsNotice(apps: runningApps) { refreshRunning() }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
            }

            List(request.items) { item in
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.name).lineLimit(1).truncationMode(.middle)
                        Text(item.url.path.abbreviatingHome)
                            .font(.caption).foregroundStyle(.secondary)
                            .lineLimit(1).truncationMode(.middle)
                            .textSelection(.enabled)
                    }
                    Spacer()
                    if blockedByRunning.contains(item) {
                        Text("App is open").font(.caption).foregroundStyle(.orange)
                    }
                    Text(item.size.formattedSize).monospacedDigit().foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
            .frame(minHeight: 240)

            VStack(alignment: .leading, spacing: 8) {
                Toggle("Delete permanently instead of moving to the Bin", isOn: $permanently)
                Group {
                    if permanently {
                        Label("These items cannot be put back. Hold the button to confirm.", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    } else if !binItems.isEmpty {
                        Text("\(binItems.count.counted("item")) already in the Bin \(binItems.count == 1 ? "is" : "are") skipped unless you delete permanently.")
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Everything goes to the Bin. You can put it back afterwards.")
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.callout)
                .id(permanently)
                .transition(.opacity)
                .animation(Motion.easeOut(0.15), value: permanently)
            }
            .padding(20)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(.pressableQuiet)
                // Moving to the Bin can be undone, so one click (or Return) is
                // enough. Deleting for good cannot, so it needs a hold, and
                // Return does nothing.
                if permanently {
                    HoldToConfirmButton(title: "Hold to Delete Permanently") {
                        model.clean(request, permanently: true)
                    }
                } else {
                    Button("Move to Bin") { model.clean(request, permanently: false) }
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.pressable)
                }
            }
            .padding([.horizontal, .bottom], 20)
        }
        .frame(width: 620, height: 560)
        .onAppear { refreshRunning() }
    }

    private func refreshRunning() {
        let owners = Set(request.items.compactMap(\.ownerBundleID))
        runningApps = SystemAccess.runningApps(owners)
    }
}

struct RunningAppsNotice: View {
    let apps: [NSRunningApplication]
    let changed: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Some of these files belong to apps that are open", systemImage: "exclamationmark.circle")
                .font(.headline)
            Text("Scrub never removes files of an open app. Quit them first, or those items are skipped.")
                .font(.callout).foregroundStyle(.secondary)
            ForEach(apps, id: \.processIdentifier) { app in
                HStack {
                    if let icon = app.icon { Image(nsImage: icon).resizable().frame(width: 16, height: 16) }
                    Text(app.localizedName ?? app.bundleIdentifier ?? "App")
                    Spacer()
                    Button("Quit") {
                        app.terminate()
                        Task {
                            try? await Task.sleep(for: .seconds(1))
                            changed()
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
    }
}

/// What happened, including anything skipped and why.
struct CleanReportSheet: View {
    @Environment(\.dismiss) private var dismiss
    let report: CleanReport

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Freed \(report.freed.formattedSize)", systemImage: report.removed.isEmpty ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                .font(.title2.bold())
                .foregroundStyle(report.removed.isEmpty ? .orange : .green)
            Text("\(report.removed.count.counted("item")) removed. \(report.skipped.count.counted("item")) skipped:")
            if !report.skipped.isEmpty {
                List(report.skipped) { skipped in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(skipped.item.url.path.abbreviatingHome).lineLimit(1).truncationMode(.middle)
                        Text(skipped.reason).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(minHeight: 160)
            }
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.pressable)
            }
        }
        .padding(20)
        .frame(width: 520)
    }
}
