import Foundation

/// Read-only scan summary for the terminal. Never deletes anything.
/// `MacSpace --report [--all]`
enum CLIReport {
    /// `MacSpace --find-duplicates <folder>`: runs the duplicate finder on one folder (read-only).
    static func findDuplicates(in folder: String) {
        var refs: [Scanner.FileRef] = []
        let keys: [URLResourceKey] = [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileIdentifierKey, .contentModificationDateKey]
        let e = FileManager.default.enumerator(at: URL(fileURLWithPath: folder), includingPropertiesForKeys: keys)
        while let url = e?.nextObject() as? URL {
            guard let v = try? url.resourceValues(forKeys: Set(keys)), v.isRegularFile == true else { continue }
            refs.append(Scanner.FileRef(path: url.path, size: Int64(v.totalFileAllocatedSize ?? 0),
                                        inode: v.fileIdentifier, modified: v.contentModificationDate))
        }
        for g in DuplicateFinder.find(refs, progress: { _ in }) {
            print("group \(g.copies.count)× \(g.size) bytes, keep: \(URL(fileURLWithPath: g.keepID).lastPathComponent)")
            for c in g.copies.sorted(by: { $0.id < $1.id }) { print("   \(URL(fileURLWithPath: c.id).lastPathComponent)") }
        }
    }

    static func run() {
        let all = CommandLine.arguments.contains("--all")
        let disk = DiskInfo.current()
        let apfs = APFSInfo.load()
        let device = DeviceInfo.load()
        print("\(device.model) · \(device.detail) · \(device.osVersion)")
        print("Disk: \(formatBytes(disk.used)) used of \(formatBytes(disk.total)), \(formatBytes(disk.available)) available")
        print("APFS: macOS \(formatBytes(apfs.macOS)), VM \(formatBytes(apfs.vm)), Update \(formatBytes(apfs.update))")
        print("Full Disk Access: \(Permissions.hasFullDiskAccess() ? "yes" : "no")\n")

        let installed = InstalledApps.load()
        var grand: Int64 = 0
        for part in LibraryPart.allCases {
            let items = Scanner.scan(part, installed: installed, apfs: apfs)
            let total = items.filter(\.isSelectable).totalSize
            grand += total
            print("== \(part.rawValue): \(formatBytes(items.totalSize)) in \(items.count) items")
            for item in (all ? items[...] : items.prefix(5)) {
                print("   [\(item.safety == .safe ? "S" : item.safety == .review ? "R" : "P")] \(formatBytes(item.size).padding(toLength: 9, withPad: " ", startingAt: 0)) \(item.path)\(item.detail.map { "  — \($0)" } ?? "")")
            }
        }

        let start = Date()
        let index = Scanner.indexHome(showHidden: false, duplicateMinimum: 1_000_000) { _ in }
        print("\n== home index (\(String(format: "%.1f", Date().timeIntervalSince(start)))s): \(index.files) files, \(index.folders) folders, \(index.duplicateCandidates.count) duplicate candidates")
        for (name, size) in index.topLevel.sorted(by: { $0.value > $1.value }).prefix(all ? 100 : 8) {
            print("   \(formatBytes(size).padding(toLength: 9, withPad: " ", startingAt: 0)) ~/\(name)")
        }
        print("== large files: \(index.large.count)")
        for item in index.large.sorted(by: { $0.size > $1.size }).prefix(all ? 1000 : 8) {
            print("   \(formatBytes(item.size).padding(toLength: 9, withPad: " ", startingAt: 0)) \(item.path)  — \(item.detail ?? "")")
        }

        let apps = AppInventory.appURLs().map(AppInventory.inspect)
        print("\n== apps: \(apps.count)")
        for app in apps.sorted(by: { $0.appSize > $1.appSize }).prefix(all ? 1000 : 8) {
            print("   \(app.name): app \(formatBytes(app.appSize)), related \(formatBytes(app.relatedSize)) in \(app.related.count) locations, last used \(formatDate(app.lastUsed))")
        }

        if CommandLine.arguments.contains("--duplicates") {
            let t = Date()
            let groups = DuplicateFinder.find(index.duplicateCandidates) { _ in }
            print("\n== duplicates (\(String(format: "%.1f", Date().timeIntervalSince(t)))s): \(groups.count) groups, \(formatBytes(groups.reduce(0) { $0 + $1.savings })) savings")
            for g in groups.prefix(all ? 1000 : 6) {
                print("   \(g.copies.count)× \(formatBytes(g.size)) \(g.name) — keep \(tildePath(g.keepID))")
            }
        }
        print("\nRecoverable (non-protected Library items): \(formatBytes(grand))")
    }
}
