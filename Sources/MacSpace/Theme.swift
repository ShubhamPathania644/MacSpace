import AppKit
import SwiftUI

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension Color {
    /// A color that follows the window's light/dark appearance.
    static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(hex: dark) : NSColor(hex: light)
        })
    }
}

/// MacSpace palette (converted from the design's OKLCH tokens).
enum Theme {
    static let background = Color.dynamic(0xF4F6F8, 0x14171C)
    static let windowShell = Color.dynamic(0xF9FAFC, 0x1C2025)
    static let foreground = Color.dynamic(0x191F25, 0xEBEFF2)
    static let card = Color.dynamic(0xFCFDFF, 0x1F2329)
    static let primary = Color.dynamic(0x047AD1, 0x4EA4F1)
    static let primaryForeground = Color.dynamic(0xFBFCFD, 0x10171F)
    static let muted = Color.dynamic(0xECEFF2, 0x282C30)
    static let mutedForeground = Color.dynamic(0x656D76, 0x9A9FA6)
    static let accent = Color.dynamic(0xE0E7EE, 0x33383F)
    static let border = Color.dynamic(0xD4D8DD, 0x41454A)
    static let input = Color.dynamic(0xDBDEE3, 0x3C4045)
    static let destructive = Color.dynamic(0xDB2C2B, 0xF36358)
    static let sidebar = Color.dynamic(0xEDEFF2, 0x181C21)
    static let sidebarAccent = Color.dynamic(0xDBE2E9, 0x2C3136)
    static let sidebarForeground = Color.dynamic(0x1D2228, 0xDEE2E5)
    static let safe = Color.dynamic(0x318C4C, 0x63B376)
    static let review = Color.dynamic(0xCE8700, 0xE6AC4C)
    static let protected = Color.dynamic(0xD33B36, 0xF9786C)
    static let diskSystem = Color.dynamic(0x1C8EE4, 0x4EA4F1)
    static let diskApps = Color.dynamic(0xB083E0, 0xBE95EC)
    static let diskDocuments = Color.dynamic(0xDE9217, 0xEDA842)
    static let diskPhotos = Color.dynamic(0x32B487, 0x51BF95)
    static let diskOther = Color.dynamic(0x8294AB, 0x96A6BB)
    static let diskFree = Color.dynamic(0xD9DFE5, 0x41454C)

    static let tilePalette: [Color] = [primary, diskApps, diskDocuments, diskPhotos, diskSystem, diskOther]

    static func color(for safety: SafetyLevel) -> Color {
        switch safety {
        case .safe: return safe
        case .review: return review
        case .protected: return protected
        }
    }
}

extension Font {
    static func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight) }
}
