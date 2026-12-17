import SwiftUI
import ShuttlXShared

// Flat "timeline" look for Today / Session detail (approved mockup, 2026-10).
// Clean: grouped-grey screen + flat grouped-white card, no border or shine.
// Any future theme keeps its own card and background.

extension View {
    @ViewBuilder
    func timelineCard(radius: CGFloat = 14) -> some View {
        if ThemeManager.shared.current.id == "clean" {
            self.background(Color(.secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        } else {
            self.themedCard()
        }
    }

    @ViewBuilder
    func timelineScreenBackground() -> some View {
        if ThemeManager.shared.current.id == "clean" {
            self.background(Color(.systemGroupedBackground).ignoresSafeArea())
        } else {
            self.themedScreenBackground()
        }
    }
}

extension ShuttlXColor {
    /// Green for TEXT and thin icons on light backgrounds (system green is ~2.2:1 on white; this is ~5.3:1,
    /// darker again with Increase Contrast). Dark mode keeps system green. Fills keep `ctaPrimary`.
    static var accentText: Color {
        Color(UIColor { trait in
            if trait.userInterfaceStyle == .dark { return .systemGreen }
            return trait.accessibilityContrast == .high
                ? UIColor(red: 0.07, green: 0.34, blue: 0.13, alpha: 1)
                : UIColor(red: 0.12, green: 0.48, blue: 0.20, alpha: 1)
        })
    }

    // V1.1 metric TEXT colours: one per metric. Light values are >= 4.8:1 on #F2F2F7; dark values are the
    // fills (`metricTime` ...). Fills (bars, rings, dots) use the metric token itself.
    private static func metricText(light: UInt32, dark: UInt32) -> Color {
        func ui(_ v: UInt32) -> UIColor {
            UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                    blue: CGFloat(v & 0xFF) / 255, alpha: 1)
        }
        return Color(UIColor { $0.userInterfaceStyle == .dark ? ui(dark) : ui(light) })
    }
    static var timeText: Color { metricText(light: 0x7A5E00, dark: 0xFFD60A) }
    static var distanceText: Color { metricText(light: 0x006A8E, dark: 0x64D2FF) }
    static var paceText: Color { accentText }
    static var speedText: Color { metricText(light: 0x0060C7, dark: 0x0A84FF) }
    static var heartText: Color { metricText(light: 0xC4251B, dark: 0xFF453A) }
    static var caloriesText: Color { metricText(light: 0xB3237A, dark: 0xFF6AB0) }

    /// Amber/yellow for TEXT on light backgrounds (system yellow is ~1.5:1, orange ~2.5:1). Dark mode keeps the system hue.
    static var warningText: Color {
        Color(UIColor { trait in
            if trait.userInterfaceStyle == .dark { return UIColor(red: 1, green: 0x9F / 255, blue: 0x0A / 255, alpha: 1) }   // #FF9F0A
            return trait.accessibilityContrast == .high
                ? UIColor(red: 0.45, green: 0.26, blue: 0.0, alpha: 1)
                : UIColor(red: 0.54, green: 0.33, blue: 0.0, alpha: 1)   // #8A5300
        })
    }

    /// Orange (Walk) for TEXT on light backgrounds.
    static var walkingText: Color {
        Color(UIColor { trait in
            if trait.userInterfaceStyle == .dark { return .systemOrange }
            return UIColor(red: 0.64, green: 0.28, blue: 0.0, alpha: 1)   // #A34700
        })
    }

    /// Text-safe colour for a live heart-rate number (zone colours: green and yellow fail contrast as text).
    static func hrText(_ bpm: Int) -> Color {
        switch HeartRateZoneCalculator.fromSharedDefaults().zone(for: Double(bpm)) {
        case 2: return accentText
        case 3: return warningText
        case 4: return walkingText
        default: return forHRZone(bpm)
        }
    }

    /// Text-safe colour for an activity name (Run green, Walk orange).
    static func activityText(_ a: DetectedActivity) -> Color {
        switch a {
        case .running: return accentText
        case .walking: return walkingText
        default: return textPrimary
        }
    }
}

extension Animation {
    /// nil (no animation) while Reduce Motion is on.
    static func ifAllowed(_ animation: Animation) -> Animation? {
        UIAccessibility.isReduceMotionEnabled ? nil : animation
    }
}
