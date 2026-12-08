import SwiftUI

struct AppCleanupPage: View {
    @EnvironmentObject var model: AppModel
    @State private var search = ""

    private var rows: [InstalledApp] {
        let list = (model.leftoverApp.map { [$0] } ?? []) + model.apps
        guard !search.isEmpty else { return list }
        return list.filter { $0.name.localizedCaseInsensitiveContains(search) || ($0.bundleID ?? "").localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        Page {
            PageHeader(eyebrow: "Installed apps · Review", title: "Application Cleanup",
                       description: "See each app's footprint and the related files it leaves behind.") {
                SearchField(text: $search, placeholder: "Search apps").frame(width: 220)
            }
            StatusBanner()
            ScanProgress()

            HStack(alignment: .top, spacing: 16) {
                appTable.frame(maxWidth: .infinity)
                if let app = model.selectedApp {
                    AppDetailPanel(app: app).frame(width: 360)
                }
            }

            InfoBanner(icon: "info.circle", text: Text("Files in Application Support and Containers may include documents or settings. Review each location before removing it. Removed items go to the Trash unless you choose otherwise."))
                .padding(.top, 18)
        }
    }

    private var appTable: some View {
        TableCard {
            HStack(spacing: 12) {
                Text("Application").frame(maxWidth: .infinity, alignment: .leading)
                Text("App size").frame(width: 80, alignment: .trailing)
                Text("Related data").frame(width: 90, alignment: .trailing)
                Text("Last used").frame(width: 100, alignment: .trailing)
            }
        } rows: {
            if model.apps.isEmpty {
                EmptyState(icon: "shippingbox", text: model.isScanning ? "Inspecting your applications…" : "Run a scan to list your applications.")
            }
            ForEach(rows) { app in
                AppRow(app: app, selected: model.selectedAppID == app.id) {
                    model.selectedAppID = app.id
                    model.appSelection = []
                }
                RowDivider()
            }
        }
    }
}

private struct AppRow: View {
    let app: InstalledApp
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    private var isLeftovers: Bool { app.id == AppModel.leftoversID }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                HStack(spacing: 10) {
                    if isLeftovers {
                        IconTile(symbol: "puzzlepiece.extension", size: 30, tint: Theme.review)
                    } else {
                        AppIconView(url: app.url, size: 30)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(app.name).font(.ui(13, .medium)).foregroundStyle(Theme.foreground).lineLimit(1)
                        Text(isLeftovers ? "\(app.related.count) items from apps that are no longer installed" : tildePath(app.url.path))
                            .font(.ui(11)).foregroundStyle(Theme.mutedForeground).lineLimit(1).truncationMode(.middle)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(isLeftovers ? "—" : formatBytes(app.appSize)).frame(width: 80, alignment: .trailing)
                Text(formatBytes(app.relatedSize)).frame(width: 90, alignment: .trailing)
                Text(isLeftovers ? "—" : formatDate(app.lastUsed)).frame(width: 100, alignment: .trailing)
                    .foregroundStyle(Theme.mutedForeground)
            }
            .font(.ui(12.5).monospacedDigit())
            .foregroundStyle(Theme.foreground)
            .padding(.horizontal, 16)
            .frame(height: 52)
            .background(selected ? Theme.primary.opacity(0.07) : hovering ? Theme.accent.opacity(0.5) : .clear)
            .overlay(alignment: .leading) {
                if selected { Rectangle().fill(Theme.primary).frame(width: 2) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

private struct AppDetailPanel: View {
    @EnvironmentObject var model: AppModel
    let app: InstalledApp

    private var items: [CleanupItem] { model.items(for: app) }
    private var selectedItems: [CleanupItem] { items.filter { model.appSelection.contains($0.id) } }
    private var isLeftovers: Bool { app.id == AppModel.leftoversID }
    private var running: Bool { !isLeftovers && AppInventory.isRunning(app) }

    var body: some View {
        Card {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(isLeftovers ? "Leftover files" : "Selected application")
                        .font(.ui(11, .medium)).foregroundStyle(Theme.mutedForeground)
                    Text(app.name).font(.ui(17, .semibold)).foregroundStyle(Theme.foreground)
                    if let id = app.bundleID {
                        Text(id).font(.ui(11)).foregroundStyle(Theme.mutedForeground)
                    }
                }
                Spacer()
                Text(formatBytes(isLeftovers ? app.relatedSize : app.appSize + app.relatedSize))
                    .font(.ui(12, .medium))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 4).fill(Theme.muted))
            }
            .padding(.bottom, 14)

            HStack {
                Text("Related locations · select items to remove").font(.ui(11.5)).foregroundStyle(Theme.mutedForeground)
                Spacer()
                Button(selectedItems.count == selectableItems.count && !selectableItems.isEmpty ? "None" : "All") {
                    if selectedItems.count == selectableItems.count {
                        model.appSelection = []
                    } else {
                        model.appSelection = Set(selectableItems.map(\.id))
                    }
                }
                .buttonStyle(.ghostCompact)
            }
            .padding(.bottom, 6)

            if running {
                Label("\(app.name) is open. Quit it before removing the app.", systemImage: "exclamationmark.triangle")
                    .font(.ui(12)).foregroundStyle(Theme.review).padding(.bottom, 8)
            }

            VStack(spacing: 0) {
                ForEach(items) { item in
                    let disabled = item.kind == .app && running
                    HStack(alignment: .top, spacing: 10) {
                        CheckBox(isOn: model.appSelection.contains(item.id), disabled: disabled) {
                            if model.appSelection.contains(item.id) { model.appSelection.remove(item.id) }
                            else { model.appSelection.insert(item.id) }
                        }
                        .padding(.top, 2)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).font(.ui(12.5, .medium)).foregroundStyle(Theme.foreground)
                                .lineLimit(1).truncationMode(.middle).help(item.name)
                            Text(item.path).font(.ui(11)).foregroundStyle(Theme.mutedForeground)
                                .lineLimit(1).truncationMode(.middle).help(item.path)
                        }
                        Spacer(minLength: 6)
                        Text(formatBytes(item.size)).font(.ui(12).monospacedDigit()).foregroundStyle(Theme.foreground)
                    }
                    .padding(.vertical, 8)
                    .contextMenu { Button("Reveal in Finder") { model.reveal(item.url) } }
                    RowDivider()
                }
                if items.isEmpty {
                    Text("No related files found.").font(.ui(12)).foregroundStyle(Theme.mutedForeground).padding(.vertical, 10)
                }
            }

            VStack(spacing: 10) {
                HStack {
                    Text("Selected for removal").font(.ui(12.5)).foregroundStyle(Theme.mutedForeground)
                    Spacer()
                    Text(formatBytes(selectedItems.totalSize)).font(.ui(13, .semibold)).foregroundStyle(Theme.foreground)
                }
                Button {
                    let removesApp = selectedItems.contains { $0.kind == .app }
                    model.startReview(ReviewRequest(
                        title: removesApp ? "Uninstall \(app.name)?" : "Review associated files",
                        detail: "\(selectedItems.count) selected location\(selectedItems.count == 1 ? "" : "s") for \(app.name).",
                        items: selectedItems,
                        historyName: isLeftovers ? "Leftovers of removed apps" : removesApp ? "Uninstalled \(app.name)" : "\(app.name) associated files"))
                } label: {
                    Label("Review selected files", systemImage: "eye").frame(maxWidth: .infinity)
                }
                .buttonStyle(.primary)
                .disabled(selectedItems.isEmpty)
            }
            .padding(.top, 14)
        }
    }

    private var selectableItems: [CleanupItem] {
        items.filter { !($0.kind == .app && running) }
    }
}
