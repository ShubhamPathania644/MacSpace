import AppKit
import SwiftUI

struct RootView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            HeaderBar()
            HStack(spacing: 0) {
                Sidebar().frame(width: 236)
                Rectangle().fill(Theme.border).frame(width: 1)
                page
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.windowShell)
            }
        }
        .background(Theme.windowShell)
        .ignoresSafeArea()
        .sheet(item: $model.review) { _ in ReviewSheet().environmentObject(model) }
        .onAppear {
            NSApp.windows.forEach { $0.isMovableByWindowBackground = false }
            let selfTestDirs = SelfTest.enabled ? SelfTest.prepare() : []
            if !model.hasScanned && !model.isScanning && !CommandLine.arguments.contains("--no-scan") { model.scanAll() }
            if SelfTest.enabled { SelfTest.run(model: model, dirs: selfTestDirs) }
            if ClickTest.enabled { ClickTest.run(model: model) }
            if let folder = Snapshot.outputFolder { Snapshot.run(model: model, folder: folder) }
        }
    }

    @ViewBuilder private var page: some View {
        switch model.screen {
        case .overview: OverviewPage()
        case .systemData: SystemDataPage()
        case .storage: StorageAnalyzerPage()
        case .apps: AppCleanupPage()
        case .caches: CacheCleanerPage()
        case .largeFiles: LargeFilesPage()
        case .duplicates: DuplicatesPage()
        case .history: HistoryPage()
        case .settings: SettingsPage()
        }
    }
}

/// Window header: room for the traffic lights, the title, appearance and settings buttons.
struct HeaderBar: View {
    @EnvironmentObject var model: AppModel
    @AppStorage(Prefs.appearance) private var appearance = "system"
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            WindowDragArea()
            HStack(spacing: 8) {
                LogoTile(size: 20)
                (Text("MacSpace ").foregroundStyle(Theme.foreground) + Text("· \(model.screen.rawValue)"))
                    .font(.ui(12, .medium))
                    .foregroundStyle(Theme.mutedForeground)
            }
            .allowsHitTesting(false)
            HStack(spacing: 2) {
                Spacer()
                IconButton(symbol: scheme == .dark ? "sun.max" : "moon",
                           help: scheme == .dark ? "Light appearance" : "Dark appearance") {
                    appearance = scheme == .dark ? "light" : "dark"
                }
                IconButton(symbol: "gearshape", help: "Settings") { model.screen = .settings }
            }
            .padding(.trailing, 12)
        }
        .frame(height: 48)
        .background(Theme.windowShell)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.border).frame(height: 1) }
    }
}

/// Lets the custom header move the window like a normal title bar (double-click zooms).
struct WindowDragArea: NSViewRepresentable {
    final class DragView: NSView {
        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 { window?.performZoom(nil) } else { window?.performDrag(with: event) }
        }
    }

    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

struct Sidebar: View {
    @EnvironmentObject var model: AppModel

    private var sections: [String] {
        var seen = Set<String>()
        return Screen.allCases.map(\.section).filter { seen.insert($0).inserted }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                LogoTile(size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text("MacSpace").font(.ui(13, .semibold)).foregroundStyle(Theme.foreground)
                    Text("Storage Utility").font(.ui(10)).foregroundStyle(Theme.mutedForeground)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .padding(.bottom, 14)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(sections, id: \.self) { section in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(section)
                                .font(.ui(10, .semibold)).tracking(0.5)
                                .foregroundStyle(Theme.mutedForeground)
                                .padding(.horizontal, 8)
                                .padding(.bottom, 4)
                            ForEach(Screen.allCases.filter { $0.section == section }) { screen in
                                NavItem(screen: screen)
                            }
                        }
                    }
                }
            }
            .scrollIndicators(.never)

            YourMacPanel()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 12)
        .background(Theme.sidebar)
    }
}

private struct NavItem: View {
    @EnvironmentObject var model: AppModel
    let screen: Screen
    @State private var hovering = false

    var body: some View {
        let active = model.screen == screen
        Button {
            model.screen = screen
        } label: {
            HStack(spacing: 10) {
                Image(systemName: screen.icon)
                    .font(.ui(13))
                    .frame(width: 18)
                    .foregroundStyle(active ? Theme.primary : Theme.mutedForeground)
                Text(screen.rawValue).font(.ui(12.5, .medium)).lineLimit(1)
                Spacer(minLength: 0)
                badge
            }
            .foregroundStyle(active ? Theme.foreground : Theme.sidebarForeground)
            .padding(.horizontal, 8)
            .frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 6)
                .fill(active ? Theme.sidebarAccent : hovering ? Theme.sidebarAccent.opacity(0.5) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(screen.rawValue)
    }

    @ViewBuilder private var badge: some View {
        if screen == .duplicates && model.isFindingDuplicates || screen == .overview && model.isScanning {
            ProgressView().controlSize(.mini)
        }
    }
}

private struct YourMacPanel: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("YOUR MAC").font(.ui(10, .semibold)).tracking(0.5).foregroundStyle(Theme.mutedForeground)
            HStack(spacing: 10) {
                Image(systemName: "laptopcomputer")
                    .font(.ui(14))
                    .foregroundStyle(Theme.mutedForeground)
                    .frame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Theme.muted))
                VStack(alignment: .leading, spacing: 1) {
                    Text(model.device.model).font(.ui(12, .medium)).foregroundStyle(Theme.foreground)
                    Text(model.device.detail).font(.ui(10.5)).foregroundStyle(Theme.mutedForeground).lineLimit(1)
                }
            }
            VStack(spacing: 6) {
                HStack {
                    Text(model.disk.name)
                    Spacer()
                    Text("\(formatGB(model.disk.used)) GB")
                }
                .font(.ui(11))
                .foregroundStyle(Theme.mutedForeground)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.diskFree)
                        Capsule().fill(Theme.primary)
                            .frame(width: geo.size.width * Double(model.disk.used) / Double(max(model.disk.total, 1)))
                    }
                }
                .frame(height: 5)
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 14)
        .overlay(alignment: .top) { Rectangle().fill(Theme.border).frame(height: 1) }
        .padding(.top, 12)
    }
}
