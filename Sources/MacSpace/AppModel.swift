import AppKit
import SwiftUI

enum Screen: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case systemData = "System Data Analyzer"
    case storage = "Storage Analyzer"
    case apps = "Application Cleanup"
    case caches = "Cache Cleaner"
    case largeFiles = "Large Files"
    case duplicates = "Duplicate Finder"
    case history = "Cleanup History"
    case settings = "Settings"

    var id: String { rawValue }

    var section: String {
        switch self {
        case .overview, .systemData, .storage, .apps, .caches: return "LIBRARY"
        case .largeFiles, .duplicates: return "INSPECT"
        case .history, .settings: return "TOOLS"
        }
    }

    var icon: String {
        switch self {
        case .overview: return "square.grid.2x2"
        case .systemData: return "waveform.path.ecg"
        case .storage: return "internaldrive"
        case .apps: return "shippingbox"
        case .caches: return "archivebox"
        case .largeFiles: return "doc.text.magnifyingglass"
        case .duplicates: return "square.on.square"
        case .history: return "clock.arrow.circlepath"
        case .settings: return "gearshape"
        }
    }
}

/// Space breakdown shown on the Overview bar (Finder-style categories).
struct StorageSegment: Identifiable {
    let name: String
    let size: Int64
    let color: Color
    var id: String { name }
}

@MainActor
final class AppModel: ObservableObject {
    // Navigation & messages
    @Published var screen: Screen = .overview
    @Published var statusMessage: String?

    // Device & disk
    @Published var device = DeviceInfo()
    @Published var disk = DiskInfo.current()
    @Published var apfs = APFSInfo()
    @Published var hasFullDiskAccess = Permissions.hasFullDiskAccess()

    // Scan state
    @Published var isScanning = false
    @Published var scanProgress: Double = 0
    @Published var scanStage = ""
    @Published var lastScan: Date?
    @Published var results = ScanResults()
    @Published var home: Scanner.HomeIndex?
    @Published var applicationsSize: Int64?
    @Published var apps: [InstalledApp] = []

    // Per-screen selections
    @Published var systemSelection: Set<String> = []
    @Published var cacheSelection: Set<String> = []
    @Published var largeSelection: Set<String> = []
    @Published var appSelection: Set<String> = []
    @Published var selectedAppID: String?
    @Published var duplicateSelection: Set<String> = []

    // Duplicate finder
    @Published var duplicateGroups: [DuplicateGroup] = []
    @Published var isFindingDuplicates = false
    @Published var duplicateProgress: Double = 0
    @Published var duplicatesScanned = false

    // Review dialog
    @Published var review: ReviewRequest?
    @Published var reviewPhase: ReviewPhase = .confirm
    private var lastMode: CleanMode = .trash

    // History
    @Published var history: [HistoryEntry] = HistoryStore.load()

    // Storage analyzer
    @Published var analyzerPath: [AnalyzerLocation] = [.root]
    @Published var analyzerSelectedID: String?
    @Published var analyzerEntries: [String: [AnalyzerEntry]] = [:]
    @Published var analyzerLoading: Set<String> = []

    init() {
        Task {
            let info = await Task.detached { (DeviceInfo.load(), APFSInfo.load()) }.value
            device = info.0
            apfs = info.1
        }
    }

    // MARK: - Scan

    var hasScanned: Bool { lastScan != nil }

