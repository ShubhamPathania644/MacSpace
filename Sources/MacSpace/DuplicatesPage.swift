import SwiftUI

struct DuplicatesPage: View {
    @EnvironmentObject var model: AppModel

    private var selectedCount: Int { model.duplicateSelection.count }

    var body: some View {
        Page {
            PageHeader(eyebrow: "File comparison · Review", title: "Duplicate Finder",
                       description: "Compare matching file contents, not just filenames. Keep the copy you want and select the rest.") {
                HStack(spacing: 8) {
                    if !model.duplicateGroups.isEmpty {
                        Button { model.selectSuggestedDuplicates() } label: { Label("Select all but suggested", systemImage: "checklist") }
                            .buttonStyle(.ghost)
                    }
                    Button { model.findDuplicates() } label: {
                        Label(model.isFindingDuplicates ? "Comparing… \(Int(model.duplicateProgress * 100))%" : "Scan for duplicates",
                              systemImage: "square.on.square")
                    }
                    .buttonStyle(.outline)
                    .disabled(model.isFindingDuplicates || model.isScanning || model.home == nil)
                }
            }
            InfoBanner(icon: "info.circle", text: Text("Each group contains files with identical contents (SHA-256), found in your home folder outside Library. Keep at least one copy of each — MacSpace won't let you select them all."))
                .padding(.bottom, 18)
            StatusBanner()
            ScanProgress()
            if model.isFindingDuplicates {
                ProgressLine(value: model.duplicateProgress).padding(.bottom, 18)
            }

            if !model.duplicatesScanned {
                Card {
                    EmptyState(icon: "square.on.square",
                               text: model.home == nil ? "Run Scan My Mac first, then compare files for duplicates."
                                   : "Compare \(model.home?.duplicateCandidates.count.formatted() ?? "0") files larger than \(UserDefaults.standard.integer(forKey: Prefs.duplicateMinimumMB)) MB for identical contents.")
                }
            } else if model.duplicateGroups.isEmpty {
                Card { EmptyState(icon: "checkmark.circle", text: "No duplicate files found.") }
            }

            LazyVStack(spacing: 14) {
                ForEach(model.duplicateGroups.prefix(300)) { group in
                    GroupCard(group: group)
                }
            }
        } bar: {
            SelectionBar(text: "\(selectedCount) cop\(selectedCount == 1 ? "y" : "ies") selected · \(formatBytes(model.duplicateSavings)) potential savings after keeping one",
                         buttonTitle: "Review selected duplicates", icon: "square.on.square", enabled: model.duplicateSavings > 0) {
                let items = model.duplicateGroups.flatMap(\.copies).filter { model.duplicateSelection.contains($0.id) }
                model.startReview(ReviewRequest(title: "Review duplicate copies",
                                                detail: "\(items.count) duplicate cop\(items.count == 1 ? "y" : "ies") will be removed. One copy of each file is always kept.",
                                                items: items, historyName: "Duplicate review"))
            }
        }
    }
}

private struct GroupCard: View {
    @EnvironmentObject var model: AppModel
    let group: DuplicateGroup

    var body: some View {
        Card(padding: 0) {
            HStack(spacing: 12) {
                IconTile(symbol: "doc.on.doc", size: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(group.name).font(.ui(13.5, .semibold)).foregroundStyle(Theme.foreground).lineLimit(1)
                    Text("\(group.copies.count) matching copies · \(formatBytes(group.size)) each")
                        .font(.ui(11.5)).foregroundStyle(Theme.mutedForeground)
                }
                Spacer()
                Text("\(formatBytes(group.savings)) possible savings").font(.ui(12, .medium)).foregroundStyle(Theme.safe)
            }
            .padding(16)
            RowDivider()
            ForEach(group.copies) { copy in
                HStack(spacing: 12) {
                    CheckBox(isOn: model.duplicateSelection.contains(copy.id)) { model.toggleDuplicate(copy, in: group) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(copy.path).font(.ui(12.5)).foregroundStyle(Theme.foreground)
                            .lineLimit(1).truncationMode(.middle).help(copy.path)
                        if copy.id == group.keepID {
                            Label("Suggested copy to keep", systemImage: "checkmark.circle.fill")
                                .font(.ui(11)).foregroundStyle(Theme.safe)
                        } else {
                            Text("Matching file content · modified \(formatDate(copy.modified))")
                                .font(.ui(11)).foregroundStyle(Theme.mutedForeground)
                        }
                    }
                    Spacer()
                    Text(formatBytes(copy.size)).font(.ui(12.5).monospacedDigit()).foregroundStyle(Theme.foreground)
                    IconButton(symbol: "folder", help: "Reveal in Finder") { model.reveal(copy.url) }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
            }
        }
    }
}
