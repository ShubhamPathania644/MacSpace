import Foundation

// MARK: - Size measurement

struct Measurement {
    var size: Int64 = 0
    var files: Int = 0
    /// Newest modification date of the item or anything inside it.
    var modified: Date?
}

enum SizeCalculator {
    /// On-disk (allocated) size of a file or folder tree. Symlinks are not followed.
    static func measure(_ url: URL) -> Measurement {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey,
                                         .fileAllocatedSizeKey, .contentModificationDateKey]
        guard let rv = try? url.resourceValues(forKeys: keys) else { return Measurement() }
        if rv.isDirectory != true || rv.isSymbolicLink == true {
            return Measurement(size: Int64(rv.totalFileAllocatedSize ?? rv.fileAllocatedSize ?? 0), files: 1,
                               modified: rv.contentModificationDate)
        }
        var m = Measurement(modified: rv.contentModificationDate)
        let fileKeys: [URLResourceKey] = [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey,
                                          .contentModificationDateKey]
        let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: fileKeys, options: [],
                                               errorHandler: { _, _ in true })
        while let f = e?.nextObject() as? URL {
            guard let v = try? f.resourceValues(forKeys: Set(fileKeys)), v.isRegularFile == true else { continue }
            m.size += Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
            m.files += 1
            if let d = v.contentModificationDate, d > (m.modified ?? .distantPast) { m.modified = d }
        }
        return m
    }
}

// MARK: - Safety rules

/// Every path must pass these rules before it can be selected or removed.
enum Safety {
    static let home = realPath(FileManager.default.homeDirectoryForCurrentUser.path)
    static let tempDir = realPath(NSTemporaryDirectory())

    static func realPath(_ path: String) -> String {
        var p = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
        while p.count > 1 && p.hasSuffix("/") { p.removeLast() }
        return p
    }

    /// Resolves symlinks in the parent folders, but not in the item itself.
    static func canonical(_ url: URL) -> String {
        let std = url.standardizedFileURL
        return realPath(std.deletingLastPathComponent().path) + "/" + std.lastPathComponent
    }

    /// Folders that must never be removed themselves (their children may be).
    private static let protectedRoots: Set<String> = {
        let rel = [
            "", "Library", "Library/Caches", "Library/Application Support", "Library/Containers",
            "Library/Group Containers", "Library/Preferences", "Library/Logs", "Library/Developer",
            "Library/LaunchAgents", "Library/Saved Application State", "Library/HTTPStorages",
            "Library/WebKit", "Desktop", "Documents", "Downloads", "Movies", "Music", "Pictures",
            "Public", "Applications", ".Trash", ".cache", ".npm", ".config",
            "Library/Application Support/MacSpace",
        ]
        return Set(rel.map { $0.isEmpty ? home : home + "/" + $0 })
    }()

    /// Trees that are never touched at all (cloud-synced or account data).
    private static let forbiddenTrees: [String] = [
        "Library/Mobile Documents", "Library/CloudStorage", "Library/Keychains", "Library/Mail",
        "Library/Messages", "Library/Accounts", "Library/Photos", "Library/Calendars", "Library/Safari",
        "Library/Cookies", "Library/Application Support/MacSpace", ".ssh", ".gnupg",
    ].map { home + "/" + $0 }

    static func isRemovable(_ url: URL) -> Bool {
        let p = canonical(url)
        guard p.hasPrefix(home + "/") || p.hasPrefix(tempDir + "/") else { return false }
        if protectedRoots.contains(p) { return false }
        for tree in forbiddenTrees where p == tree || p.hasPrefix(tree + "/") { return false }
        if let ownID = Bundle.main.bundleIdentifier, p.contains(ownID) { return false }
        return true
    }

    /// System-wide locations that can be cleaned with an administrator password.
    private static let adminRoots: [String] = ["/Library/Caches", "/Library/Logs", "/private/var/log", "/Library/Updates"]
        .flatMap { [$0, realPath($0)] }

