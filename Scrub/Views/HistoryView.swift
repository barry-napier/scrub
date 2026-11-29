import ScrubCore
import SwiftUI

/// Every removal Scrub made, and putting the last clean back (S8). The
/// chart shows space freed per week; the table below has every value.
struct HistoryView: View {
    @EnvironmentObject private var model: AppModel

    private var weeks: [ColumnPoint] {
        let formatter = Date.FormatStyle().month(.abbreviated).day()
        return model.freedPerWeek().map { ColumnPoint(id: $0.start, label: $0.start.formatted(formatter), value: $0.value) }
    }

    private var freedTotal: Int64 {
        model.history.filter { !$0.restored }.reduce(0) { $0 + $1.size }
    }

    var body: some View {
        VStack(spacing: 0) {
            ModuleHeader(title: "History", subtitle: "Everything Scrub removed. The list stays on this Mac.") {
                Button("Put Back Last Clean") { model.putBack() }
                    .buttonStyle(.pressable)
                    .disabled(!model.canRestore)
            }
            if model.history.isEmpty {
                EmptyState(symbol: "clock.arrow.circlepath", text: "Nothing removed yet. Cleans you make show up here, and the last one can be put back.")
            } else {
                VStack(spacing: 16) {
                    Panel {
                        HStack(alignment: .top, spacing: 28) {
                            VStack(alignment: .leading, spacing: 6) {
                                Eyebrow("Freed so far")
                                Text(freedTotal.formattedSize)
                                    .font(.system(size: 34, weight: .bold))
                                    .tracking(-0.6)
                                Text("\(model.history.filter { !$0.restored }.count.counted("item")) removed")
                                    .font(.callout)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            .frame(width: 170, alignment: .leading)
                            VStack(alignment: .leading, spacing: 10) {
                                Eyebrow("Freed per week")
                                ColumnChart(points: weeks, height: 110)
                            }
                        }
                    }
                    Table(model.history) {
                        TableColumn("Item") { record in
                            Text(record.path.abbreviatingHome).lineLimit(1).truncationMode(.middle)
                        }
                        TableColumn("Size") { Text($0.size.formattedSize).monospacedDigit() }
                            .width(min: 70, ideal: 80)
                        TableColumn("When") { Text($0.date.formatted(date: .abbreviated, time: .shortened)) }
                            .width(min: 120, ideal: 150)
                        TableColumn("How") { record in
                            if record.restored {
                                Pill(text: "Put back", symbol: "arrow.uturn.backward", color: Theme.success)
                            } else if record.mode == .bin {
                                Pill(text: "Bin", symbol: "trash", color: Theme.textSecondary)
                            } else {
                                Pill(text: "Deleted", symbol: "xmark", color: Theme.danger)
                            }
                        }
                        .width(min: 90, ideal: 100)
                    }
                    .onGlass()
                }
                .padding([.horizontal, .bottom], 24)
            }
        }
    }
}
