import ScrubCore
import SwiftUI

/// Every removal Scrub made, and putting the last clean back (S8).
struct HistoryView: View {
    @EnvironmentObject private var model: AppModel
    @State private var restoreMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            ModuleHeader(title: "History", subtitle: "Everything Scrub removed. The list stays on this Mac.") {
                Button("Put Back Last Clean") {
                    let report = model.restoreLastClean()
                    restoreMessage = report.failed.isEmpty
                        ? "Put back \(report.restored.count) items."
                        : "Put back \(report.restored.count) items. \(report.failed.count) could not be put back: "
                            + report.failed.map { "\($0.path.abbreviatingHome) (\($0.reason))" }.joined(separator: "; ")
                }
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
        .alert("Put back", isPresented: Binding(get: { restoreMessage != nil }, set: { if !$0 { restoreMessage = nil } })) {
            Button("OK") {}
        } message: {
            Text(restoreMessage ?? "")
        }
    }
}
