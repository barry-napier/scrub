import ScrubCore
import SwiftUI

/// Junk, grouped by kind. Each group opens to show its items (F1.2, F2.1, F2.2).
struct JunkView: View {
    @EnvironmentObject private var model: AppModel
    @State private var expanded: Set<ItemKind> = []

    private var groups: [(ItemKind, [CleanItem])] {
        let items = model.junk ?? []
        return ItemKind.allCases.compactMap { kind in
            let inKind = items.filter { $0.kind == kind }.sorted { $0.size > $1.size }
            return inKind.isEmpty ? nil : (kind, inKind)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ModuleHeader(title: "Junk", subtitle: "Files apps and macOS can do without. Every item shows its size and place.") {
                ScanButton(section: .junk, hasResults: model.junk != nil) { model.scanJunk() }
            }
            if let junk = model.junk {
                if junk.isEmpty {
                    EmptyState(symbol: "checkmark.circle", text: "No junk found.")
                } else {
                    List {
                        ForEach(groups, id: \.0) { kind, items in
                            DisclosureGroup(isExpanded: Binding(
                                get: { expanded.contains(kind) },
                                set: { if $0 { expanded.insert(kind) } else { expanded.remove(kind) } })
                            ) {
                                ForEach(items) { ItemRow(item: $0) }
                            } label: {
                                GroupHeader(kind: kind, items: items)
                            }
                        }
                    }
                }
                CleanBar(items: model.selectedJunk, buttonTitle: "Clean…") {
                    model.requestClean(model.selectedJunk, title: "Clean junk")
                }
            } else if model.isScanning(.junk) {
                EmptyState(symbol: "magnifyingglass", text: "Looking for junk…")
            } else {
                EmptyState(symbol: "trash", text: "Scan to find caches, logs, Xcode build files, old backups, the Bin and unfinished downloads.")
            }
        }
    }
}

/// A group's tick box ticks or unticks everything in it.
struct GroupHeader: View {
    @EnvironmentObject private var model: AppModel
    let kind: ItemKind
    let items: [CleanItem]

    private var tickedCount: Int { items.filter(model.isSelected).count }

    var body: some View {
        HStack {
            Toggle(isOn: Binding(
                get: { tickedCount == items.count },
                set: { model.setSelected(items, $0) })
            ) { EmptyView() }
                .labelsHidden()
                .accessibilityLabel(Text("Remove all \(kind.title)"))
            VStack(alignment: .leading, spacing: 1) {
                Text(kind.title).font(.headline)
                Text(kind.explanation).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text("\(tickedCount) of \(items.count)").font(.caption).foregroundStyle(.secondary)
            Text(items.totalSize.formattedSize).bold().monospacedDigit()
        }
        .padding(.vertical, 4)
    }
}

struct EmptyState: View {
    let symbol: String
    let text: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 40)).foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(text).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 420)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
