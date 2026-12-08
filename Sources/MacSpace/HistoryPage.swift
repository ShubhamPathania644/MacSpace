import SwiftUI

struct HistoryPage: View {
    @EnvironmentObject var model: AppModel
    @State private var confirmClear = false

    var body: some View {
        Page {
            PageHeader(eyebrow: "Activity · Your Mac", title: "Cleanup History",
                       description: "A record of everything MacSpace has cleaned on this Mac.") {
                Button { confirmClear = true } label: { Label("Clear history", systemImage: "trash") }
                    .buttonStyle(.outline)
                    .disabled(model.history.isEmpty)
            }

            HStack(spacing: 16) {
                stat("Items cleaned", model.history.reduce(0) { $0 + $1.itemCount }.formatted())
                stat("Space recovered", formatBytes(model.history.reduce(0) { $0 + $1.bytes }))
                stat("Last cleanup", model.history.first.map { formatDate($0.date) } ?? "—")
            }
            .padding(.bottom, 20)

            TableCard {
                HStack {
                    Text("Cleanup").frame(maxWidth: .infinity, alignment: .leading)
                    Text("Space").frame(width: 100, alignment: .trailing)
                    Text("Date").frame(width: 170, alignment: .trailing)
                }
            } rows: {
                if model.history.isEmpty {
                    EmptyState(icon: "clock.arrow.circlepath", text: "No cleanups yet.")
                }
                ForEach(model.history) { entry in
                    HStack {
                        HStack(spacing: 10) {
                            IconTile(symbol: "clock.arrow.circlepath", size: 30)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(entry.name).font(.ui(13, .medium)).foregroundStyle(Theme.foreground).lineLimit(1)
                                Text("\(entry.itemCount) item\(entry.itemCount == 1 ? "" : "s") · \(entry.method)")
                                    .font(.ui(11.5)).foregroundStyle(Theme.mutedForeground)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text(formatBytes(entry.bytes)).font(.ui(13, .medium).monospacedDigit()).foregroundStyle(Theme.foreground)
                            .frame(width: 100, alignment: .trailing)
                        Text(entry.date.formatted(date: .abbreviated, time: .shortened)).font(.ui(12.5))
                            .foregroundStyle(Theme.mutedForeground)
                            .frame(width: 170, alignment: .trailing)
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 54)
                    RowDivider()
                }
            }

            FootNote(icon: "lock", text: "History is stored only on this Mac. Items moved to the Trash can still be restored until you empty it.")
        }
        .confirmationDialog("Clear cleanup history?", isPresented: $confirmClear) {
            Button("Clear History", role: .destructive) { model.clearHistory() }
        } message: {
            Text("This only removes the log. It doesn't change any files.")
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        Card {
            Text(title).font(.ui(11.5)).foregroundStyle(Theme.mutedForeground)
            Text(value).font(.ui(24, .semibold)).foregroundStyle(Theme.foreground).padding(.top, 4)
        }
    }
}
