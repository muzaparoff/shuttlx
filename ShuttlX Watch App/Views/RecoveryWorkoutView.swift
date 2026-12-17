import SwiftUI
#if os(watchOS)
import WatchKit
import ShuttlXShared
#endif

/// Gym recovery main page. The state tag (READY / SET N / REST m:ss) sits on the
/// system-clock line like the free-run activity tag, BPM is the hero with the
/// EASY / STEADY / HARD word next to it, and one contextual button drives the flow:
///
///   - `.idle` / `.rest` -> "Start Set" (green ctaPrimary)
///   - `.work`           -> "End Set"   (red ctaDestructive)
///
/// The heart cues come from the `WorkoutPage` helpers so every mode uses one heart
/// reference (`resolvedHeartLimit`): the zone word, and the "Ease off" or no-HR banner.
/// At 90 % of the limit `WorkoutMainPage` shows `HeartLimitPage` instead, with `GymSetButton`
/// at the bottom. Sizes are mockup px via `WatchScale`, solved, never scaled.
struct RecoveryWorkoutView: View, WorkoutPage {
    @Environment(WatchWorkoutManager.self) var workoutManager
    let hrCalculator: HeartRateZoneCalculator
    /// Same pinning as the free-run pages: the page ends at the screen bottom.
    let pageHeight: CGFloat?