    static func isAdminRemovable(_ url: URL) -> Bool {
        let p = canonical(url)
        guard !p.contains("/../"), let root = adminRoots.first(where: { p.hasPrefix($0 + "/") }) else { return false }
        let rest = p.dropFirst(root.count + 1)
        guard !rest.isEmpty else { return false }
        if root.hasSuffix("/var/log") {
            // Only rotated/compressed archives; live logs stay.
            return !rest.contains("/") && rest.range(of: #"(\.(gz|bz2|xz|zip)|\.\d+)$"#, options: .regularExpression) != nil
        }
        return true
    }

    /// Third-party apps directly in /Applications or ~/Applications (or one folder deeper).
    static func isRemovableApp(_ url: URL) -> Bool {
        guard url.pathExtension == "app" else { return false }
        let p = canonical(url)
        let roots = ["/Applications", home + "/Applications"]
        let parent = (p as NSString).deletingLastPathComponent
        guard roots.contains(parent) || roots.contains((parent as NSString).deletingLastPathComponent) else { return false }
        let id = Bundle(url: url)?.bundleIdentifier ?? ""
        if id.hasPrefix("com.apple.") || id == Bundle.main.bundleIdentifier { return false }
        return true
    }
}

// MARK: - Removal

enum Cleaner {
    static func clean(_ items: [CleanupItem], mode: CleanMode) -> CleanReport {
        let fm = FileManager.default
        var report = CleanReport()
        var adminItems: [CleanupItem] = []

        for item in items {
            func fail(_ message: String, retryable: Bool = false) {
                report.failures.append(CleanFailure(name: item.name, path: item.path, message: message,
                                                    item: retryable ? item : nil))
            }
            switch item.kind {
            case .snapshot, .system:
                adminItems.append(item)
                continue
            case .info:
                fail("Managed by macOS")
                continue
            case .file, .app:
                break
            }
            guard let url = item.url else { continue }
            let isApp = item.kind == .app
            guard isApp ? Safety.isRemovableApp(url) : Safety.isRemovable(url) else {
                fail("Blocked by MacSpace safety rules")
                continue
            }
            let alreadyInTrash = Safety.canonical(url).hasPrefix(Safety.home + "/.Trash/")
            do {
                if mode == .permanent || alreadyInTrash {
                    try fm.removeItem(at: url)
                    report.bytesDeleted += item.size
                } else {
                    var trashed: NSURL?
                    try fm.trashItem(at: url, resultingItemURL: &trashed)
                    report.bytesMovedToTrash += item.size
                    if let t = trashed as URL? { report.trashed.append((t, item.size)) }
                }
                report.removed.insert(item.id)
            } catch {
                // removeItem may have deleted part of a folder before failing.
                if !fm.fileExists(atPath: url.path) {
                    report.removed.insert(item.id)
                    report.bytesDeleted += item.size
                } else {
                    fail(friendly(error), retryable: true)
                }
            }
        }

        if !adminItems.isEmpty {
            report.merge(runAdmin(adminItems, mode: .permanent))
        }
        // Apps that could not be moved normally (root-owned App Store / installer apps).
        let failedApps = report.failures.compactMap(\.item).filter { $0.kind == .app }
        if !failedApps.isEmpty {
            report.failures.removeAll { $0.item?.kind == .app }
            report.merge(runAdmin(failedApps, mode: mode))
        }
        return report
    }

