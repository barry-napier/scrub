import ScrubCore
import SwiftUI

/// Every removal Scrub made, and putting the last clean back (S8).
struct HistoryView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            ModuleHeader(title: "History", subtitle: "Everything Scrub removed. The list stays on this Mac.") {
                Button("Put Back Last Clean") { model.putBack() }
                    .buttonStyle(.pressable)
                    .disabled(!model.canRestore)
            }
            if model.history.isEmpty {
                EmptyState(symbol: "clock.arrow.circlepath", text: "Nothing removed yet.")
            } else {
                Table(model.history) {
                    TableColumn("Item") { record in
                        Text(record.path.abbreviatingHome).lineLimit(1).truncationMode(.middle)
                    }
                    TableColumn("Size") { Text($0.size.formattedSize).monospacedDigit() }
                        .width(min: 70, ideal: 80)
                    TableColumn("When") { Text($0.date.formatted(date: .abbreviated, time: .shortened)) }
                        .width(min: 120, ideal: 150)
                    TableColumn("How") { record in
                        Text(record.restored ? "Put back" : record.mode == .bin ? "Bin" : "Deleted")
                            .foregroundStyle(record.restored ? .green : record.mode == .bin ? .primary : .red)
                    }
                    .width(min: 60, ideal: 70)
                }
            }
        }
    }
}
