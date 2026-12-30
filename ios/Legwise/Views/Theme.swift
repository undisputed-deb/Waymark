import SwiftUI
import UIKit

/// App colors, with light and dark values.
enum Theme {
    static let background = adaptive(0xF4F5F2, 0x0E1116)
    static let surface = adaptive(0xFFFFFF, 0x1A1F27)
    static let ink = adaptive(0x14181F, 0xF2F4F7)
    static let ink2 = adaptive(0x4A5260, 0xAEB6C4)
    static let accent = adaptive(0x1F4FD1, 0x8FB0FF)
    static let eco = adaptive(0x0F6B45, 0x5FD3A0)
    static let warn = adaptive(0x8A5300, 0xF2B75C)
    /// Text on a mode color fill.
    static let onMode = adaptive(0xFFFFFF, 0x0E1116)

    static func mode(_ mode: LegMode) -> Color {
        switch mode {
        case .car: adaptive(0x1A1A1F, 0xE6E8EC)
        case .subway, .tram: adaptive(0x1F4FD1, 0x8FB0FF)
        case .bus: adaptive(0xA84300, 0xFF9D5C)
        case .train, .intercity, .ferry, .other: adaptive(0x6B3FA0, 0xC4A2F5)
        case .walk: adaptive(0x5A6270, 0xA9B1BE)
        case .bike, .bikeshare: adaptive(0x00707A, 0x4FD0DB)
        case .scooter: adaptive(0xA8246B, 0xFF8CC3)
        }
    }

    private static func adaptive(_ light: Int, _ dark: Int) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }
}

extension View {
    func themedList() -> some View {
        scrollContentBackground(.hidden).background(Theme.background)
    }
}