    /// Removes items as root after one administrator password prompt, then verifies each one.
    /// Every path is re-validated against the safety rules first.
    static func runAdmin(_ items: [CleanupItem], mode: CleanMode) -> CleanReport {
        var report = CleanReport()
        var commands: [String] = []
        var targets: [(item: CleanupItem, trashedTo: URL?, isGone: () -> Bool)] = []
        let fm = FileManager.default
        let stamp = Int(Date().timeIntervalSince1970)

        for (i, item) in items.enumerated() {
            switch item.kind {
            case .snapshot(let token):
                commands.append("/usr/bin/tmutil deletelocalsnapshots \(token)")
                targets.append((item, nil, { !SystemInfo.snapshots().contains { $0.dateToken == token } }))
            case .file, .app, .system:
                guard let url = item.url else { continue }
                let allowed: Bool
                switch item.kind {
                case .app: allowed = Safety.isRemovableApp(url)
                case .system: allowed = Safety.isAdminRemovable(url)
                default: allowed = Safety.isRemovable(url)
                }
                guard allowed else {
                    report.failures.append(CleanFailure(name: item.name, path: item.path, message: "Blocked by MacSpace safety rules"))
                    continue
                }
                var dest: URL?
                if mode == .trash && item.kind != .system {
                    let ext = url.pathExtension.isEmpty ? "" : "." + url.pathExtension
                    dest = URL(fileURLWithPath: Safety.home + "/.Trash/" + url.deletingPathExtension().lastPathComponent + " \(stamp)-\(i)" + ext)
                    commands.append("/bin/mv \(Shell.quote(url.path)) \(Shell.quote(dest!.path))")
                } else {
                    commands.append("/bin/rm -rf \(Shell.quote(url.path))")
                }
                targets.append((item, dest, { !fm.fileExists(atPath: url.path) }))
            case .info:
                report.failures.append(CleanFailure(name: item.name, path: item.path, message: "Managed by macOS"))
            }
        }
        guard !commands.isEmpty else { return report }

        let result = Shell.runAsAdmin(commands.joined(separator: "; "))
        let cancelled = result.output.contains("User canceled") || result.output.contains("-128")
        for target in targets {
            let item = target.item
            if !cancelled && target.isGone() {
                report.removed.insert(item.id)
                if let dest = target.trashedTo {
                    report.bytesMovedToTrash += item.size
                    report.trashed.append((dest, item.size))
                } else {
                    report.bytesDeleted += item.size
                }
            } else {
                let message = cancelled ? "Administrator password was cancelled"
                    : (result.output.isEmpty ? "macOS refused to remove this item" : friendlyAdmin(result.output))
                report.failures.append(CleanFailure(name: item.name, path: item.path, message: message))
            }
        }
        return report
    }

    /// Permanently deletes items that were just moved to the Trash.
    static func purge(_ trashed: [(URL, Int64)]) -> (freed: Int64, failed: Int) {
        var freed: Int64 = 0
        var failed = 0
        for (url, size) in trashed {
            if (try? FileManager.default.removeItem(at: url)) != nil || !FileManager.default.fileExists(atPath: url.path) {
                freed += size
            } else {
                failed += 1
            }
        }
        return (freed, failed)
    }

    private static func friendly(_ error: Error) -> String {
        let ns = error as NSError
        let underlying = (ns.userInfo[NSUnderlyingErrorKey] as? NSError)?.code ?? ns.code
        if underlying == 1 /* EPERM */ {
            return "Operation not permitted — protected by macOS. Grant Full Disk Access or retry with your password."
        }
        if underlying == 13 /* EACCES */ || ns.code == NSFileWriteNoPermissionError {
            return "Permission denied — owned by another user. Retry with your administrator password."
        }
        if underlying == 16 /* EBUSY */ { return "In use — quit the app that uses it and try again." }
        return ns.localizedDescription
    }

    private static func friendlyAdmin(_ output: String) -> String {
        output.contains("Operation not permitted")
            ? "Protected by macOS (System Integrity Protection or privacy settings)."
            : output
    }
}

// MARK: - Shell helper

enum Shell {
    @discardableResult
    static func run(_ executable: String, _ args: [String]) -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = args
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do { try process.run() } catch { return (-1, error.localizedDescription) }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    /// Single-quotes a string for /bin/sh.
    static func quote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }

    /// Runs a shell command as root after macOS asks the user for an administrator password.
    static func runAsAdmin(_ command: String) -> (ok: Bool, output: String) {
        let escaped = command.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let r = run("/usr/bin/osascript", ["-e", "do shell script \"\(escaped)\" with administrator privileges"])
        return (r.status == 0, r.output.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

// MARK: - Permissions

enum Permissions {
    /// The TCC database is only readable when the app has Full Disk Access.
    static func hasFullDiskAccess() -> Bool {
        let probes = ["/Library/Application Support/com.apple.TCC/TCC.db", Safety.home + "/Library/Safari/Bookmarks.plist"]
        return probes.contains { FileHandle(forReadingAtPath: $0) != nil }
    }

    static let fullDiskAccessSettingsURL =
        URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!
}