    var body: some View {
        let hr = workoutManager.heartRate
        let word = heartZoneWord
        // A banner is showing: the rest rings step aside to pay for it on 40mm.
        let bannerShown = isHighIntensityWarning || workoutManager.noHeartRateDetected
        let h = WatchScale.height
        let unitSize = WatchScale.text(11)
        let timeSize = WatchScale.pt(16)
        let capsuleSize = WatchScale.text(13)
        let ring = Self.ringDiameter
        let captionSize = WatchScale.text(10)
        let buttonHeight = max(44, WatchScale.pt(50))
        let bannerLabel = max(10, h * 0.08)
        // V1.1 (I7): every row but the HR hero has a fixed height, so the hero is
        // solved from what is left of the page (cap pt(50)) and from the row width
        // (three digits at 0.62em plus "BPM"). Solved, never scaled.
        let fixed = unitSize * 1.2                                   // tag line
            + max(timeSize * 1.2, capsuleSize * 1.4 + 3)             // time + zone capsule
            + 2 * WatchScale.pt(4)
            + max(ring + captionSize * 1.2 + 2, bannerLabel * 2.4 + 8) // rest rings or banner
            + 4 + buttonHeight
        let available = (pageHeight ?? h * 0.89) - max(10, h * 0.055) - fixed
        let widthFit = (WatchScale.width - 16 - CGFloat(3) * 0.62 * unitSize - 4) / (3 * 0.62)
        let hrSize = max(24, min(WatchScale.pt(50), widthFit, available / 1.2).rounded(.down))
        #if DEBUG
        let _ = BodyCounter.hit("RecoveryWorkoutView")
        let _ = BodyCounter.enabled ? Self._printChanges() : ()
        #endif

        return VStack(spacing: 0) {
            GymStateTag()
                .frame(maxWidth: .infinity, alignment: .leading)

            // Total time stays on the gym page (yellow), the zone word right after it:
            // the right end of this row meets the system clock on 46mm (snapshot 2026-12-17).
            HStack(alignment: .center, spacing: 6) {
                WorkoutClockReader(clock: workoutManager.clock) { elapsed in
                    Text(FormattingUtils.formatTimer(elapsed))
                        .font(.system(size: timeSize, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(workoutManager.isPaused ? ShuttlXColor.ctaWarning : ShuttlXColor.metricTime)
                        .fixedSize()
                        .accessibilityLabel("Elapsed time \(FormattingUtils.formatTimer(elapsed))")
                }
                if let word { zoneCapsule(word, size: capsuleSize) }
                Spacer(minLength: 0)
            }
            .padding(.top, WatchScale.pt(4))

            Spacer(minLength: WatchScale.pt(2))

            // HR hero in the heart-rate red; the capsule above carries the zone.
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(hr > 0 ? "\(hr)" : "\u{2014}")
                    .font(.system(size: hrSize, weight: .heavy))
                    .monospacedDigit()
                    .foregroundStyle(hr > 0 ? ShuttlXColor.metricHeartRate : ShuttlXColor.textSecondary)
                    .contentTransition(.numericText())
                    .fixedSize()
                Text("BPM")
                    .font(.system(size: unitSize, weight: .bold))
                    .foregroundStyle(ShuttlXColor.metricHeartRate.opacity(0.7))
                    .fixedSize()
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(hr > 0
                                ? "Heart rate \(hr) beats per minute" + (word.map { ", effort \($0.lowercased())" } ?? "")
                                : "Heart rate no data")
            .accessibilityAddTraits(.updatesFrequently)

            Spacer(minLength: WatchScale.pt(2))

            if bannerShown {
                gymSafetyBanner
            } else if workoutManager.recoveryState == .rest {
                // Only a rest follows the clock; the other states draw the rings once.
                WorkoutClockReader(clock: workoutManager.clock) { _ in restRings(rest: restElapsed) }
            } else {
                restRings(rest: nil)
            }

            Spacer(minLength: 4)

            GymSetButton()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 8)
        // Keep the button clear of the TabView page dots.
        .padding(.bottom, max(10, WatchScale.height * 0.055))
        .frame(height: pageHeight)
    }

    /// pt(34), at least 36 so "1:00" at the 10 pt floor fits inside the line on 40mm.
    static var ringDiameter: CGFloat { max(36, WatchScale.pt(34)) }

    /// Wall-clock rest time, read inside a 1 Hz `WorkoutClockReader` so only these
    /// subtrees re-render each second (the manager publishes `restStartTime` once per rest).
    private var restElapsed: TimeInterval {
        workoutManager.restStartTime.map { Date().timeIntervalSince($0) } ?? 0
    }

    /// The 1:00 and 2:00 rest marks as two fixed rings (always the same row height).
    private func restRings(rest: TimeInterval?) -> some View {
        HStack(spacing: 6) {
            restRing(minute: 1, rest: rest, value: workoutManager.latestHRR1)
            restRing(minute: 2, rest: rest, value: workoutManager.latestHRR2)
        }
        .frame(maxWidth: .infinity)
    }

    /// Grey track with "1:00" before a rest; fills in the distance cyan during one; a
    /// captured mark shows the drop ("−24") and "BPM · 1 MIN" under it. Neutral cyan,
    /// never green or red: it describes, it does not judge.
    private func restRing(minute: Int, rest: TimeInterval?, value: Int?) -> some View {
        let mark = TimeInterval(minute * 60)
        let label = "\(minute):00"
        let done = value != nil && (rest.map { $0 >= mark } ?? true)
        let fraction = done ? 1 : rest.map { min(1, $0 / mark) } ?? 0
        let d = Self.ringDiameter
        let line = max(3, WatchScale.pt(4))
        let inside = done ? "\u{2212}\(value ?? 0)" : label
        let insideSize = max(10, min(WatchScale.pt(12), (d - 2 * line - 2) / (CGFloat(inside.count) * 0.62))).rounded(.down)
        let cyan = ShuttlXColor.metricDistance
        return VStack(spacing: 2) {
            ZStack {
                GlassRing(arcs: fraction > 0 ? [GlassRing.Arc(fraction: fraction, color: cyan)] : [],
                          trackColor: .white, trackOpacity: 0.18, lineWidth: line)
                Text(inside)
                    .font(.system(size: insideSize, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(done ? cyan : ShuttlXColor.textSecondary)
                    .fixedSize()
            }
            .frame(width: d, height: d)
            Text("BPM \u{00B7} \(minute) MIN")
                .font(.system(size: WatchScale.text(10), weight: .bold))
                .foregroundStyle(cyan.opacity(0.7))
                .fixedSize()
                .opacity(done ? 1 : 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(done
                            ? "\(label) mark: \(value ?? 0) BPM drop"
                            : rest != nil ? "\(label) mark not yet reached" : "\(label) mark")
    }
}

/// `● READY` / `● SET 2` / `● REST 00:48`, or `⏸︎ PAUSED`, in the free-run tag style.
/// Short enough to share the top line with the system clock on 40mm.
struct GymStateTag: View {
    @Environment(WatchWorkoutManager.self) var workoutManager

    var body: some View {
        if workoutManager.isPaused {
            tag("\u{23F8}\u{FE0E} PAUSED", ShuttlXColor.ctaWarning, a11y: "Paused")
        } else {
            switch workoutManager.recoveryState {
            case .idle:
                tag("\u{25CF} READY", ShuttlXColor.textSecondary, a11y: "Ready")
            case .work:
                tag("\u{25CF} SET \(workoutManager.recoverySetNumber)", ShuttlXColor.ctaPrimary,
                    a11y: "Set \(workoutManager.recoverySetNumber)")
            case .rest:
                // The rest clock feeds the 1:00 / 2:00 marks; only this tag re-renders per second.
                WorkoutClockReader(clock: workoutManager.clock) { _ in
                    let rest = workoutManager.restStartTime.map { Date().timeIntervalSince($0) } ?? 0
                    // V1.1: rest in the distance cyan (amber is for paused and instructions).
                    tag("\u{25CF} REST \(FormattingUtils.formatTimer(rest))", ShuttlXColor.metricDistance,
                        a11y: "Rest \(FormattingUtils.formatTimer(rest))")
                }
            }
        }
    }

    private func tag(_ text: String, _ color: Color, a11y: String) -> some View {
        let size = WatchScale.text(11)
        return Text(text)
            .font(.system(size: size, weight: .bold))
            .tracking(size * 0.08)
            .monospacedDigit()
            .foregroundStyle(color)
            .fixedSize()
            .accessibilityLabel(a11y)
    }
}

/// The one gym control: green "Start Set" (ready / rest), red "End Set" (set).
/// No haptic here: the set event in `WatchWorkoutManager.processRecoveryEvents`
/// plays it (`.click` on start, `.stop` on end), so a tap buzzes once.
struct GymSetButton: View {
    @Environment(WatchWorkoutManager.self) var workoutManager

    var body: some View {
        let working = workoutManager.recoveryState == .work
        let set = workoutManager.recoverySetNumber
        Button {
            if working {
                workoutManager.manualEndStation()
            } else {
                workoutManager.manualStartStation()
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: working ? "stop.fill" : "play.fill")
                Text(working ? "End Set" : "Start Set")
                    .fixedSize()
            }
            .font(.system(size: WatchScale.pt(17), weight: .heavy))
            .foregroundStyle(ShuttlXColor.iconOnCTA)
            .frame(maxWidth: .infinity)
            .frame(height: max(44, WatchScale.pt(50)))
            .background(Capsule().fill(working ? ShuttlXColor.ctaDestructive : ShuttlXColor.ctaPrimary))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(working ? "End Set" : "Start Set")
        .accessibilityHint(working
                           ? "Ends set \(set) and starts a rest period"
                           : workoutManager.recoveryState == .rest
                               ? "Begins the next set and records this rest period"
                               : "Begins set 1 of your heart recovery workout")
    }
}
