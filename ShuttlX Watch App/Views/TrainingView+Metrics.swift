import SwiftUI
import HealthKit
import WatchKit
import ShuttlXShared

/// Shared reads for the workout pages. Each page is its own struct that reads the
/// `@Observable` manager from the environment, so it re-renders only when what it
/// reads changes; the helpers below live here so every page uses one heart reference.
@MainActor
protocol WorkoutPage {
    var workoutManager: WatchWorkoutManager { get }
    /// Read once per workout by TrainingView (age for the estimated limit).
    var hrCalculator: HeartRateZoneCalculator { get }
}

extension WorkoutPage {
    var screenHeight: CGFloat { WatchScale.height }
    var screenWidth: CGFloat { WatchScale.width }
}

// MARK: - Always-On Display (Reduced Luminance)

/// Wrist down (any page): the cue that matters (R8), then time and BPM. Static text
/// only, no animation; the countdowns are system timer text, so they keep counting
/// while dimmed without per-second state.
struct AODPage: View, WorkoutPage {
    @Environment(WatchWorkoutManager.self) var workoutManager
    let hrCalculator: HeartRateZoneCalculator

    var body: some View {
        #if DEBUG
        let _ = BodyCounter.hit("AODPage")
        #endif
        VStack(spacing: 12) {
            Spacer()
            cue
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
                .opacity(0.75)
            // AOD: full screen width minus a small margin. At 1h+ the h:mm:ss form
            // is 7 glyphs — on a 40mm screen that overflows 36pt, so the component
            // shrinks it to fit rather than truncating.
            ElapsedTimerText(referenceDate: workoutManager.timerReferenceDate,
                             clock: workoutManager.clock,
                             baseSize: 36,
                             availableWidth: screenWidth - 16,
                             color: ShuttlXColor.textPrimary.opacity(0.78))
            if workoutManager.heartRate > 0 {
                Text("\(workoutManager.heartRate) BPM")
                    .font(.system(size: 22, weight: .bold))
                    .monospacedDigit()
                    // V1.1 (I9): numbers white on Always-On; only the cue keeps its colour.
                    .foregroundColor(ShuttlXColor.textPrimary.opacity(0.78))
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
        .fontDesign(.rounded)
    }

    /// Gym: READY / SET n / REST m:ss. Intervals: step name + countdown. Free run: the
    /// zone word. Paused (every mode): PAUSED.
    @ViewBuilder private var cue: some View {
        let size = WatchScale.pt(20)
        if workoutManager.isPaused {
            Text("\u{23F8}\u{FE0E} PAUSED")
                .font(.system(size: size, weight: .heavy))
                .foregroundColor(ShuttlXColor.ctaWarning)
        } else {
            switch workoutManager.workoutMode {
            case .freeRun:
                if let word = heartZoneWord {
                    Text(word)
                        .font(.system(size: size, weight: .heavy))
                        .foregroundColor(zoneWordColor(word))
                        .accessibilityLabel("Effort \(word.lowercased())")
                }
            case .interval:
                if let engine = workoutManager.intervalEngine {
                    IntervalStepName(engine: engine, referenceDate: workoutManager.timerReferenceDate,
                                     maxSize: size, width: screenWidth - 16)
                }
            case .gymRecovery:
                switch workoutManager.recoveryState {
                case .idle:
                    Text("READY")
                        .font(.system(size: size, weight: .heavy))
                        .foregroundColor(ShuttlXColor.textSecondary)
                case .work:
                    Text("SET \(workoutManager.recoverySetNumber)")
                        .font(.system(size: size, weight: .heavy))
                        .foregroundColor(ShuttlXColor.ctaPrimary)
                case .rest:
                    if let start = workoutManager.restStartTime {
                        HStack(spacing: 5) {
                            Text("REST")
                            Text(timerInterval: start...Date.distantFuture, countsDown: false)
                        }
                        .font(.system(size: size, weight: .heavy))
                        .foregroundColor(ShuttlXColor.metricDistance)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

}

// MARK: - Interval Workout Display
//
// Interval mode only. Free run renders `RunningPage` + `FreeRunMorePage`
// (TrainingView+Running.swift) — the one-word layout from the timeline mockup.

/// R7: five elements (program name, countdown + phase, step bar / NEXT, banners,
/// HR + zone word at the bottom). Distance, pace, time and calories are on `MorePage`.
struct IntervalPage: View, WorkoutPage {
    @Environment(WatchWorkoutManager.self) var workoutManager
    let hrCalculator: HeartRateZoneCalculator
    let pageHeight: CGFloat?

    var body: some View {
        #if DEBUG
        let _ = BodyCounter.hit("IntervalPage")
        #endif
        // Every size is mockup px via `WatchScale.pt`, then SOLVED against the row
        // width — never scale-to-fit (see .claude/rules/watchos.md). Measured
        // 2026-10-20 on 40mm: the old 0.08h header ran into the system clock and the
        // TIME row sat on the page dots.
        let rowWidth = screenWidth - 16                 // .padding(.horizontal, 8)
        let labelSize = WatchScale.text(11)
        return ZStack {
            // Step-type wash, hosted in its own view that observes the engine
            // so it does not re-evaluate on every manager publish.
            if let engine = workoutManager.intervalEngine {
                IntervalStepWash(engine: engine)
            }

            VStack(alignment: .leading, spacing: 0) {
                // Program name ("5K INTERVAL") shares its line with the system clock
                // (top right, ~0.31w on 40mm), so it is capped to the left 60%.
                Text(workoutManager.workoutName.uppercased())
                    .font(.system(size: labelSize, weight: .bold))
                    .tracking(labelSize * 0.08)
                    .foregroundColor(workoutManager.isPaused ? ShuttlXColor.ctaWarning : ShuttlXColor.ctaPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: screenWidth * 0.6, alignment: .leading)
                    .modifier(PausePulse(active: workoutManager.isPaused, low: 0.3))

                if let engine = workoutManager.intervalEngine {
                    // A banner costs about the NEXT line plus some hero on 40mm.
                    let banner = isHighIntensityWarning || workoutManager.noHeartRateDetected
                    IntervalCountdownHero(engine: engine, rowWidth: rowWidth, labelSize: labelSize,
                                          showNext: !banner,
                                          heroCap: banner ? WatchScale.pt(48) : WatchScale.pt(64))
                        .padding(.top, WatchScale.pt(3))
                } else {
                    ElapsedTimerText(referenceDate: workoutManager.timerReferenceDate,
                                     clock: workoutManager.clock,
                                     baseSize: WatchScale.pt(44),
                                     availableWidth: rowWidth,
                                     weight: .heavy,
                                     color: ShuttlXColor.metricTime)
                        .padding(.top, WatchScale.pt(4))
                }

                Spacer(minLength: 0)

                if isHighIntensityWarning {
                    highIntensityWarningView(labelSize: labelSize).padding(.bottom, 4)
                }
                if workoutManager.noHeartRateDetected {
                    noHeartRateBanner(labelSize: labelSize).padding(.bottom, 4)
                }

                intervalHeartRateRow(labelSize: labelSize)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 8)
            // Keep the last line clear of the TabView page dots.
            .padding(.bottom, max(10, screenHeight * 0.055))
            // Same pinning as the free-run pages: HR sits at the screen bottom.
            .frame(height: pageHeight)
        }
        .overlay(alignment: .top) {
            if let engine = workoutManager.intervalEngine {
                OverallProgressStrip(engine: engine)
                    .allowsHitTesting(false)
            }
        }
    }

    /// `[digits][BPM] ... [zone word]` at the bottom, as on the run/walk Workout page.
    /// HR is red like the other pages; the word is the running page's EASY / STEADY /
    /// HARD from `resolvedHeartLimit` (no limit and no age: no word).
    private func intervalHeartRateRow(labelSize: CGFloat) -> some View {
        let hr = workoutManager.heartRate
        let word = heartZoneWord
        return HStack(alignment: .center, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(hr > 0 ? "\(hr)" : "\u{2014}")
                    .font(.system(size: WatchScale.pt(30), weight: .bold))
                    .monospacedDigit()
                    .foregroundColor(hr > 0 ? ShuttlXColor.metricHeartRate : ShuttlXColor.textSecondary)
                    .fixedSize()
                Text("BPM")
                    .font(.system(size: labelSize, weight: .bold))
                    .foregroundColor(ShuttlXColor.metricHeartRate.opacity(0.7))
                    .fixedSize()
            }
            Spacer(minLength: 4)
            if let word {
                // Same capsule as the run/walk Workout page.
                zoneCapsule(word)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(hr > 0 ? "\(hr) beats per minute" + (word.map { ", effort \($0.lowercased())" } ?? "") : "Heart rate no data")
        .accessibilityAddTraits(.updatesFrequently)
    }

}

extension WorkoutPage {
    /// Synced from the phone ("km" / "mi" / region). Data stays in km.
    var distanceUnit: DistanceUnit { WatchSyncCoordinator.shared.distanceUnit }

    /// Speed replaces pace while a cycling segment runs (min/km is unreadable on a bike).
    var showsSpeed: Bool { workoutManager.currentActivity == .cycling }

    var speedValueText: String {
        guard let pace = workoutManager.currentPace, pace > 0 else { return "\u{2014}" }
        return String(format: "%.1f", 3600 / pace / distanceUnit.km)
    }

    var speedUnit: String { distanceUnit == .mi ? "MPH" : "KM/H" }

    // MARK: - Apple-style Metric Line (free run)

    /// One free-run metric line: a big tabular-digit number with a SMALL unit suffix
    /// riding the same baseline, plus an optional trailing accessory.
    ///
    /// This replaces the `[LABEL][spacer][value]` two-column `metricRow` on the
    /// free-run screen. The label column was pure overhead — it consumed
    /// `labelWidth` (0.20h ≈ 39pt on 40mm, 50pt on 46mm) of every row and forced
    /// the numbers down to fit what was left. Attaching the unit to the number
    /// instead (Apple Workout's Outdoor Run pattern) says the same thing in ~24pt
    /// and lets the digits claim the rest.
    ///
    /// `firstTextBaseline` alignment is what makes the suffix read as part of the
    /// number rather than as a second, smaller metric; it also means the suffix
    /// contributes no line height of its own.
    @ViewBuilder
    func unitNumber<Accessory: View>(_ value: String, _ unit: String, _ color: Color,
                                     _ valueSize: CGFloat, _ unitSize: CGFloat,
                                     @ViewBuilder accessory: () -> Accessory) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: max(1, unitSize * 0.18)) {
            Text(value)
                .font(.system(size: valueSize, weight: .bold))
                .monospacedDigit()
                .foregroundColor(color)
                .lineLimit(1)
                // NO `minimumScaleFactor`, and `fixedSize` on BOTH axes. Measured
                // 2026-08-06: with `vertical: false` and a 0.6 floor, HR and PACE
                // rendered at exactly 0.67 × their solved size on both watches even
                // though the row had horizontal room to spare — the VStack proposes
                // each child a share of the height, and an unfixed-vertical Text
                // answers a tight proposal by scaling itself (and its width) down.
                // That is the same silent shrink that made the old layout render a
                // 49.7pt hero at 25pt. Sizes are solved by `fittedMetricSize`, so
                // the row must render them as asked or the solve is meaningless.
                .fixedSize()
                .layoutPriority(1)
            // V1.1 (I3): the unit takes its number's colour at 70 %.
            Text(unit)
                .font(.system(size: unitSize, weight: .bold))
                .foregroundColor(color.opacity(0.7))
                .lineLimit(1)
                .fixedSize()
            accessory()
        }
    }

    /// Largest point size at which `glyphs` characters, a fixed-size unit
    /// suffix and an optional accessory all fit `available` points of row width.
    ///
    /// Solving the size up front is the whole trick: SwiftUI does NOT report an
    /// overflowing metrics stack — it quietly scale-to-fits every row, which is how
    /// the previous layout ended up rendering its 49.7pt hero at 25pt and its 30.5pt
    /// PACE at 21pt on a 40mm screen while the source still said "0.26h" and
    /// "0.155h". Every free-run number is now sized, not scaled.
    ///
    /// `advance` 0.62em is an upper bound for numbers in the system font with
    /// `.monospacedDigit()` (SF Compact bold: digits 0.57em, `:` and `.` narrower;
    /// measured with CoreText 2026-11-09).
    func fittedMetricSize(glyphs: Int, unit: String, unitSize: CGFloat,
                          accessoryWidth: CGFloat, available: CGFloat,
                          cap: CGFloat) -> CGFloat {
        guard glyphs > 0 else { return cap }
        let advance: CGFloat = 0.62
        let unitWidth = CGFloat(unit.count) * advance * unitSize
        let gaps = max(1, unitSize * 0.18) + (accessoryWidth > 0 ? 4 : 0) + 2
        let budget = available - unitWidth - accessoryWidth - gaps
        return max(10, min(cap, budget / (CGFloat(glyphs) * advance)))
    }

    // MARK: - Metric Row
    //
    // The `[LABEL][spacer][value]` two-column row is GONE. Its only remaining
    // caller was the free-run PACE line, which now uses `unitNumber` — the label
    // column cost `labelWidth` (0.20h) of row width for a word the unit suffix says
    // in a third of the space. Interval mode never used it (it composes its rows
    // inline). Do not reintroduce it on the free-run stack.

    // MARK: - Computed Properties

    var heartRateText: String {
        guard workoutManager.heartRate > 0 else { return "\u{2014} BPM" }
        return "\(workoutManager.heartRate) BPM"
    }

    var isHighIntensityWarning: Bool {
        isHighHR(workoutManager.heartRate)
    }

    /// The limit every free-run heart element is measured against (zone word, bar,
    /// "Ease off", heart-limit page) and the same one the heart alerts use: the synced
    /// limit (own or estimated, resolved on the phone), else the estimate from the
    /// watch's Health age. nil in effort-only mode, or with no limit and no age: then
    /// no zone word, no bar and no banner (never the old 190 bpm fallback).
    var resolvedHeartLimit: Int? {
        WatchSyncCoordinator.shared.heartSafety.effectiveUpperLimit(age: hrCalculator.age)
    }

    /// "Ease off — HR high": above the resolved limit, the alert's own threshold.
    func isHighHR(_ hr: Int) -> Bool {
        guard hr > 0, let limit = resolvedHeartLimit else { return false }
        return hr > limit
    }

    /// HR the zone word and bar are measured against. nil: no word, no bar.
    var zoneReferenceHR: Double? { resolvedHeartLimit.map(Double.init) }

    /// EASY < 70% / STEADY < 90% / HARD of `resolvedHeartLimit`
    /// (`HeartSafetySettings.zoneWord`). nil without HR or without a limit.
    var heartZoneWord: String? {
        let hr = workoutManager.heartRate
        guard hr > 0, let limit = resolvedHeartLimit else { return nil }
        return HeartSafetySettings(upperLimit: limit).zoneWord(hr: hr)
    }

    /// V1.1 (I2): the zone word as an outlined status capsule.
    func zoneCapsule(_ word: String, size: CGFloat = WatchScale.text(13)) -> some View {
        StatusCapsule(text: word, color: zoneWordColor(word), size: size)
            .accessibilityLabel("Effort \(word.lowercased())")
    }

    func zoneWordColor(_ word: String) -> Color {
        switch word {
        case "EASY": return ShuttlXColor.running.mix(with: .white, by: 0.45)
        case "STEADY": return ShuttlXColor.running
        default: return ShuttlXColor.ctaWarning
        }
    }

    /// Safety-relevant warning — it must be fully readable, never elided.
    ///
    /// It used to sit in `HStack { Spacer(); Text }`, which handed the text only the
    /// leftover width, and the tight vertical budget of the metrics stack meant
    /// SwiftUI proposed a single line's height and truncated to "Heart rate high…"
    /// on BOTH 40mm and 46mm. Now the banner spans the full row width, is allowed
    /// two lines, and `fixedSize(vertical:)` guarantees it is granted the height
    /// those lines need instead of being compressed into an ellipsis.
    @ViewBuilder
    func highIntensityWarningView(labelSize: CGFloat) -> some View {
        HStack {
            // Tight copy on ONE line (two lines pushed the interval page's bottom row
            // off a 40mm screen). The size is SOLVED against the row, never
            // scale-to-fit; action first, the full sentence is the a11y label.
            Text(TrainingView.easeOffText)
                .font(.system(size: bannerSize(TrainingView.easeOffText, labelSize: labelSize), weight: .bold))
                // Amber, not red: an instruction, not an alarm (timeline mockup). V1.1 (I2):
                // filled, as every safety instruction (outlined is for status).
                .foregroundColor(ShuttlXColor.iconOnCTA)
                .lineLimit(1)
                .fixedSize()
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(ShuttlXColor.ctaWarning, in: RoundedRectangle(cornerRadius: 8))
        }
        .transition(.opacity.combined(with: .scale(scale: 0.9)))
        .animation(.easeInOut(duration: 0.4), value: isHighIntensityWarning)
        .accessibilityLabel("Heart rate high — ease off. Heart rate above your limit of \(resolvedHeartLimit ?? 0).")
        .accessibilityAddTraits(.updatesFrequently)
    }

    /// Non-blocking banner shown when no HR sample has arrived after the grace
    /// period. HealthKit never reports read-permission denial, so a missing HR
    /// reading is otherwise invisible to the user. We can't deep-link straight to
    /// the per-app Health permissions on watchOS, so the copy tells the user
    /// where to check (wrist fit + iPhone Health → ShuttlX).
    func noHeartRateBanner(labelSize: CGFloat) -> some View {
        let lines = ["No heart rate", "Check wrist & Health"]
        let size = lines.map { bannerSize($0, labelSize: labelSize) }.min() ?? labelSize
        return HStack(spacing: 0) {
            // minLength 0: default spacers forced the row wider than the page.
            Spacer(minLength: 0)
            // Two fixed lines, one solved size: nothing can elide or shrink.
            VStack(spacing: 0) {
                ForEach(lines, id: \.self) { Text($0).fixedSize() }
            }
                .font(.system(size: size, weight: .bold))
                // V1.1 (I2): filled amber, a safety instruction.
                .foregroundColor(ShuttlXColor.iconOnCTA)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(ShuttlXColor.ctaWarning, in: RoundedRectangle(cornerRadius: 8))
            Spacer(minLength: 0)
        }
        .transition(.opacity.combined(with: .scale(scale: 0.9)))
        .animation(.easeInOut(duration: 0.4), value: workoutManager.noHeartRateDetected)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("No heart rate detected. Check that the watch is snug on your wrist and that ShuttlX has heart rate access in the Health app.")
    }

    /// Banner text size: `labelSize` (floor included), lowered only if `text` would
    /// not fit the row minus the banner's 6pt side padding. Monospaced 0.62em advance.
    /// The row is the page width minus 8pt padding per side; the TabView pages are
    /// 2pt per side narrower than the screen (measured in 40mm and 46mm snapshots),
    /// hence 20, not 16.
    func bannerSize(_ text: String, labelSize: CGFloat) -> CGFloat {
        let available = screenWidth - 20 - 12
        return min(labelSize, available / (CGFloat(text.count) * 0.62))
    }

    /// Full "12.84 km" form. No longer used by the live timer (both modes now show
    /// distance in the compact slot, see `compactDistanceValue`) — kept as the
    /// unit-bearing formatting entry point for any full-width distance surface.
    var distanceText: String {
        FormattingUtils.formatDistance(workoutManager.totalDistance)
    }

    /// Free-run distance split into number and unit so the unit can be rendered as a
    /// small baseline suffix (see `unitNumber`). Sub-km keeps metres because "0.45"
    /// reads worse than "450 M" at a glance.
    var compactDistanceValue: String {
        let km = workoutManager.totalDistance
        if distanceUnit == .km, km < 1.0 { return "\(Int(km * 1000))" }
        return String(format: "%.2f", distanceUnit.value(fromKm: km))
    }

    var compactDistanceUnit: String {
        distanceUnit == .mi ? "MI" : workoutManager.totalDistance < 1.0 ? "M" : "KM"
    }

    var accessibleDistance: String {
        let dist = workoutManager.totalDistance
        if distanceUnit == .mi { return String(format: "%.2f miles", distanceUnit.value(fromKm: dist)) }
        if dist < 1.0 {
            return "\(Int(dist * 1000)) meters"
        }
        return String(format: "%.2f kilometers", dist)
    }

    var paceText: String {
        // Compact tertiary metric — the "PACE" label + the accessibility string
        // ("…per kilometer") carry the unit, so we drop the "/KM" suffix here to
        // keep the value legible in the two-up row (it overflowed the half-width
        // slot on 41–46mm and clipped to "PACE --…").
        guard let pace = workoutManager.currentPace else { return "—" }
        return FormattingUtils.formatPace(pace, unit: distanceUnit)
    }

    /// Free-run PACE value without its unit — "/KM" is rendered as a small baseline
    /// suffix by `unitNumber`. Identical to `paceText`; named separately because the
    /// free-run row sizes itself from `.count` and the intent (a bare value) matters.
    var paceValueText: String { paceText }

    var accessiblePace: String {
        guard let pace = workoutManager.currentPace else { return "Average pace no data" }
        let perUnit = pace * distanceUnit.km
        let minutes = Int(perUnit) / 60
        let seconds = Int(perUnit) % 60
        return "Average pace \(minutes) minutes \(seconds) seconds per \(distanceUnit == .mi ? "mile" : "kilometer")"
    }
}

extension TrainingView {
    static let easeOffText = "Ease off \u{2014} HR high"

    /// Split time "6:12" (h:mm:ss past an hour).
    static func splitClock(_ t: TimeInterval) -> String {
        let s = Int(t.rounded())
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
                         : String(format: "%d:%02d", s / 60, s % 60)
    }

    /// "KM 3" / "MI 2"
    static func splitLabel(_ unit: DistanceUnit, _ number: Int) -> String {
        "\(unit.symbol.uppercased()) \(number)"
    }

    /// "Kilometre 3, 6 minutes 12 seconds"
    static func splitAccessible(_ unit: DistanceUnit, _ split: SplitCounter.Split) -> String {
        "\(unit.name.capitalized) \(split.number), \(FormattingUtils.formatTimeAccessible(split.splitTime.rounded()))"
    }
}

// MARK: - Elapsed Timer Text

/// Elapsed-workout clock that ticks WITHOUT a SwiftUI invalidation.
///
/// While the workout is running we hand SwiftUI a wall-clock anchor and let the
/// render server advance the digits (`Text(timerInterval:)`). That decouples the
/// on-screen seconds from `WatchWorkoutManager.elapsedTime`, which is published
/// from the 1 Hz main-actor tick and therefore stalls whenever the main actor is
/// backlogged (cold-launch WatchConnectivity storm). It is also the Always-On-safe
/// form: the system keeps a timerInterval text updating in reduced-luminance state.
///
/// When `referenceDate` is nil (paused / stopped) it falls back to static text so a
/// paused clock does not keep counting.
///
/// Format note: `Text(timerInterval:)` renders `m:ss` / `h:mm:ss` — no leading zero
/// on the minutes field, unlike `FormattingUtils.formatTimer`'s `mm:ss`.
///
/// SIZING — verified on Apple Watch Series 11 46mm, watchOS 26.5:
/// `Text(timerInterval:)` does **not** honour `minimumScaleFactor`. Its content is
/// advanced by the render server, so SwiftUI never measures a candidate string to
/// scale against; at 1h27m the row rendered "1:27…" at full point size instead of
/// shrinking. The view therefore picks its own point size from the glyph count the
/// current elapsed magnitude implies (5 for `mm:ss`, 7 for `h:mm:ss`, 8 past 10h)
/// and the horizontal budget the call site passes in. `minimumScaleFactor` is still
/// applied for the static (paused) branch, where it does work.
struct ElapsedTimerText: View {
    let referenceDate: Date?
    /// Observed here, not by the page: only this view re-renders on the 1 Hz tick.
    @ObservedObject var clock: WorkoutClock
    /// Point size used when the value fits `mm:ss`. Never exceeded.
    let baseSize: CGFloat
    /// Horizontal space the digits may occupy, in points.
    let availableWidth: CGFloat
    var weight: Font.Weight = .bold
    var color: Color = ShuttlXColor.textPrimary

    /// Upper bound per glyph for the system font with `.monospacedDigit()`: h:mm:ss
    /// in SF Compact bold is 3.34em for 7 glyphs (0.48em each), so 0.62 leaves room.
    private static let advanceRatio: CGFloat = 0.62

    /// Prefer the wall clock over the published `elapsed`: the whole point of this
    /// view is to keep rendering when `elapsed` publishes late, so the size decision
    /// must not lag either. Switches a hair BEFORE the hour boundary (3590s) so the
    /// wider form is already sized for when the render server rolls over to it.
    private var elapsed: TimeInterval { clock.elapsed }

    private var effectiveElapsed: TimeInterval {
        guard let referenceDate else { return max(0, elapsed) }
        return max(max(0, elapsed), Date().timeIntervalSince(referenceDate))
    }

    private var glyphCount: Int {
        let s = effectiveElapsed
        if s >= 35_990 { return 8 }   // 10:00:00
        if s >= 3_590 { return 7 }    // 1:00:00
        return 5                      // 59:59
    }

    private var fittedSize: CGFloat {
        let widthCap = availableWidth / (CGFloat(glyphCount) * Self.advanceRatio)
        return max(12, min(baseSize, widthCap))
    }

    var body: some View {
        Group {
            if let referenceDate {
                Text(timerInterval: referenceDate...Date.distantFuture, countsDown: false)
            } else {
                Text(FormattingUtils.formatTimer(elapsed))
            }
        }
        .font(.system(size: fittedSize, weight: weight))
        .monospacedDigit()
        .foregroundColor(color)
        .lineLimit(1)
        // MEASURED 2026-08-06 (SE 3 40mm + Series 11 46mm, watchOS 26.5): a
        // `minimumScaleFactor` on the RUNNING branch does not act as a safety net
        // here — it fires unconditionally and pins the clock to the floor. Snapshot
        // measurements of the digits: 25.7pt rendered against a 49.7pt `fittedSize`
        // on 40mm, 33.0pt against 64.5pt on 46mm, and 17.7pt against 35.5pt at
        // 1h27m — 0.49–0.51× in every single case, i.e. exactly the old 0.5 floor.
        // `Text(timerInterval:)` is advanced by the render server, so SwiftUI sizes
        // it from an internal worst-case template rather than the string on screen,
        // decides that template overflows, and scales all the way down. The result
        // was a hero clock rendering at HALF the size the code asked for.
        //
        // `fittedSize` already solves the point size against `availableWidth`, so
        // no scale-to-fit is wanted on EITHER branch. The paused/static branch has
        // the same failure in a different guise: `fixedSize(vertical: false)` let
        // the VStack's height proposal shrink it, and the paused clock rendered at
        // ~22pt next to a 35.6pt BPM row. `fixedSize()` on both axes is what makes
        // the solved size the rendered size. Both `Text(timerInterval:)` and
        // `FormattingUtils.formatTimer` produce the same glyph counts `glyphCount`
        // solves for (5 for mm:ss, 7 for h:mm:ss), so the two branches stay in sync.
        .fixedSize()
        .accessibilityLabel("\(referenceDate == nil ? "Paused, " : "")elapsed time \(FormattingUtils.formatTimeAccessible(elapsed))")
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// Hands `content` the 1 Hz elapsed time; only this subtree follows the clock.
struct WorkoutClockReader<Content: View>: View {
    @ObservedObject var clock: WorkoutClock
    @ViewBuilder let content: (TimeInterval) -> Content

    var body: some View { content(clock.elapsed) }
}

/// Paused pulse (0.8 s each way) without an endless SwiftUI animation: a
/// `TimelineView` that is `paused:` (no frames at all) unless the workout is
/// paused, the screen is awake (not Always-On) and Reduce Motion is off.
struct PausePulse: ViewModifier {
    let active: Bool
    let low: Double
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let on = active && !isLuminanceReduced && !reduceMotion
        TimelineView(.animation(minimumInterval: 1.0 / 15, paused: !on)) { context in
            content.opacity(on ? Self.opacity(at: context.date, low: low) : 1)
        }
    }

    /// Ease in-out between 1 and `low`, 1.6 s per cycle.
    static func opacity(at date: Date, low: Double) -> Double {
        let phase = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6
        return 1 - (1 - low) * (0.5 - 0.5 * cos(2 * .pi * phase))
    }
}

/// AOD step name + countdown ("WORK 1:24"); observes the engine so it changes with
/// the step. While running the countdown is system timer text to the step's
/// wall-clock end; paused (`referenceDate` nil) it is static.
struct IntervalStepName: View {
    @ObservedObject var engine: IntervalEngine
    let referenceDate: Date?
    let maxSize: CGFloat
    let width: CGFloat

    var body: some View {
        if let step = engine.currentStep {
            let name = step.type.displayName.uppercased()
            // Name + space + "m:ss" (5); capitals ~0.72em in SF Compact heavy. Solved, never scaled.
            let size = min(maxSize, width / (CGFloat(name.count + 6) * 0.72))
            HStack(spacing: 5) {
                Text(name)
                if let referenceDate, let end = engine.currentStepEndElapsed {
                    Text(timerInterval: referenceDate...referenceDate.addingTimeInterval(end), countsDown: true)
                } else {
                    Text(FormattingUtils.formatTimer(max(0, engine.currentStepTimeRemaining)))
                }
            }
            .font(.system(size: size, weight: .heavy))
            .foregroundColor(ShuttlXColor.forStepType(step.type))
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - Interval Countdown Hero
//
// V1.1 (I8): the step as an outlined capsule ("WORK 3/8") above the countdown,
// which gets the full row (cap pt(64), lower while a banner shows), then one dot
// per step (done grey, current in the step colour, left dim) and, after a gap,
// "NEXT · REST 1:00". Too many steps for 6 pt dots: the old step bar.
struct IntervalCountdownHero: View {
    /// Observed directly: the countdown ticks with the engine, not with the manager.
    @ObservedObject var engine: IntervalEngine
    let rowWidth: CGFloat
    let labelSize: CGFloat
    let showNext: Bool
    var heroCap: CGFloat = WatchScale.pt(64)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let stepColor = engine.currentStep.map { ShuttlXColor.forStepType($0.type) } ?? ShuttlXColor.textPrimary
        let stepProgress: Double = {
            guard let step = engine.currentStep, step.duration > 0 else { return 0 }
            return 1.0 - (engine.currentStepTimeRemaining / step.duration)
        }()
        let countdown = FormattingUtils.formatTimer(max(0, engine.currentStepTimeRemaining))
        let stepText = "\(engine.currentStep?.type.displayName.uppercased() ?? "STEP") \(engine.currentStepIndex + 1)/\(engine.totalStepsCount)"
        // Full row; 0.62em per glyph upper bound. Solved, never scaled.
        let heroSize = max(16, min(heroCap, rowWidth / (CGFloat(countdown.count) * 0.62)).rounded(.down))
        let types = engine.stepTypes
        let dotGap: CGFloat = 4
        let dotWidth = types.isEmpty ? 0 : min(14, (rowWidth - dotGap * CGFloat(types.count - 1)) / CGFloat(types.count))

        return VStack(alignment: .leading, spacing: 0) {
            StatusCapsule(text: stepText, color: stepColor)

            Text(countdown)
                .font(.system(size: heroSize, weight: .heavy))
                .monospacedDigit()
                .foregroundColor(stepColor)
                .contentTransition(.numericText())
                .fixedSize()

            if dotWidth >= 6 {
                HStack(spacing: dotGap) {
                    ForEach(Array(types.enumerated()), id: \.offset) { index, type in
                        Capsule()
                            .fill(index < engine.currentStepIndex ? Color.white.opacity(0.45)
                                  : index == engine.currentStepIndex ? ShuttlXColor.forStepType(type)
                                  : Color.white.opacity(0.14))
                            .frame(width: dotWidth, height: WatchScale.pt(6))
                    }
                }
                .accessibilityHidden(true)
            } else {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(stepColor.opacity(0.15))
                        Capsule()
                            .fill(stepColor)
                            .frame(width: max(0, proxy.size.width * stepProgress))
                            .animation(.linear(duration: 1), value: stepProgress)
                    }
                }
                .frame(height: 3)
                .padding(.top, WatchScale.pt(3))
            }

            // Next-step preview — only when there is a next step
            if showNext, let next = engine.nextStep {
                HStack(spacing: 4) {
                    Text("NEXT \u{00B7}")
                        .font(.system(size: labelSize, weight: .bold))
                        .foregroundColor(ShuttlXColor.textSecondary)
                    Text(next.type.displayName.uppercased())
                        .font(.system(size: labelSize, weight: .bold))
                        .foregroundColor(ShuttlXColor.forStepType(next.type))
                    Text(formatStepDuration(next.duration))
                        .font(.system(size: labelSize, weight: .bold))
                        .foregroundColor(ShuttlXColor.textSecondary)
                        .monospacedDigit()
                }
                .fixedSize()
                .padding(.top, WatchScale.pt(8))
                .transition(.opacity)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: engine.currentStepIndex)
                .accessibilityLabel("Next: \(next.type.displayName), \(formatStepDuration(next.duration))")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .id(engine.currentStepIndex)
        .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.95)))
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: engine.currentStepIndex)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Time remaining in \(engine.currentStep?.type.displayName ?? "step"), \(FormattingUtils.formatTimeAccessible(engine.currentStepTimeRemaining)), step \(engine.currentStepIndex + 1) of \(engine.totalStepsCount)")
        .accessibilityAddTraits(.updatesFrequently)
    }

    /// Compact duration label for the next-step preview: "45s" under 60s, "1:30" otherwise.
    private func formatStepDuration(_ seconds: TimeInterval) -> String {
        let s = Int(seconds)
        if s < 60 { return "\(s)s" }
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

// MARK: - Overall Interval Progress Strip

/// Thin bar at the top of the watch timer showing overall workout progress.
/// Advances smoothly through all steps from 0% to 100%.
///
/// Isolated into its own @ObservedObject view so it only re-evaluates on
/// engine publishes — same decoupling approach as IntervalStepWash.
struct OverallProgressStrip: View {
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
                Capsule()
                    .fill(Color.white.opacity(0.10))
                Capsule()
                    .fill(ShuttlXColor.ctaPrimary.opacity(0.75))
                    .frame(width: max(0, proxy.size.width * progress))
                    .animation(
                        reduceMotion ? nil : .linear(duration: 1),
                        value: progress
                    )
            }
        }
        .frame(height: 3)
        .ignoresSafeArea()
        .accessibilityLabel("Workout progress \(Int(progress * 100)) percent")
        .accessibilityAddTraits(.updatesFrequently)
    }
}
