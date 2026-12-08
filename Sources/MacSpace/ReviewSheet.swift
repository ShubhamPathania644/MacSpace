import SwiftUI

/// Confirm → progress → result dialog used by every screen.
struct ReviewSheet: View {
    @EnvironmentObject var model: AppModel
    @State private var mode: CleanMode = .trash

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let request = model.review {
                switch model.reviewPhase {
                case .confirm: confirm(request)
                case .progress: progress(request)
                case .success(let report): success(report)
                }
            }
        }
        .padding(24)
        .frame(width: 460)
        .background(Theme.card)
        .onAppear { if let r = model.review { mode = r.suggestedMode } }
    }

    // MARK: Confirm

    private func confirm(_ request: ReviewRequest) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                IconTile(symbol: "doc.text.magnifyingglass", size: 40)
                Spacer()
                IconButton(symbol: "xmark", help: "Close") { model.closeReview() }
            }
            .padding(.bottom, 14)
            Text(request.title).font(.ui(17, .semibold)).foregroundStyle(Theme.foreground)
            Text(request.detail).font(.ui(13)).foregroundStyle(Theme.mutedForeground)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 6)

            HStack {
                Text("Potential space").font(.ui(12.5)).foregroundStyle(Theme.mutedForeground)
                Spacer()
                Text(formatBytes(request.total)).font(.ui(17, .semibold)).foregroundStyle(Theme.foreground)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 6).fill(Theme.muted))
            .padding(.vertical, 16)

            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(request.items.prefix(200)) { item in
                        HStack {
                            Text(item.path).font(.ui(11.5)).foregroundStyle(Theme.mutedForeground)
                                .lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text(item.size > 0 ? formatBytes(item.size) : "—").font(.ui(11.5).monospacedDigit())
                                .foregroundStyle(Theme.foreground)
                        }
                    }
                    if request.items.count > 200 {
                        Text("and \(request.items.count - 200) more…").font(.ui(11.5)).foregroundStyle(Theme.mutedForeground)
                    }
                }
            }
            .frame(maxHeight: 150)
            .padding(.bottom, 16)

            Picker("", selection: $mode) {
                Text("Move to Trash").tag(CleanMode.trash)
                Text("Delete permanently").tag(CleanMode.permanent)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: .infinity)

            Label(note(for: request), systemImage: "info.circle")
                .font(.ui(12))
                .foregroundStyle(Theme.mutedForeground)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 14)

            HStack {
                Spacer()
                Button("Cancel") { model.closeReview() }
                    .buttonStyle(.outline)
                    .keyboardShortcut(.cancelAction)
                Button {
                    model.confirmReview(mode: mode)
                } label: {
                    Label(mode == .trash ? "Move to Trash" : "Delete permanently", systemImage: mode == .trash ? "trash" : "xmark.bin")
                }
                .buttonStyle(mode == .trash ? DSButtonStyle(kind: .primary) : DSButtonStyle(kind: .destructive))
                .keyboardShortcut(.defaultAction)
            }
        }
    }

    private func note(for request: ReviewRequest) -> String {
        var parts: [String] = []
        parts.append(mode == .trash ? "Items go to the Trash, so you can restore them. Space is freed when you empty the Trash."
                                    : "Permanently deleted items can't be restored.")
        if request.items.contains(where: { $0.path.hasPrefix("~/.Trash/") }) {
            parts.append("Items already in the Trash are always deleted permanently.")
        }
        if request.needsAdmin {
            parts.append("System items and snapshots are deleted permanently after you enter your administrator password.")
        }
        return parts.joined(separator: " ")
    }

    // MARK: Progress

    private func progress(_ request: ReviewRequest) -> some View {
        VStack(spacing: 14) {
            ProgressView().controlSize(.large)
            Text("Cleaning up \(request.items.count) item\(request.items.count == 1 ? "" : "s")…")
                .font(.ui(14, .medium)).foregroundStyle(Theme.foreground)
            Text(formatBytes(request.total)).font(.ui(12.5)).foregroundStyle(Theme.mutedForeground)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    // MARK: Success

    private func success(_ report: CleanReport) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: report.removed.isEmpty ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.ui(30))
                .foregroundStyle(report.removed.isEmpty ? Theme.review : Theme.safe)
                .padding(.bottom, 12)
            Text(report.removed.isEmpty ? "Nothing was removed" : "Cleanup complete")
                .font(.ui(17, .semibold)).foregroundStyle(Theme.foreground)
            Text(summary(report)).font(.ui(13)).foregroundStyle(Theme.mutedForeground)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 6)

            VStack(alignment: .leading, spacing: 4) {
                Text(report.bytesMovedToTrash > 0 && report.bytesDeleted == 0 ? "Moved to Trash" : "Space recovered")
                    .font(.ui(12)).foregroundStyle(Theme.mutedForeground)
                Text(formatBytes(report.totalBytes)).font(.ui(22, .semibold)).foregroundStyle(Theme.foreground)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 6).fill(Theme.muted))
            .padding(.vertical, 18)

            if !report.failures.isEmpty {
                Text("\(report.failures.count) item\(report.failures.count == 1 ? "" : "s") couldn't be removed")
                    .font(.ui(12.5, .medium)).foregroundStyle(Theme.review)
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(report.failures) { f in
                            VStack(alignment: .leading, spacing: 1) {
                                Text(f.path).font(.ui(11.5)).foregroundStyle(Theme.foreground).lineLimit(1).truncationMode(.middle)
                                Text(f.message).font(.ui(11)).foregroundStyle(Theme.mutedForeground).lineLimit(2)
                            }
                        }
                    }
                }
                .frame(maxHeight: 120)
                .padding(.top, 6)
                .padding(.bottom, 16)
            }

            if !report.failures.isEmpty && !model.hasFullDiskAccess
                && report.failures.contains(where: { $0.message.contains("Full Disk Access") || $0.message.contains("privacy") }) {
                Label("Some items are protected by macOS privacy settings. Give MacSpace Full Disk Access, then try again.",
                      systemImage: "lock.shield")
                    .font(.ui(12)).foregroundStyle(Theme.mutedForeground)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 12)
            }

            VStack(spacing: 8) {
                if !report.trashed.isEmpty {
                    Button { model.emptyFromTrash(report) } label: {
                        Label("Free \(formatBytes(report.bytesMovedToTrash)) now — empty these from the Trash", systemImage: "xmark.bin")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.outline)
                }
                if !report.retryable.isEmpty {
                    Button { model.retryWithAdmin(report) } label: {
                        Label("Retry \(report.retryable.count) item\(report.retryable.count == 1 ? "" : "s") with administrator password", systemImage: "lock.open")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.outline)
                }
                HStack(spacing: 8) {
                    if !model.hasFullDiskAccess && !report.failures.isEmpty {
                        Button("Open Full Disk Access") { model.openFullDiskAccessSettings() }
                            .buttonStyle(.outline)
                    }
                    Button { model.closeReview() } label: { Text("Done").frame(maxWidth: .infinity) }
                        .buttonStyle(.primary)
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
    }

    private func summary(_ report: CleanReport) -> String {
        if report.removed.isEmpty { return "None of the selected items could be removed. See the details below." }
        var s = "\(report.removed.count) item\(report.removed.count == 1 ? " was" : "s were") removed."
        if report.bytesMovedToTrash > 0 { s += " They're in the Trash — empty them to free the space." }
        return s
    }
}
