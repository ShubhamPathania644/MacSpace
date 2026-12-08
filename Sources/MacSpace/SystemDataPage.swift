import SwiftUI

struct SystemDataPage: View {
    @EnvironmentObject var model: AppModel
    @AppStorage(Prefs.safeFirst) private var safeFirst = true
    @State private var search = ""
    @State private var safetyFilter = "All safety levels"
    @State private var sizeFilter = "Any size"
    @State private var dateFilter = "Any date"
    @State private var expanded: String?

    private var categories: [SystemCategory] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        return model.systemCategories.filter { c in
            let matchesSearch = q.isEmpty || ([c.name, c.location] + c.items.flatMap { [$0.name, $0.path] })
                .contains { $0.lowercased().contains(q) }
            let matchesSafety = safetyFilter == "All safety levels" || c.safety.rawValue == safetyFilter
            let gb = Double(c.size) / 1e9
            let matchesSize = switch sizeFilter {
            case "Over 1 GB": gb > 1
            case "Over 5 GB": gb > 5
            case "Over 20 GB": gb > 20
            default: true
            }
            let matchesDate = switch dateFilter {
            case "Modified in 30 days": isWithin30Days(c.modified)
            case "Older than 30 days": c.modified != nil && !isWithin30Days(c.modified)
            default: true
            }
            return matchesSearch && matchesSafety && matchesSize && matchesDate && (!c.items.isEmpty || !q.isEmpty)
        }
        .sorted {
            if safeFirst && $0.safety != $1.safety { return $0.safety.sortRank < $1.safety.sortRank }
            return $0.size > $1.size
        }
    }

    private var selectedItems: [CleanupItem] {
        model.systemCategories.flatMap(\.items).filter { model.systemSelection.contains($0.id) }
    }

    var body: some View {
        Page {
            PageHeader(eyebrow: "\(model.disk.name) · Transparency", title: "System Data Analyzer",
                       description: "See what sits inside System Data, with clear paths and a safety label for every category.") {
                ScanButton(title: "Analyze System Data")
            }
            InfoBanner(icon: "info.circle", text: Text("**System Data is not one folder.** It includes caches, backups, logs, developer data, snapshots and protected macOS files. Protected items cannot be selected."))
                .padding(.bottom, 18)
            StatusBanner()
            ScanProgress()

            HStack(spacing: 8) {
                SearchField(text: $search, placeholder: "Search categories or paths")
                FilterMenu(selection: $safetyFilter,
                           options: ["All safety levels"] + SafetyLevel.allCases.map(\.rawValue), width: 190)
                FilterMenu(selection: $sizeFilter, options: ["Any size", "Over 1 GB", "Over 5 GB", "Over 20 GB"], width: 130)
                FilterMenu(selection: $dateFilter, options: ["Any date", "Modified in 30 days", "Older than 30 days"], width: 180)
            }
            .padding(.bottom, 16)

            TableCard {
                HStack(spacing: 12) {
                    Text("Category").frame(maxWidth: .infinity, alignment: .leading)
                    Text("Size").frame(width: 80, alignment: .trailing)
                    Text("Location").frame(width: 260, alignment: .leading)
                    Text("Safety").frame(width: 150, alignment: .leading)
                    Color.clear.frame(width: 28)
                }
            } rows: {
                if !model.hasScanned {
                    EmptyState(icon: "waveform.path.ecg", text: model.isScanning ? "Analyzing System Data…" : "Run a scan to analyze System Data.")
                } else if categories.isEmpty {
                    EmptyState(icon: "line.3.horizontal.decrease.circle", text: "No categories match these filters.")
                }
                ForEach(categories) { category in
                    CategoryRow(category: category, expanded: expanded == category.id) {
                        withAnimation(.easeOut(duration: 0.15)) { expanded = expanded == category.id ? nil : category.id }
                    }
                    RowDivider()
                }
            }

            FootNote(icon: "lock", text: "Protected macOS files stay locked, even when filters change.")
        } bar: {
            SelectionBar(text: "\(selectedItems.count) item\(selectedItems.count == 1 ? "" : "s") selected · \(formatBytes(selectedItems.totalSize))",
                         buttonTitle: "Review selected files", enabled: !selectedItems.isEmpty) {
                model.startReview(ReviewRequest(
                    title: "Review selected items",
                    detail: "\(selectedItems.count) selected items from System Data will be removed.",
                    items: selectedItems, historyName: "System Data cleanup"))
            }
        }
    }
}

