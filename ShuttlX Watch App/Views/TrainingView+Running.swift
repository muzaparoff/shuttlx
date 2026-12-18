import SwiftUI
import WatchKit
import ShuttlXShared

/// Workout pages: `RunningPage` (free-run Workout page: time, distance, pace,
/// BPM + zone word), `HeartLimitPage` (takes over the Workout page at 90 % of the
/// limit, free run and gym) and `MorePage` (every mode). Each page is its own
/// struct so it re-renders only on what it reads (`@Observable` manager).
/// Sizes are mockup px via `WatchScale.pt` — solved, never scale-to-fit.
struct RunningPage: View, WorkoutPage {
    @Environment(WatchWorkoutManager.self) var workoutManager
    let hrCalculator: HeartRateZoneCalculator
    let pageHeight: CGFloat?

    /// Workout page (Wave 4b, owner decision): tag, total time (hero), distance,
    /// pace (speed while cycling), then BPM with the zone word at the bottom. The
    /// switch or split toast takes the pace row for 4 s; "Ease off" takes the
    /// distance row; the two-line no-HR banner takes distance + pace (a toast then
    /// sits under the banner).
    var body: some View {
        #if DEBUG
        let _ = BodyCounter.hit("RunningPage")
        #endif
        let activity = workoutManager.currentActivity
        let paused = workoutManager.isPaused
        let tagColor = paused ? ShuttlXColor.ctaWarning
            : activity == .unknown ? ShuttlXColor.textSecondary : activity.themeColor
        let hr = workoutManager.heartRate
        let word = heartZoneWord
        let noHR = workoutManager.noHeartRateDetected
        let labelSize = max(10, screenHeight * 0.08)

        // V1.1: tag on the clock line (I1 spike: a toolbar item renders a row lower on
        // watchOS 27, so the tag row stays), then an even, centred stack in the metric
        // colours: time (hero) / distance / pace or speed / BPM + zone capsule.
        return VStack(spacing: 0) {
            // Paused: the word, not just the amber clock (colour alone is not a state).
            Text(paused ? "\u{23F8}\u{FE0E} PAUSED" : "\u{25CF} \(activity.watchTag)")
                .font(.system(size: WatchScale.text(11), weight: .bold))
                .tracking(WatchScale.text(11) * 0.08)
                .foregroundStyle(tagColor)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel(paused ? "Paused" : activity == .unknown ? workoutManager.workoutName : activity.displayName)

            Spacer(minLength: WatchScale.pt(2))

            ElapsedTimerText(referenceDate: workoutManager.timerReferenceDate,
                             clock: workoutManager.clock,
                             baseSize: WatchScale.pt(44),
                             availableWidth: screenWidth - 16,
                             weight: .heavy,
                             color: paused ? ShuttlXColor.ctaWarning : ShuttlXColor.metricTime)
                .modifier(PausePulse(active: paused, low: 0.35))

            Spacer(minLength: WatchScale.pt(4))

            Group {
                if isHighIntensityWarning {
                    highIntensityWarningView(labelSize: labelSize)
                } else if noHR {
                    noHeartRateBanner(labelSize: labelSize)
                } else {
                    unitNumber(compactDistanceValue, compactDistanceUnit, ShuttlXColor.metricDistance,
                               WatchScale.pt(24), WatchScale.text(11)) { EmptyView() }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("Distance \(accessibleDistance)")
                }
            }

            // The switch toast wins; a split toast waits behind it (WatchWorkoutManager).
            if let sw = workoutManager.activitySwitch {
                Spacer(minLength: WatchScale.pt(4))
                activitySwitchToast(sw)
            } else if let split = workoutManager.splitToast {
                Spacer(minLength: WatchScale.pt(4))
                splitToastView(split)
            } else if !noHR {
                Spacer(minLength: WatchScale.pt(4))
                paceRow
            }

            Spacer(minLength: WatchScale.pt(4))

            HStack(alignment: .center, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(hr > 0 ? "\(hr)" : "\u{2014}")
                        .font(.system(size: WatchScale.pt(30), weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(ShuttlXColor.metricHeartRate)
                        .fixedSize()
                    Text("BPM")
                        .font(.system(size: WatchScale.text(11), weight: .bold))
                        .foregroundStyle(ShuttlXColor.metricHeartRate.opacity(0.7))
                        .fixedSize()
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(hr > 0 ? "Heart rate \(hr) beats per minute" : "Heart rate no data")
                .accessibilityAddTraits(.updatesFrequently)
                if let word {
                    zoneCapsule(word)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 8)
        // Keep the last line clear of the TabView page dots.
        .padding(.bottom, max(10, screenHeight * 0.055))
        // The page TabView proposes no height, so the maxHeight frame above collapses
        // to the content and a short stack floated to the centre. Pinned to
        // `pageHeight`, BPM stays at the bottom whatever is shown.
        .frame(height: pageHeight)
    }

    /// Rolling pace ("6:12 /KM"), or speed in the cycling colour while cycling
    /// (min/km is unreadable on a bike). Same size as distance; updates with it.
    @ViewBuilder
    private var paceRow: some View {
        if showsSpeed {
            unitNumber(speedValueText, speedUnit, ShuttlXColor.metricSpeed,
                       WatchScale.pt(24), WatchScale.text(11)) { EmptyView() }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(speedValueText == "\u{2014}" ? "Speed no data"
                                    : "Speed \(speedValueText) \(distanceUnit == .mi ? "miles" : "kilometers") per hour")
        } else {
            unitNumber(paceValueText, distanceUnit.paceSuffix.uppercased(), ShuttlXColor.metricPace,
                       WatchScale.pt(24), WatchScale.text(11)) { EmptyView() }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(accessiblePace)
        }
    }
}

/// Audit W3 / 3A: the activity or PAUSED tag stays, BPM is white up to the limit
    /// and amber above it, the pill warns "Near your limit" from 90 % and says
    /// "Ease off" only above the limit (the alert's threshold), and a small timer +
    /// the limit sit at the bottom.
    /// `gym`: the gym state tag replaces the activity tag and the set button replaces
/// the timer + limit row (both do not fit with the button on 40mm), so End Set /
/// Start Set stays one tap away.
struct HeartLimitPage: View, WorkoutPage {
    @Environment(WatchWorkoutManager.self) var workoutManager
    let hrCalculator: HeartRateZoneCalculator
    let pageHeight: CGFloat?
    let limit: Int
    var gym = false

    var body: some View {
        #if DEBUG
        let _ = BodyCounter.hit("HeartLimitPage")
        #endif
        let hr = workoutManager.heartRate
        let over = hr > limit
        let paused = workoutManager.isPaused
        let activity = workoutManager.currentActivity
        let pill = over ? TrainingView.easeOffText : "Near your limit"
        // V1.1 (I6): full-width pill, text at the label size (mockup 15 px) unless it
        // would not fit, about twice the text height tall.
        let pillSize = bannerSize(pill, labelSize: WatchScale.pt(15))
        let small = WatchScale.text(11)
        return VStack(alignment: .leading, spacing: 0) {
            if gym {
                GymStateTag()
            } else {
                Text(paused ? "\u{23F8}\u{FE0E} PAUSED" : "\u{25CF} \(activity.watchTag)")
                    .font(.system(size: small, weight: .bold))
                    .tracking(small * 0.08)
                    .foregroundStyle(paused ? ShuttlXColor.ctaWarning
                                     : activity == .unknown ? ShuttlXColor.textSecondary : activity.themeColor)
                    .accessibilityLabel(paused ? "Paused" : activity == .unknown ? workoutManager.workoutName : activity.displayName)
            }
            Text("\(hr)")
                .font(.system(size: WatchScale.pt(58), weight: .heavy))
                .monospacedDigit()
                .foregroundStyle(over ? ShuttlXColor.ctaWarning : ShuttlXColor.textPrimary)
                .fixedSize()
                .padding(.top, WatchScale.pt(4))
                .accessibilityLabel("Heart rate \(hr), limit \(limit)")
                .accessibilityAddTraits(.updatesFrequently)
            WatchFillBar(fraction: Double(hr) / Double(limit),
                         fill: LinearGradient(colors: [ShuttlXColor.running, ShuttlXColor.ctaWarning],
                                              startPoint: .leading, endPoint: .trailing),
                         height: WatchScale.pt(9))
                .padding(.top, WatchScale.pt(6))
            Text(pill)
                .font(.system(size: pillSize, weight: .heavy))
                .foregroundStyle(over ? ShuttlXColor.iconOnCTA : ShuttlXColor.ctaWarning)
                .lineLimit(1)
                .fixedSize()
                .frame(maxWidth: .infinity, minHeight: (pillSize * 2.2).rounded())
                .background {
                    // Filled above the limit (an instruction); outlined while near it (status).
                    Capsule().fill(ShuttlXColor.ctaWarning.opacity(over ? 1 : 0.18))
                    Capsule().stroke(ShuttlXColor.ctaWarning, lineWidth: 1.5)
                }
                .padding(.top, WatchScale.pt(10))
                .accessibilityLabel(over ? "Ease off, heart rate above your limit of \(limit)" : "Near your limit of \(limit)")
            if over {
                AboveLimitCounter(size: small)
                    .frame(maxWidth: .infinity)
                    .padding(.top, WatchScale.pt(4))
            }
            Spacer(minLength: 0)
            if gym {
                GymSetButton()
            } else {
                HStack(alignment: .firstTextBaseline) {
                    ElapsedTimerText(referenceDate: workoutManager.timerReferenceDate,
                                     clock: workoutManager.clock,
                                     baseSize: WatchScale.pt(16),
                                     availableWidth: (screenWidth - 16) * 0.55,
                                     color: paused ? ShuttlXColor.ctaWarning : ShuttlXColor.metricTime)
                    Spacer(minLength: 4)
                    Text("LIMIT \(limit)")
                        .font(.system(size: small, weight: .bold))
                        .foregroundStyle(ShuttlXColor.textSecondary)
                        .fixedSize()
                        .accessibilityHidden(true)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.bottom, max(10, screenHeight * 0.055))
        .frame(height: pageHeight)
    }
}

/// "above limit 0:42" (V1.2): continuous active time above the limit, from
/// `aboveLimitSinceElapsed` (memory only; pauses freeze it, at or below the limit
/// clears it). Only this line follows the 1 Hz clock.
private struct AboveLimitCounter: View {
    @Environment(WatchWorkoutManager.self) var workoutManager
    let size: CGFloat

    var body: some View {
        if let since = workoutManager.aboveLimitSinceElapsed {
            WorkoutClockReader(clock: workoutManager.clock) { elapsed in
                let seconds = max(0, elapsed - since)
                Text("above limit \(TrainingView.splitClock(seconds))")
                    .font(.system(size: size, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(ShuttlXColor.ctaWarning)
                    .fixedSize()
                    .accessibilityLabel("Above your limit for \(FormattingUtils.formatTimeAccessible(seconds))")
            }
        }
    }
}

extension WorkoutPage {
    /// Gym page banner: "Ease off" above the limit, else the no-HR banner, else nothing.
    @ViewBuilder
    var gymSafetyBanner: some View {
        let labelSize = max(10, screenHeight * 0.08)
        if isHighIntensityWarning {
            highIntensityWarningView(labelSize: labelSize)
        } else if workoutManager.noHeartRateDetected {
            noHeartRateBanner(labelSize: labelSize)
        }
    }

}

/// More page (right of the Workout page) in every mode. Free run = last split,
/// this part (activity word + time in the part), average pace, calories, BPM (V1.2;
/// live pace / speed stay on the Workout page, Wave 4b);
/// intervals = distance, pace (speed while cycling), time, calories, BPM (they left
/// the interval page, R7); gym = time, calories, BPM. HR and the safety banner never leave the screen (watchos.md): while
/// a banner shows it takes the calories row.
struct MorePage: View, WorkoutPage {
    @Environment(WatchWorkoutManager.self) var workoutManager
    let hrCalculator: HeartRateZoneCalculator
    let pageHeight: CGFloat?
    var clockInset: CGFloat? = nil

    var body: some View {
        #if DEBUG
        let _ = BodyCounter.hit("MorePage")
        #endif
        let h = screenHeight
        let rowWidth = screenWidth - 16
        let unitSize = max(11, h * 0.062)
        let mode = workoutManager.workoutMode
        let split = mode == .freeRun ? workoutManager.splitCounter(for: distanceUnit).lastSplit : nil
        let rows = mode == .interval ? 5 : mode == .gymRecovery ? 3 : (split == nil ? 4 : 5)
        // V1.1: free run and gym rows carry a small label above the number (the label
        // says the unit); interval rows keep their unit suffix (five rows, no room).
        // Width cap: five rows 0.12h, four 0.15h, three 0.15h. V1.2: also solved for
        // height (labels, the banner and the paddings come off the page first), so
        // five labelled free-run rows plus a banner stay inside the page on 40mm.
        let labelled = mode != .interval
        let hr = workoutManager.heartRate
        let hrText = hr > 0 ? "\(hr)" : "\u{2014}"
        let calText = workoutManager.calories > 0 ? "\(workoutManager.calories)" : "\u{2014}"
        let labelSize = max(10, h * 0.08)
        // Rows start under the clock line: on 46mm the clock sits lower than one label
        // line, and a centred label ran into it (V1.2 snapshots).
        let topPad = max(WatchScale.text(11) * 1.2 + 2, clockInset ?? 0)
        let bottomPad = max(10, h * 0.055)
        // The banners' own solved sizes (`bannerSize`) and paddings.
        let bannerHeight: CGFloat = isHighIntensityWarning
            ? bannerSize(TrainingView.easeOffText, labelSize: labelSize) * 1.2 + 6
            : workoutManager.noHeartRateDetected
            ? 2 * min(bannerSize("No heart rate", labelSize: labelSize),
                      bannerSize("Check wrist & Health", labelSize: labelSize)) * 1.2 + 4
            : 0
        let numberRows = CGFloat(rows - (bannerHeight > 0 ? 1 : 0))
        let labelLine = labelled ? WatchScale.text(10) * 1.2 : 0
        let heightCap = ((pageHeight ?? h) - topPad - bottomPad - bannerHeight - numberRows * labelLine)
            / (numberRows * 1.2)
        let cap = min(h * (rows == 5 ? 0.12 : 0.15), heightCap.rounded(.down))
        let word = heartZoneWord
        let capsuleSize = WatchScale.text(13)
        func size(_ value: String, _ unit: String, accessory: CGFloat = 0) -> CGFloat {
            fittedMetricSize(glyphs: max(3, value.count), unit: unit, unitSize: unitSize,
                             accessoryWidth: accessory, available: rowWidth, cap: cap)
        }

        return VStack(spacing: 0) {
            Spacer(minLength: 0)
            if mode == .interval {
                unitNumber(compactDistanceValue, compactDistanceUnit, ShuttlXColor.metricDistance,
                           size(compactDistanceValue, compactDistanceUnit), unitSize) { EmptyView() }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Distance \(accessibleDistance)")
                Spacer(minLength: 0)
                if showsSpeed {
                    unitNumber(speedValueText, speedUnit, ShuttlXColor.metricSpeed,
                               size(speedValueText, speedUnit), unitSize) { EmptyView() }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(speedValueText == "\u{2014}" ? "Speed no data"
                                            : "Speed \(speedValueText) \(distanceUnit == .mi ? "miles" : "kilometers") per hour")
                } else {
                    let paceUnit = distanceUnit.paceSuffix.uppercased()
                    unitNumber(paceValueText, paceUnit, ShuttlXColor.metricPace,
                               size(paceValueText, paceUnit), unitSize) { EmptyView() }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(accessiblePace)
                }
                Spacer(minLength: 0)
            }
            if let split {
                let value = TrainingView.splitClock(split.splitTime)
                labelledRow("LAST \(TrainingView.splitLabel(distanceUnit, split.number))") {
                    unitNumber(value, "", ShuttlXColor.metricPace, size(value, ""), unitSize) { EmptyView() }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Last split, \(TrainingView.splitAccessible(distanceUnit, split))")
                Spacer(minLength: 0)
            }
            if mode == .freeRun {
                partRow(cap: cap, unitSize: unitSize, rowWidth: rowWidth)
                Spacer(minLength: 0)
                averagePaceRow(cap: cap, unitSize: unitSize, rowWidth: rowWidth)
                Spacer(minLength: 0)
            }
            if mode != .freeRun {
                // Total time: the Workout page of these modes shows the step or set clock.
                labelledRow(labelled ? "TIME" : nil) {
                    ElapsedTimerText(referenceDate: workoutManager.timerReferenceDate,
                                     clock: workoutManager.clock,
                                     baseSize: cap,
                                     availableWidth: rowWidth,
                                     color: workoutManager.isPaused ? ShuttlXColor.ctaWarning : ShuttlXColor.metricTime)
                }
                Spacer(minLength: 0)
            }
            if isHighIntensityWarning {
                highIntensityWarningView(labelSize: labelSize)
            } else if workoutManager.noHeartRateDetected {
                noHeartRateBanner(labelSize: labelSize)
            } else {
                labelledRow(labelled ? "CALORIES" : nil) {
                    let unit = labelled ? "" : "KCAL"
                    unitNumber(calText, unit, ShuttlXColor.metricCalories, size(calText, unit), unitSize) { EmptyView() }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(workoutManager.calories > 0 ? "\(workoutManager.calories) calories, estimate" : "Calories no data")
            }
            Spacer(minLength: 0)
            labelledRow(labelled ? "BPM" : nil) {
                if labelled {
                    unitNumber(hrText, "", ShuttlXColor.metricHeartRate, size(hrText, ""), unitSize) { EmptyView() }
                } else {
                    // Interval: the zone capsule rides the BPM row (V1.1).
                    let capsule = word.map { StatusCapsule.width($0, size: capsuleSize) + 4 } ?? 0
                    unitNumber(hrText, "BPM", ShuttlXColor.metricHeartRate, size(hrText, "BPM", accessory: capsule), unitSize) {
                        if let word { zoneCapsule(word, size: capsuleSize).padding(.leading, 4) }
                    }
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(hr > 0 ? "Heart rate \(hr) beats per minute" + (word.map { ", effort \($0.lowercased())" } ?? "")
                                : "Heart rate no data")
            .accessibilityAddTraits(.updatesFrequently)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 8)
        // The first row stays under the clock line (the page starts at it).
        .padding(.top, topPad)
        .padding(.bottom, bottomPad)
        .frame(height: pageHeight)
    }

    /// V1.2 "THIS PART": the open part's activity word in its colour + the time in
    /// it (yellow). Only this row follows the 1 Hz clock. The part reopens on resume,
    /// so paused time is never in it; while paused it holds at the pause.
    private func partRow(cap: CGFloat, unitSize: CGFloat, rowWidth: CGFloat) -> some View {
        let activity = workoutManager.currentActivity
        let word = activity.watchTag
        let color = activity == .unknown ? ShuttlXColor.textSecondary : activity.themeColor
        let start = workoutManager.currentSegmentStartTime
        let pausedAt = workoutManager.isPaused ? workoutManager.pauseStartDate : nil
        return labelledRow("THIS PART") {
            WorkoutClockReader(clock: workoutManager.clock) { _ in
                let seconds = start.map { max(0, (pausedAt ?? Date()).timeIntervalSince($0)) } ?? 0
                let clock = TrainingView.splitClock(seconds)
                // Capital letters run about 0.72em (watchos.md), digits 0.62em.
                let wordGlyphs = Int((CGFloat(word.count + 1) * 0.72 / 0.62).rounded(.up))
                let size = fittedMetricSize(glyphs: wordGlyphs + clock.count, unit: "", unitSize: unitSize,
                                            accessoryWidth: 0, available: rowWidth, cap: cap)
                HStack(alignment: .firstTextBaseline, spacing: size * 0.25) {
                    Text(word)
                        .font(.system(size: size, weight: .heavy))
                        .foregroundStyle(color)
                        .fixedSize()
                    Text(clock)
                        .font(.system(size: size, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(ShuttlXColor.metricTime)
                        .fixedSize()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("This part, \(activity == .unknown ? "run or walk" : activity.displayName.lowercased()), \(FormattingUtils.formatTimeAccessible(seconds))")
            }
        }
    }

    /// V1.2 "AVG PACE": total distance over active time, in the synced unit. "—" until
    /// the live pace's first guards pass (20 s in, 0.05 km).
    private func averagePaceRow(cap: CGFloat, unitSize: CGFloat, rowWidth: CGFloat) -> some View {
        let km = workoutManager.totalDistance
        let unit = distanceUnit
        let suffix = unit.paceSuffix.uppercased()
        return labelledRow("AVG PACE") {
            WorkoutClockReader(clock: workoutManager.clock) { elapsed in
                let pace: TimeInterval? = elapsed >= 20 && km >= 0.05 ? elapsed / km : nil
                let value = pace.map { FormattingUtils.formatPace($0, unit: unit) } ?? "\u{2014}"
                unitNumber(value, suffix, ShuttlXColor.metricPace,
                           fittedMetricSize(glyphs: max(4, value.count), unit: suffix, unitSize: unitSize,
                                            accessoryWidth: 0, available: rowWidth, cap: cap),
                           unitSize) { EmptyView() }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(pace.map { p -> String in
                        let per = Int(p * unit.km)
                        return "Average pace \(per / 60) minutes \(per % 60) seconds per \(unit == .mi ? "mile" : "kilometer")"
                    } ?? "Average pace no data")
            }
        }
    }

    /// Small bold label above a centred number (nil: the number alone).
    @ViewBuilder
    private func labelledRow<Content: View>(_ label: String?, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) {
            if let label {
                Text(label)
                    .font(.system(size: WatchScale.text(10), weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(ShuttlXColor.textSecondary)
                    .fixedSize()
            }
            content()
        }
    }
}

extension WorkoutPage {
    // MARK: - Overlays

    /// "KM 3 · 6:12" — green toast in the switch-toast row for `undoWindow` seconds.
    func splitToastView(_ toast: WatchWorkoutManager.SplitToast) -> some View {
        Text("\(TrainingView.splitLabel(toast.unit, toast.split.number)) \u{00B7} \(TrainingView.splitClock(toast.split.splitTime))")
            .font(.system(size: WatchScale.pt(14), weight: .heavy))
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(ShuttlXColor.iconOnCTA)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 12).padding(.trailing, 6).padding(.vertical, 4)
            .frame(minHeight: 24 + 8)
            .background(ShuttlXColor.ctaPrimary, in: RoundedRectangle(cornerRadius: 18))
            .transition(.opacity)
            .accessibilityLabel(TrainingView.splitAccessible(toast.unit, toast.split))
            .task(id: toast.id) {
                AccessibilityNotification.Announcement(TrainingView.splitAccessible(toast.unit, toast.split)).post()
            }
    }

    /// "Now walking · Undo" — full-width orange toast for `WatchWorkoutManager.undoWindow`.
    func activitySwitchToast(_ sw: WatchWorkoutManager.ActivitySwitch) -> some View {
        HStack {
            Text(sw.to.nowText)
                .font(.system(size: WatchScale.pt(14), weight: .heavy))
                .lineLimit(1)
                .fixedSize()
            Spacer(minLength: 4)
            Button("Undo") { workoutManager.undoActivitySwitch() }
                .font(.system(size: WatchScale.pt(12), weight: .heavy))
                .fixedSize()
                .buttonStyle(.plain)
                .padding(.horizontal, 10)
                .frame(minHeight: 24)
                .background(Color.black.opacity(0.18), in: Capsule())
                .contentShape(Rectangle().inset(by: -10))   // ~44pt hit area
                .accessibilityHint("Goes back to \(sw.from.displayName.lowercased())")
        }
        .foregroundStyle(ShuttlXColor.iconOnCTA)
        .padding(.leading, 12).padding(.trailing, 6).padding(.vertical, 4)
        .background(ShuttlXColor.ctaWarning, in: RoundedRectangle(cornerRadius: 18))
        .transition(.opacity)
        .task(id: sw.id) {
            AccessibilityNotification.Announcement("\(sw.to.nowText). Undo available.").post()
        }
    }
}
