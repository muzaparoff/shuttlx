import SwiftUI
import ShuttlXShared

/// Full-screen iPhone workout view. Drives `iPhoneWorkoutController` and
/// renders a mode-branched body:
///
///   - `.freeRun`     — elapsed timer hero + metric grid
///   - `.interval`    — step-countdown hero with step-color wash + step pill
///                      + tertiary 2-up rows; identical visual hierarchy to
///                      the watch's Sprint-2 design, scaled up for iPhone
///   - `.gymRecovery` — idle/work/rest sub-views mirroring the watch's
///                      `RecoveryWorkoutView`
///
/// Theme-aware (`.themedScreenBackground()` + `ShuttlXColor.*` / `ShuttlXFont.*`)
/// across all 7 themes. Controls bar is sticky at the bottom with safe-area
/// insets honored. Presented as `.fullScreenCover` so the workout dominates
/// the device during the session.
struct iPhoneWorkoutTimerView: View {
    @ObservedObject var controller: iPhoneWorkoutController
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showingFinishConfirmation = false
    @State private var showingCancelConfirmation = false

    @Environment(ThemeManager.self) private var themeManager
    /// Decoded once (and on appear), not on every redraw.
    @State private var heart = HeartSafetySettings.load()

    var body: some View {
        ZStack {
            // Step-color wash (interval mode only). 8% opacity is the cap that
            // doesn't crush text contrast against the darker themed grounds
            // (tuned on the darkest themes; still right for Clean).
            if let washColor = intervalStepColor {
                washColor
                    .opacity(0.08)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.4),
                               value: controller.intervalEngine?.currentStep?.label)
            }

