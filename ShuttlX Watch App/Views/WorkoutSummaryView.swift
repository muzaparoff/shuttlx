import SwiftUI
import HealthKit
import WatchKit
import ShuttlXShared

// MARK: - Workout Summary Data

struct WorkoutSummary {
    let duration: TimeInterval
    let distance: Double
    let avgHeartRate: Int
    let calories: Int
    let steps: Int
    let avgPace: TimeInterval?
    var splitUnit: DistanceUnit = .km
    /// Whole-unit splits in `splitUnit` (none in gym recovery or under one unit).
    var splits: [SplitCounter.Split] = []
    var completedSets: Int? = nil
    var averageHRR1: Double? = nil
    /// No body mass in Health (or read access withheld), so ShuttlX's per-phase
    /// MET calorie estimate was suppressed rather than run against a placeholder
    /// weight — Phase 2 / plan item 5.
    var bodyMassUnavailable: Bool = false
    /// Id of the saved TrainingSession, so the effort answer can be attached to it.
    var sessionID: UUID? = nil
    /// Finalized parts, for the summary ribbon.
    var segments: [ActivitySegment] = []
    /// Gym: sets with a 1-minute rest check (story line "6 sets, rest checks on 5.").
    var restChecks: Int? = nil
    /// `LimitVerdict` over this workout's active HR readings (memory only, V1.2).
    /// nil: no limit in force or no readings.
    var percentUnderLimit: Int? = nil
    /// The session's `maxHeartRate` (active time only).
    var peakHeartRate: Int? = nil
}

// MARK: - Post-Workout Summary Screen (timeline mockup watch screens 7 + 8)

struct WorkoutSummaryView: View {
    let summary: WorkoutSummary
    let onDismiss: () -> Void
    @Environment(WatchWorkoutManager.self) private var workoutManager
    /// Done -> the effort screen (when enabled), whose Save/Skip dismisses.
    @State private var showingEffort: Bool

    init(summary: WorkoutSummary, startOnEffort: Bool = false, onDismiss: @escaping () -> Void) {
        self.summary = summary
        self.onDismiss = onDismiss
        _showingEffort = State(initialValue: startOnEffort)
    }

    private var asksEffort: Bool {
        summary.sessionID != nil && WatchSyncCoordinator.shared.heartSafety.showEffortOnWatch
    }

    var body: some View {
        if showingEffort {
            EffortView(
                onSave: { value in
                    if let id = summary.sessionID {
                        WatchSyncCoordinator.shared.updateSessionEffort(id: id, effortRPE: value)
                    }
                    onDismiss()
                },
                onSkip: onDismiss
            )
        } else {
            summaryPage
        }
    }

