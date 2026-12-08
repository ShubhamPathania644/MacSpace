import AppKit

struct InstalledApp: Identifiable {
    let id: String
    let name: String
    let bundleID: String?
    let url: URL
    let version: String?
    var appSize: Int64
    var related: [CleanupItem]
    var lastUsed: Date?

    var relatedSize: Int64 { related.totalSize }

    /// The app bundle itself, as a removable item.
    var bundleItem: CleanupItem {
        .file(url, name: "\(name) application", detail: version.map { "Version \($0)" }, safety: .review,
              owner: name, kind: .app, measure: Measurement(size: appSize, files: 1, modified: nil))
    }

    var allItems: [CleanupItem] { [bundleItem] + related }
}

enum AppInventory {
    /// Third-party app bundles in /Applications (and one folder deeper) and ~/Applications.
    static func appURLs() -> [URL] {
        let fm = FileManager.default
        var urls: [URL] = []
        for root in ["/Applications", Safety.home + "/Applications"] {
            for url in Scanner.children(URL(fileURLWithPath: root)) {
                if url.pathExtension == "app" {
                    urls.append(url)
                } else if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                    urls += Scanner.children(url).filter { $0.pathExtension == "app" }
                }
            }
        }
        return urls.filter { url in
            let id = Bundle(url: url)?.bundleIdentifier ?? ""
            return !id.hasPrefix("com.apple.") && id != Bundle.main.bundleIdentifier && fm.isReadableFile(atPath: url.path)
        }
    }

    static func inspect(_ url: URL) -> InstalledApp {
        let bundle = Bundle(url: url)
        let info = bundle?.infoDictionary ?? [:]
        let name = (info["CFBundleDisplayName"] as? String) ?? url.deletingPathExtension().lastPathComponent
        let id = bundle?.bundleIdentifier
        let lastUsed = NSMetadataItem(url: url)?.value(forAttribute: "kMDItemLastUsedDate") as? Date
        let names = Set([name, url.deletingPathExtension().lastPathComponent, info["CFBundleName"] as? String,
                         info["CFBundleExecutable"] as? String].compactMap { $0 }.filter { $0.count >= 3 })
        return InstalledApp(id: url.path, name: name, bundleID: id, url: url,
                            version: info["CFBundleShortVersionString"] as? String,
                            appSize: SizeCalculator.measure(url).size,
                            related: relatedItems(bundleID: id, names: names, appName: name), lastUsed: lastUsed)
    }

    /// Files an app keeps in ~/Library, found by bundle identifier and by name.
    static func relatedItems(bundleID: String?, names: Set<String>, appName: String) -> [CleanupItem] {
        let fm = FileManager.default
        let lib = Safety.home + "/Library/"
        var candidates: [(String, String)] = []   // (path, label)

        if let id = bundleID, !id.isEmpty {
            let lower = id.lowercased()
            candidates += [
                ("Application Support/\(id)", "Application support"),
                ("Caches/\(id)", "Application cache"),
                ("Containers/\(id)", "Sandbox container"),
                ("HTTPStorages/\(id)", "HTTP storage"),
                ("HTTPStorages/\(id).binarycookies", "Cookies file"),
                ("WebKit/\(id)", "WebKit data"),
                ("Saved Application State/\(id).savedState", "Saved window state"),
                ("Logs/\(id)", "Logs"),
                ("Application Scripts/\(id)", "Application scripts"),
            ].map { (lib + $0.0, $0.1) }
            func scan(_ dir: String, label: String, match: (String) -> Bool) {
                for url in Scanner.children(URL(fileURLWithPath: lib + dir)) where match(url.lastPathComponent) {
                    candidates.append((url.path, label))
                }
            }
            scan("Containers", label: "Extension container") { $0.lowercased().hasPrefix(lower + ".") }
            scan("Preferences", label: "Preferences") { $0.lowercased().hasPrefix(lower) && $0.hasSuffix(".plist") }
            scan("LaunchAgents", label: "Login item") { $0.lowercased().hasPrefix(lower) }
            scan("Group Containers", label: "Shared group container") {
                guard let n = Scanner.normalizeGroupContainer($0)?.lowercased() else { return false }
                return n == lower || n.hasPrefix(lower + ".")
            }
        }
        // Vendor folders, e.g. com.google.Chrome → "Application Support/Google/Chrome".
        let vendor = bundleID.flatMap { id -> String? in
            let parts = id.split(separator: ".")
            return parts.count >= 3 ? String(parts[1]).lowercased() : nil
        }
        func vendorDirs(_ dir: String) -> [String] {
            guard let vendor else { return [] }
            return Scanner.children(URL(fileURLWithPath: lib + dir))
                .filter { $0.lastPathComponent.lowercased() == vendor }
                .map { dir + "/" + $0.lastPathComponent }
        }
        let supportDirs = ["Application Support"] + vendorDirs("Application Support")
        let cacheDirs = ["Caches"] + vendorDirs("Caches")
        for name in names {
            candidates += supportDirs.map { (lib + "\($0)/\(name)", "Application support") }
            candidates += cacheDirs.map { (lib + "\($0)/\(name)", "Application cache") }
            candidates.append((lib + "Logs/\(name)", "Logs"))
        }

        var seen = Set<String>()
        return candidates.compactMap { path, label in
            let url = URL(fileURLWithPath: path)
            guard seen.insert(url.standardizedFileURL.path).inserted, fm.fileExists(atPath: path),
                  Safety.isRemovable(url) else { return nil }
            return .file(url, name: label, safety: .review, owner: appName, measure: SizeCalculator.measure(url))
        }
        .sorted { $0.size > $1.size }
    }

    static func isRunning(_ app: InstalledApp) -> Bool {
        NSWorkspace.shared.runningApplications.contains {
            $0.bundleURL?.standardizedFileURL.path == app.url.standardizedFileURL.path
        }
    }
}
