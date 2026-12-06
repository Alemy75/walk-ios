import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

/// All colours used by the placeholder vector art and UI chrome.
enum Palette {
    // Wolf
    static let fur = Color(hex: 0x8E98AB)
    static let furDark = Color(hex: 0x6C7588)
    static let furFar = Color(hex: 0x5E6678)
    static let furLight = Color(hex: 0xE3E7EE)
    static let earInner = Color(hex: 0xC9A3A8)
    static let nose = Color(hex: 0x2A2E39)
    static let eye = Color(hex: 0x23262F)
    static let tongue = Color(hex: 0xF07A8A)
    static let outline = Color(hex: 0x4A5163)

    // UI
    static let accent = Color(hex: 0xFF7A2F)
    static let ink = Color(hex: 0x1F2430)
    static let inkSoft = Color(hex: 0x6B7280)
    static let paper = Color(hex: 0xF7F4EF)
    static let card = Color.white
    static let coin = Color(hex: 0xF5B82E)
    static let coinDark = Color(hex: 0xC98A12)
    static let flame = Color(hex: 0xFF6A2B)
    static let success = Color(hex: 0x2FA36B)
    static let danger = Color(hex: 0xE5484D)

    static func rarity(_ r: Rarity) -> Color {
        switch r {
        case .common: Color(hex: 0x9AA3B2)
        case .rare: Color(hex: 0x3E7BFA)
        case .epic: Color(hex: 0x9B5CF6)
        case .legendary: Color(hex: 0xF2A60C)
        }
    }

    static let gold = Gradient(colors: [Color(hex: 0xFFE08A), Color(hex: 0xF5B82E), Color(hex: 0xD48D0B)])
}
