import ScrubCore
import SwiftUI

/// Installed apps, and removing one with the files it leaves behind (F5.1, F5.2).
struct UninstallerView: View {
    @EnvironmentObject private var model: AppModel
    @State private var sortOrder = [KeyPathComparator(\InstalledApp.size, order: .reverse)]
    @State private var chosen: InstalledApp.ID?
    @State private var search = ""

    private var rows: [InstalledApp] {
        (model.apps ?? [])
            .filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
            .sorted(using: sortOrder)
    }

    var body: some View {
        VStack(spacing: 0) {
            ModuleHeader(title: "Uninstaller", subtitle: "Removes an app together with its settings, caches and support files.") {
                ScanButton(section: .uninstaller, hasResults: model.apps != nil) { model.scanApps() }
            }
            if model.apps != nil {
                HSplitView {
                    VStack(spacing: 0) {
                        TextField("Search apps", text: $search)
                            .textFieldStyle(.roundedBorder)
                            .padding(8)
                        Table(rows, selection: $chosen, sortOrder: $sortOrder) {
                            TableColumn("App", value: \.name) { app in
                                HStack {
                                    Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path))
                                        .resizable().frame(width: 18, height: 18).accessibilityHidden(true)
                                    Text(app.name).foregroundStyle(app.isApple ? .secondary : .primary)
                                }
                            }
                            TableColumn("Size", value: \.size) { Text($0.size.formattedSize).monospacedDigit() }
                                .width(min: 70, ideal: 80)
                            TableColumn("Last Used", value: \.lastUsedOrNever) { app in
                                Text(app.lastUsed.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "Unknown")
                            }
                            .width(min: 90, ideal: 100)
                            TableColumn("Source", value: \.source.rawValue).width(min: 80, ideal: 90)
                        }
                    }
                    .frame(minWidth: 380)
                    Group {
                        if let app = rows.first(where: { $0.id == chosen }) {
                            AppDetail(app: app).id(app.id)
                        } else {
                            EmptyState(symbol: "app.dashed", text: "Pick an app to see what removing it would free.")
                        }
                    }
                    .frame(minWidth: 300)
                }
            } else if model.isScanning(.uninstaller) {
                EmptyState(symbol: "magnifyingglass", text: "Listing your apps and their sizes…")
            } else {
                EmptyState(symbol: "xmark.app", text: "Scan to list the apps on this Mac.")
                    .onAppear { model.scanApps() }
            }
        }
    }
}

struct AppDetail: View {
    @EnvironmentObject private var model: AppModel
    let app: InstalledApp
    @State private var leftovers: [CleanItem]?

    private var toRemove: [CleanItem] {
        [app.asItem] + (leftovers ?? []).filter(model.isSelected)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path))
                    .resizable().frame(width: 48, height: 48).accessibilityHidden(true)
                VStack(alignment: .leading) {
                    Text(app.name).font(.title2.bold())
                    Text([app.version.map { "Version \($0)" }, app.bundleID].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(16)

            if app.isApple {
                Text("Apple apps are part of macOS, so Scrub does not remove them.")
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                Spacer()
            } else if let leftovers {
                listing(leftovers)
                    .transition(.opacity)
            } else {
                ProgressView("Looking for its files…").frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.opacity)
            }
        }
        .animation(Motion.easeOut(0.2), value: leftovers == nil)
        .task {
            guard !app.isApple else { return }
            let found = await model.leftovers(for: app)
            model.setSelected(found.filter { $0.kind.isKnownSafe }, true)
            leftovers = found
        }
    }

    @ViewBuilder
    private func listing(_ leftovers: [CleanItem]) -> some View {
        VStack(spacing: 0) {
                List {
                    Section("The app") {
                        HStack {
                            Text(app.url.path.abbreviatingHome).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text(app.size.formattedSize).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                    Section(leftovers.isEmpty ? "No other files found" : "Files it left in your Library") {
                        ForEach(leftovers) { item in
                            ItemRow(item: item, detail: item.kind == .appLeftoverByName
                                    ? "Name match only · " + item.url.deletingLastPathComponent().path.abbreviatingHome
                                    : nil)
                        }
                    }
                }
                CleanBar(items: toRemove, buttonTitle: "Uninstall…") {
                    model.requestClean(toRemove, title: "Uninstall \(app.name)")
                }
        }
    }
}

extension InstalledApp {
    var lastUsedOrNever: Date { lastUsed ?? .distantPast }
}
