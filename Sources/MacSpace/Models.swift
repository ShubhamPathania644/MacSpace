import Foundation

// MARK: - Safety

enum SafetyLevel: String, CaseIterable {
    case safe = "Safe to Clean"
    case review = "Requires Review"
    case protected = "Protected System File"

    var symbol: String {
        switch self {
        case .safe: return "checkmark.circle"
        case .review: return "exclamationmark.triangle"
        case .protected: return "lock"
        }
    }

    var sortRank: Int {
        switch self {
        case .safe: return 0
        case .review: return 1
        case .protected: return 2
        }
    }
}

// MARK: - Items

enum ItemKind: Hashable {
    /// A file or folder inside the home folder or the user's temporary folder.
    case file
    /// An application bundle in /Applications or ~/Applications.
    case app
    /// A Time Machine local snapshot (deleted with tmutil + administrator password).
    case snapshot(String)
    /// A system-wide file or folder (/Library/Caches, /Library/Logs…), removed with the administrator password.
    case system
    /// Display only — managed by macOS.
    case info
}

struct CleanupItem: Identifiable, Hashable {
    let id: String
    let url: URL?
    let name: String
    let path: String
    var detail: String?
    var size: Int64
    var files: Int
    var modified: Date?
    var safety: SafetyLevel
    var kind: ItemKind = .file
    var owner: String?

    var isSelectable: Bool { safety != .protected && kind != .info }

    static func file(_ url: URL, name: String? = nil, detail: String? = nil, safety: SafetyLevel,
                     owner: String? = nil, kind: ItemKind = .file, measure m: Measurement) -> CleanupItem {
        CleanupItem(id: url.standardizedFileURL.path, url: url, name: name ?? url.lastPathComponent,
                    path: tildePath(url.path), detail: detail, size: m.size, files: m.files,
                    modified: m.modified, safety: safety, kind: kind, owner: owner)
    }

    static func info(id: String, name: String, path: String, detail: String? = nil, size: Int64,
                     files: Int = 0, modified: Date? = nil) -> CleanupItem {
        CleanupItem(id: id, url: nil, name: name, path: path, detail: detail, size: size, files: files,
                    modified: modified, safety: .protected, kind: .info)
    }
}

extension Array where Element == CleanupItem {
    var totalSize: Int64 { reduce(0) { $0 + $1.size } }
}

// MARK: - Scan results

/// The independent parts of ~/Library and the system that the scanner inspects.
enum LibraryPart: String, CaseIterable {
    case caches, webCaches, developer, logs, temporary, backups, leftovers, trash
    case snapshots, systemCaches, systemLogs, systemUpdates, virtualMemory, systemFiles
}

struct ScanResults {
    var parts: [LibraryPart: [CleanupItem]] = [:]

    subscript(_ part: LibraryPart) -> [CleanupItem] {
        get { parts[part] ?? [] }
        set { parts[part] = newValue }
    }

    var allItems: [CleanupItem] { parts.values.flatMap { $0 } }

    mutating func remove(ids: Set<String>) {
        for key in parts.keys { parts[key]?.removeAll { ids.contains($0.id) } }
    }
}

/// One row of the System Data Analyzer.
struct SystemCategory: Identifiable {
    let id: String
    let name: String
    let icon: String
    let location: String
    let safety: SafetyLevel
    var items: [CleanupItem]

    var size: Int64 { items.totalSize }
    var files: Int { items.reduce(0) { $0 + $1.files } }
    var modified: Date? { items.compactMap(\.modified).max() }
    var selectableItems: [CleanupItem] { items.filter(\.isSelectable) }
}

/// One row of the Cache Cleaner.
struct CacheGroup: Identifiable {
    let id: String
    let name: String
    let detail: String
    let icon: String
    let safety: SafetyLevel
    var items: [CleanupItem]
    var size: Int64 { items.totalSize }
}

// MARK: - Cleaning

enum CleanMode: String {
    case trash, permanent
}

struct CleanFailure: Identifiable {
    let id = UUID()
    let name: String
    let path: String
    let message: String
    /// Set when the item can be retried with the administrator password.
    var item: CleanupItem? = nil
}

struct CleanReport {
    var removed: Set<String> = []
    var bytesDeleted: Int64 = 0
    var bytesMovedToTrash: Int64 = 0
    var failures: [CleanFailure] = []
    /// Where trashed items ended up, so they can be emptied from the Trash right away.
    var trashed: [(URL, Int64)] = []
    var totalBytes: Int64 { bytesDeleted + bytesMovedToTrash }
    var retryable: [CleanupItem] { failures.compactMap(\.item) }

    mutating func merge(_ other: CleanReport) {
        removed.formUnion(other.removed)
        bytesDeleted += other.bytesDeleted
        bytesMovedToTrash += other.bytesMovedToTrash
        failures += other.failures
        trashed += other.trashed
    }
}

struct ReviewRequest: Identifiable {
    let id = UUID()
    let title: String
    let detail: String
    let items: [CleanupItem]
    let historyName: String
    var total: Int64 { items.totalSize }
    /// Caches, logs and temp files are deleted right away; personal files go to the Trash.
    var suggestedMode: CleanMode {
        switch Prefs.removalSetting {
        case "trash": return .trash
        case "permanent": return .permanent
        default: return items.allSatisfy { $0.safety == .safe || $0.kind == .system } ? .permanent : .trash
        }
    }
    var needsAdmin: Bool {
        items.contains { if case .snapshot = $0.kind { return true }; return $0.kind == .system }
    }
}

enum ReviewPhase {
    case confirm, progress, success(CleanReport)
}

// MARK: - Formatting

func tildePath(_ path: String) -> String {
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
}

/// Decimal units, as Finder shows them ("18.4 GB", "906 MB").
func formatBytes(_ bytes: Int64) -> String {
    let b = Double(bytes)
    switch b {
    case 1e12...: return String(format: "%.1f TB", b / 1e12)
    case 1e9...: return String(format: "%.1f GB", b / 1e9)
    case 1e6...: return String(format: "%.0f MB", b / 1e6)
    case 1e3...: return String(format: "%.0f KB", b / 1e3)
    case 1...: return "\(bytes) bytes"
    default: return "0 KB"
    }
}

/// Whole gigabytes, for big headline numbers ("387").
func formatGB(_ bytes: Int64) -> String { String(format: "%.0f", Double(bytes) / 1e9) }

private let mediumDate: DateFormatter = {
    let f = DateFormatter()
    f.dateStyle = .medium
    f.timeStyle = .none
    return f
}()

func formatDate(_ date: Date?) -> String {
    guard let date else { return "—" }
    let cal = Calendar.current
    if cal.isDateInToday(date) { return "Today" }
    if cal.isDateInYesterday(date) { return "Yesterday" }
    return mediumDate.string(from: date)
}

func isWithin30Days(_ date: Date?) -> Bool {
    guard let date else { return false }
    return date > Date().addingTimeInterval(-30 * 86_400)
}
