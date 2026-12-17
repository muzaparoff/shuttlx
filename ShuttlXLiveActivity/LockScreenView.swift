import SwiftUI
import WidgetKit
import ActivityKit
import AppIntents

// The extension does not link ShuttlXShared or the Theme files, so ShuttlXColor / ShuttlXFont
// are unavailable here. Colours below are the Clean theme's own values (.green running,
// .orange walking, .red heart rate / destructive) and fonts are system fonts at the sizes
// the mockup specifies.

typealias LAState = WorkoutActivityAttributes.ContentState

enum LAStyle {
    static func color(_ activity: String) -> Color {
        switch activity {
        case "running": return .green
        case "walking": return .orange
        default: return .secondary
        }
    }

    static func label(_ activity: String) -> String {
        switch activity {
        case "running": return "RUN"
        case "walking": return "WALK"
        default: return "WORKOUT"
        }
    }

    /// V1.1 metric colours (the extension cannot import the theme: one local table, same hex values as
    /// `ThemeColors.metric*`). The card sits on a dark tint, so the dark-mode fills are right here.
    static let timeYellow = Color(red: 1.0, green: 0xD6 / 255, blue: 0x0A / 255)         // #FFD60A
    static let distanceCyan = Color(red: 0x64 / 255, green: 0xD2 / 255, blue: 1.0)       // #64D2FF
    static let paceGreen = Color(red: 0x30 / 255, green: 0xD1 / 255, blue: 0x58 / 255)   // #30D158
    static let heartRed = Color(red: 1.0, green: 0x45 / 255, blue: 0x3A / 255)           // #FF453A
    static let easyGreen = Color(red: 0.55, green: 0.85, blue: 0.62)

    /// EASY pale green, STEADY green, HARD orange. Never red.
    static func zoneColor(_ word: String) -> Color {
        switch word {
        case "HARD": return Color(red: 1.0, green: 0x9F / 255, blue: 0x0A / 255)   // #FF9F0A
        case "STEADY": return paceGreen
        default: return easyGreen
        }
    }

    /// Distance in the user's unit (App Group `distanceUnit` "km" | "mi", else the region), 2 decimals.
    static func distanceText(_ km: Double) -> String {
        let stored = UserDefaults(suiteName: "group.com.shuttlx.shared")?.string(forKey: "distanceUnit")
        let miles = stored == "mi" || (stored == nil && Locale.current.measurementSystem == .us)
        return miles ? String(format: "%.2f mi", km / 1.609344) : String(format: "%.2f km", km)
    }

    static func formatTimer(_ interval: TimeInterval) -> String {
        let t = Int(interval)
        let h = t / 3600, m = (t % 3600) / 60, s = t % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }
}

/// Elapsed time: system-ticking while running, static while paused (the watch stops broadcasting).
struct LATimer: View {
    let state: LAState
    var body: some View {
        Group {
            if state.isPaused {
                Text(LAStyle.formatTimer(state.elapsedTime))
            } else {
                Text(timerInterval: state.timerReferenceDate...Date.distantFuture, countsDown: false)
            }
        }
        .monospacedDigit()
        .multilineTextAlignment(.leading)
    }
}

/// Outlined status capsule (V1.1): colour at 18 % fill, 1.5 pt stroke, rounded heavy text.
struct LACapsule: View {
    let word: String
    var size: CGFloat = 12
    var body: some View {
        let c = LAStyle.zoneColor(word)
        Text(word)
            .font(.system(size: size, weight: .heavy, design: .rounded))
            .foregroundStyle(c)
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(c.opacity(0.18), in: Capsule())
            .overlay(Capsule().strokeBorder(c, lineWidth: 1.5))
    }
}

/// 7pt ribbon of parts so far; falls back to one capsule in the current activity colour.
struct LARibbon: View {
    let state: LAState
    var height: CGFloat = 7

    private var parts: [WorkoutActivityAttributes.Part] {
        if let p = state.parts, !p.isEmpty { return p }
        return [.init(activity: state.currentActivity, seconds: 1)]
    }

    var body: some View {
        let total = Double(max(1, parts.reduce(0) { $0 + $1.seconds }))
        GeometryReader { geo in
            HStack(spacing: 2) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                    Capsule()
                        .fill(LAStyle.color(part.activity))
                        .frame(width: max(6, geo.size.width * Double(part.seconds) / total))
                }
            }
        }
        .frame(height: height)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }
}

struct LAButtons: View {
    let state: LAState
    var body: some View {
        HStack(spacing: 8) {
            Button(intent: PauseResumeWorkoutIntent(resume: state.isPaused)) {
                Text(state.isPaused ? "Resume" : "Pause")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(.white.opacity(0.16), in: Capsule())
            }
            Button(intent: EndWorkoutIntent()) {
                Text("Finish…")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color(red: 0.016, green: 0.129, blue: 0.05))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Color.green, in: Capsule())
            }
        }
        .buttonStyle(.plain)
    }
}

struct LockScreenView: View {
    let context: ActivityViewContext<WorkoutActivityAttributes>

    var body: some View { LockScreenCard(state: context.state) }
}

/// Pure-state card so a DEBUG host (and previews) can render it without an ActivityViewContext.
struct LockScreenCard: View {
    let state: LAState

    private var statusText: String {
        if state.isPaused { return state.pauseReason == "noMotion" ? "Paused – no motion" : "Paused" }
        return LAStyle.label(state.currentActivity)
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("● \(statusText)")
                    .font(.system(size: 12, weight: .heavy))
                    .tracking(0.7)
                    .foregroundStyle(state.isPaused ? Color.orange : LAStyle.color(state.currentActivity))
                Spacer()
                Text("Apple Watch")
                    .font(.system(size: 12))
                    .opacity(0.7)
            }

            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 0) {
                    LATimer(state: state)
                        .font(.system(size: 34, weight: .semibold, design: .rounded))
                        .foregroundStyle(state.isPaused ? Color.secondary : LAStyle.timeYellow)
                    if state.distance > 0 {
                        Text(LAStyle.distanceText(state.distance))
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(LAStyle.distanceCyan)
                    }
                }
                Spacer(minLength: 8)
                if state.heartRate > 0 {
                    VStack(alignment: .trailing, spacing: 0) {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text("\(state.heartRate)")
                                .font(.system(size: 26, weight: .bold, design: .rounded))
                                .foregroundStyle(LAStyle.heartRed)
                            Text("bpm")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(LAStyle.heartRed.opacity(0.7))
                        }
                        if let zone = state.zoneWord {
                            LACapsule(word: zone)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Heart rate \(state.heartRate) beats per minute\(state.zoneWord.map { ", " + $0.lowercased() } ?? "")")
                }
            }

            LARibbon(state: state)
            LAButtons(state: state)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .activityBackgroundTint(.black.opacity(0.75))
        // Tapping deep-links into ShuttlX (handled by ShuttlXApp.onOpenURL).
        .widgetURL(URL(string: "shuttlx://workout/active"))
    }
}