    func scanAll() {
        guard !isScanning else { return }
        isScanning = true
        statusMessage = nil
        scanProgress = 0.03
        scanStage = "Checking installed apps…"
        hasFullDiskAccess = Permissions.hasFullDiskAccess()
        systemSelection = []; cacheSelection = []; largeSelection = []; appSelection = []; duplicateSelection = []
        duplicateGroups = []; duplicatesScanned = false
        analyzerEntries = [:]

        let showHidden = Prefs.showHiddenItems
        let duplicateMinimum = Prefs.duplicateMinimumBytes

        Task {
            let base = await Task.detached { (InstalledApps.load(), APFSInfo.load()) }.value
            let installed = base.0
            apfs = base.1
            scanProgress = 0.08
            scanStage = "Scanning Library, home folder and apps…"

            enum Piece {
                case part(LibraryPart, [CleanupItem])
                case home(Scanner.HomeIndex)
                case applications(Int64)
                case apps([InstalledApp])
            }
            let apfsInfo = apfs
            var fresh = ScanResults()
            await withTaskGroup(of: Piece.self) { group in
                for part in LibraryPart.allCases {
                    group.addTask { await Task.detached { .part(part, Scanner.scan(part, installed: installed, apfs: apfsInfo)) }.value }
                }
                group.addTask {
                    await Task.detached {
                        .home(Scanner.indexHome(showHidden: showHidden, duplicateMinimum: duplicateMinimum) { folder in
                            Task { @MainActor in self.scanStage = "Measuring ~/\(folder)…" }
                        })
                    }.value
                }
                group.addTask {
                    await Task.detached {
                        .applications(["/Applications", Safety.home + "/Applications"]
                            .map { SizeCalculator.measure(URL(fileURLWithPath: $0)).size }.reduce(0, +))
                    }.value
                }
                group.addTask {
                    await Task.detached {
                        let urls = AppInventory.appURLs()
                        return .apps(await withTaskGroup(of: InstalledApp.self) { g in
                            for url in urls { g.addTask { AppInventory.inspect(url) } }
                            var list: [InstalledApp] = []
                            for await app in g { list.append(app) }
                            return list
                        })
                    }.value
                }

                let total = Double(LibraryPart.allCases.count + 3)
                var done = 0.0
                for await piece in group {
                    done += 1
                    scanProgress = 0.08 + 0.92 * done / total
                    switch piece {
                    case .part(let part, let items): fresh[part] = items; results[part] = items
                    case .home(let index): home = index
                    case .applications(let size): applicationsSize = size
                    case .apps(let list): apps = list.sorted { $0.appSize + $0.relatedSize > $1.appSize + $1.relatedSize }
                    }
                }
            }
            results = fresh
            // Pre-select everything that is safe to clean, so one click cleans it.
            systemSelection = Set(safeItems.map(\.id))
            cacheSelection = Set(cacheGroups.filter { $0.safety == .safe }.map(\.id))
            if selectedAppID == nil || !apps.contains(where: { $0.id == selectedAppID }) {
                selectedAppID = leftoverApp != nil ? AppModel.leftoversID : apps.first?.id
            }
            disk = DiskInfo.current()
            lastScan = Date()
            isScanning = false
            scanProgress = 1
            statusMessage = "Scan complete · \(formatBytes(recoverableSize)) ready for review"
        }
    }

    // MARK: - Derived data

    /// Items rated Safe to Clean (caches, logs, developer caches, temp files).
    var safeItems: [CleanupItem] {
        systemCategories.flatMap(\.items).filter { $0.isSelectable && $0.safety == .safe && $0.kind == .file }
    }

    /// One-click cleanup of every Safe to Clean item.
    func cleanSafeItems() {
        let items = safeItems
        startReview(ReviewRequest(
            title: "Clean up \(formatBytes(items.totalSize))?",
            detail: "\(items.count) caches, logs, developer caches and temporary files. Apps rebuild them when needed. Quit Chrome, Slack and other open apps first for the best result.",
            items: items, historyName: "Quick cleanup"))
    }

    var recoverableSize: Int64 {
        systemCategories.flatMap(\.items).filter(\.isSelectable).totalSize
    }

    var cacheInsight: Int64 { results[.caches].totalSize + results[.webCaches].totalSize }
    var largeItems: [CleanupItem] {
        ((home?.large ?? []) + results[.backups].filter { $0.size >= Scanner.largeFileMinimum }
            .map { var i = $0; i.detail = "Device backup"; return i })
        .sorted { $0.size > $1.size }
    }

