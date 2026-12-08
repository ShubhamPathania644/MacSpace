import SwiftUI

struct StorageAnalyzerPage: View {
    @EnvironmentObject var model: AppModel
    @State private var search = ""
    @State private var sort = "Largest first"

    private var location: AnalyzerLocation { model.analyzerPath.last ?? .root }

    private var entries: [AnalyzerEntry] {
        let all = model.analyzerEntries(for: location) ?? []
        guard !search.isEmpty else { return all }
        return all.filter { $0.name.localizedCaseInsensitiveContains(search) }
    }

    private var selected: AnalyzerEntry? {
        entries.first { $0.id == model.analyzerSelectedID }
    }

    var body: some View {
        Page {
            PageHeader(eyebrow: "\(model.disk.name) · Browse", title: "Storage Analyzer",
                       description: "Explore a visual map of the largest areas on your disk. Double-click a tile to open it.") {
                Button { model.reveal(selected?.url ?? currentURL) } label: { Label("Reveal in Finder", systemImage: "folder") }
                    .buttonStyle(.outline)
                    .disabled((selected?.url ?? currentURL) == nil)
            }
            StatusBanner()

            HStack {
                breadcrumb
                Spacer()
                SearchField(text: $search, placeholder: "Search folders").frame(width: 220)
                FilterMenu(selection: $sort, options: ["Largest first", "Name"], width: 140)
            }
            .padding(.bottom, 14)

            HStack(alignment: .top, spacing: 16) {
                mapCard.frame(maxWidth: .infinity)
                DetailPanel(entry: selected, location: location, sort: sort).frame(width: 320)
            }

            FootNote(text: "Sizes are measured live from your disk. Folders macOS protects may be partly counted.")
        }
        .onAppear { model.loadAnalyzer(location) }
        .onChange(of: location) { _, newValue in
            model.loadAnalyzer(newValue)
            model.analyzerSelectedID = nil
            search = ""
        }
    }

    private var currentURL: URL? {
        if case .folder(let url) = location { return url }
        return nil
    }

    private var breadcrumb: some View {
        HStack(spacing: 4) {
            ForEach(Array(model.analyzerPath.enumerated()), id: \.offset) { index, loc in
                if index > 0 {
                    Image(systemName: "chevron.right").font(.ui(10, .semibold)).foregroundStyle(Theme.mutedForeground)
                }
                Button {
                    model.analyzerPath = Array(model.analyzerPath.prefix(index + 1))
                } label: {
                    if index == 0 { Label(model.disk.name, systemImage: "internaldrive") } else { Text(loc.title) }
                }
                .buttonStyle(.ghostCompact)
                .disabled(index == model.analyzerPath.count - 1)
            }
        }
    }

    private var mapCard: some View {
        Card {
            SectionHeader(title: "Disk map", detail: "Tile area represents approximate space used.")
            Group {
                if !model.hasScanned && location == .root {
                    EmptyState(icon: "internaldrive", text: model.isScanning ? "Measuring your disk…" : "Run a scan to map your disk.")
                } else if model.analyzerLoading.contains(location.key) {
                    VStack(spacing: 10) {
                        ProgressView()
                        Text("Measuring \(location.title)…").font(.ui(12)).foregroundStyle(Theme.mutedForeground)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if entries.isEmpty {
                    EmptyState(icon: "folder", text: search.isEmpty ? "This folder is empty or can't be read." : "No matching folders.")
                } else {
                    TreemapView(entries: tiles, selectedID: model.analyzerSelectedID) { entry in
                        model.analyzerSelectedID = entry.id
                    } onOpen: { entry in
                        if let target = entry.target { model.analyzerPath.append(target) }
                    }
                }
            }
            .frame(height: 440)

            HStack {
                Text("Double-click a folder to open it")
                Spacer()
                Text("\(entries.count.formatted()) items")
                Text("·")
                Text("\(formatBytes(entries.reduce(0) { $0 + $1.size })) used")
            }
            .font(.ui(11.5))
            .foregroundStyle(Theme.mutedForeground)
            .padding(.top, 12)
        }
    }

    /// Largest 30 entries, the rest grouped into one tile.
    private var tiles: [AnalyzerEntry] {
        let sorted = entries.sorted { $0.size > $1.size }
        guard sorted.count > 30 else { return sorted }
        let rest = sorted.dropFirst(29)
        return Array(sorted.prefix(29)) + [AnalyzerEntry(id: "rest", name: "\(rest.count) smaller items",
                                                         size: rest.reduce(0) { $0 + $1.size }, url: nil,
                                                         target: nil, color: Theme.diskOther)]
    }
}

struct TreemapView: View {
    let entries: [AnalyzerEntry]
    let selectedID: String?
    let onSelect: (AnalyzerEntry) -> Void
    let onOpen: (AnalyzerEntry) -> Void

    var body: some View {
        GeometryReader { geo in
            let rects = Treemap.layout(entries.map { Double(max($0.size, 1)) }, in: CGRect(origin: .zero, size: geo.size))
            ZStack(alignment: .topLeading) {
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    let r = rects[index].insetBy(dx: 2, dy: 2)
                    tile(entry, index: index, size: r.size)
                        .frame(width: max(r.width, 0), height: max(r.height, 0))
                        .offset(x: r.minX, y: r.minY)
                }
            }
        }
    }

    private func tile(_ entry: AnalyzerEntry, index: Int, size: CGSize) -> some View {
        let color = entry.color ?? Theme.tilePalette[index % Theme.tilePalette.count]
        let isSelected = entry.id == selectedID
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 6).fill(color.opacity(isSelected ? 1 : 0.82))
            if size.width > 60 && size.height > 34 {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        if entry.target != nil { Image(systemName: "folder.fill").font(.ui(10)) }
                        Text(entry.name).font(.ui(12, .semibold)).lineLimit(1)
                    }
                    Text(formatBytes(entry.size)).font(.ui(11)).opacity(0.9)
                }
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.25), radius: 1, y: 0.5)
                .padding(8)
            }
            if isSelected {
                RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.foreground, lineWidth: 2)
            }
        }
        .contentShape(Rectangle())
        .help("\(entry.name) · \(formatBytes(entry.size))")
        .gesture(TapGesture(count: 2).onEnded { onOpen(entry) }.exclusively(before: TapGesture().onEnded { onSelect(entry) }))
    }
}

