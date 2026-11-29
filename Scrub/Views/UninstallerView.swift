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
            #if DEBUG
            Color.clear.frame(height: 0)
                .onChange(of: model.apps?.count) { _ in
                    if let name = model.debugPickApp { chosen = model.apps?.first { $0.name == name }?.id }
                }
            #endif
            ModuleHeader(title: "Uninstaller", subtitle: "Removes an app together with its settings, caches and support files.") {
                ScanButton(section: .uninstaller, hasResults: model.apps != nil) { model.scanApps() }
            }
            if model.apps != nil {
                HStack(alignment: .top, spacing: 16) {
                    VStack(spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass").foregroundStyle(Theme.textTertiary)
                            TextField("Search apps", text: $search)
                                .textFieldStyle(.plain)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Theme.panel, in: Capsule())
                        .overlay(Capsule().strokeBorder(Theme.edgeStrong))
                        Table(rows, selection: $chosen, sortOrder: $sortOrder) {
                            TableColumn("App", value: \.name) { app in
                                HStack {
                                    Image(nsImage: app.icon)
                                        .resizable().frame(width: 18, height: 18).accessibilityHidden(true)
                                    Text(app.name).foregroundStyle(app.isApple ? Theme.textTertiary : Theme.text)
                                }
                            }
                            TableColumn("Size", value: \.size) { Text($0.size.formattedSize).monospacedDigit() }
                                .width(min: 70, ideal: 80, max: 90)
                            TableColumn("Last Used", value: \.lastUsedOrNever) { app in
                                Text(app.lastUsed.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "—")
                                    .foregroundStyle(app.lastUsed == nil ? Theme.textTertiary : Theme.text)
                            }
                            .width(min: 90, ideal: 100, max: 110)

                        }
                        .onGlass()
                    }
                    .frame(minWidth: 260)
                    Group {
                        if let app = rows.first(where: { $0.id == chosen }) {
                            AppDetail(app: app).id(app.id)
                        } else {
                            EmptyState(symbol: "app.dashed", text: "Pick an app to see what removing it would free.")
                        }
                    }
                    .frame(minWidth: 320, idealWidth: 360, maxWidth: 380)
                    .layoutPriority(1)
                    .frame(maxHeight: .infinity)
                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.edge))
                }
                .padding([.horizontal, .bottom], 24)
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
            HStack(spacing: 14) {
                Image(nsImage: app.icon)
                    .resizable().frame(width: 56, height: 56)
                    .shadow(color: .black.opacity(0.35), radius: 10, y: 5)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(app.name).font(.title2.bold()).lineLimit(2)
                    Text([app.version.map { "Version \($0)" }, app.bundleID].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(Theme.textTertiary).lineLimit(1).truncationMode(.middle)
                    Pill(text: app.source.rawValue, symbol: app.isApple ? "apple.logo" : nil,
                         color: app.isApple ? Theme.textSecondary : Theme.accentInk)
                }
            }
            .padding(18)

            if app.isApple {
                Text("Apple apps are part of macOS, so Scrub does not remove them.")
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.horizontal, 18)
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
        let files = leftovers.filter(model.isSelected).totalSize
        VStack(alignment: .leading, spacing: 0) {
            // The split of what goes: the app, and the files it left behind.
            VStack(alignment: .leading, spacing: 8) {
                Eyebrow("What removing it frees")
                SplitBar(parts: [(app.size, true), (files, false)])
                HStack(spacing: 14) {
                    LegendItem(swatch: .accent, name: "App", value: app.size.formattedSize)
                    LegendItem(swatch: .muted, name: "Its files", value: files.formattedSize)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 14)
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    Eyebrow(leftovers.isEmpty ? "No other files found" : "Files it left in your Library")
                        .padding(.bottom, 4)
                    ForEach(leftovers) { item in
                        ItemRow(item: item, detail: item.kind == .appLeftoverByName
                                ? "Name match only · " + item.url.deletingLastPathComponent().path.abbreviatingHome
                                : nil)
                    }
                }
                .padding(.horizontal, 14)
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