    var systemCategories: [SystemCategory] {
        [
            SystemCategory(id: "caches", name: "Application Caches", icon: "archivebox", location: "~/Library/Caches",
                           safety: .safe, items: results[.caches]),
            SystemCategory(id: "web", name: "Browser & App Web Caches", icon: "globe",
                           location: "~/Library/Application Support/*/Cache", safety: .safe, items: results[.webCaches]),
            SystemCategory(id: "dev", name: "Developer Data", icon: "chevron.left.forwardslash.chevron.right",
                           location: "~/Library/Developer, ~/.npm, ~/.cache", safety: .safe, items: results[.developer]),
            SystemCategory(id: "logs", name: "Application Logs", icon: "doc.text", location: "~/Library/Logs",
                           safety: .safe, items: results[.logs]),
            SystemCategory(id: "temp", name: "Temporary Files", icon: "clock", location: tildePath(NSTemporaryDirectory()),
                           safety: .safe, items: results[.temporary]),
            SystemCategory(id: "backups", name: "iOS Device Backups", icon: "iphone",
                           location: "~/Library/Application Support/MobileSync/Backup", safety: .review,
                           items: results[.backups]),
            SystemCategory(id: "leftovers", name: "Application Leftovers", icon: "puzzlepiece.extension",
                           location: "~/Library/Containers, Preferences…", safety: .review, items: results[.leftovers]),
            SystemCategory(id: "trash", name: "Trash", icon: "trash", location: "~/.Trash", safety: .review,
                           items: results[.trash]),
            SystemCategory(id: "snapshots", name: "Time Machine Snapshots", icon: "clock.arrow.circlepath",
                           location: "Local APFS snapshots", safety: .review, items: results[.snapshots]),
            SystemCategory(id: "systemCaches", name: "System Caches", icon: "archivebox.fill", location: "/Library/Caches",
                           safety: .review, items: results[.systemCaches]),
            SystemCategory(id: "systemLogs", name: "System Logs", icon: "doc.text.below.ecg",
                           location: "/Library/Logs, /private/var/log", safety: .review, items: results[.systemLogs]),
            SystemCategory(id: "updates", name: "macOS Update Files", icon: "arrow.down.to.line", location: "/Library/Updates",
                           safety: .review, items: results[.systemUpdates]),
            SystemCategory(id: "vm", name: "Virtual Memory", icon: "memorychip", location: "/private/var/vm",
                           safety: .protected, items: results[.virtualMemory]),
            SystemCategory(id: "system", name: "Protected macOS Files", icon: "lock.shield", location: "/System",
                           safety: .protected, items: results[.systemFiles]),
        ]
    }

