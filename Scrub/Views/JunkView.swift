import ScrubCore
import SwiftUI

/// Junk, grouped by kind (F1.2, F2.1, F2.2). Chips along the top show one
/// kind at a time; each group can be ticked or unticked as a whole.
struct JunkView: View {
    @EnvironmentObject private var model: AppModel

    private var groups: [(ItemKind, [CleanItem])] {
        let items = model.junk ?? []
        return ItemKind.allCases.compactMap { kind in
            let inKind = items.filter { $0.kind == kind }.sorted { $0.size > $1.size }
            return inKind.isEmpty ? nil : (kind, inKind)
        }
    }

    private var shown: [(ItemKind, [CleanItem])] {
        guard let filter = model.junkFilter else { return groups }
        return groups.filter { $0.0 == filter }
    }

    var body: some View {
        VStack(spacing: 0) {
            ModuleHeader(title: "Junk", subtitle: "Files apps and macOS can do without. Every item shows its size and place.") {
                ScanButton(section: .junk, hasResults: model.junk != nil) { model.scanJunk() }
            }
            if let junk = model.junk {
                if junk.isEmpty {
                    EmptyState(symbol: "checkmark.seal", text: "No junk found. Nice and tidy.")
                } else {
                    chips
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 6, pinnedViews: []) {
                            ForEach(shown, id: \.0) { kind, items in
                                GroupHeader(kind: kind, items: items)
                                    .padding(.top, 14)
                                    .padding(.bottom, 4)
                                ForEach(items) { ItemRow(item: $0) }
                            }
                        }
                        .padding(.horizontal, 24)
                        .padding(.bottom, 16)
                    }
                    CleanBar(items: model.selectedJunk, buttonTitle: "Clean…") {
                        model.requestClean(model.selectedJunk, title: "Clean junk")
                    }
                }
            } else if model.isScanning(.junk) {
                EmptyState(symbol: "magnifyingglass", text: "Looking for junk…", busy: true)
            } else {
                EmptyState(symbol: "trash", text: "Scan to find caches, logs, Xcode build files, old backups, the Bin and unfinished downloads.")
            }
        }
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Chip(title: "All", detail: (model.junk ?? []).totalSize.formattedSize, isOn: model.junkFilter == nil) {
                    model.junkFilter = nil
                }
                ForEach(groups, id: \.0) { kind, items in
                    Chip(title: kind.title, detail: items.totalSize.formattedSize, symbol: kind.symbol,
                         isOn: model.junkFilter == kind) {
                        model.junkFilter = model.junkFilter == kind ? nil : kind
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 4)
        }
    }
}

/// A group's label, what it is, and a tick box for the whole group.
struct GroupHeader: View {
    @EnvironmentObject private var model: AppModel
    let kind: ItemKind
    let items: [CleanItem]

    private var tickedCount: Int { items.filter(model.isSelected).count }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Eyebrow(kind.title)
                Text(kind.explanation).font(.caption).foregroundStyle(Theme.textTertiary)
            }
            Spacer()
            Text("\(tickedCount) of \(items.count) ticked · \(items.totalSize.formattedSize)")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
            Button(tickedCount == items.count ? "Untick All" : "Tick All") {
                model.setSelected(items, tickedCount != items.count)
            }
            .buttonStyle(.pressableQuiet)
            .controlSize(.small)
        }
        .accessibilityElement(children: .contain)
    }
}

struct EmptyState: View {
    let symbol: String
    let text: String
    var busy = false

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle().fill(Theme.pink.opacity(0.14)).frame(width: 90).blur(radius: 24)
                IconSquare(symbol: symbol, size: 56)
            }
            if busy { ProgressView().controlSize(.small) }
            Text(text)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
