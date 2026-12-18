import SwiftUI
import WatchKit
import ShuttlXShared

/// Controls page: two big circles, green Pause, red End.
struct ControlsPage: View, WorkoutPage {
    @Environment(WatchWorkoutManager.self) var workoutManager
    let hrCalculator: HeartRateZoneCalculator
    /// END tapped: TrainingView raises the confirm card.
    let onEnd: () -> Void

    var body: some View {
        #if DEBUG
        let _ = BodyCounter.hit("ControlsPage")
        #endif
        // V1.1 (I10): two circles as wide as the row allows, capped by the height left
        // under the header with room for the safety banner (40mm about 69 pt).
        let d = max(56, min((screenWidth - 12) / 2, (screenHeight * 0.35).rounded(.down)))
        let headerSize = WatchScale.pt(16)
        return VStack(spacing: 0) {
            // Time + BPM: HR never leaves the screen (audit W1 / 1E).
            HStack(alignment: .firstTextBaseline) {
                ElapsedTimerText(referenceDate: workoutManager.timerReferenceDate,
                                 clock: workoutManager.clock,
                                 baseSize: headerSize,
                                 availableWidth: (screenWidth - 16) * 0.55,
                                 color: workoutManager.isPaused ? ShuttlXColor.ctaWarning : ShuttlXColor.metricTime)
                Spacer(minLength: 4)
                ControlsHeartRate(size: headerSize)
            }
            .padding(.horizontal, 8)
            .padding(.bottom, WatchScale.pt(10))

            HStack(spacing: 4) {
                Button(action: {
                    // Pause = stop, resume = start (Apple Workout pairing). Rest steps keep
                    // directionDown, so a pause no longer feels like a rest step.
                    #if os(watchOS)
                    WKInterfaceDevice.current().play(workoutManager.isPaused ? .start : .stop)
                    #endif
                    if workoutManager.isPaused {
                        workoutManager.resumeWorkout()
                    } else {
                        workoutManager.pauseWorkout()
                    }
                }) {
                    controlCircle(workoutManager.isPaused ? "Resume" : "Pause",
                                  glyph: workoutManager.isPaused ? "play.fill" : "pause.fill",
                                  fill: ShuttlXColor.ctaPrimary, text: ShuttlXColor.iconOnCTA, diameter: d)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(workoutManager.isPaused ? "Resume workout" : "Pause workout")

                // No haptic on the tap: nothing has stopped yet. The confirm card plays
                // `.stop` after End & Save or Discard.
                Button(action: onEnd) {
                    controlCircle("End", glyph: "xmark", fill: ShuttlXColor.ctaDestructive, text: .white, diameter: d)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("End workout")
                .accessibilityHint("Asks to save and end, or keep going")
            }

            // The banner, else the zone word. Its own view: an HR sample re-renders only
            // this slot and the header BPM, never the circles.
            ControlsZoneSlot(hrCalculator: hrCalculator)
                .padding(.top, WatchScale.pt(10))
            // No hint: the page dots show the pages (watch plan step 3).
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Glyph over the word ("Pause" / "Resume", "End"), solved for the circle.
    private func controlCircle(_ label: String, glyph: String, fill: Color, text: Color, diameter: CGFloat) -> some View {
        VStack(spacing: diameter * 0.04) {
            Image(systemName: glyph)
                .font(.system(size: diameter * 0.3, weight: .bold))
            Text(label)
                .font(.system(size: max(10, min(WatchScale.pt(14), diameter * 0.75 / (6 * 0.62))), weight: .heavy))
                .lineLimit(1)
                .fixedSize()
        }
            .foregroundStyle(text)
            .frame(width: diameter, height: diameter)
            .background(fill, in: Circle())
            .contentShape(Circle())
    }
}

/// Header BPM (reads HR, so it is kept out of `ControlsPage`).
private struct ControlsHeartRate: View {
    @Environment(WatchWorkoutManager.self) var workoutManager
    let size: CGFloat

    var body: some View {
        let hr = workoutManager.heartRate
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(hr > 0 ? "\(hr)" : "\u{2014}")
                .font(.system(size: size, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(ShuttlXColor.metricHeartRate)
                .fixedSize()
            Text("BPM")
                .font(.system(size: WatchScale.text(10), weight: .bold))
                .foregroundStyle(ShuttlXColor.metricHeartRate.opacity(0.7))
                .fixedSize()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(hr > 0 ? "Heart rate \(hr) beats per minute" : "Heart rate no data")
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// Under the circles: "Ease off" or the no-HR banner when one applies (it wins the
/// slot), else the EASY / STEADY / HARD capsule at the Workout page's size (V1.2).
/// No limit and no age, or effort-only: nothing.
private struct ControlsZoneSlot: View, WorkoutPage {
    @Environment(WatchWorkoutManager.self) var workoutManager
    let hrCalculator: HeartRateZoneCalculator

    var body: some View {
        #if DEBUG
        let _ = BodyCounter.hit("ControlsZoneSlot")
        #endif
        let labelSize = max(10, screenHeight * 0.08)
        if isHighIntensityWarning {
            highIntensityWarningView(labelSize: labelSize)
                .padding(.horizontal, 8)
        } else if workoutManager.noHeartRateDetected {
            noHeartRateBanner(labelSize: labelSize)
        } else if let word = heartZoneWord {
            zoneCapsule(word)
        }
    }
}

/// END: confirm first, Discard needs a second confirmation (audit W6 / 6B).
enum EndPromptStage { case confirm, discard }

extension TrainingView {
    /// "0:24:13 · 3.42 km" for the end card (time and distance drawn in their colours).
    var endSummaryLine: String { "\(endTimeText) \u{00B7} \(distanceText)" }
    var endTimeText: String { FormattingUtils.formatTimer(workoutManager.elapsedTime) }
}

/// End & Save is the primary action; Discard is small and asks again.
struct EndWorkoutPrompt: View {
    let stage: EndPromptStage
    let summaryLine: String
    let timeText: String
    let distanceText: String
    let onEndAndSave: () -> Void
    let onKeepGoing: () -> Void
    let onAskDiscard: () -> Void
    let onDiscard: () -> Void

    var body: some View {
        switch stage {
        case .confirm:
            WatchPromptCard(announcement: "End workout? \(summaryLine)") {
                Text("End workout?")
                    .font(.system(size: WatchScale.pt(17), weight: .heavy))
                HStack(spacing: 4) {
                    Text(timeText).foregroundStyle(ShuttlXColor.metricTime)
                    Text("\u{00B7}").foregroundStyle(ShuttlXColor.textSecondary)
                    Text(distanceText).foregroundStyle(ShuttlXColor.metricDistance)
                }
                    .font(.system(size: WatchScale.text(12), weight: .bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.top, WatchScale.pt(3))
                    .accessibilityElement(children: .combine)
            } buttons: {
                Button("End & Save", action: onEndAndSave)
                    .buttonStyle(WatchPillButtonStyle.primary)
                    .accessibilityHint("Saves the workout and shows your summary")
                Button("Keep going", action: onKeepGoing)
                    .buttonStyle(WatchPillButtonStyle.secondary)
                    .accessibilityHint("Goes back to the workout")
                Button("Discard", action: onAskDiscard)
                    .font(.system(size: WatchScale.text(12), weight: .semibold))
                    .foregroundStyle(ShuttlXColor.ctaDestructive)
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity, minHeight: 24)
                    .contentShape(Rectangle().inset(by: -10))   // ~44pt hit area
                    .accessibilityHint("Asks again before deleting this workout")
            }
        case .discard:
            WatchPromptCard(announcement: "Discard this workout? It won't be saved to Health or ShuttlX.") {
                Text("Discard workout?")
                    .font(.system(size: WatchScale.pt(17), weight: .heavy))
                Text("It won't be saved to Health or ShuttlX.")
                    .font(.system(size: WatchScale.text(11)))
                    .foregroundStyle(ShuttlXColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, WatchScale.pt(3))
            } buttons: {
                Button("Keep", action: onKeepGoing)
                    .buttonStyle(WatchPillButtonStyle.primary)
                    .accessibilityHint("Goes back to the workout")
                Button("Discard", action: onDiscard)
                    .buttonStyle(WatchPillButtonStyle.endAndSave)
                    .accessibilityHint("Deletes this workout")
            }
        }
    }
}
