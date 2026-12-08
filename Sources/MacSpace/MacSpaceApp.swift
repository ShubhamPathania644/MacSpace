import AppKit
import SwiftUI

@main
struct MacSpaceApp: App {
    @StateObject private var model = AppModel()
    @AppStorage(Prefs.appearance) private var appearance = "system"

    init() {
        Prefs.register()
        // `MacSpace --report` prints a read-only scan summary to the terminal and exits.
        if let i = CommandLine.arguments.firstIndex(of: "--find-duplicates"), i + 1 < CommandLine.arguments.count {
            CLIReport.findDuplicates(in: CommandLine.arguments[i + 1])
            exit(0)
        }
        if CommandLine.arguments.contains("--report") {
            CLIReport.run()
            exit(0)
        }
    }

    var body: some Scene {
        WindowGroup("MacSpace") {
            RootView()
                .environmentObject(model)
                .frame(minWidth: 1100, minHeight: 700)
                .onAppear {
                    applyAppearance()
                    Brand.followAppearanceInDock()
                }
                .onChange(of: appearance) { _, _ in applyAppearance() }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1320, height: 860)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { model.screen = .settings }.keyboardShortcut(",")
            }
            CommandGroup(after: .newItem) {
                Button("Scan My Mac") { model.scanAll() }.keyboardShortcut("r")
            }
            CommandMenu("Go") {
                ForEach(Array(Screen.allCases.enumerated()), id: \.element) { index, screen in
                    Button(screen.rawValue) { model.screen = screen }
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                }
            }
        }
    }

    private func applyAppearance() {
        switch appearance {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: NSApp.appearance = nil
        }
    }
}
