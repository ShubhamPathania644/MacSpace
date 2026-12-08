import AppKit
import Foundation

/// Development aid: `MacSpace --selftest` creates throwaway folders in ~/Library/Caches,
/// cleans them through the same review flow the UI uses (Trash and permanent delete),
/// prints the results and quits. It never touches anything it did not create.
@MainActor
enum SelfTest {
    static var enabled: Bool { CommandLine.arguments.contains("--selftest") }

    static func prepare() -> [URL] {
        let caches = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches")
        let stamp = Int(Date().timeIntervalSince1970)
        let dirs = ["trash", "permanent"].map { caches.appendingPathComponent("msp-selftest-\($0)-\(stamp)") }
        for dir in dirs {
            try? FileManager.default.createDirectory(at: dir.appendingPathComponent("nested"), withIntermediateDirectories: true)
            try? Data(repeating: 7, count: 2_000_000).write(to: dir.appendingPathComponent("nested/blob.bin"))
        }
        return dirs
    }

    static func run(model: AppModel, dirs: [URL]) {
        Task { @MainActor in
            func log(_ s: String) { print("[selftest] \(s)"); fflush(stdout) }
            try? await Task.sleep(for: .seconds(1))
            while model.isScanning || !model.hasScanned { try? await Task.sleep(for: .milliseconds(300)) }
            log("scan done; caches items: \(model.results[.caches].count)")
            log("safe items preselected: \(model.systemSelection.count) of \(model.safeItems.count) safe; cache groups selected: \(model.cacheSelection.sorted())")

            for (dir, mode) in zip(dirs, [CleanMode.trash, .permanent]) {
                let id = dir.standardizedFileURL.path
                guard let item = model.results[.caches].first(where: { $0.id == id }) else {
                    log("FAIL: \(dir.lastPathComponent) not found in scan results"); continue
                }
                log("found \(item.name) size=\(item.size) selectable=\(item.isSelectable) removable=\(Safety.isRemovable(dir))")
                model.screen = .systemData
                model.systemSelection = [id]
                model.startReview(ReviewRequest(title: "selftest", detail: "", items: [item], historyName: "Self-test (\(mode.rawValue))"))
                try? await Task.sleep(for: .milliseconds(500))
                model.confirmReview(mode: mode)
                while true {
                    if case .success(let report) = model.reviewPhase {
                        log("\(mode.rawValue): removed=\(report.removed.count) deleted=\(report.bytesDeleted) trashed=\(report.bytesMovedToTrash) failures=\(report.failures.map { "\($0.path): \($0.message)" })")
                        if let (trashURL, _) = report.trashed.first {
                            log("in Trash at \(trashURL.lastPathComponent): \(FileManager.default.fileExists(atPath: trashURL.path)); emptying it now")
                            model.emptyFromTrash(report)
                            while true {
                                if case .success(let after) = model.reviewPhase, after.trashed.isEmpty { log("after empty: deleted=\(after.bytesDeleted) trashed=\(after.bytesMovedToTrash) stillInTrash=\(FileManager.default.fileExists(atPath: trashURL.path))"); break }
                                try? await Task.sleep(for: .milliseconds(200))
                            }
                        }
                        break
                    }
                    try? await Task.sleep(for: .milliseconds(200))
                }
                model.closeReview()
                log("still on disk: \(FileManager.default.fileExists(atPath: dir.path)); still listed: \(model.results[.caches].contains { $0.id == id })")
            }
            let checks = ["/Library/Caches/com.example", "/Library/Caches", "/Library/Logs/DiagnosticReports", "/private/var/log/system.log",
                          "/private/var/log/wifi.log.0.bz2", "/var/log/install.log.1", "/System/Library/Caches/x", "/Library/Caches/../Preferences/x",
                          "/Library/Updates/abc", "/etc/hosts"]
            for c in checks { log("adminRemovable \(c): \(Safety.isAdminRemovable(URL(fileURLWithPath: c)))") }
            log("system caches: \(model.results[.systemCaches].count) items \(formatBytes(model.results[.systemCaches].totalSize)); system logs deletable: \(model.results[.systemLogs].filter(\.isSelectable).count)")
            model.history.removeAll { $0.name.hasPrefix("Self-test") }
            HistoryStore.save(model.history)
            log("history entries after cleanup: \(model.history.count)")
            NSApp.terminate(nil)
        }
    }
}

