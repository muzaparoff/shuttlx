import SwiftUI
#if os(watchOS)
import WatchKit
import ShuttlXShared
#endif

struct TrainingView: View, WorkoutPage {
    @Environment(WatchWorkoutManager.self) var workoutManager
    /// 0 Controls, 1 Workout (opens here), 2 More.
    @State var selectedTab = 1
    /// END tapped: the confirm card, then (Discard) its second confirmation.
    @State var endPrompt: EndPromptStage?
    @State var showingAuthDeniedAlert = false
    /// Heart-limit page on/off with hysteresis (`HeartLimitMode`, Shared): updated per HR sample.
    @State var heartLimitModeOn = false
    @Environment(\.dismiss) var dismiss
    @Environment(\.isLuminanceReduced) var isLuminanceReduced
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(ThemeManager.self) var themeManager

    @State var hrCalculator = HeartRateZoneCalculator.fromSharedDefaults()
    /// Full height of a free-run page: from the tag line to the screen bottom. The
    /// running page pins itself to it; a stack shorter than the TabView floated to
    /// the centre (no HR: no zone word or bar).
    @State var pageHeight: CGFloat?
    /// From the top of a pinned page to the TabView top (the line under the clock):
    /// `screenHeight - TabView maxY`. The More page starts its rows there (V1.2).
    @State var clockInset: CGFloat?

    var body: some View {
        // Summary is now shown by ContentView when workoutManager.pendingSummary != nil,
        // which is set BEFORE stopWorkout() (so isWorkoutActive is already false when
        // ContentView reads it — S-1 fix). TrainingView only ever shows the workout UI.
        #if DEBUG
        let _ = BodyCounter.hit("TrainingView")
        let _ = BodyCounter.enabled ? Self._printChanges() : ()
        #endif
        workoutTabView
    }

