import SwiftUI
import os.log
import WatchConnectivity
import ShuttlXShared

/// Watch home: the two programs. Run/Walk = the big Start (free run, finds run and
/// walk itself); Mixed = Heart Recovery (gym) and the interval programs list. The
/// iPhone can still start gym recovery too (`"gymRecovery"` -> WatchSyncCoordinator).
struct StartTrainingView: View {
    @Environment(WatchWorkoutManager.self) var workoutManager
    @Environment(WatchSyncCoordinator.self) var sharedDataManager

    /// This week's active minutes (D1 ring); nil until the first read.
    @State private var weekMinutes: Int?
    /// Health age for the estimated limit (read in `.task`).
    @State private var age: Int?

    private let logger = Logger(subsystem: "com.shuttlx.ShuttlX.watchkitapp", category: "StartTrainingView")

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if let weekMinutes {
                    // V1.1 asked for "THIS WEEK · N of 150 min"; it shares the line with the
                    // system clock and ran into it on 40mm and 46mm, so the short form stays.
                    Text("\(weekMinutes) of \(WeekMinutes.goal) min")
                        .accessibilityLabel("This week")
                        .accessibilityValue("\(weekMinutes) of \(WeekMinutes.goal) minutes")
                } else {
                    Text("SHUTTLX")
                }
            }
                .font(.system(size: WatchScale.text(11), weight: .bold))
                .monospacedDigit()
                .foregroundStyle(ShuttlXColor.ctaPrimary)
                .lineLimit(1)
                .fixedSize()
                .frame(maxWidth: .infinity, alignment: .leading)

            if workoutManager.authorizationDenied {
                ErrorBanner(icon: "heart.slash.fill",
                            message: "Allow Health access in the Health app on your iPhone.",
                            color: ShuttlXColor.heartRate)
                    .padding(.top, 4)
            } else if let error = workoutManager.startupError {
                ErrorBanner(icon: "exclamationmark.triangle.fill", message: error,
                            color: ShuttlXColor.ctaWarning)
                    .padding(.top, 4)
            }

            Button(action: {
                logger.info("Start Run/Walk tapped")
                #if os(watchOS)
                WKInterfaceDevice.current().play(.start)
                #endif
                workoutManager.startWorkout()
            }) {
                Group {
                    if workoutManager.isStarting && workoutManager.workoutMode == .freeRun {
                        ProgressView().tint(ShuttlXColor.iconOnCTA)
                    } else {
                        Text("Start")
                            .font(.system(size: WatchScale.pt(22), weight: .heavy))
                    }
                }
                .foregroundStyle(ShuttlXColor.iconOnCTA)
                .frame(width: WatchScale.pt(104), height: WatchScale.pt(104))
                .background(ShuttlXColor.ctaPrimary, in: Circle())
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            // D1: thin static week ring around Start, drawn outside the layout (no
            // added height). Dim so it never reads as a pressed or selected state.
            .background {
                // V1.1: the V1 weight, full green (never red).
                GlassRing(progress: Double(weekMinutes ?? 0) / Double(WeekMinutes.goal),
                          accentColor: ShuttlXColor.ctaPrimary,
                          trackOpacity: 0.2, lineWidth: WatchScale.pt(6))
                    .frame(width: WatchScale.pt(104) + 2 * WatchScale.pt(9),
                           height: WatchScale.pt(104) + 2 * WatchScale.pt(9))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .padding(.top, WatchScale.pt(12))
            .accessibilityLabel("Start Run/Walk")
            .accessibilityHint("Begins an open-ended workout that finds running and walking by itself")

            Text("Run/Walk")
                .font(.system(size: WatchScale.text(11)))
                .foregroundStyle(ShuttlXColor.textSecondary)
                .lineLimit(1)
                .fixedSize()
                .padding(.top, WatchScale.pt(8))
                .accessibilityHidden(true)

            // V1.2: today's limit, the same one the workout uses (synced, else the
            // estimate from the Health age). None in effort-only mode or without both.
            if let limit = sharedDataManager.heartSafety.effectiveUpperLimit(age: age) {
                Text("LIMIT \(Text("\(limit)").foregroundStyle(ShuttlXColor.metricHeartRate)) \u{00B7} today")
                    .font(.system(size: WatchScale.text(10), weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(ShuttlXColor.textSecondary)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.top, 2)
                    .accessibilityLabel("Heart limit today, \(limit) beats per minute")
            }

            Spacer(minLength: 4)

            NavigationLink {
                ProgramsListView()
            } label: {
                HStack(alignment: .firstTextBaseline) {
                    Text("Mixed")
                    Spacer(minLength: 4)
                    Text("Intervals \u{203A}")
                        .font(.system(size: WatchScale.text(11)))
                        .foregroundStyle(ShuttlXColor.textSecondary)
                }
                .font(.system(size: WatchScale.pt(13), weight: .semibold))
                .foregroundStyle(ShuttlXColor.textPrimary)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 44)
                .secondaryGlass(ShuttlXColor.watchCardBackground, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Mixed")
            .accessibilityHint("Interval programs synced from your iPhone")
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .toolbar(.hidden, for: .navigationBar)
        .background(Color.black.ignoresSafeArea())
        .fontDesign(.rounded)
        // Home reappears after every workout (summary Done), so this also refreshes then.
        .task {
            age = HeartRateZoneCalculator.fromSharedDefaults().age
            weekMinutes = await loadWeekMinutes()
        }
    }

    private func loadWeekMinutes() async -> Int {
        #if DEBUG
        if let fake = ProcessInfo.processInfo.environment["SHUTTLX_SNAPSHOT_WEEKMIN"].flatMap(Int.init) { return fake }
        #endif
        return await sharedDataManager.thisWeekMinutes()
    }
}

/// "Mixed": Heart Recovery (gym sets with rest checks) first, then the interval
/// programs synced from the iPhone.
struct ProgramsListView: View {
    @Environment(WatchWorkoutManager.self) var workoutManager
    @Environment(WatchSyncCoordinator.self) var sharedDataManager
    /// V1.2 "Last": newest start per template id, and of gym recovery, from this
    /// watch's sessions (stored + unsynced).
    @State private var lastByTemplate: [UUID: Date] = [:]
    @State private var lastGym: Date?
    #if DEBUG
    @State private var showingDebugView = false
    #endif

    private let logger = Logger(subsystem: "com.shuttlx.ShuttlX.watchkitapp", category: "ProgramsListView")

    var body: some View {
        ScrollView {
            VStack(spacing: ShuttlXSpacing.lg) {
                heartRecoveryRow

                if sharedDataManager.workoutTemplates.isEmpty {
                    Text("Add interval programs on your iPhone.")
                        .font(ShuttlXFont.cardCaption)
                        .foregroundStyle(ShuttlXColor.textSecondary)
                        .multilineTextAlignment(.center)
                }
                ForEach(sharedDataManager.workoutTemplates) { template in
                    Button(action: {
                        logger.info("Starting interval workout: \(template.name)")
                        #if os(watchOS)
                        WKInterfaceDevice.current().play(.start)
                        #endif
                        workoutManager.startIntervalWorkout(template: template)
                    }) {
                        HStack(spacing: ShuttlXSpacing.md) {
                            if workoutManager.isStarting && workoutManager.workoutName == template.name {
                                ProgressView()
                                    .frame(width: 28)
                            } else {
                                Image(systemName: "flame.fill")
                                    .font(ShuttlXFont.watchTemplateTitle)
                                    .foregroundStyle(ShuttlXColor.calories)
                                    .frame(width: 28)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(template.name)
                                    .font(ShuttlXFont.watchTemplateTitle)
                                    .foregroundStyle(ShuttlXColor.textPrimary)
                                subtitle(Self.rowSubtitle(template), last: lastByTemplate[template.id])
                            }
                            Spacer()
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, ShuttlXSpacing.lg)
                        .padding(.vertical, ShuttlXSpacing.md)
                        .overlay(alignment: .leading) { rowBar(Self.barColor(template)) }
                    }
                    .buttonStyle(WatchGlassRowButtonStyle())
                    .accessibilityLabel("\(template.name), \(template.summaryText)" + Self.lastSpoken(lastByTemplate[template.id]))
                    .accessibilityHint("Start this interval workout")
                }

                #if DEBUG
                Button(action: { showingDebugView = true }) {
                    Image(systemName: "ant")
                        .font(ShuttlXFont.cardCaption)
                        .foregroundStyle(ShuttlXColor.textSecondary)
                }
                .sheet(isPresented: $showingDebugView) {
                    DebugView()
                }
                #endif
            }
            .padding(.horizontal, ShuttlXSpacing.xs)
        }
        .navigationTitle("Mixed")
        .fontDesign(.rounded)
        #if DEBUG
        .defaultScrollAnchor(ProcessInfo.processInfo.environment["SHUTTLX_SNAPSHOT_SCROLL"] == "bottom" ? .bottom
                             : ProcessInfo.processInfo.environment["SHUTTLX_SNAPSHOT_SCROLL"] == "center" ? .center : nil)
        #endif
        .task { await loadLast() }
    }

    /// Starts gym recovery on the watch alone (no phone needed), like the template rows.
    /// The heart sits inline with the title (no icon column), so on 40mm the title
    /// keeps one line and the subtitle gets the full row width (two lines at most).
    private var heartRecoveryRow: some View {
        let title = "Heart Recovery"
        // Row content width: list padding (xs) and row padding (lg) on both sides.
        let contentWidth = WatchScale.width - 2 * ShuttlXSpacing.xs - 2 * ShuttlXSpacing.lg
        let gap: CGFloat = 4
        // Solved, not scaled: semibold advance ~0.6em per glyph plus a 1em icon.
        let titleSize = min(WatchScale.pt(17), (contentWidth - gap) / (CGFloat(title.count) * 0.6 + 1))
        return Button(action: {
            logger.info("Starting heart recovery workout")
            #if os(watchOS)
            WKInterfaceDevice.current().play(.start)
            #endif
            workoutManager.startGymRecoveryWorkout(phoneSessionID: nil)
        }) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: gap) {
                    if workoutManager.isStarting && workoutManager.workoutMode == .gymRecovery {
                        ProgressView()
                            .frame(width: titleSize, height: titleSize)
                    } else {
                        Image(systemName: "heart.fill")
                            .font(.system(size: titleSize * 0.9, weight: .semibold))
                            .foregroundStyle(ShuttlXColor.heartRate)
                            .frame(width: titleSize)
                    }
                    Text(title)
                        .font(.system(size: titleSize, weight: .semibold, design: .rounded))
                        .foregroundStyle(ShuttlXColor.textPrimary)
                        .fixedSize()
                }
                // V1.1 (I5): one line on 40mm.
                subtitle("Sets + rest checks", last: lastGym)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, ShuttlXSpacing.lg)
            .padding(.vertical, ShuttlXSpacing.md)
            .overlay(alignment: .leading) { rowBar(ShuttlXColor.metricHeartRate) }
        }
        .buttonStyle(WatchGlassRowButtonStyle())
        .accessibilityLabel("Heart Recovery, sets with rest checks" + Self.lastSpoken(lastGym))
        .accessibilityHint("Starts a gym session. You start and end each set yourself.")
    }

    /// V1.1: colour bar on the row's leading edge.
    private func rowBar(_ color: Color) -> some View {
        Capsule().fill(color)
            .frame(width: 4)
            .padding(.vertical, ShuttlXSpacing.md)
            .padding(.leading, 4)
            .accessibilityHidden(true)
    }

    /// "5× · 11m": `summaryText` without "total", so it fits one line on 40mm (V1.1 I5).
    /// VoiceOver keeps the full `summaryText`.
    static func rowSubtitle(_ template: WorkoutTemplate) -> String {
        let minutes = Int(template.totalDuration) / 60
        let work = template.intervals.filter { $0.type == .work }.count * template.repeatCount
        return work > 0 ? "\(work)\u{00D7} \u{00B7} \(minutes)m" : "\(minutes)m"
    }

    /// A template's bar: the colour of its first work step, else green.
    static func barColor(_ template: WorkoutTemplate) -> Color {
        template.allSteps.first(where: { $0.type == .work }).map { ShuttlXColor.forStepType($0.type) }
            ?? ShuttlXColor.ctaPrimary
    }

    /// Row subtitle, plus "Last: 2 days ago" on the same line when it fits, else on
    /// a second line (never scaled). No "Last" for a program never done.
    @ViewBuilder
    private func subtitle(_ text: String, last: Date?) -> some View {
        Group {
            if let last {
                // No-break spaces inside the date words: a narrow row (40mm, large
                // text) wraps after "Last:", never inside "2 days ago" or with "…".
                let lastText = "Last: " + Self.lastWord(last).replacingOccurrences(of: " ", with: "\u{00A0}")
                ViewThatFits(in: .horizontal) {
                    Text("\(text) \u{00B7} \(lastText)").lineLimit(1)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(text).lineLimit(1)
                        Text(lastText)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else {
                Text(text).lineLimit(1)
            }
        }
        .font(ShuttlXFont.cardCaption)
        .monospacedDigit()
        .foregroundStyle(ShuttlXColor.textSecondary)
    }

    /// "today", "yesterday", "3 days ago", then the date ("12 Dec" in the user's
    /// format). `spoken`: the month in full for VoiceOver.
    static func lastWord(_ date: Date, now: Date = Date(), calendar: Calendar = .current, spoken: Bool = false) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date),
                                           to: calendar.startOfDay(for: now)).day ?? 0
        switch days {
        case ..<1: return "today"
        case 1: return "yesterday"
        case 2...6: return "\(days) days ago"
        default: return date.formatted(.dateTime.day().month(spoken ? .wide : .abbreviated))
        }
    }

    static func lastSpoken(_ date: Date?) -> String {
        date.map { ", last done \(lastWord($0, spoken: true))" } ?? ""
    }

    /// Off the main thread (the coordinator reads sessions.json on a detached task).
    private func loadLast() async {
        var byTemplate: [UUID: Date] = [:]
        var gym: Date?
        for session in await sharedDataManager.localSessions() {
            let start = session.startDate
            if session.sessionMode == .gymRecovery {
                gym = max(gym ?? start, start)
            } else if let id = session.templateID {
                byTemplate[id] = max(byTemplate[id] ?? start, start)
            }
        }
        lastByTemplate = byTemplate
        lastGym = gym
    }
}

// MARK: - Error Banner

private struct ErrorBanner: View {
    let icon: String
    let message: String
    let color: Color

    var body: some View {
        HStack(spacing: ShuttlXSpacing.sm) {
            Image(systemName: icon)
                .font(ShuttlXFont.cardCaption)
                .foregroundStyle(color)
            Text(message)
                .font(ShuttlXFont.watchControlLabel)
                .foregroundStyle(ShuttlXColor.textSecondary)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .padding(ShuttlXSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.1), in: RoundedRectangle(cornerRadius: ShuttlXSpacing.sm))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(message)
    }
}

#Preview {
    NavigationStack {
        StartTrainingView()
            .environment(WatchWorkoutManager())
            .environment(WatchSyncCoordinator.shared)
    }
}
