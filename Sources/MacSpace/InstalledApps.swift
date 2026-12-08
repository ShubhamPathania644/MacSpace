import AppKit

/// Bundle identifiers of every app (and app extension) installed on this Mac.
/// Used to decide whether a reverse-DNS named folder still belongs to an installed app.
struct InstalledApps {
    let bundleIDs: Set<String>
    let vendors: Set<String>

    static func load() -> InstalledApps {
        var appPaths = Set<String>()

        // 1. Spotlight knows about apps anywhere on disk.
        let spotlight = Shell.run("/usr/bin/mdfind", ["kMDItemContentType == 'com.apple.application-bundle'"])
        for line in spotlight.output.split(separator: "\n") where line.hasSuffix(".app") {
            appPaths.insert(String(line))
        }

        // 2. Walk the standard folders too, in case Spotlight indexing is off.
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let roots = ["/Applications", "/Applications/Utilities", "/System/Applications",
                     "/System/Applications/Utilities", "/System/Library/CoreServices", home + "/Applications"]
        for root in roots {
            for name in (try? FileManager.default.contentsOfDirectory(atPath: root)) ?? [] where name.hasSuffix(".app") {
                appPaths.insert(root + "/" + name)
            }
        }

        var ids = Set<String>()
        for path in appPaths {
            collectIDs(bundlePath: path, into: &ids)
            // Helpers, login items and extensions have their own containers and preferences.
            for sub in ["Contents/Library/LoginItems", "Contents/Helpers", "Contents/Frameworks",
                        "Contents/PlugIns", "Contents/Extensions", "Contents/Library/Helpers"] {
                let dir = path + "/" + sub
                for name in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
                where name.hasSuffix(".app") || name.hasSuffix(".appex") {
                    collectIDs(bundlePath: dir + "/" + name, into: &ids)
                }
            }
        }
        for app in NSWorkspace.shared.runningApplications {
            if let id = app.bundleIdentifier { ids.insert(id.lowercased()) }
        }

        return InstalledApps(bundleIDs: ids, vendors: Set(ids.compactMap(vendor(of:))))
    }

    private static func collectIDs(bundlePath: String, into ids: inout Set<String>) {
        let plist = URL(fileURLWithPath: bundlePath + "/Contents/Info.plist")
        if let dict = NSDictionary(contentsOf: plist), let id = dict["CFBundleIdentifier"] as? String {
            ids.insert(id.lowercased())
        }
    }

    private static let systemPrefixes = ["is.workflow.", "group.is.workflow.", "com.apple", "systemgroup."]

    /// "com.google.chrome.helper" -> "com.google"
    static func vendor(of id: String) -> String? {
        let parts = id.split(separator: ".")
        guard parts.count >= 3 else { return nil }
        return parts.prefix(2).joined(separator: ".")
    }

    /// True for names like "com.vendor.App" (at least three dot-separated parts).
    static func looksLikeBundleID(_ name: String) -> Bool {
        name.range(of: #"^[A-Za-z0-9-]+(\.[A-Za-z0-9_-]+){2,}$"#, options: .regularExpression) != nil
    }

    /// Conservative: returns true whenever the id could plausibly belong to something installed.
    func owns(_ rawID: String) -> Bool {
        let id = rawID.lowercased()
        if id.hasPrefix("com.apple.") || id.contains(".com.apple.") || id.hasPrefix("group.com.apple") { return true }
        // Apple components that use non-com.apple identifiers (e.g. Shortcuts was "is.workflow").
        if Self.systemPrefixes.contains(where: { id.hasPrefix($0) }) { return true }
        if bundleIDs.contains(id) { return true }
        for installed in bundleIDs where id.hasPrefix(installed + ".") || installed.hasPrefix(id + ".") {
            return true
        }
        // Same vendor still has an app installed (shared updaters, helpers…): keep it.
        if let v = InstalledApps.vendor(of: id), vendors.contains(v) { return true }
        return false
    }
}
