import AppKit

/// The MacSpace logo, in a light and a dark version (see Support/Icon).
enum Brand {
    /// The rounded logo tile, filling the whole image. `nil` when run outside the app bundle (`swift run`).
    static let logoLight = image("Logo-light")
    static let logoDark = image("Logo-dark")

    /// Full app icons (tile with the standard macOS margin) for the Dock.
    private static let iconLight = image("AppIcon-light")
    private static let iconDark = image("AppIcon-dark")

    private static func image(_ name: String) -> NSImage? {
        Bundle.main.url(forResource: name, withExtension: "png").flatMap(NSImage.init(contentsOf:))
    }

    private static var observation: NSKeyValueObservation?

    /// Shows the dark icon in the Dock while the app is in dark mode and the light one otherwise.
    /// Follows both the system setting and MacSpace's own Appearance setting.
    static func followAppearanceInDock() {
        guard observation == nil, iconLight != nil else { return }
        observation = NSApp.observe(\.effectiveAppearance, options: [.initial, .new]) { app, _ in
            DispatchQueue.main.async {
                let dark = app.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                app.applicationIconImage = dark ? iconDark : iconLight
            }
        }
    }
}