    var cacheGroups: [CacheGroup] {
        let caches = results[.caches]
        let web = results[.webCaches]
        var used = Set<String>()
        func take(_ items: [CleanupItem], _ match: (CleanupItem) -> Bool) -> [CleanupItem] {
            let picked = items.filter { !used.contains($0.id) && match($0) }
            picked.forEach { used.insert($0.id) }
            return picked
        }
        let browsers: [(String, String, (CleanupItem) -> Bool)] = [
            ("Safari", "Web cache and website data", { ($0.owner ?? "") == "com.apple.Safari" || $0.owner == "Safari" }),
            ("Google Chrome", "Cached images and files",
             { $0.owner == "Google" && ($0.url == nil || $0.path.contains("Chrome") || $0.path.hasSuffix("Caches/Google")) }),
            ("Firefox", "Cached web content", { ["Firefox", "Mozilla"].contains($0.owner ?? "") }),
            ("Microsoft Edge", "Cached images and files", { ($0.owner ?? "") == "Microsoft Edge" || $0.path.contains("/Microsoft Edge/") }),
            ("Brave", "Cached images and files", { $0.owner == "BraveSoftware" }),
            ("Arc", "Cached images and files", { ["Arc", "company.thebrowser.Browser"].contains($0.owner ?? "") }),
        ]
        var groups: [CacheGroup] = browsers.map { name, detail, match in
            CacheGroup(id: name, name: name, detail: detail, icon: "globe", safety: .safe,
                       items: take(caches + web, match))
        }
        groups.append(CacheGroup(id: "web", name: "App web caches", detail: "Slack, VS Code and other Electron apps",
                                 icon: "app.badge", safety: .safe, items: take(web) { _ in true }))
        groups.append(CacheGroup(id: "apps", name: "Application caches", detail: "Caches from installed apps",
                                 icon: "archivebox", safety: .review, items: take(caches) { _ in true }))
        groups.append(CacheGroup(id: "dev", name: "Developer tools", detail: "Package manager and Xcode build caches",
                                 icon: "hammer", safety: .safe, items: results[.developer].filter { $0.safety == .safe }))
        groups.append(CacheGroup(id: "system", name: "System caches", detail: "/Library/Caches · needs your administrator password",
                                 icon: "lock.open", safety: .review, items: results[.systemCaches]))
        groups.append(CacheGroup(id: "temp", name: "Temporary directories", detail: "Temporary files unused for 3+ days",
                                 icon: "clock", safety: .safe, items: results[.temporary]))
        return groups.filter { !$0.items.isEmpty }
    }

    var storageSegments: [StorageSegment] {
        var segments = [StorageSegment(name: "macOS", size: apfs.macOS, color: Theme.diskSystem)]
        if let home, let apps = applicationsSize {
            let docs = ["Documents", "Desktop", "Downloads"].compactMap { home.topLevel[$0] }.reduce(0, +)
            let photos = home.topLevel["Pictures"] ?? 0
            let other = home.topLevel.filter { !["Documents", "Desktop", "Downloads", "Pictures"].contains($0.key) }
                .values.reduce(0, +)
            let systemData = max(0, disk.used - apfs.macOS - apps - docs - photos - other)
            segments += [
                StorageSegment(name: "System Data", size: systemData, color: Theme.primary),
                StorageSegment(name: "Applications", size: apps, color: Theme.diskApps),
                StorageSegment(name: "Documents", size: docs, color: Theme.diskDocuments),
                StorageSegment(name: "Photos", size: photos, color: Theme.diskPhotos),
                StorageSegment(name: "Other", size: other, color: Theme.diskOther),
            ]
        } else {
            segments.append(StorageSegment(name: "Not yet analyzed", size: max(0, disk.used - apfs.macOS), color: Theme.diskOther))
        }
        segments.append(StorageSegment(name: "Available", size: disk.available, color: Theme.diskFree))
        return segments
    }

    // MARK: - Applications

    static let leftoversID = "leftovers"

    /// Pseudo app collecting files of apps that are no longer installed.
    var leftoverApp: InstalledApp? {
        let items = results[.leftovers]
        guard !items.isEmpty else { return nil }
        return InstalledApp(id: AppModel.leftoversID, name: "Removed apps (leftovers)", bundleID: nil,
                            url: URL(fileURLWithPath: Safety.home + "/Library"), version: nil, appSize: 0,
                            related: items, lastUsed: nil)
    }

    var selectedApp: InstalledApp? {
        if selectedAppID == AppModel.leftoversID { return leftoverApp }
        return apps.first { $0.id == selectedAppID }
    }

    func items(for app: InstalledApp) -> [CleanupItem] {
        app.id == AppModel.leftoversID ? app.related : app.allItems
    }

    // MARK: - Duplicates

