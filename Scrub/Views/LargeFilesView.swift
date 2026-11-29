import QuickLook
import ScrubCore
import SwiftUI
import UniformTypeIdentifiers

/// Big files, and files not opened for a long time (F3.1, F3.2).
/// Nothing here is ticked for the person: these are their own files (S4).
struct LargeFilesView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var preferences: Preferences
    @State private var sortOrder = [KeyPathComparator(\CleanItem.size, order: .reverse)]
    @State private var rowSelection = Set<CleanItem.ID>()
    @State private var fileType: FileType = .all
    @State private var preview: URL?

    private var rows: [CleanItem] {
        (model.largeFiles ?? [])
            .filter { preferences.largeFileFilter.includes($0) && fileType.matches($0.url) }
            .sorted(using: sortOrder)
    }

    private var ticked: [CleanItem] { rows.filter(model.isSelected) }

    var body: some View {
        VStack(spacing: 0) {
            ModuleHeader(title: "Large & Old Files", subtitle: "Your own files that are big, or that you have not opened in a long time.") {
                HStack(spacing: 10) {
                    // Space previews the selected file, as in Finder.
                    Button("Quick Look") { togglePreview() }
                        .keyboardShortcut(.space, modifiers: [])
                        .buttonStyle(.pressableQuiet)
                        .disabled(rowSelection.isEmpty)
                        .help("Preview the selected file (Space)")
                    ScanButton(section: .largeFiles, hasResults: model.largeFiles != nil) { model.scanLargeFiles() }
                }
            }
            filters
            if let all = model.largeFiles, rows.isEmpty, !model.isScanning(.largeFiles) {
                EmptyState(
                    symbol: "checkmark.seal",
                    text: all.isEmpty
                        ? "No large files in your home folder."
                        : "Nothing over \(Int64(preferences.largeFileMinimumMB * 1_000_000).formattedSize) or unopened for that long. \(all.count.counted("file")) over 10 MB are hidden by these settings: try a smaller size.")
            } else if model.largeFiles != nil {
                Table(rows, selection: $rowSelection, sortOrder: $sortOrder) {
                    TableColumn("") { item in
                        Toggle(isOn: model.binding(for: item)) { EmptyView() }
                            .labelsHidden()
                            .accessibilityLabel(Text("Remove \(item.name)"))
                    }
                    .width(24)
                    TableColumn("Name", value: \.name) { item in
                        HStack {
                            Image(nsImage: item.icon)
                                .resizable().frame(width: 16, height: 16).accessibilityHidden(true)
                            Text(item.name).lineLimit(1).truncationMode(.middle)
                        }
                    }
                    TableColumn("Size", value: \.size) { item in
                        Text(item.size.formattedSize).monospacedDigit()
                    }
                    .width(min: 70, ideal: 80)
                    TableColumn("Last Opened", value: \.lastOpenedOrNever) { item in
                        Text(item.lastOpened.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "Unknown")
                    }
                    .width(min: 90, ideal: 110)
                    TableColumn("Folder", value: \.folder) { item in
                        Text(item.folder.abbreviatingHome).foregroundStyle(Theme.textSecondary).lineLimit(1).truncationMode(.middle)
                    }
                }
                .contextMenu(forSelectionType: CleanItem.ID.self) { ids in
                    if let id = ids.first, let item = rows.first(where: { $0.id == id }) {
                        Button("Quick Look") { preview = item.url }
                        Button("Show in Finder") { SystemAccess.reveal(item.url) }
                        Button("Never Show This") { preferences.ignore(item.url); model.largeFiles?.removeAll { $0.id == id } }
                    }
                } primaryAction: { ids in
                    if let id = ids.first { preview = URL(fileURLWithPath: id) }
                }
                .quickLookPreview($preview, in: rows.map(\.url))
                .onGlass()
                .padding(.horizontal, 24)
                .padding(.bottom, 4)
                CleanBar(items: ticked, buttonTitle: "Move to Bin…") {
                    model.requestClean(ticked, title: "Remove files")
                }
            } else if model.isScanning(.largeFiles) {
                EmptyState(symbol: "magnifyingglass", text: "Looked at \(model.largeFilesLooked.counted("file"))…")
            } else {
                EmptyState(symbol: "doc.text.magnifyingglass", text: "Scan to list big and old files in your home folder. Select one and press Space to preview it.")
            }
        }
    }

    private func togglePreview() {
        if preview != nil {
            preview = nil
        } else if let id = rowSelection.first {
            preview = URL(fileURLWithPath: id)
        }
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !rows.isEmpty || fileType != .all {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(FileType.allCases) { type in
                        let count = (model.largeFiles ?? [])
                            .filter { preferences.largeFileFilter.includes($0) && type.matches($0.url) }.count
                        if type == .all || count > 0 {
                            Chip(title: type.title, detail: count.formatted(), isOn: fileType == type) {
                                fileType = type
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            }
            }
            sizeFilters
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
    }

    private var sizeFilters: some View {
        HStack(spacing: 16) {
            Picker("Bigger than", selection: $preferences.largeFileMinimumMB) {
                Text("50 MB").tag(50)
                Text("100 MB").tag(100)
                Text("500 MB").tag(500)
                Text("1 GB").tag(1000)
                Text("5 GB").tag(5000)
            }
            .fixedSize()
            Picker("or not opened for", selection: $preferences.unopenedDays) {
                Text("6 months").tag(182)
                Text("1 year").tag(365)
                Text("2 years").tag(730)
                Text("Never mind").tag(365 * 100)
            }
            .fixedSize()
            Spacer()
            Text("\(rows.count.counted("file")) · \(rows.totalSize.formattedSize)")
                .foregroundStyle(Theme.textSecondary).monospacedDigit()
        }
        .font(.callout)
    }
}

enum FileType: String, CaseIterable, Identifiable {
    case all, video, images, audio, archives, diskImages, documents, other
    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "All"
        case .video: "Video"
        case .images: "Images"
        case .audio: "Audio"
        case .archives: "Archives"
        case .diskImages: "Disk images"
        case .documents: "Documents"
        case .other: "Other"
        }
    }

    func matches(_ url: URL) -> Bool {
        if self == .all { return true }
        let type = UTType(filenameExtension: url.pathExtension.lowercased())
        let kind: FileType
        if let type {
            if type.conforms(to: .movie) { kind = .video }
            else if type.conforms(to: .image) { kind = .images }
            else if type.conforms(to: .audio) { kind = .audio }
            else if type.conforms(to: .diskImage) || url.pathExtension.lowercased() == "iso" { kind = .diskImages }
            else if type.conforms(to: .archive) { kind = .archives }
            else if type.conforms(to: .content) || type.conforms(to: .text) { kind = .documents }
            else { kind = .other }
        } else {
            kind = .other
        }
        return kind == self
    }
}

extension CleanItem {
    var lastOpenedOrNever: Date { lastOpened ?? .distantPast }
    var folder: String { url.deletingLastPathComponent().path }
}
