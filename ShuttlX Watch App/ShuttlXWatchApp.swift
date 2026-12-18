import SwiftUI
import WatchKit
import WidgetKit
import os.log
import ShuttlXShared

/// watchOS relaunches the app after a crash mid-workout and calls
/// `handleActiveWorkoutRecovery()` — possibly in the background, before any view
/// appears (so the onAppear recovery trigger alone could fire much later).
/// `beginLaunchRecovery()` is idempotent; whichever caller is first wins.
final class WatchAppDelegate: NSObject, WKApplicationDelegate {
    /// Set by `ShuttlXWatchApp.init`, which runs before any delegate callback.
    @MainActor static weak var workoutManager: WatchWorkoutManager?

    func handleActiveWorkoutRecovery() {
        Logger(subsystem: "com.shuttlx.ShuttlX.watchkitapp", category: "AppInitialization")
            .warning("handleActiveWorkoutRecovery — recovering live HKWorkoutSession")
        Self.workoutManager?.beginLaunchRecovery()
    }
}

@main
struct ShuttlXWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchAppDelegate.self) private var appDelegate
    @State private var sharedDataManager: WatchSyncCoordinator
    @State private var workoutManager: WatchWorkoutManager
    
    private let logger = Logger(subsystem: "com.shuttlx.ShuttlX.watchkitapp", category: "AppInitialization")
    
    init() {
        logger.info("ShuttlXWatchApp initialization starting")

        let dataManager = WatchSyncCoordinator.shared
        let manager = WatchWorkoutManager()
        manager.setSharedDataManager(dataManager)
        dataManager.setWorkoutManager(manager)
        WatchAppDelegate.workoutManager = manager

        self._sharedDataManager = State(initialValue: dataManager)
        self._workoutManager = State(initialValue: manager)

        logger.info("ShuttlXWatchApp initialization completed")
    }
    
    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if let snapshot = ProcessInfo.processInfo.environment["SHUTTLX_SNAPSHOT"] {
                // SHUTTLX_SNAPSHOT_ELAPSED (seconds) seeds a RUNNING free-run state
                // instead of the interval snapshot — used to capture the wall-clock
                // timer at 1h+ without waiting. SHUTTLX_SNAPSHOT_AOD=1 forces the
                // Always-On (reduced luminance) variant.
                // SHUTTLX_SNAPSHOT_HR overrides the seeded heart rate (no synced limit
                // and no watch age = no zone word and no "Ease off"; pass
                // SHUTTLX_SNAPSHOT_LIMIT for those). SHUTTLX_SNAPSHOT_PACE overrides pace in sec/km, or
                // "none" for the nil case that renders "—".
                // SHUTTLX_SNAPSHOT_PAUSED=1 freezes the seeded workout the way
                // pauseWorkout() does (isPaused + nil timerReferenceDate) so the
                // paused presentation can be captured — it is the only state
                // signal on the free-run screen now that the FREE RUN header,
                // which used to blink amber, is interval-only.
                let env = ProcessInfo.processInfo.environment
                let freeRunElapsed = env["SHUTTLX_SNAPSHOT_ELAPSED"].flatMap(Double.init)
                let hrOverride = env["SHUTTLX_SNAPSHOT_HR"].flatMap(Int.init)
                let paceOverride = env["SHUTTLX_SNAPSHOT_PACE"]
                let pausedOverride = env["SHUTTLX_SNAPSHOT_PAUSED"] == "1"
                // SHUTTLX_SNAPSHOT_SCREEN=home|mixed|summary|effort renders those screens
                // instead of the workout. SHUTTLX_SNAPSHOT_OVERLAY=toast|unusual|autopaused|nohr|end|discard
                // raises a workout overlay, SHUTTLX_SNAPSHOT_LIMIT=<bpm> fakes a synced
                // heart limit (heart-limit mode), SHUTTLX_SNAPSHOT_TAB=<n> opens a page,
                // SHUTTLX_SNAPSHOT_ACTIVITY=running|walking|cycling sets the tag,
                // SHUTTLX_SNAPSHOT_HEALTHFAIL=1 shows the summary's "Not saved to Health",
                // SHUTTLX_SNAPSHOT_UNIT=km|mi fakes the synced distance unit
                // (OVERLAY=split: the km/mile toast + page-1 last split; overlays can be
                // comma-separated), SHUTTLX_SNAPSHOT_SCROLL=bottom scrolls the summary down.
                let unitOverride = env["SHUTTLX_SNAPSHOT_UNIT"].flatMap(DistanceUnit.init(rawValue:))
                let screen = env["SHUTTLX_SNAPSHOT_SCREEN"]
                if screen == "home" || screen == "mixed" {
                    NavigationStack {
                        if screen == "mixed" { ProgramsListView() } else { StartTrainingView() }
                    }
                        .environment(ThemeManager.shared)
                        .environment(sharedDataManager)
                        .environment(workoutManager)
                        .task {
                            // V1.2 Home limit line.
                            if let limit = env["SHUTTLX_SNAPSHOT_LIMIT"].flatMap(Int.init) {
                                sharedDataManager.applyPreviewHeartSafety(HeartSafetySettings(upperLimit: limit))
                            }
                        }
                } else if screen == "summary" || screen == "effort" {
                    // In a NavigationStack like the app (ContentView): the "Summary" title bar.
                    NavigationStack {
                        if let summary = workoutManager.pendingSummary {
                            WorkoutSummaryView(summary: summary, startOnEffort: screen == "effort") {}
                        } else {
                            Color.black
                        }
                    }
                    .environment(ThemeManager.shared)
                    .environment(sharedDataManager)
                    .environment(workoutManager)
                    .task {
                        if let unitOverride { sharedDataManager.applyPreviewDistanceUnit(unitOverride) }
                        workoutManager.applySummaryPreview(healthSaveFailed: env["SHUTTLX_SNAPSHOT_HEALTHFAIL"] == "1",
                                                          gym: env["SHUTTLX_SNAPSHOT_GYM"] != nil)
                    }
                } else {
                // Inside a NavigationStack like the app (ContentView): the clock-line
                // toolbar items need one.
                NavigationStack { TrainingView() }
                    .environment(ThemeManager.shared)
                    .environment(\.isLuminanceReduced, env["SHUTTLX_SNAPSHOT_AOD"] == "1")
                    .environment(sharedDataManager)
                    .environment(workoutManager)
                    .task {
                        ThemeManager.shared.selectTheme(snapshot)
                        if let unitOverride { sharedDataManager.applyPreviewDistanceUnit(unitOverride) }
                        if let limit = env["SHUTTLX_SNAPSHOT_LIMIT"].flatMap(Int.init) {
                            sharedDataManager.applyPreviewHeartSafety(HeartSafetySettings(upperLimit: limit))
                        }
                        if let freeRunElapsed {
                            workoutManager.applyFreeRunPreviewSnapshot(elapsed: freeRunElapsed)
                        } else {
                            workoutManager.applyPreviewSnapshot()
                        }
                        // SHUTTLX_SNAPSHOT_GYM=idle|work|rest: the gym recovery page in that state
                        // (total time = SHUTTLX_SNAPSHOT_ELAPSED when set, else 14:32).
                        if let gym = env["SHUTTLX_SNAPSHOT_GYM"] {
                            workoutManager.applyGymPreviewSnapshot(state: gym, elapsed: freeRunElapsed)
                        }
                        if let hrOverride { workoutManager.heartRate = hrOverride }
                        // SHUTTLX_SNAPSHOT_ABOVE=<sec>: heart-limit page "above limit m:ss".
                        if let above = env["SHUTTLX_SNAPSHOT_ABOVE"].flatMap(Double.init) {
                            workoutManager.applyPreviewAboveLimit(seconds: above)
                        }
                        if let paceOverride {
                            workoutManager.currentPace = paceOverride == "none"
                                ? nil
                                : Double(paceOverride)
                        }
                        if pausedOverride { workoutManager.applyPausedPreviewState() }
                        if let a = env["SHUTTLX_SNAPSHOT_ACTIVITY"].flatMap(DetectedActivity.init(rawValue:)) {
                            workoutManager.currentActivity = a
                        }
                        // Comma-separated: e.g. "split,nohr" (toast + banner).
                        for overlay in (env["SHUTTLX_SNAPSHOT_OVERLAY"] ?? "").split(separator: ",") {
                            workoutManager.applyPreviewOverlay(String(overlay))
                        }
                    }
                }
            } else {
                appRoot
            }
            #else
            appRoot
            #endif
        }
    }

    @ViewBuilder
    private var appRoot: some View {
            ContentView()
                .environment(ThemeManager.shared)
                .environment(sharedDataManager)
                .environment(workoutManager)
                .onOpenURL { url in
                    guard url.scheme == "shuttlx" else { return }
                    switch url.host {
                    case "start-workout":
                        logger.info("Deep link received — starting free-form workout")
                        // onOpenURL can be delivered before onAppear on a cold launch.
                        // beginLaunchRecovery() is idempotent, and startWorkout() awaits
                        // the task it creates — calling it here guarantees the deep-link
                        // start is serialized behind orphan recovery either way.
                        workoutManager.beginLaunchRecovery()
                        if !workoutManager.isWorkoutActive {
                            workoutManager.startWorkout()
                        }
                    default:
                        logger.info("Deep link received — opening home")
                    }
                }
                .onAppear {
                    logger.info("ContentView appeared")
                    // Request HealthKit permissions early (must be after window exists)
                    workoutManager.requestHealthKitPermissionsIfNeeded()
                    // Crash recovery (orphaned HK session + crashed-workout backup)
                    // runs off first render. It is owned by the workout manager as a
                    // Task so that a workout started before it finishes — e.g. a
                    // complication deep link on a cold launch — awaits it instead of
                    // racing it (which left two live HK sessions and auto-stopped the
                    // new workout ~1 minute in).
                    workoutManager.beginLaunchRecovery()
                    #if DEBUG
                    // Simulator automation: SHUTTLX_DEBUG_START=freeRun|gymRecovery starts that
                    // workout at launch (gym recovery otherwise starts only from the iPhone);
                    // SHUTTLX_DEBUG_STOP_AFTER=<sec> ends it (Discard path, nothing saved).
                    let env = ProcessInfo.processInfo.environment
                    // SHUTTLX_DEBUG_LIMIT=<bpm> fakes a synced heart limit; interval starts the
                    // first program in the list.
                    if let limit = env["SHUTTLX_DEBUG_LIMIT"].flatMap(Int.init) {
                        sharedDataManager.applyPreviewHeartSafety(HeartSafetySettings(upperLimit: limit))
                    }
                    switch env["SHUTTLX_DEBUG_START"] {
                    case "freeRun": workoutManager.startWorkout()
                    case "gymRecovery": workoutManager.startGymRecoveryWorkout()
                    case "interval":
                        Task {
                            try? await Task.sleep(for: .seconds(2))   // templates load async
                            if let template = sharedDataManager.workoutTemplates.first {
                                workoutManager.startIntervalWorkout(template: template)
                            }
                        }
                    default: break
                    }
                    // SHUTTLX_DEBUG_FINISH_AFTER=<sec>: End & Save (the summary shows, the
                    // session is stored like a real one).
                    if let secs = env["SHUTTLX_DEBUG_FINISH_AFTER"].flatMap(Double.init) {
                        Task {
                            try? await Task.sleep(for: .seconds(secs))
                            workoutManager.finishAndSave()
                        }
                    }
                    // SHUTTLX_DEBUG_GYM_REST=1: Start Station at 3 s, End Station at 6 s (gym rest state).
                    if env["SHUTTLX_DEBUG_GYM_REST"] == "1" {
                        Task {
                            try? await Task.sleep(for: .seconds(3))
                            workoutManager.manualStartStation()
                            try? await Task.sleep(for: .seconds(3))
                            workoutManager.manualEndStation()
                        }
                    }
                    if let secs = env["SHUTTLX_DEBUG_STOP_AFTER"].flatMap(Double.init) {
                        Task {
                            try? await Task.sleep(for: .seconds(secs))
                            workoutManager.stopWorkout()
                        }
                    }
                    #endif
                }
    }
}