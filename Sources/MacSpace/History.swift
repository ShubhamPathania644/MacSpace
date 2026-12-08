import Foundation

struct HistoryEntry: Codable, Identifiable {
    var id = UUID()
    let name: String
    let bytes: Int64
    let itemCount: Int
    let date: Date
    /// "Moved to Trash" or "Deleted"
    let method: String
}

/// Cleanup history, kept in ~/Library/Application Support/MacSpace/history.json.
enum HistoryStore {
    private static var fileURL: URL {
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/MacSpace", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("history.json")
    }

    static func load() -> [HistoryEntry] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([HistoryEntry].self, from: data)) ?? []
    }

    static func save(_ entries: [HistoryEntry]) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .prettyPrinted
        if let data = try? encoder.encode(entries) { try? data.write(to: fileURL, options: .atomic) }
    }
}

/// User preferences (also bound with @AppStorage in the Settings screen).
enum Prefs {
    static let appearance = "appearance"            // "system" | "light" | "dark"
    static let safeFirst = "safeFirst"
    static let showHidden = "showHidden"
    static let removalMethod = "removalMethod"      // "trash" | "permanent"
    static let duplicateMinimumMB = "duplicateMinimumMB"

    static func register() {
        UserDefaults.standard.register(defaults: [
            appearance: "system", safeFirst: true, showHidden: false,
            removalMethod: "smart", duplicateMinimumMB: 1,
        ])
    }

    static var showHiddenItems: Bool { UserDefaults.standard.bool(forKey: showHidden) }
    static var duplicateMinimumBytes: Int64 { Int64(max(UserDefaults.standard.integer(forKey: duplicateMinimumMB), 1)) * 1_000_000 }
    /// "smart" (default), "trash" or "permanent".
    static var removalSetting: String { UserDefaults.standard.string(forKey: removalMethod) ?? "smart" }
}
