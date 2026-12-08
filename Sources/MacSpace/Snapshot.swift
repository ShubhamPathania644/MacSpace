import AppKit
import SwiftUI

/// Development aid: `MacSpace --snapshot <folder>` scans, then saves a PNG of every screen
/// (light and dark) plus the review dialog, and quits. It never confirms a cleanup.
@MainActor
enum Snapshot {
    static var outputFolder: String? {
        guard let i = CommandLine.arguments.firstIndex(of: "--snapshot"), i + 1 < CommandLine.arguments.count else { return nil }
        return CommandLine.arguments[i + 1]
    }

    static func run(model: AppModel, folder: String) {
        Task { @MainActor in
            try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
            try? await Task.sleep(for: .seconds(1))
            while model.isScanning || !model.hasScanned { try? await Task.sleep(for: .milliseconds(500)) }

            for appearance in ["light", "dark"] {
                UserDefaults.standard.set(appearance, forKey: Prefs.appearance)
                NSApp.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
                for screen in Screen.allCases {
                    model.screen = screen
                    if screen == .systemData { model.systemSelection = Set(model.results[.caches].prefix(3).map(\.id)) }
                    try? await Task.sleep(for: .milliseconds(1500))
                    capture(name: "\(appearance)-\(Screen.allCases.firstIndex(of: screen)!)-\(screen.rawValue)", folder: folder)
                    if appearance == "dark" { break }
                }
            }
            UserDefaults.standard.set("light", forKey: Prefs.appearance)
            NSApp.appearance = NSAppearance(named: .aqua)

            // Storage analyzer drilled into a folder.
            model.screen = .storage
            model.analyzerPath = [.root, .folder(URL(fileURLWithPath: "/Applications"))]
            while model.analyzerLoading.contains(URL(fileURLWithPath: "/Applications").standardizedFileURL.path)
                    || model.analyzerEntries(for: .folder(URL(fileURLWithPath: "/Applications"))) == nil {
                try? await Task.sleep(for: .milliseconds(300))
            }
            model.analyzerSelectedID = model.analyzerEntries(for: model.analyzerPath.last!)?.first?.id
            try? await Task.sleep(for: .milliseconds(1500))
            capture(name: "light-2b-storage-folder", folder: folder)

            // Review dialog (closed again without cleaning).
            model.screen = .caches
            model.startReview(ReviewRequest(title: "Review selected caches", detail: "Snapshot preview only.",
                                            items: Array(model.results[.caches].prefix(5)), historyName: "snapshot"))
            try? await Task.sleep(for: .milliseconds(1500))
            if let sheet = NSApp.windows.first(where: { $0.isSheet && $0.isVisible }) {
                capture(window: sheet, name: "light-review-sheet", folder: folder)
            }
            model.closeReview()
            try? await Task.sleep(for: .milliseconds(500))
            NSApp.terminate(nil)
        }
    }

    private static func capture(name: String, folder: String) {
        guard let window = NSApp.windows.first(where: { $0.isVisible && !$0.isSheet && $0.contentView != nil }) else { return }
        capture(window: window, name: name, folder: folder)
    }

    private static func capture(window: NSWindow, name: String, folder: String) {
        guard let view = window.contentView?.superview ?? window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        let safe = name.replacingOccurrences(of: " ", with: "-")
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(folder)/\(safe).png"))
    }
}
