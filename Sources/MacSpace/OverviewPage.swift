import SwiftUI

struct OverviewPage: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Page {
            PageHeader(eyebrow: "\(model.disk.name) · Overview", title: "Storage overview",
                       description: "A clearer picture of what's using space on your Mac.") {
                HStack(spacing: 8) {
                    ScanButton(style: model.hasScanned ? .outline : .primary)
                    if model.hasScanned {
                        Button { model.cleanSafeItems() } label: {
                            Label("Clean Up \(formatBytes(model.safeItems.totalSize))", systemImage: "trash")
                        }
                        .buttonStyle(.primary)
                        .disabled(model.safeItems.isEmpty || model.isScanning)
                        .help("Delete every item marked Safe to Clean")
                    }
                }
            }
            StatusBanner()
            ScanProgress()

            HStack(alignment: .top, spacing: 16) {
                DiskCard().frame(maxWidth: .infinity)
                InsightsCard().frame(width: 320)
            }
            .fixedSize(horizontal: false, vertical: true)

            QuickActions().padding(.top, 28)

            HStack {
                Label("\(model.device.model) · \(model.device.detail)", systemImage: "laptopcomputer")
                Spacer()
                Label(model.lastScan.map { "Live data · scanned \($0.formatted(date: .omitted, time: .shortened))" }
                      ?? "Live data · not scanned yet", systemImage: "info.circle")
            }
            .font(.ui(12))
            .foregroundStyle(Theme.mutedForeground)
            .padding(.top, 28)
        }
    }
}

private struct DiskCard: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Card {
            SectionHeader(title: model.disk.name,
                          detail: "\(formatGB(model.disk.total)) GB SSD · \(model.device.osVersion)") {
                Button { model.screen = .storage } label: {
                    HStack(spacing: 4) { Text("Details"); Image(systemName: "chevron.right").font(.ui(10, .semibold)) }
                }
                .buttonStyle(.ghostCompact)
            }
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    (Text(formatGB(model.disk.used)).font(.ui(32, .semibold)).foregroundStyle(Theme.foreground)
                     + Text(" GB used").font(.ui(15)).foregroundStyle(Theme.mutedForeground))
                    Text("of \(formatGB(model.disk.total)) GB total").font(.ui(12)).foregroundStyle(Theme.mutedForeground)
                }
                Spacer()
                (Text("\(formatGB(model.disk.available)) GB").font(.ui(14, .semibold)).foregroundStyle(Theme.foreground)
                 + Text(" available").font(.ui(13)).foregroundStyle(Theme.mutedForeground))
            }
            .padding(.bottom, 16)

            StorageBar(segments: model.storageSegments, total: model.disk.total)
                .frame(height: 14)
                .padding(.bottom, 16)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .leading), count: 4),
                      alignment: .leading, spacing: 10) {
                ForEach(model.storageSegments) { s in
                    HStack(spacing: 7) {
                        Circle().fill(s.color).frame(width: 8, height: 8)
                        Text(s.name).font(.ui(12)).foregroundStyle(Theme.foreground).lineLimit(1)
                        Text(formatBytes(s.size)).font(.ui(12)).foregroundStyle(Theme.mutedForeground).lineLimit(1)
                    }
                }
            }
        }
    }
}

struct StorageBar: View {
    let segments: [StorageSegment]
    let total: Int64

    var body: some View {
        GeometryReader { geo in
            let gaps = CGFloat(max(segments.count - 1, 0)) * 2
            HStack(spacing: 2) {
                ForEach(segments) { s in
                    Rectangle()
                        .fill(s.color)
                        .frame(width: max(0, (geo.size.width - gaps) * Double(s.size) / Double(max(total, 1))))
                        .help("\(s.name): \(formatBytes(s.size))")
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }
}

private struct InsightsCard: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                Label("STORAGE INSIGHTS", systemImage: "sparkles")
                    .font(.ui(11, .medium)).tracking(0.4)
                    .foregroundStyle(Theme.mutedForeground)
                    .padding(.bottom, 14)
                if model.hasScanned {
                    Text(formatBytes(model.recoverableSize)).font(.ui(36, .semibold)).foregroundStyle(Theme.foreground)
                    Text("potentially recoverable").font(.ui(13)).foregroundStyle(Theme.mutedForeground).padding(.top, 2)
                } else {
                    Text("—").font(.ui(36, .semibold)).foregroundStyle(Theme.foreground)
                    Text(model.isScanning ? "scanning your Mac…" : "run a scan to see what you can recover")
                        .font(.ui(13)).foregroundStyle(Theme.mutedForeground).padding(.top, 2)
                }
                Spacer(minLength: 24)
                VStack(spacing: 11) {
                    row("Application caches", model.hasScanned ? formatBytes(model.cacheInsight) : "—", .caches)
                    row("Temporary files", model.hasScanned ? formatBytes(model.results[.temporary].totalSize) : "—", .systemData)
                    row("Large files over 500 MB", model.hasScanned ? "\(model.largeItems.count) found" : "—", .largeFiles)
                    row("Application leftovers", model.hasScanned ? formatBytes(model.results[.leftovers].totalSize) : "—", .apps)
                }
                .padding(.top, 16)
                .overlay(alignment: .top) { Rectangle().fill(Theme.border).frame(height: 1) }
            }
        }
    }

    private func row(_ label: String, _ value: String, _ target: Screen) -> some View {
        Button { model.screen = target } label: {
            HStack {
                Text(label).foregroundStyle(Theme.mutedForeground)
                Spacer()
                Text(value).font(.ui(13, .medium)).foregroundStyle(Theme.foreground)
            }
            .font(.ui(13))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct QuickActions: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "Quick actions", detail: "Choose an area to review.")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                action("Analyze System Data", "Understand what makes up System Data", "waveform.path.ecg") { model.screen = .systemData }
                action("Clean Application Caches", "Review cache files safely", "archivebox") { model.screen = .caches }
                action("Find Large Files", "Browse files over 500 MB", "doc.text.magnifyingglass") { model.screen = .largeFiles }
                action("Review Applications", "Inspect app data and leftovers", "shippingbox") { model.screen = .apps }
                action("Explore Storage", "Browse folders by size", "folder") { model.screen = .storage }
                action("Scan My Mac", "Run a full storage scan", "sparkles") { model.scanAll() }
            }
        }
    }

    private func action(_ title: String, _ detail: String, _ icon: String, _ run: @escaping () -> Void) -> some View {
        QuickActionButton(title: title, detail: detail, icon: icon, action: run)
    }
}

private struct QuickActionButton: View {
    let title: String
    let detail: String
    let icon: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                IconTile(symbol: icon, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.ui(13, .medium)).foregroundStyle(Theme.foreground)
                    Text(detail).font(.ui(11.5)).foregroundStyle(Theme.mutedForeground).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.ui(11, .semibold)).foregroundStyle(Theme.mutedForeground)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 8).fill(hovering ? Theme.accent.opacity(0.6) : Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.border, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