private struct CategoryRow: View {
    @EnvironmentObject var model: AppModel
    let category: SystemCategory
    let expanded: Bool
    let toggle: () -> Void

    private var selectable: [CleanupItem] { category.selectableItems }
    private var allSelected: Bool { !selectable.isEmpty && selectable.allSatisfy { model.systemSelection.contains($0.id) } }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button(action: toggle) {
                    HStack(spacing: 10) {
                        Image(systemName: "chevron.right")
                            .font(.ui(10, .semibold))
                            .rotationEffect(.degrees(expanded ? 90 : 0))
                            .foregroundStyle(Theme.mutedForeground)
                            .frame(width: 12)
                        Image(systemName: category.icon).font(.ui(14)).foregroundStyle(Theme.primary).frame(width: 20)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(category.name).font(.ui(13, .medium)).foregroundStyle(Theme.foreground)
                            Text("\(category.files.formatted()) files · \(category.safety == .protected ? "Managed by macOS" : formatDate(category.modified))")
                                .font(.ui(11.5)).foregroundStyle(Theme.mutedForeground)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)

                Text(category.size > 0 ? formatBytes(category.size) : "—")
                    .font(.ui(13, .medium).monospacedDigit()).foregroundStyle(Theme.foreground)
                    .frame(width: 80, alignment: .trailing)
                Text(category.location).font(.ui(12)).foregroundStyle(Theme.mutedForeground)
                    .lineLimit(1).truncationMode(.middle)
                    .frame(width: 260, alignment: .leading)
                    .help(category.location)
                SafetyBadge(safety: category.safety).frame(width: 150, alignment: .leading)
                IconButton(symbol: allSelected ? "checkmark.square.fill" : "checkmark.square",
                           help: "Select safe files in \(category.name)") {
                    if allSelected {
                        model.systemSelection.subtract(selectable.map(\.id))
                    } else {
                        model.systemSelection.formUnion(selectable.map(\.id))
                    }
                }
                .disabled(selectable.isEmpty)
                .opacity(selectable.isEmpty ? 0.3 : 1)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 56)

            if expanded {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(category.location).font(.ui(11.5)).foregroundStyle(Theme.mutedForeground)
                        Spacer()
                        SafetyBadge(safety: category.safety)
                    }
                    .padding(.bottom, 8)
                    if category.items.isEmpty {
                        Text("Nothing found here.").font(.ui(12)).foregroundStyle(Theme.mutedForeground).padding(.vertical, 6)
                    }
                    ForEach(category.items.prefix(300)) { item in
                        EntryRow(item: item)
                    }
                    if category.items.count > 300 {
                        Text("and \(category.items.count - 300) more…").font(.ui(12)).foregroundStyle(Theme.mutedForeground).padding(.top, 6)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .padding(.leading, 30)
                .background(Theme.muted.opacity(0.45))
            }
        }
    }
}

private struct EntryRow: View {
    @EnvironmentObject var model: AppModel
    let item: CleanupItem

    var body: some View {
        HStack(spacing: 12) {
            CheckBox(isOn: model.systemSelection.contains(item.id), disabled: !item.isSelectable) {
                if model.systemSelection.contains(item.id) { model.systemSelection.remove(item.id) }
                else { model.systemSelection.insert(item.id) }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(item.name).font(.ui(12.5)).foregroundStyle(Theme.foreground).lineLimit(1)
                Text(item.detail ?? item.path).font(.ui(11)).foregroundStyle(Theme.mutedForeground)
                    .lineLimit(1).truncationMode(.middle)
            }
            .frame(width: 280, alignment: .leading)
            .help(item.name)
            Text(item.path).font(.ui(11.5)).foregroundStyle(Theme.mutedForeground)
                .lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
                .help(item.path)
            Text(item.size > 0 ? formatBytes(item.size) : "—").font(.ui(12.5).monospacedDigit())
                .foregroundStyle(Theme.foreground)
                .frame(width: 80, alignment: .trailing)
            SafetyBadge(safety: item.safety).frame(width: 150, alignment: .leading)
            IconButton(symbol: "magnifyingglass", help: "Reveal in Finder") { model.reveal(item.url) }
                .disabled(item.url == nil)
                .opacity(item.url == nil ? 0.3 : 1)
        }
        .padding(.vertical, 5)
    }
}