    func findDuplicates() {
        guard !isFindingDuplicates else { return }
        guard let candidates = home?.duplicateCandidates else {
            statusMessage = "Run Scan My Mac first so MacSpace can index your files."
            return
        }
        isFindingDuplicates = true
        duplicateProgress = 0
        duplicateSelection = []
        Task {
            let groups = await Task.detached {
                DuplicateFinder.find(candidates) { p in Task { @MainActor in self.duplicateProgress = p } }
            }.value
            duplicateGroups = groups
            duplicatesScanned = true
            isFindingDuplicates = false
            statusMessage = groups.isEmpty ? "No duplicate files found."
                : "Found \(groups.count) groups of identical files · \(formatBytes(groups.reduce(0) { $0 + $1.savings })) possible savings"
        }
    }

    /// Toggles a copy, but never lets every copy of a file be selected.
    func toggleDuplicate(_ copy: CleanupItem, in group: DuplicateGroup) {
        if duplicateSelection.contains(copy.id) {
            duplicateSelection.remove(copy.id)
            return
        }
        let selectedInGroup = group.copies.filter { duplicateSelection.contains($0.id) }.count
        guard selectedInGroup + 1 < group.copies.count else {
            statusMessage = "Keep at least one copy of “\(group.name)”."
            return
        }
        duplicateSelection.insert(copy.id)
    }

    func selectSuggestedDuplicates() {
        duplicateSelection = Set(duplicateGroups.flatMap { g in g.copies.filter { $0.id != g.keepID }.map(\.id) })
    }

    var duplicateSavings: Int64 {
        duplicateGroups.reduce(0) { total, g in
            let n = g.copies.filter { duplicateSelection.contains($0.id) }.count
            return total + Int64(min(n, g.copies.count - 1)) * g.size
        }
    }

    // MARK: - Review & clean

    func startReview(_ request: ReviewRequest) {
        guard !request.items.isEmpty else { return }
        reviewPhase = .confirm
        review = request
    }

    func confirmReview(mode: CleanMode) {
        guard let request = review else { return }
        lastMode = mode
        reviewPhase = .progress
        Task {
            let report = await Task.detached { Cleaner.clean(request.items, mode: mode) }.value
            finish(report, request: request)
        }
    }

    /// Retries failed items as root, after one administrator password prompt.
    func retryWithAdmin(_ previous: CleanReport) {
        guard let request = review else { return }
        let items = previous.retryable
        let mode = lastMode
        reviewPhase = .progress
        Task {
            let retry = await Task.detached { Cleaner.runAdmin(items, mode: mode) }.value
            var merged = previous
            merged.failures.removeAll { $0.item != nil }
            merged.merge(retry)
            finish(retry, request: request, display: merged)
        }
    }

    /// Permanently deletes the items this cleanup just moved to the Trash.
    func emptyFromTrash(_ previous: CleanReport) {
        let trashed = previous.trashed
        reviewPhase = .progress
        Task {
            let result = await Task.detached { Cleaner.purge(trashed) }.value
            var updated = previous
            updated.bytesDeleted += result.freed
            updated.bytesMovedToTrash = max(0, updated.bytesMovedToTrash - result.freed)
            updated.trashed = []
            if result.freed > 0, let i = history.indices.first {
                let e = history[i]
                history[i] = HistoryEntry(id: e.id, name: e.name, bytes: e.bytes, itemCount: e.itemCount, date: e.date, method: "Deleted")
                HistoryStore.save(history)
            }
            if result.failed > 0 {
                updated.failures.append(CleanFailure(name: "Trash", path: "~/.Trash",
                                                     message: "\(result.failed) item(s) could not be emptied from the Trash."))
            }
            disk = DiskInfo.current()
            reviewPhase = .success(updated)
        }
    }

    private func finish(_ report: CleanReport, request: ReviewRequest, display: CleanReport? = nil) {
        apply(report)
        if !report.removed.isEmpty {
            let entry = HistoryEntry(name: request.historyName, bytes: report.totalBytes,
                                     itemCount: report.removed.count, date: Date(),
                                     method: report.bytesMovedToTrash > 0 ? "Moved to Trash" : "Deleted")
            history.insert(entry, at: 0)
            HistoryStore.save(history)
        }
        hasFullDiskAccess = Permissions.hasFullDiskAccess()
        reviewPhase = .success(display ?? report)
    }

