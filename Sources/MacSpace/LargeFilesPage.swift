import SwiftUI

struct LargeFilesPage: View {
    @EnvironmentObject var model: AppModel
    @State private var search = ""
    @State private var minimum = "500 MB"

    private var files: [CleanupItem] {
        let min: Int64 = minimum == "5 GB" ? 5_000_000_000 : minimum == "1 GB" ? 1_000_000_000 : Scanner.largeFileMinimum
        return model.largeItems.filter { f in
            f.size >= min && (search.isEmpty || "\(f.name) \(f.path) \(f.detail ?? "")".localizedCaseInsensitiveContains(search))
        }
    }

    private var selected: [CleanupItem] { model.largeItems.filter { model.largeSelection.contains($0.id) } }

    var body: some View {
        Page {
            PageHeader(eyebrow: "Personal files · Browse", title: "Large Files",
                       description: "Find installers, archives, backups, and media that may be taking up space.")
            StatusBanner()
            ScanProgress()

            HStack(spacing: 8) {
                SearchField(text: $search, placeholder: "Search file names or paths")
                FilterMenu(selection: $minimum, options: ["500 MB", "1 GB", "5 GB"], width: 110)
                Button { search = ""; minimum = "500 MB" } label: { Label("Clear filters", systemImage: "xmark") }
                    .buttonStyle(.outline)
            }
            .padding(.bottom, 16)

            TableCard {
                HStack(spacing: 12) {
                    Color.clear.frame(width: 16)
                    Text("File").frame(maxWidth: .infinity, alignment: .leading)
                    Text("Size").frame(width: 80, alignment: .trailing)
                    Text("Type").frame(width: 130, alignment: .leading)
                    Text("Modified").frame(width: 110, alignment: .leading)
                    Color.clear.frame(width: 28)
                }
            } rows: {
                if !model.hasScanned {
                    EmptyState(icon: "doc.text.magnifyingglass", text: model.isScanning ? "Searching your home folder…" : "Run a scan to find large files.")
                } else if files.isEmpty {
                    EmptyState(icon: "checkmark.circle", text: "No files match the current filters.")
                }
                ForEach(files) { file in
                    LargeFileRow(file: file)
                    RowDivider()
                }
            }

            FootNote(text: "Selected files are moved to the Trash unless you choose to delete them permanently.")
        } bar: {
            SelectionBar(text: "\(selected.count) selected · \(formatBytes(selected.totalSize))",
                         buttonTitle: "Review selected files", enabled: !selected.isEmpty) {
                model.startReview(ReviewRequest(title: "Review large files",
                                                detail: "\(selected.count) selected file\(selected.count == 1 ? "" : "s") will be removed.",
                                                items: selected, historyName: "Large files review"))
            }
        }
    }
}

private struct LargeFileRow: View {
    @EnvironmentObject var model: AppModel
    let file: CleanupItem

    var body: some View {
        HStack(spacing: 12) {
            CheckBox(isOn: model.largeSelection.contains(file.id)) {
                if model.largeSelection.contains(file.id) { model.largeSelection.remove(file.id) }
                else { model.largeSelection.insert(file.id) }
            }
            HStack(spacing: 10) {
                if let url = file.url { AppIconView(url: url, size: 28) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(file.name).font(.ui(13, .medium)).foregroundStyle(Theme.foreground).lineLimit(1).help(file.name)
                    Text(tildePath(file.url?.deletingLastPathComponent().path ?? file.path))
                        .font(.ui(11)).foregroundStyle(Theme.mutedForeground).lineLimit(1).truncationMode(.middle)
                        .help(file.path)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(formatBytes(file.size)).font(.ui(13, .medium).monospacedDigit()).foregroundStyle(Theme.foreground)
                .frame(width: 80, alignment: .trailing)
            Text(file.detail ?? "File").font(.ui(12)).foregroundStyle(Theme.mutedForeground).lineLimit(1)
                .frame(width: 130, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text(formatDate(file.modified)).font(.ui(12)).foregroundStyle(Theme.foreground)
                Text(isWithin30Days(file.modified) ? "Recent" : "Older than 30 days").font(.ui(10.5)).foregroundStyle(Theme.mutedForeground)
            }
            .frame(width: 110, alignment: .leading)
            IconButton(symbol: "folder", help: "Reveal \(file.name) in Finder") { model.reveal(file.url) }
        }
        .padding(.horizontal, 16)
        .frame(height: 54)
    }
}