            standardTimerBody
        }
        .overlay(alignment: .top) {
            if let engine = controller.intervalEngine {
                iOSOverallProgressStrip(engine: engine)
                    .allowsHitTesting(false)
            }
        }
        .themedScreenBackground()
        .onAppear { heart = HeartSafetySettings.load() }
        .alert("Finish Workout", isPresented: $showingFinishConfirmation) {
            Button("Save & Finish") {
                _ = controller.finish()
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(controller.watchLinked
                 ? "Save this workout to your history? Your Apple Watch stops too, and its recording is the one kept."
                 : "Save this workout to your history?")
        }
        .confirmationDialog("Discard workout?", isPresented: $showingCancelConfirmation, titleVisibility: .visible) {
            Button("Discard", role: .destructive) {
                controller.cancel()
                dismiss()
            }
            Button("Keep going", role: .cancel) {}
        } message: {
            Text(controller.watchLinked
                 ? "This workout will not be saved. Your Apple Watch discards its recording too."
                 : "This workout will not be saved.")
        }
    }

    private var standardTimerBody: some View {
        VStack(spacing: 24) {
            header
            if let notice = controller.watchNotice {
                Text(notice)
                    .font(ShuttlXFont.cardCaption)
                    .foregroundStyle(ShuttlXColor.warningText)
                    .accessibilityLabel("Notice: \(notice)")
            }
            heroSection
            metricsSection
            Spacer(minLength: 0)
            controlsBar
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    // MARK: - Header (workout name + step pill)

    private var header: some View {
        HStack(spacing: 8) {
            Text(controller.workoutName.uppercased())
                .font(ShuttlXFont.sectionHeader)
                .foregroundStyle(controller.isPaused ? ShuttlXColor.warningText : ShuttlXColor.accentText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer()
            Button {
                showingCancelConfirmation = true
            } label: {
                Label("Discard workout", systemImage: "trash")
                    .font(ShuttlXFont.cardCaption)
                    .foregroundStyle(ShuttlXColor.ctaDestructive)
                    .frame(minHeight: 44)
            }
            .accessibilityLabel("Discard workout")
        }
    }

    // MARK: - Hero (the largest element on screen)

    @ViewBuilder
    private var heroSection: some View {
        switch controller.mode {
        case .freeRun:
            elapsedTimerHero
        case .interval:
            intervalCountdownHero
        case .gymRecovery:
            recoveryHero
        }
    }

    /// Free-run hero: elapsed time, theme-tinted.
    private var elapsedTimerHero: some View {
        VStack(spacing: 4) {
            Text(FormattingUtils.formatTimer(controller.elapsedTime))
                .font(.system(size: 88, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(ShuttlXColor.timeText)
                .contentTransition(.numericText())
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text("ELAPSED")
                .font(ShuttlXFont.cardCaption.weight(.bold))
                .foregroundStyle(ShuttlXColor.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Elapsed time \(FormattingUtils.formatTimeAccessible(controller.elapsedTime))")
        .accessibilityAddTraits(.updatesFrequently)
    }

    /// Interval hero: step countdown with capsule progress bar — same visual
    /// language as the watch's `intervalCountdownHero`, scaled up.
    private var intervalCountdownHero: some View {
        let engine = controller.intervalEngine
        let stepColor = engine?.currentStep.map { ShuttlXColor.forStepType(appType(for: $0.type)) } ?? ShuttlXColor.textPrimary
        let stepText = engine?.currentStep.map { stepTextColor(appType(for: $0.type)) } ?? ShuttlXColor.textPrimary
        let progress: Double = {
            guard let step = engine?.currentStep, step.duration > 0,
                  let remaining = engine?.currentStepTimeRemaining else { return 0 }
            return 1.0 - (remaining / step.duration)
        }()
        let remaining = engine?.currentStepTimeRemaining ?? 0

        return VStack(spacing: 10) {
            // Step capsule above the countdown: which phase and which step of how many.
            if let engine = engine, let step = engine.currentStep {
                StatusCapsule(title: "\(displayName(for: step.type).uppercased()) \(engine.currentStepIndex + 1)/\(engine.totalStepsCount)",
                              color: stepColor, textColor: stepText, font: ShuttlXFont.cardTitle)
                    .accessibilityHidden(true)
            }
            Text(FormattingUtils.formatTimer(max(0, remaining)))
                .font(.system(size: 104, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(stepText)
                .contentTransition(.numericText())
                .minimumScaleFactor(0.6)
                .lineLimit(1)

            if let engine = engine, engine.totalStepsCount <= 12 {
                stepDots(engine: engine, color: stepColor)
            } else {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(stepColor.opacity(0.15))
                        Capsule()
                            .fill(stepColor)
                            .frame(width: max(0, proxy.size.width * progress))
                            .animation(.ifAllowed(.linear(duration: 1)), value: progress)
                    }
                }
                .frame(height: 6)
                .frame(maxWidth: 280)
            }

            // Next-step preview
            if let next = engine?.nextStep {
                HStack(spacing: 6) {
                    Text("NEXT")
                        .font(ShuttlXFont.cardCaption.weight(.bold))
                        .foregroundStyle(ShuttlXColor.textSecondary.opacity(0.6))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(ShuttlXColor.textSecondary.opacity(0.5))
                    Text(displayName(for: next.type).uppercased())
                        .font(ShuttlXFont.cardCaption.weight(.semibold))
                        .foregroundStyle(stepTextColor(appType(for: next.type)))
                    Text(formatStepDuration(next.duration))
                        .font(ShuttlXFont.cardCaption)
                        .foregroundStyle(ShuttlXColor.textSecondary.opacity(0.6))
                        .monospacedDigit()
                }
                .transition(.opacity)
                .accessibilityLabel("Next: \(displayName(for: next.type)), \(formatStepDuration(next.duration))")
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Time remaining in \(engine?.currentStep.map { displayName(for: $0.type) } ?? "step"), \(FormattingUtils.formatTimeAccessible(remaining))")
        .accessibilityAddTraits(.updatesFrequently)
    }

    /// One dot per step: done = filled, current = ring, ahead = faint. Fewer than 13 steps only.
    private func stepDots(engine: IntervalEngine, color: Color) -> some View {
        HStack(spacing: 8) {
            ForEach(0..<engine.totalStepsCount, id: \.self) { i in
                Circle()
                    .fill(i <= engine.currentStepIndex ? color : color.opacity(0.2))
                    .frame(width: i == engine.currentStepIndex ? 12 : 9, height: i == engine.currentStepIndex ? 12 : 9)
            }
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }

    /// Gym-recovery hero — single unified layout in every state (Sprint 7
    /// redesign). HR is permanently the largest number on screen; the state
    /// pill above + station/rest clock under it communicate "where in the
    /// flow am I", and the two stacked buttons (rendered separately, in the
    /// controls bar) drive the manual transitions.
    private var recoveryHero: some View {
        let bpm = controller.heartRateMonitor.current
        let isRest = controller.recoveryState == .rest

        return VStack(spacing: 10) {
            // State capsule — READY / SET N · set-elapsed / REST · rest-elapsed
            recoveryStatePill

            // HR hero — 104pt in every state
            Text(bpm > 0 ? "\(bpm)" : "—")
                .font(.system(size: 104, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(bpm > 0 ? ShuttlXColor.heartText : ShuttlXColor.textSecondary)
                .contentTransition(.numericText())
                .minimumScaleFactor(0.6)
                .lineLimit(1)

            HStack(spacing: 8) {
                Text("BPM")
                    .font(ShuttlXFont.cardCaption.weight(.bold))
                    .foregroundStyle(ShuttlXColor.textSecondary)
                if let word = zoneWord(bpm) { StatusCapsule(zoneWord: word) }
                // Recovering arrow during rest (green when HR safely back in Z1/Z2)
                if isRest && bpm > 0, let safe = isHRSafe(bpm) {
                    Image(systemName: "arrow.down")
                        .foregroundStyle(safe
                                         ? ShuttlXColor.accentText
                                         : ShuttlXColor.heartRate.opacity(0.7))
                }
            }

            // HRR milestone pills — only during rest
            if isRest {
                HStack(spacing: 12) {
                    milestoneBadge(label: "1:00",
                                   reached: controller.restElapsedTime >= 60,
                                   value: controller.latestHRR1)
                    milestoneBadge(label: "2:00",
                                   reached: controller.restElapsedTime >= 120,
                                   value: controller.latestHRR2)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(bpm > 0
                            ? "Heart rate \(bpm) beats per minute, \(recoveryStateA11yLabel)"
                            : "Heart rate no data, \(recoveryStateA11yLabel)")
        .accessibilityAddTraits(.updatesFrequently)
    }

    private var recoveryStatePill: some View {
        let (text, color, textColor): (String, Color, Color) = {
            switch controller.recoveryState {
            case .idle:
                return ("READY", ShuttlXColor.textSecondary, ShuttlXColor.textSecondary)
            case .work:
                return ("SET \(controller.recoverySetNumber) \u{00B7} \(FormattingUtils.formatTimer(controller.stationElapsedTime))",
                        ShuttlXColor.ctaPrimary, ShuttlXColor.accentText)
            case .rest:
                // Rest length in cyan, not graded.
                return ("REST \u{00B7} \(FormattingUtils.formatTimer(controller.restElapsedTime))",
                        ShuttlXColor.metricDistance, ShuttlXColor.distanceText)
            }
        }()
        return StatusCapsule(title: text, color: color, textColor: textColor, font: ShuttlXFont.cardTitle)
            .padding(.vertical, 3)
    }

    private var recoveryStateA11yLabel: String {
        switch controller.recoveryState {
        case .idle: return "ready to start a set"
        case .work: return "on set \(controller.recoverySetNumber)"
        case .rest: return "resting between sets"
        }
    }

    // MARK: - Metrics section (mode-branched)

    @ViewBuilder
    private var metricsSection: some View {
        switch controller.mode {
        case .freeRun:
            freeRunMetricsGrid
        case .interval:
            intervalMetricsRows
        case .gymRecovery:
            EmptyView()
        }
    }

    private var freeRunMetricsGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            heartRateCard
            metricCard(label: "DIST",
                       value: FormattingUtils.formatDistance(controller.totalDistance, unit: .current),
                       color: ShuttlXColor.distanceText)
            metricCard(label: "PACE",
                       value: controller.currentPace.map { FormattingUtils.formatPaceWithUnit($0, unit: .current) } ?? "—",
                       color: ShuttlXColor.paceText)
            metricCard(label: "STEPS",
                       value: "\(controller.totalSteps)",
                       color: ShuttlXColor.textPrimary)
        }
    }

    private var intervalMetricsRows: some View {
        VStack(spacing: 10) {
            heartRateCard
            HStack(spacing: 10) {
                metricCard(label: "DIST",
                           value: FormattingUtils.formatDistance(controller.totalDistance, unit: .current),
                           color: ShuttlXColor.distanceText,
                           compact: true)
                metricCard(label: "PACE",
                           value: controller.currentPace.map { FormattingUtils.formatPaceWithUnit($0, unit: .current) } ?? "—",
                           color: ShuttlXColor.paceText,
                           compact: true)
            }
            metricCard(label: "TIME",
                       value: FormattingUtils.formatTimer(controller.elapsedTime),
                       color: ShuttlXColor.timeText)
        }
    }

    /// HR card with source-device name pill (Apple Watch / Powerbeats Pro 2 /
    /// AirPods Pro 3 / etc.). This is the surface the user sees confirming
    /// which device is feeding HR data to the workout.
    private var heartRateCard: some View {
        let monitor = controller.heartRateMonitor
        let bpm = monitor.current
        let noSource = monitor.noSourceDetected
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: noSource ? "heart.slash.fill" : "heart.fill")
                .foregroundStyle(noSource ? ShuttlXColor.textSecondary : ShuttlXColor.metricHeartRate)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(bpm > 0 ? "\(bpm)" : "—")
                        .font(ShuttlXFont.metricMedium)
                        .monospacedDigit()
                        .foregroundStyle(bpm > 0 ? ShuttlXColor.heartText : ShuttlXColor.textSecondary)
                    Text("BPM")
                        .font(ShuttlXFont.cardCaption.weight(.semibold))
                        .foregroundStyle(bpm > 0 ? ShuttlXColor.heartText.opacity(0.7) : ShuttlXColor.textSecondary)
                    if let word = zoneWord(bpm) { StatusCapsule(zoneWord: word) }
                }
                // Three source states:
                //   1. Got a sample → show device name (Apple Watch / Powerbeats Pro 2 / AirPods Pro 3 / strap)
                //   2. No sample yet, < 10s in → "Searching for HR source…"
                //   3. No sample after 10s → actionable: "No HR source detected — pair Apple Watch, AirPods Pro, or Powerbeats Pro 2"
                if let source = monitor.sourceName {
                    Text(source)
                        .font(ShuttlXFont.cardCaption)
                        .foregroundStyle(ShuttlXColor.textSecondary)
                        .lineLimit(1)
                } else if noSource {
                    Text("No HR source detected")
                        .font(ShuttlXFont.cardCaption.weight(.semibold))
                        .foregroundStyle(ShuttlXColor.warningText)
                    Text("Pair Apple Watch, AirPods Pro, or Powerbeats Pro 2 to record heart rate.")
                        .font(ShuttlXFont.cardCaption)
                        .foregroundStyle(ShuttlXColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Searching for HR source…")
                        .font(ShuttlXFont.cardCaption)
                        .foregroundStyle(ShuttlXColor.textSecondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .themedCard(accent: noSource ? ShuttlXColor.textSecondary : ShuttlXColor.metricHeartRate)
        .accessibilityElement(children: .combine)
        .accessibilityLabel({
            if bpm > 0 {
                return "Heart rate \(bpm) beats per minute\(monitor.sourceName.map { " from \($0)" } ?? "")"
            }
            if noSource {
                return "No heart rate source detected. Pair Apple Watch, AirPods Pro, or Powerbeats Pro 2 to record heart rate."
            }
            return "Searching for heart rate source"
        }())
    }

    private func metricCard(label: String, value: String, color: Color, compact: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(ShuttlXFont.cardCaption.weight(.bold))
                .foregroundStyle(ShuttlXColor.textSecondary)
            Text(value)
                .font(compact ? ShuttlXFont.metricSmall : ShuttlXFont.metricMedium)
                .monospacedDigit()
                .foregroundStyle(color)
                .contentTransition(.numericText())
                .minimumScaleFactor(0.7)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(compact ? 12 : 14)
        .themedCard(accent: color)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label): \(value)")
    }

    // MARK: - Controls bar (sticky bottom)

    private var controlsBar: some View {
        VStack(spacing: 12) {
            // Gym Recovery only — two stacked set buttons (Start/End) above the
            // global Pause/Finish/Cancel row. Mutually exclusive: only one enabled
            // at a time based on the segmenter state.
            if controller.mode == .gymRecovery {
                let canStartStation = controller.recoveryState != .work
                let canEndStation = controller.recoveryState == .work

                Button {
                    controller.manualStartStation()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "play.fill")
                        Text("Start Set")
                            .font(ShuttlXFont.cardTitle)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(Capsule().fill(canStartStation ? ShuttlXColor.ctaPrimary : ShuttlXColor.surface))
                    .foregroundStyle(canStartStation ? .white : ShuttlXColor.textSecondary)
                    .overlay(canStartStation ? nil : Capsule().stroke(ShuttlXColor.surfaceBorder, lineWidth: 1))
                }
                .disabled(!canStartStation)
                .accessibilityLabel("Start Set")
                .accessibilityHint(controller.recoveryState == .rest
                                   ? "Begins the next set and records this rest period"
                                   : "Begins set 1 of your gym recovery workout")

                Button {
                    controller.manualEndStation()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "stop.fill")
                        Text("End Set")
                            .font(ShuttlXFont.cardTitle)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(Capsule().fill(canEndStation ? ShuttlXColor.ctaDestructive : ShuttlXColor.surface))
                    .foregroundStyle(canEndStation ? .white : ShuttlXColor.textSecondary)
                    .overlay(canEndStation ? nil : Capsule().stroke(ShuttlXColor.surfaceBorder, lineWidth: 1))
                }
                .disabled(!canEndStation)
                .accessibilityLabel("End Set")
                .accessibilityHint("Ends the current set and starts a rest period with HRR captures")
            }

            // Global controls: labelled bars (no icon-only buttons). Discard lives in the "…" menu in the header.
            if controller.mode == .interval, controller.intervalEngine?.isComplete == false {
                Button {
                    controller.skipStep()
                } label: {
                    Label("Skip step", systemImage: "forward.end.fill")
                        .font(ShuttlXFont.cardTitle)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(Capsule().fill(ShuttlXColor.surface))
                        .overlay(Capsule().stroke(ShuttlXColor.surfaceBorder, lineWidth: 1))
                        .foregroundStyle(ShuttlXColor.textPrimary)
                }
                .accessibilityLabel("Skip step")
            }

            Button {
                if controller.isPaused { controller.resume() } else { controller.pause() }
            } label: {
                Label(controller.isPaused ? "Resume" : "Pause",
                      systemImage: controller.isPaused ? "play.fill" : "pause.fill")
                    .font(ShuttlXFont.cardTitle.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 60)
                    .background(Capsule().fill(ShuttlXColor.ctaPrimary))
                    .foregroundStyle(ShuttlXColor.iconOnCTA)
            }
            .accessibilityLabel(controller.isPaused ? "Resume workout" : "Pause workout")

            Button {
                showingFinishConfirmation = true
            } label: {
                Text("End & Save")
                    .font(ShuttlXFont.cardTitle.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(Capsule().fill(ShuttlXColor.ctaDestructive))
                    .foregroundStyle(.white)
            }
            .accessibilityLabel("End and save workout")
            .accessibilityHint("Asks to confirm, then saves and ends")
        }
    }

    // MARK: - Helpers

    private var intervalStepColor: Color? {
        guard controller.mode == .interval,
              let step = controller.intervalEngine?.currentStep else { return nil }
        return stepColor(for: step.type)
    }

    /// EASY / STEADY / HARD from the resolved heart limit (same rule as the watch). nil with no reading, or no limit and no age.
    private func zoneWord(_ bpm: Int) -> String? {
        guard bpm > 0 else { return nil }
        return heart.zoneWord(hr: bpm, age: DeviceManager.shared.userAge)
    }

    private func isHRSafe(_ bpm: Int) -> Bool? {
        zoneWord(bpm).map { $0 == "EASY" }
    }

    /// Step name / countdown as TEXT: green and orange fills fail contrast as text on white.
    private func stepTextColor(_ type: IntervalType) -> Color {
        switch type {
        case .work: return ShuttlXColor.accentText
        case .rest: return ShuttlXColor.distanceText
        default: return ShuttlXColor.forStepType(type)
        }
    }

    private func milestoneBadge(label: String, reached: Bool, value: Int?) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(ShuttlXFont.cardCaption.weight(.bold))
            if reached, let v = value {
                Text("-\(v)")
                    .font(ShuttlXFont.cardCaption.weight(.bold))
                    .foregroundStyle(ShuttlXColor.accentText)
            }
        }
        .foregroundStyle(reached ? ShuttlXColor.textPrimary : ShuttlXColor.textSecondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(reached ? ShuttlXColor.ctaPrimary.opacity(0.18) : ShuttlXColor.surface)
        )
        .overlay(
            Capsule()
                .stroke(reached ? ShuttlXColor.ctaPrimary.opacity(0.5) : ShuttlXColor.surfaceBorder, lineWidth: 1)
        )
        .accessibilityLabel(reached
                            ? (value != nil ? "\(label) mark: \(value!) BPM drop" : "\(label) reached")
                            : "\(label) mark not yet reached")
    }
}

// MARK: - Overall Interval Progress Strip (iOS)

/// Thin 4pt bar across the top of the iOS interval timer showing total workout
/// progress from 0% (first step started) to 100% (last step complete).
/// Uses the same engine-observation pattern as the watchOS counterpart.
private struct iOSOverallProgressStrip: View {
    @ObservedObject var engine: IntervalEngine
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var progress: Double {
        guard engine.totalStepsCount > 0 else { return 0 }
        let stepFraction: Double = {
            guard let step = engine.currentStep, step.duration > 0 else { return 0 }
            return 1.0 - (engine.currentStepTimeRemaining / step.duration)
        }()
        return min(1.0, (Double(engine.currentStepIndex) + stepFraction) / Double(engine.totalStepsCount))
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Rectangle()
                    .fill(Color.white.opacity(0.10))
                Rectangle()
                    .fill(ShuttlXColor.ctaPrimary.opacity(0.8))
                    .frame(width: max(0, proxy.size.width * progress))
                    .animation(
                        reduceMotion ? nil : .linear(duration: 1),
                        value: progress
                    )
            }
        }
        .frame(height: 4)
        .ignoresSafeArea()
        .accessibilityLabel("Workout progress \(Int(progress * 100)) percent")
        .accessibilityAddTraits(.updatesFrequently)
    }
}

#Preview {
    let controller = iPhoneWorkoutController()
    iPhoneWorkoutTimerView(controller: controller)
        .environment(ThemeManager.shared)
}
