import WidgetKit
import SwiftUI

// MARK: - WidgetTheme
// Provides background, surface, and accent colors per theme ID.
// Widget extensions cannot access ShuttlXColor/ThemeManager — all colors are defined locally.
//
// Only "clean" is a live theme (Synthwave, Arcade, Classic Radio, Neovim, FM Tuner,
// VU Meter and Mixtape were deleted app-wide). Unknown ids fall back to Clean.

struct WidgetTheme {
    let background: Color
    let backgroundDark: Color  // slightly darker, used as gradient end
    let surface: Color
    let accent: Color

    static func forID(_ id: String) -> WidgetTheme {
        // Single theme today; switch on `id` when another is added.
        return WidgetTheme(
            background:     Color(red: 0.08, green: 0.08, blue: 0.12),
            backgroundDark: Color(red: 0.04, green: 0.04, blue: 0.08),
            surface:        Color(red: 0.14, green: 0.14, blue: 0.20),
            accent:         Color(red: 0.25, green: 0.80, blue: 0.45)   // system green
        )
    }

    /// Reads the active theme ID from the App Group UserDefaults. Shared by
    /// every timeline provider in this target — avoids re-implementing the
    /// same UserDefaults lookup per widget file.
    static func currentThemeID() -> String {
        UserDefaults(suiteName: "group.com.shuttlx.shared")?.string(forKey: "selectedThemeID") ?? "clean"
    }

    static func fromDefaults() -> WidgetTheme {
        forID(currentThemeID())
    }
}

// MARK: - Semantic metric colors (fixed, independent of theme)

/// V1.1: the six metric colours, the same hex values as `ThemeColors.metric*` (widgets cannot import the theme).
/// Widgets sit on a dark surface, so the dark-mode fills are right. The weekly goal ring stays green (accent).
enum WidgetMetricColor {
    static let duration  = Color(red: 1.0, green: 0xD6 / 255, blue: 0x0A / 255)         // time    #FFD60A
    static let distance  = Color(red: 0x64 / 255, green: 0xD2 / 255, blue: 1.0)         // distance #64D2FF
    static let pace      = Color(red: 0x30 / 255, green: 0xD1 / 255, blue: 0x58 / 255)  // pace    #30D158
    static let speed     = Color(red: 0x0A / 255, green: 0x84 / 255, blue: 1.0)         // speed   #0A84FF
    static let heartRate = Color(red: 1.0, green: 0x45 / 255, blue: 0x3A / 255)         // heart   #FF453A
    static let calories  = Color(red: 1.0, green: 0x6A / 255, blue: 0xB0 / 255)         // energy  #FF6AB0
}