/// Development aid: `MacSpace --clicktest` sends real mouse clicks to the window and logs what each one did.
@MainActor
enum ClickTest {
    static var enabled: Bool { CommandLine.arguments.contains("--clicktest") }

    static func run(model: AppModel) {
        Task { @MainActor in
            func log(_ s: String) { print("[clicktest] \(s)"); fflush(stdout) }
            try? await Task.sleep(for: .seconds(1))
            while model.isScanning || !model.hasScanned { try? await Task.sleep(for: .milliseconds(300)) }
            guard let window = NSApp.windows.first(where: { $0.isVisible && !$0.isSheet }) else { log("no window"); return }
            window.setContentSize(NSSize(width: 1320, height: 790))
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            try? await Task.sleep(for: .milliseconds(800))
            let h = window.contentView!.bounds.height
            log("content size \(window.contentView!.bounds.size), hosting: \(type(of: window.contentView!))")

            @MainActor func click(_ x: CGFloat, _ yFromTop: CGFloat) async {
                let p = NSPoint(x: x, y: h - yFromTop)
                let hit = window.contentView?.superview?.hitTest(p) ?? window.contentView?.hitTest(p)
                log("  hitTest(\(Int(x)),\(Int(yFromTop))) → \(hit.map { String(describing: type(of: $0)) } ?? "nil")")
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    if let e = NSEvent.mouseEvent(with: type, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                  windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) {
                        window.sendEvent(e)
                    }
                    try? await Task.sleep(for: .milliseconds(60))
                }
                try? await Task.sleep(for: .milliseconds(400))
            }

            model.screen = .overview
            try? await Task.sleep(for: .milliseconds(500))
            if let view = window.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: rep)
                let img = NSImage(size: view.bounds.size); img.addRepresentation(rep)
                img.lockFocusFlipped(true)
                NSColor.red.setFill()
                for (x, y) in [(78.0, 356.0), (436.0, 605.0), (1118.0, 605.0), (1060.0, 133.0), (1118.0, 671.0), (1250.0, 125.0), (1288.0, 22.0)] {
                    NSBezierPath(ovalIn: NSRect(x: x - 6, y: y - 6, width: 12, height: 12)).fill()
                }
                img.unlockFocus()
                if let tiff = img.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                    try? png.write(to: URL(fileURLWithPath: ProcessInfo.processInfo.environment["CLICKTEST_PNG"] ?? "/tmp/clicktest.png"))
                }
            }
            await click(78, 356); log("sidebar 'Large Files' → screen = \(model.screen.rawValue)")
            model.screen = .overview; try? await Task.sleep(for: .milliseconds(500))
            await click(436, 605); log("quick action 'Analyze System Data' → screen = \(model.screen.rawValue)")
            model.screen = .overview; try? await Task.sleep(for: .milliseconds(500))
            await click(1118, 605); log("quick action 'Find Large Files' → screen = \(model.screen.rawValue)")
            model.screen = .overview; try? await Task.sleep(for: .milliseconds(500))
            await click(1060, 133); log("header 'Scan My Mac' → scanning = \(model.isScanning)")
            while model.isScanning { try? await Task.sleep(for: .milliseconds(300)) }
            try? await Task.sleep(for: .milliseconds(500))
            await click(1118, 671); log("quick action 'Scan My Mac' → scanning = \(model.isScanning)")
            while model.isScanning { try? await Task.sleep(for: .milliseconds(300)) }
            model.screen = .overview; try? await Task.sleep(for: .milliseconds(500))
            await click(1250, 125); log("header 'Clean Up' → review open = \(model.review != nil)")
            model.closeReview(); try? await Task.sleep(for: .milliseconds(500))
            await click(1288, 22); log("gear (header) → screen = \(model.screen.rawValue)")
            NSApp.terminate(nil)
        }
    }
}
