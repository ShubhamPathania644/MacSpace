import SwiftUI

struct CacheCleanerPage: View {
    @EnvironmentObject var model: AppModel
    @State private var search = ""
    @State private var expanded: String?

    private var groups: [CacheGroup] {
        let all = model.cacheGroups
        guard !search.isEmpty else { return all }
        return all.filter { "\($0.name) \($0.detail)".localizedCaseInsensitiveContains(search) }
    }

    private var selectedGroups: [CacheGroup] { model.cacheGroups.filter { model.cacheSelection.contains($0.id) } }
    private var selectedSize: Int64 { selectedGroups.reduce(0) { $0 + $1.size } }

    var body: some View {
        Page {
            PageHeader(eyebrow: "Temporary data · Review", title: "Cache Cleaner",
                       description: "Choose cache groups to clean. Browser profiles, cookies, passwords, and sessions are never included.")
            StatusBanner()
            ScanProgress()

            HStack(alignment: .top, spacing: 16) {
                Card(padding: 0) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Cache categories").font(.ui(13, .semibold)).foregroundStyle(Theme.foreground)
                            Text("\(model.cacheGroups.count) categories found on this Mac").font(.ui(11.5)).foregroundStyle(Theme.mutedForeground)
                        }
                        Spacer()
                        SearchField(text: $search, placeholder: "Search caches").frame(width: 220)
                    }
                    .padding(16)
                    RowDivider()
                    if !model.hasScanned {
                        EmptyState(icon: "archivebox", text: model.isScanning ? "Looking for caches…" : "Run a scan to find caches.")
                    } else if groups.isEmpty {
                        EmptyState(icon: "magnifyingglass", text: "No cache categories match your search.")
                    }
                    ForEach(groups) { group in
                        CacheGroupRow(group: group, expanded: expanded == group.id) {
                            withAnimation(.easeOut(duration: 0.15)) { expanded = expanded == group.id ? nil : group.id }
                        }
                        RowDivider()
                    }
                }
                .frame(maxWidth: .infinity)

                summary.frame(width: 300)
            }
        }
    }

    private var summary: some View {
        VStack(spacing: 16) {
            Card {
                Label("REVIEW SUMMARY", systemImage: "archivebox")
                    .font(.ui(11, .medium)).tracking(0.4).foregroundStyle(Theme.mutedForeground)
                    .padding(.bottom, 14)
                Text(formatBytes(selectedSize)).font(.ui(32, .semibold)).foregroundStyle(Theme.foreground)
                Text("selected for cleanup").font(.ui(13)).foregroundStyle(Theme.mutedForeground)
                VStack(spacing: 12) {
                    HStack {
                        Text("Selected categories").font(.ui(12.5)).foregroundStyle(Theme.mutedForeground)
                        Spacer()
                        Text("\(selectedGroups.count)").font(.ui(13, .medium)).foregroundStyle(Theme.foreground)
                    }
                    Button {
                        let items = selectedGroups.flatMap(\.items)
                        model.startReview(ReviewRequest(
                            title: "Review selected caches",
                            detail: "\(selectedGroups.count) cache categor\(selectedGroups.count == 1 ? "y" : "ies") (\(items.count) folders). Quit the apps involved first for best results.",
                            items: items, historyName: "Cache cleanup · \(selectedGroups.map(\.name).joined(separator: ", "))"))
                    } label: {
                        Label("Clean selected caches", systemImage: "sparkles").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.primary)
                    .disabled(selectedGroups.isEmpty)
                }
                .padding(.top, 16)
                .overlay(alignment: .top) { Rectangle().fill(Theme.border).frame(height: 1) }
                .padding(.top, 18)
            }
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "shield.lefthalf.filled").foregroundStyle(Theme.safe)
                (Text("Your personal data stays private. ").font(.ui(12.5, .semibold)).foregroundStyle(Theme.foreground)
                 + Text("Passwords, profiles, cookies, saved sessions, and essential app data are excluded from cache selections.")
                    .font(.ui(12.5)).foregroundStyle(Theme.mutedForeground))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.safe.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.safe.opacity(0.2), lineWidth: 1))
        }
    }
}

private struct CacheGroupRow: View {
    @EnvironmentObject var model: AppModel
    let group: CacheGroup
    let expanded: Bool
    let toggleExpanded: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                CheckBox(isOn: model.cacheSelection.contains(group.id)) {
                    if model.cacheSelection.contains(group.id) { model.cacheSelection.remove(group.id) }
                    else { model.cacheSelection.insert(group.id) }
                }
                Button(action: toggleExpanded) {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(group.name).font(.ui(13, .medium)).foregroundStyle(Theme.foreground)
                            Text("\(group.detail) · \(group.items.count) folder\(group.items.count == 1 ? "" : "s")")
                                .font(.ui(11.5)).foregroundStyle(Theme.mutedForeground)
                        }
                        Spacer()
                        Image(systemName: "chevron.down").font(.ui(10, .semibold)).foregroundStyle(Theme.mutedForeground)
                            .rotationEffect(.degrees(expanded ? 180 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                SafetyBadge(safety: group.safety)
                Text(formatBytes(group.size)).font(.ui(13, .medium).monospacedDigit()).foregroundStyle(Theme.foreground)
                    .frame(width: 80, alignment: .trailing)
            }
            .padding(.horizontal, 16)
            .frame(height: 58)

            if expanded {
                VStack(spacing: 4) {
                    ForEach(group.items.prefix(100)) { item in
                        HStack {
                            Text(item.path).font(.ui(11.5)).foregroundStyle(Theme.mutedForeground)
                                .lineLimit(1).truncationMode(.middle).help(item.path)
                            Spacer()
                            Text(formatBytes(item.size)).font(.ui(11.5).monospacedDigit()).foregroundStyle(Theme.foreground)
                            IconButton(symbol: "magnifyingglass", help: "Reveal in Finder") { model.reveal(item.url) }
                        }
                    }
                    if group.items.count > 100 {
                        Text("and \(group.items.count - 100) more…").font(.ui(11.5)).foregroundStyle(Theme.mutedForeground)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .padding(.leading, 28)
                .background(Theme.muted.opacity(0.45))
            }
        }
    }
}