private struct DetailPanel: View {
    @EnvironmentObject var model: AppModel
    let entry: AnalyzerEntry?
    let location: AnalyzerLocation
    let sort: String

    var body: some View {
        Card {
            if let entry {
                SectionHeader(title: entry.name, detail: entry.url.map { tildePath($0.path) } ?? entry.note ?? "Area of \(model.disk.name)")
                VStack(alignment: .leading, spacing: 3) {
                    Text("Estimated size").font(.ui(11.5)).foregroundStyle(Theme.mutedForeground)
                    Text(formatBytes(entry.size)).font(.ui(26, .semibold)).foregroundStyle(Theme.foreground)
                }
                .padding(.bottom, 14)

                if let target = entry.target {
                    contents(of: target)
                } else if let note = entry.note {
                    Text(note).font(.ui(12.5)).foregroundStyle(Theme.mutedForeground).padding(.bottom, 12)
                }

                VStack(spacing: 8) {
                    if let target = entry.target {
                        Button { model.analyzerPath.append(target) } label: {
                            Label("Open", systemImage: "arrow.down.right.circle").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.primary)
                    }
                    Button { model.reveal(entry.url) } label: {
                        Label("Reveal in Finder", systemImage: "folder").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.outline)
                    .disabled(entry.url == nil)
                    if let url = entry.url, let kind = removableKind(url) {
                        Button {
                            let item = CleanupItem.file(url, safety: .review, kind: kind,
                                                        measure: Measurement(size: entry.size, files: 1, modified: nil))
                            model.startReview(ReviewRequest(title: "Remove \(entry.name)?",
                                                            detail: tildePath(url.path) + (kind == .file ? "" : " · needs your administrator password if macOS asks"),
                                                            items: [item],
                                                            historyName: "Storage Analyzer · \(entry.name)"))
                        } label: {
                            Label(kind == .app ? "Uninstall…" : "Remove…", systemImage: "trash").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.ghost)
                    }
                }
                .padding(.top, 6)
            } else {
                SectionHeader(title: location.title, detail: "Select a tile to see its details.")
                VStack(alignment: .leading, spacing: 3) {
                    Text("Total").font(.ui(11.5)).foregroundStyle(Theme.mutedForeground)
                    Text(formatBytes((model.analyzerEntries(for: location) ?? []).reduce(0) { $0 + $1.size }))
                        .font(.ui(26, .semibold)).foregroundStyle(Theme.foreground)
                }
                .padding(.bottom, 14)
                list(model.analyzerEntries(for: location) ?? [])
            }
        }
    }

    private func removableKind(_ url: URL) -> ItemKind? {
        if Safety.isRemovable(url) { return .file }
        if Safety.isRemovableApp(url) { return .app }
        if Safety.isAdminRemovable(url) { return .system }
        return nil
    }

    @ViewBuilder private func contents(of target: AnalyzerLocation) -> some View {
        if let children = model.analyzerEntries(for: target) {
            list(children)
        } else {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Measuring contents…").font(.ui(12)).foregroundStyle(Theme.mutedForeground)
            }
            .padding(.bottom, 12)
            .onAppear { model.loadAnalyzer(target) }
        }
    }

    private func list(_ items: [AnalyzerEntry]) -> some View {
        let ordered = sort == "Name" ? items.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
                                     : items.sorted { $0.size > $1.size }
        return VStack(spacing: 2) {
            ForEach(ordered.prefix(8)) { child in
                HStack(spacing: 8) {
                    Image(systemName: child.target != nil ? "folder" : "doc").font(.ui(12)).foregroundStyle(Theme.mutedForeground)
                        .frame(width: 16)
                    Text(child.name).font(.ui(12.5)).foregroundStyle(Theme.foreground).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 6)
                    Text(formatBytes(child.size)).font(.ui(12).monospacedDigit()).foregroundStyle(Theme.mutedForeground)
                }
                .padding(.vertical, 5)
            }
            if ordered.count > 8 {
                Text("+ \(ordered.count - 8) more").font(.ui(11.5)).foregroundStyle(Theme.mutedForeground)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 2)
            }
        }
        .padding(.bottom, 12)
    }
}