    private var workoutTabView: some View {
        ZStack {
            // Background sits behind the TabView as a non-interactive layer.
            // drawingGroup() was previously used here but it prevents dynamic
            // theme switching mid-workout and is unnecessary now that engine
            // objectWillChange forwarding was removed (that was the real source
            // of 3-6x/sec background re-renders).
            Color.clear
                .themedScreenBackground()
                .ignoresSafeArea()
                .allowsHitTesting(false)

            // Every mode: Controls | Workout | More, opening on Workout (watch plan
            // step 3; one swipe right to pause, as in Apple Workout). Each page is its
            // own struct: it re-renders only on what it reads.
            TabView(selection: $selectedTab) {
                page(ControlsPage(hrCalculator: hrCalculator, onEnd: { endPrompt = .confirm }))
                    .tag(0)
                page(WorkoutMainPage(hrCalculator: hrCalculator, pageHeight: pageHeight,
                                     heartLimitModeOn: heartLimitModeOn))
                    .tag(1)
                page(MorePage(hrCalculator: hrCalculator, pageHeight: pageHeight, clockInset: clockInset))
                    .tag(2)
            }
            .tabViewStyle(PageTabViewStyle())
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // The TabView sits inside the safe area (40mm: y40-178 of 197) and centres
            // each page. A page this tall, centred there, ends at the screen bottom —
            // where the page-dot inset is measured from.
            .onGeometryChange(for: CGFloat.self, of: { 2 * (WatchScale.height - $0.frame(in: .global).midY) }) {
                pageHeight = $0
            }
            .onGeometryChange(for: CGFloat.self, of: { WatchScale.height - $0.frame(in: .global).maxY }) {
                clockInset = $0
            }
            // VoiceOver must not reach the workout behind a prompt card.
            .accessibilityHidden(overlayShowing)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Long-workout safety prompt sits above both tabs and swallows touches.
        // An overlay (not fullScreenCover) so no system close button can dismiss
        // it without an answer.
        .overlay {
            if workoutManager.safetyPromptVisible {
                SafetyPromptView(
                    onContinue: { workoutManager.continueAfterSafetyPrompt() },
                    onEndAndSave: { workoutManager.finishAndSave() }
                )
            } else if let unusual = workoutManager.unusualHeartRate {
                UnusualHeartRateView(
                    bpm: unusual.bpm, rise: unusual.rise,
                    onOK: { workoutManager.dismissUnusualHeartRate() },
                    onPause: {
                        workoutManager.pauseWorkout()
                        workoutManager.dismissUnusualHeartRate()
                    }
                )
            } else if let stage = endPrompt {
                EndWorkoutPrompt(stage: stage, summaryLine: endSummaryLine,
                                 timeText: endTimeText, distanceText: distanceText,
                                 onEndAndSave: {
                                     endPrompt = nil
                                     workoutManager.finishAndSave()
                                     // After the action, not on the END tap: nothing had stopped yet.
                                     #if os(watchOS)
                                     WKInterfaceDevice.current().play(.stop)
                                     #endif
                                 },
                                 onKeepGoing: { endPrompt = nil },
                                 onAskDiscard: { endPrompt = .discard },
                                 onDiscard: {
                                     endPrompt = nil
                                     workoutManager.stopWorkout()
                                     #if os(watchOS)
                                     WKInterfaceDevice.current().play(.stop)
                                     #endif
                                 })
            } else if workoutManager.isPaused, workoutManager.autoPauseReason != nil {
                AutoPausedView(
                    seconds: WatchSyncCoordinator.shared.heartSafety.noMotionSeconds,
                    onResume: { workoutManager.resumeWorkout() },
                    onEndAndSave: { workoutManager.finishAndSave() }
                )
            }
        }
        // V1.1: rounded numerals on every workout page and prompt (still monospaced digits).
        .fontDesign(.rounded)
        // Reads HR in its own body, so an HR sample does not re-render this view.
        .background(HeartLimitModeTracker(hrCalculator: hrCalculator, isOn: $heartLimitModeOn))
        #if DEBUG
        .onAppear {
            let env = ProcessInfo.processInfo.environment
            if let tab = env["SHUTTLX_SNAPSHOT_TAB"].flatMap(Int.init) {
                selectedTab = tab
            }
            if env["SHUTTLX_SNAPSHOT_OVERLAY"] == "end" { endPrompt = .confirm }
            if env["SHUTTLX_SNAPSHOT_OVERLAY"] == "discard" { endPrompt = .discard }
        }
        #endif
        .navigationBarHidden(true)
        // A Health save failure is shown on WorkoutSummaryView ("Not saved to
        // Health"): it is reported after the summary has replaced this view.
        .alert("Health Access Required", isPresented: Binding(
            get: { showingAuthDeniedAlert },
            set: { showingAuthDeniedAlert = $0 }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("ShuttlX needs Health access to record your workout. Open the Health app or iPhone Settings to grant permission.")
        }
        .onChange(of: workoutManager.authorizationDenied) { _, isDenied in
            if isDenied {
                showingAuthDeniedAlert = true
            }
        }
    }

    /// Wrist down: every page shows the same minimal view (R8). Swapped inside the
    /// TabView page, where the Always-On view always lived: outside it the
    /// simulator's system timer text dropped its seconds ("12:--").
    @ViewBuilder
    private func page<Page: View>(_ content: Page) -> some View {
        if isLuminanceReduced {
            AODPage(hrCalculator: hrCalculator)
        } else {
            content
        }
    }

    /// Same conditions as the `.overlay` above.
    private var overlayShowing: Bool {
        workoutManager.safetyPromptVisible || workoutManager.unusualHeartRate != nil || endPrompt != nil
            || (workoutManager.isPaused && workoutManager.autoPauseReason != nil)
    }

}

/// The main (Workout) page of every mode: the heart-limit page at 90 %
/// of the limit, else the mode's own page.
struct WorkoutMainPage: View, WorkoutPage {
    @Environment(WatchWorkoutManager.self) var workoutManager
    let hrCalculator: HeartRateZoneCalculator
    let pageHeight: CGFloat?
    let heartLimitModeOn: Bool

    var body: some View {
        #if DEBUG
        let _ = BodyCounter.hit("WorkoutMainPage")
        #endif
        if workoutManager.workoutMode == .interval {
            IntervalPage(hrCalculator: hrCalculator, pageHeight: pageHeight)
        } else if heartLimitModeOn, let limit = resolvedHeartLimit {
            // Heart-limit mode: on at 90 % of the resolved limit, off below 85 %
            // (`HeartLimitMode`). Gym keeps its set button at the bottom.
            HeartLimitPage(hrCalculator: hrCalculator, pageHeight: pageHeight, limit: limit,
                           gym: workoutManager.workoutMode == .gymRecovery)
        } else if workoutManager.workoutMode == .gymRecovery {
            RecoveryWorkoutView(hrCalculator: hrCalculator, pageHeight: pageHeight)
        } else {
            RunningPage(hrCalculator: hrCalculator, pageHeight: pageHeight)
        }
    }
}

/// Heart-limit mode on/off with hysteresis (`HeartLimitMode`, Shared), updated per HR
/// sample. No haptic here: the above-limit buzz comes only from HeartAlertEvaluator
/// (two samples, 10 s, cooldown), so one event buzzes once.
private struct HeartLimitModeTracker: View, WorkoutPage {
    @Environment(WatchWorkoutManager.self) var workoutManager
    let hrCalculator: HeartRateZoneCalculator
    @Binding var isOn: Bool

    var body: some View {
        Color.clear
            .accessibilityHidden(true)
            .onChange(of: workoutManager.heartRate, initial: true) { _, hr in
                isOn = HeartLimitMode.isOn(hr: hr, limit: resolvedHeartLimit, wasOn: isOn)
            }
    }
}
