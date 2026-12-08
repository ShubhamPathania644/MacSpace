import Foundation

// MARK: - Disk capacity

struct DiskInfo {
    var name = "Macintosh HD"
    var total: Int64 = 0
    /// Space available for new data, including purgeable space macOS frees on demand (what Finder shows).
    var available: Int64 = 0
    var used: Int64 { max(0, total - available) }

    static func current() -> DiskInfo {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityKey,
                                         .volumeAvailableCapacityForImportantUsageKey, .volumeNameKey]
        guard let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys) else { return DiskInfo() }
        let free = max(Int64(v.volumeAvailableCapacity ?? 0), v.volumeAvailableCapacityForImportantUsage ?? 0)
        return DiskInfo(name: v.volumeName ?? "Macintosh HD", total: Int64(v.volumeTotalCapacity ?? 0), available: free)
    }
}

// MARK: - APFS volumes

/// Space used by the APFS volumes in the startup container.
struct APFSInfo {
    var systemVolume: Int64 = 0
    var preboot: Int64 = 0
    var recovery: Int64 = 0
    var vm: Int64 = 0
    var update: Int64 = 0

    /// What Finder labels "macOS".
    var macOS: Int64 { systemVolume + preboot + recovery }

    static func load() -> APFSInfo {
        let out = Shell.run("/usr/sbin/diskutil", ["apfs", "list", "-plist"]).output
        guard let data = out.data(using: .utf8),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let containers = plist["Containers"] as? [[String: Any]] else { return APFSInfo() }

        // The startup container is the biggest one that holds a System volume.
        let startup = containers
            .filter { (($0["Volumes"] as? [[String: Any]]) ?? []).contains { roles($0).contains("System") } }
            .max { ($0["CapacityCeiling"] as? Int64 ?? 0) < ($1["CapacityCeiling"] as? Int64 ?? 0) }
        var info = APFSInfo()
        for volume in (startup?["Volumes"] as? [[String: Any]]) ?? [] {
            let used = (volume["CapacityInUse"] as? NSNumber)?.int64Value ?? 0
            let r = roles(volume)
            if r.contains("System") { info.systemVolume += used }
            if r.contains("Preboot") { info.preboot += used }
            if r.contains("Recovery") { info.recovery += used }
            if r.contains("VM") { info.vm += used }
            if r.contains("Update") { info.update += used }
        }
        return info
    }

    private static func roles(_ volume: [String: Any]) -> [String] { volume["Roles"] as? [String] ?? [] }
}

// MARK: - Device

struct DeviceInfo {
    var model = "Mac"
    var chip = ""
    var memory = ""
    var osVersion = ""

    /// "Apple M1 · 8 GB memory"
    var detail: String {
        [chip.isEmpty ? nil : chip, memory.isEmpty ? nil : "\(memory) memory"].compactMap { $0 }.joined(separator: " · ")
    }

    static func load() -> DeviceInfo {
        var info = DeviceInfo()
        let v = ProcessInfo.processInfo.operatingSystemVersion
        let names = [12: "Monterey", 13: "Ventura", 14: "Sonoma", 15: "Sequoia", 26: "Tahoe"]
        let version = v.patchVersion > 0 ? "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)" : "\(v.majorVersion).\(v.minorVersion)"
        info.osVersion = ["macOS", names[v.majorVersion], version].compactMap { $0 }.joined(separator: " ")

        let out = Shell.run("/usr/sbin/system_profiler", ["SPHardwareDataType", "-json"]).output
        if let data = out.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let hw = (json["SPHardwareDataType"] as? [[String: Any]])?.first {
            info.model = hw["machine_name"] as? String ?? info.model
            info.chip = hw["chip_type"] as? String ?? hw["cpu_type"] as? String ?? ""
            info.memory = hw["physical_memory"] as? String ?? ""
        }
        return info
    }
}

// MARK: - Snapshots & swap

struct LocalSnapshot: Hashable {
    let name: String

    var isTimeMachine: Bool { name.hasPrefix("com.apple.TimeMachine.") }

    /// "com.apple.TimeMachine.2026-12-08-101010.local" -> "2026-12-08-101010"
    var dateToken: String? {
        guard isTimeMachine else { return nil }
        let token = name.replacingOccurrences(of: "com.apple.TimeMachine.", with: "")
            .replacingOccurrences(of: ".local", with: "")
        return token.range(of: #"^[0-9-]+$"#, options: .regularExpression) != nil ? token : nil
    }

    var date: Date? {
        guard let token = dateToken else { return nil }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd-HHmmss"
        return f.date(from: token)
    }
}

enum SystemInfo {
    static func snapshots() -> [LocalSnapshot] {
        Shell.run("/usr/bin/tmutil", ["listlocalsnapshots", "/"]).output
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.hasPrefix("com.apple.") }
            .map { LocalSnapshot(name: $0) }
    }
}