    func closeReview() {
        review = nil
        reviewPhase = .confirm
    }

    private func apply(_ report: CleanReport) {
        let ids = report.removed
        results.remove(ids: ids)
        home?.large.removeAll { ids.contains($0.id) }
        home?.duplicateCandidates.removeAll { ids.contains(URL(fileURLWithPath: $0.path).standardizedFileURL.path) }
        for i in duplicateGroups.indices { duplicateGroups[i].copies.removeAll { ids.contains($0.id) } }
        duplicateGroups.removeAll { $0.copies.count < 2 }
        apps.removeAll { ids.contains($0.bundleItem.id) }
        for i in apps.indices { apps[i].related.removeAll { ids.contains($0.id) } }
        if let id = selectedAppID, id != AppModel.leftoversID, !apps.contains(where: { $0.id == id }) {
            selectedAppID = apps.first?.id
        }
        for keyPath in [\AppModel.systemSelection, \.largeSelection, \.appSelection, \.duplicateSelection] {
            self[keyPath: keyPath].subtract(ids)
        }
        cacheSelection = cacheSelection.filter { id in cacheGroups.contains { $0.id == id } }
        analyzerEntries = [:]
        disk = DiskInfo.current()
    }

    func clearHistory() {
        history = []
        HistoryStore.save(history)
    }

    // MARK: - Finder

    func reveal(_ url: URL?) {
        guard let url else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func openFullDiskAccessSettings() {
        NSWorkspace.shared.open(Permissions.fullDiskAccessSettingsURL)
    }

    // MARK: - Storage analyzer

    func analyzerEntries(for location: AnalyzerLocation) -> [AnalyzerEntry]? {
        if location == .root { return rootEntries }
        return analyzerEntries[location.key]
    }

    private var rootEntries: [AnalyzerEntry] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        func url(_ p: String) -> URL { home.appendingPathComponent(p) }
        let otherNames = (self.home?.topLevel.keys.map { $0 } ?? [])
            .filter { !["Documents", "Desktop", "Downloads", "Pictures"].contains($0) }
        let systemDataURLs = [url("Library"), URL(fileURLWithPath: "/Library"), URL(fileURLWithPath: "/opt/homebrew"),
                              URL(fileURLWithPath: "/usr/local")]
            .filter { FileManager.default.fileExists(atPath: $0.path) }
        let targets: [String: AnalyzerLocation] = [
            "System Data": .group("System Data", systemDataURLs),
            "Applications": .folder(URL(fileURLWithPath: "/Applications")),
            "Documents": .group("Documents", ["Documents", "Desktop", "Downloads"].map(url)),
            "Photos": .folder(url("Pictures")),
            "Other": .group("Other", otherNames.map(url)),
        ]
        return storageSegments.enumerated()
            .filter { $0.element.name != "Available" && $0.element.size > 0 }
            .map { i, s in
                AnalyzerEntry(id: "area:" + s.name, name: s.name, size: s.size, url: nil, target: targets[s.name],
                              color: s.color,
                              note: s.name == "macOS" ? "Sealed system volume — managed by macOS." : nil)
            }
    }

    func loadAnalyzer(_ location: AnalyzerLocation) {
        guard location != .root, analyzerEntries[location.key] == nil, !analyzerLoading.contains(location.key) else { return }
        analyzerLoading.insert(location.key)
        let showHidden = Prefs.showHiddenItems
        Task {
            let entries = await Task.detached { AnalyzerEntry.measureChildren(of: location, showHidden: showHidden) }.value
            analyzerEntries[location.key] = entries
            analyzerLoading.remove(location.key)
        }
    }
}