    private var summaryPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // V1.1 (I11): the "Summary" title bar replaces the WORKOUT COMPLETE
                // caption, so scrolled rows pass under a system bar, not the clock.
                // The time (yellow) above the parts ring, distance and BPM beside it.
                Text(timeText)
                    .font(.system(size: timeSize, weight: .heavy))
                    .monospacedDigit()
                    .foregroundStyle(ShuttlXColor.metricTime)
                    .fixedSize()
                    .accessibilityLabel("Time \(FormattingUtils.formatDuration(summary.duration))")
                HStack(alignment: .center, spacing: ringGap) {
                    partsRing
                    VStack(alignment: .leading, spacing: 0) {
                        if summary.distance > 0 {
                            valueUnit(distanceText, summary.splitUnit.symbol, ShuttlXColor.metricDistance)
                        }
                        if summary.avgHeartRate > 0 {
                            valueUnit("\(summary.avgHeartRate)", "bpm", ShuttlXColor.metricHeartRate)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.top, WatchScale.pt(2))
                // One line slot under the ring (V1.2; 40mm has room for one before Done):
                // "Not saved to Health" when the save failed (the failure line replaces
                // the old TrainingView alert, which never appeared), else the story
                // ("Mostly running (48 min)", gym "6 sets, rest checks on 5"). The story
                // then and "Saved to Health ✓" go below the fold.
                if workoutManager.healthKitSaveError != nil {
                    Text("Not saved to Health")
                        .font(.system(size: WatchScale.text(11), weight: .semibold))
                        .foregroundStyle(ShuttlXColor.ctaWarning)
                        .padding(.top, WatchScale.pt(4))
                        .accessibilityLabel("Not saved to Health. The workout is kept in ShuttlX.")
                } else if let story = storyText, storyFitsOneLine {
                    storyLine(story)
                        .padding(.top, WatchScale.pt(4))
                }
                Button("Done") {
                    #if os(watchOS)
                    WKInterfaceDevice.current().play(.click)
                    #endif
                    if asksEffort { showingEffort = true } else { onDismiss() }
                }
                .buttonStyle(WatchPillButtonStyle.primary)
                .padding(.top, WatchScale.pt(8))
            }
            .padding(.horizontal, 8)

            // Below the fold: everything the mockup's first screen leaves out.
            extraRows
                .padding(.horizontal, 8)
                .padding(.top, WatchScale.pt(20))
        }
        .scrollIndicators(.hidden)
        .navigationTitle("Summary")
        // V1.2: the title on the clock line (not the large title under it), so the
        // story line fits and Done stays above the fold on 40mm.
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .fontDesign(.rounded)
        #if DEBUG
        .defaultScrollAnchor(ProcessInfo.processInfo.environment["SHUTTLX_SNAPSHOT_SCROLL"] == "bottom" ? .bottom
                             : ProcessInfo.processInfo.environment["SHUTTLX_SNAPSHOT_SCROLL"] == "center" ? .center : nil)
        #endif
        // One haptic for the Health outcome, when it is known: success when saved,
        // failure for "Not saved to Health" (it used to play success either way).
        .onChange(of: healthOutcome, initial: true) { _, outcome in
            #if os(watchOS)
            switch outcome {
            case true?: WKInterfaceDevice.current().play(.success)
            case false?: WKInterfaceDevice.current().play(.failure)
            case nil: break
            }
            #endif
        }
    }

    // MARK: Parts ring (D1)

    private var ringSize: CGFloat { WatchScale.pt(54) }
    private var ringLine: CGFloat { WatchScale.pt(6) }
    private var ringGap: CGFloat { WatchScale.pt(10) }
    private var sideUnitSize: CGFloat { WatchScale.pt(13) }
    private var distanceText: String { FormattingUtils.formatDistanceValue(summary.distance, unit: summary.splitUnit) }
    private var timeText: String { FormattingUtils.formatTimer(summary.duration) }

    /// pt(32), lowered only if the string would not fit the row
    /// (0.62em per glyph, the watch's upper bound for monospaced digits).
    private var timeSize: CGFloat {
        min(WatchScale.pt(32), ((WatchScale.width - 16) / (CGFloat(timeText.count) * 0.62)).rounded(.down))
    }

    /// Distance and BPM share one size, solved for the column beside the ring.
    private var sideValueSize: CGFloat {
        let column = WatchScale.width - 16 - ringSize - ringGap
        func fit(_ value: String, _ unit: String) -> CGFloat {
            let unitWidth = CGFloat(unit.count) * 0.62 * sideUnitSize + 3
            return (column - unitWidth) / (CGFloat(value.count) * 0.62)
        }
        // pt(22): two lines stay within the pt(54) ring's height, so Done keeps its place on 40mm.
        return min(WatchScale.pt(22), fit(distanceText, summary.splitUnit.symbol), fit("\(summary.avgHeartRate)", "bpm")).rounded(.down)
    }

    private var partsTotal: TimeInterval { summary.segments.reduce(0) { $0 + max(0, $1.duration) } }

    /// Static ring of the run / walk / cycle parts in order, or the bare track when
    /// there are none (gym recovery): an empty ring states nothing.
    private var partsRing: some View {
        let total = partsTotal
        let arcs = total > 0
            ? summary.segments.map { GlassRing.Arc(fraction: max(0, $0.duration) / total, color: $0.activityType.themeColor) }
            : []
        return GlassRing(arcs: arcs, trackColor: ShuttlXColor.textPrimary, trackOpacity: 0.18, lineWidth: ringLine)
            .frame(width: ringSize, height: ringSize)
            .accessibilityElement()
            .accessibilityLabel(partsDescription)
            .accessibilityHidden(arcs.isEmpty)
    }

    /// "Walk 12 min, Run 48 min" (colour is never the only cue).
    private var partsDescription: String {
        summary.segments.map { segment -> String in
            let word: String
            switch segment.activityType {
            case .running: word = "Run"
            case .walking: word = "Walk"
            case .cycling: word = "Cycle"
            case .stationary, .unknown: word = "Still"
            }
            return "\(word) \(Int((max(0, segment.duration) / 60).rounded())) min"
        }.joined(separator: ", ")
    }

    /// The iPhone story's activity part (`WorkoutStory.activityPhrase`, the time and
    /// distance are right above) or, for gym, "6 sets, rest checks on 5". nil: no line.
    private var storyText: String? {
        if let sets = summary.completedSets {
            guard sets > 0 else { return nil }
            let checks = summary.restChecks ?? 0
            return "\(sets) set\(sets == 1 ? "" : "s")" + (checks > 0 ? ", rest checks on \(checks)" : "")
        }
        guard let phrase = WorkoutStory.activityPhrase(summary.segments) else { return nil }
        return phrase.prefix(1).uppercased() + phrase.dropFirst()
    }

    /// The slot under the ring holds ONE line: two lines push Done below the fold on
    /// 40mm (measured: 5 pt). A longer story ("walking 30 min and running 27 min")
    /// opens the rows below the fold instead. SF Compact regular runs 0.49 to 0.53em
    /// per character for these phrases (measured), so 0.53 is the bound.
    private var storyFitsOneLine: Bool {
        guard let story = storyText else { return false }
        return CGFloat(story.count) * 0.53 * WatchScale.text(11) <= WatchScale.width - 16
    }

    /// At most two lines at the 10 pt floor, never scaled.
    private func storyLine(_ text: String) -> some View {
        Text(text)
            .font(.system(size: WatchScale.text(11)))
            .foregroundStyle(ShuttlXColor.textSecondary)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// nil until HealthKit answers; true saved, false failed.
    private var healthOutcome: Bool? {
        workoutManager.healthKitSaved ? true : workoutManager.healthKitSaveError != nil ? false : nil
    }

    private func valueUnit(_ value: String, _ unit: String, _ color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value)
                .font(.system(size: sideValueSize, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(color)
            Text(unit)
                .font(.system(size: sideUnitSize, weight: .bold))
                .foregroundStyle(color.opacity(0.7))
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var extraRows: some View {
        VStack(spacing: ShuttlXSpacing.md) {
            if let story = storyText, workoutManager.healthKitSaveError != nil || !storyFitsOneLine {
                storyLine(story)
            }
            // Saved only after HealthKit confirmed finishWorkout().
            if workoutManager.healthKitSaved {
                Text("Saved to Health \u{2713}")
                    .font(.system(size: WatchScale.text(11)))
                    .foregroundStyle(ShuttlXColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            // V1.2: same words as the iPhone session detail (LimitVerdict, describe only).
            if let percent = summary.percentUnderLimit {
                Text(WorkoutStory.verdict(percentUnder: percent))
                    .font(ShuttlXFont.cardCaption)
                    .foregroundStyle(ShuttlXColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let peak = summary.peakHeartRate {
                summaryRow(icon: "heart.fill", color: ShuttlXColor.heartRate,
                           label: "Peak", value: "\(peak) BPM")
            }
            if summary.calories > 0 {
                summaryRow(icon: "flame.fill", color: ShuttlXColor.calories,
                           label: "Calories", value: "\(summary.calories) kcal")
            }
            if let pace = summary.avgPace, pace > 0, pace < 3600 {
                summaryRow(icon: "gauge.with.dots.needle.33percent", color: ShuttlXColor.pace,
                           label: "Avg Pace", value: FormattingUtils.formatPaceWithUnit(pace, unit: summary.splitUnit))
            }
            if summary.steps > 0 {
                summaryRow(icon: "shoeprints.fill", color: ShuttlXColor.steps,
                           label: "Steps", value: "\(summary.steps)")
            }
            if let sets = summary.completedSets {
                summaryRow(icon: "figure.strengthtraining.traditional", color: ShuttlXColor.ctaPrimary,
                           label: "Sets monitored", value: "\(sets)")
            }
            if let hrr1 = summary.averageHRR1 {
                summaryRow(icon: "arrow.down.heart.fill", color: ShuttlXColor.heartRate,
                           label: "Avg HRR (1min)", value: "\(Int(hrr1.rounded())) BPM")
            }
            if !summary.splits.isEmpty { splitsList }
            if summary.bodyMassUnavailable {
                // Non-blocking: without a weight ShuttlX declines to invent its own estimate.
                Text("Add your weight in the Health app for accurate calories.")
                    .font(ShuttlXFont.cardCaption)
                    .foregroundColor(ShuttlXColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.bottom, ShuttlXSpacing.lg)
    }

    /// "SPLITS" then one "KM 1   9:40" row per whole unit; "est." when a late
    /// distance batch crossed it together with another one.
    private var splitsList: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("SPLITS")
                .font(.system(size: WatchScale.text(11), weight: .bold))
                .tracking(WatchScale.text(11) * 0.08)
                .foregroundStyle(ShuttlXColor.textSecondary)
                .accessibilityAddTraits(.isHeader)
            ForEach(summary.splits, id: \.number) { split in
                HStack(alignment: .firstTextBaseline) {
                    Text(TrainingView.splitLabel(summary.splitUnit, split.number))
                        .font(.system(size: WatchScale.text(12), weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(ShuttlXColor.textSecondary)
                    Spacer(minLength: 4)
                    if split.estimated {
                        Text("est.")
                            .font(.system(size: WatchScale.text(10)))
                            .foregroundStyle(ShuttlXColor.textSecondary)
                    }
                    Text(TrainingView.splitClock(split.splitTime))
                        .font(ShuttlXFont.watchSummaryMetric)
                        .monospacedDigit()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(TrainingView.splitAccessible(summary.splitUnit, split) + (split.estimated ? ", estimated" : ""))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func summaryRow(icon: String, color: Color, label: String, value: String) -> some View {
        HStack {
            Image(systemName: icon)
                .font(ShuttlXFont.cardCaption)
                .foregroundColor(color)
                .frame(width: 24)
            Text(label)
                .font(ShuttlXFont.cardCaption)
                .foregroundColor(ShuttlXColor.textSecondary)
            Spacer()
            Text(value)
                .font(ShuttlXFont.watchSummaryMetric)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Effort 0-10 (Digital Crown)

struct EffortView: View {
    let onSave: (Int) -> Void
    let onSkip: () -> Void
    @State private var crown: Double = 5
    @FocusState private var focused: Bool

    private var value: Int { Int(crown.rounded()) }

    /// Borg CR10 anchors (mockup: 6 = "Hard").
    static func word(_ n: Int) -> String {
        switch n {
        case 0: return "Rest"
        case 1: return "Very easy"
        case 2: return "Easy"
        case 3: return "Moderate"
        case 4: return "Somewhat hard"
        case 5, 6: return "Hard"
        case 7, 8, 9: return "Very hard"
        default: return "Max"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // One adjustable element for VoiceOver: swipe up/down = the Crown.
            VStack(spacing: 0) {
                Text("How hard was it?")
                    .font(.system(size: WatchScale.pt(15), weight: .heavy))
                // V1.1 (I12): a white ring around the number, filled to the answer
                // (amber is kept for instructions).
                ZStack {
                    GlassRing(progress: Double(value) / 10, accentColor: ShuttlXColor.textPrimary,
                              trackOpacity: 0.18, lineWidth: WatchScale.pt(6))
                    Text("\(value)")
                        .font(.system(size: WatchScale.pt(40), weight: .heavy))
                        .monospacedDigit()
                        .foregroundStyle(ShuttlXColor.textPrimary)
                        .fixedSize()
                }
                .frame(width: WatchScale.pt(78), height: WatchScale.pt(78))
                .padding(.top, WatchScale.pt(6))
                Text(Self.word(value))
                    .font(.system(size: WatchScale.pt(13), weight: .bold))
                    .foregroundStyle(ShuttlXColor.textPrimary)
                    .padding(.top, WatchScale.pt(4))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("How hard was it?")
            .accessibilityValue("\(value) of 10, \(Self.word(value))")
            .accessibilityHint("Swipe up or down, or turn the Digital Crown, to change.")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: crown = min(10, Double(value + 1))
                case .decrement: crown = max(0, Double(value - 1))
                @unknown default: break
                }
            }
            HStack(spacing: 6) {
                Button("Skip", action: onSkip)
                    .buttonStyle(WatchPillButtonStyle.secondary)
                    .accessibilityHint("Closes without saving an effort")
                Button("Save") { onSave(value) }
                    .buttonStyle(WatchPillButtonStyle.primary)
                    .accessibilityHint("Saves effort \(value) of 10")
            }
            .padding(.top, WatchScale.pt(8))
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .fontDesign(.rounded)
        .focusable()
        .focused($focused)
        .digitalCrownRotation($crown, from: 0, through: 10, by: 1, sensitivity: .low,
                              isContinuous: false, isHapticFeedbackEnabled: true)
        .onAppear { focused = true }
    }
}

#Preview {
    NavigationStack {
        TrainingView()
            .environment(WatchWorkoutManager())
    }
}

