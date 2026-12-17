import SwiftUI
import ShuttlXShared

struct ProgramsTabView: View {
    @EnvironmentObject var planManager: PlanManager
    @EnvironmentObject var templateManager: TemplateManager
    @EnvironmentObject var workoutController: iPhoneWorkoutController
    @ObservedObject var sharedData = PhoneSyncCoordinator.shared

    #if DEBUG
    /// Screenshot seam (SHUTTLX_SHOW_PLANS=1): auto-pushes the Training
    /// Plans list on appear so the four built-in plans can be captured
    /// without synthetic taps. See the screenshot-seams MARK in ShuttlXApp.
    @State private var autoShowPlans =
        ProcessInfo.processInfo.environment["SHUTTLX_SHOW_PLANS"] == "1"
    #endif

    var body: some View {
        List {
            // Run/Walk: the open-ended free run (finds Run and Walk itself). Hidden while a watch
            // workout is active so users can't double-launch a session on both devices.
            if !sharedData.isWorkoutActiveOnWatch {
                Section {
                    startRow(
                        title: "Start Run/Walk",
                        subtitle: "Open-ended · finds Run and Walk itself · HR · GPS",
                        systemImage: "figure.run.circle.fill",
                        color: ShuttlXColor.running,
                        action: { workoutController.presentFreeRun() }
                    )
                    .programBar(ShuttlXColor.metricPace)
                } header: {
                    Text("Run/Walk")
                }
            }

            // Mixed: Gym Recovery, interval programs (one-tap start; long-press for Edit / Delete)
            // and training plans. The deep links (shuttlx://plan, start-template) are unchanged.
            Section {
                if !sharedData.isWorkoutActiveOnWatch {
                    startRow(
                        title: "Gym Recovery",
                        subtitle: "Heart recovery checks between sets",
                        systemImage: "heart.circle.fill",
                        color: ShuttlXColor.heartRate,
                        action: { workoutController.presentGymRecovery() }
                    )
                    .programBar(ShuttlXColor.metricHeartRate)
                    ForEach(templateManager.templates) { template in
                        templateStartRow(template)
                            .programBar(ShuttlXColor.metricTime)
                    }
                }
                if let active = planManager.activePlan() {
                    activePlanRow(plan: active.plan, progress: active.progress)
                        .programBar(ShuttlXColor.metricDistance)
                }
                NavigationLink {
                    PlanListView()
                } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Training Plans")
                                .font(ShuttlXFont.cardTitle)
                            Text("\(planManager.plans.count) plan\(planManager.plans.count == 1 ? "" : "s")")
                                .font(ShuttlXFont.cardCaption)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "calendar.badge.clock")
                            .foregroundStyle(ShuttlXColor.accentText)
                    }
                }
                .accessibilityLabel("Training Plans, \(planManager.plans.count) plans")
                .accessibilityHint("View and manage training plans")
                .programBar(ShuttlXColor.metricDistance)
                NavigationLink {
                    TemplateListView()
                } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Interval Workouts")
                                .font(ShuttlXFont.cardTitle)
                            Text("\(templateManager.templates.count) workout\(templateManager.templates.count == 1 ? "" : "s")")
                                .font(ShuttlXFont.cardCaption)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "timer")
                            .foregroundStyle(ShuttlXColor.walking)
                    }
                }
                .accessibilityLabel("Interval Workouts, \(templateManager.templates.count) workouts")
                .accessibilityHint("View and manage interval workout templates")
                .programBar(ShuttlXColor.metricTime)
            } header: {
                Text("Mixed")
            }
        }
        .scrollContentBackground(.hidden)
        .timelineScreenBackground()
        .navigationTitle("Programs")
        #if DEBUG
        .navigationDestination(isPresented: $autoShowPlans) {
            PlanListView()
        }
        #endif
    }

    private func startRow(title: String, subtitle: String, systemImage: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.title2)
                    .foregroundStyle(color)
                    .frame(width: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(ShuttlXFont.cardTitle)
                        .foregroundStyle(ShuttlXColor.textPrimary)
                    Text(subtitle)
                        .font(ShuttlXFont.cardCaption)
                        .foregroundStyle(ShuttlXColor.textSecondary)
                }
                Spacer()
                Image(systemName: "play.circle.fill")
                    .foregroundStyle(color)
            }
            .padding(.vertical, 4)
        }
        .accessibilityLabel("\(title). \(subtitle)")
        .accessibilityHint("Starts the workout on your iPhone")
    }

    private func templateStartRow(_ template: WorkoutTemplate) -> some View {
        let sportColor = template.sportType?.themeColor ?? ShuttlXColor.running
        return Button {
            workoutController.presentInterval(template: template)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: template.sportType?.systemImage ?? "flame.fill")
                    .font(.title2)
                    .foregroundStyle(sportColor)
                    .frame(width: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(template.name)
                        .font(ShuttlXFont.cardTitle)
                        .foregroundStyle(ShuttlXColor.textPrimary)
                    Text(template.summaryText)
                        .font(ShuttlXFont.cardCaption)
                        .foregroundStyle(ShuttlXColor.textSecondary)
                }
                Spacer()
                Image(systemName: "play.circle.fill")
                    .foregroundStyle(sportColor)
            }
            .padding(.vertical, 4)
        }
        .accessibilityLabel("Start \(template.name)")
        .accessibilityHint(template.summaryText)
    }

    private func activePlanRow(plan: TrainingPlan, progress: PlanProgress) -> some View {
        NavigationLink {
            PlanDetailView(plan: plan)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    if let sport = plan.sportType {
                        Image(systemName: sport.systemImage)
                            .foregroundStyle(sport.themeColor)
                    }
                    Text(plan.name)
                        .font(ShuttlXFont.cardTitle)
                }

                // Progress bar
                let pct = planManager.completionPercentage(for: progress)
                ProgressView(value: pct)
                    .tint(ShuttlXColor.ctaPrimary)

                HStack {
                    Text("\(Int(pct * 100))% complete")
                        .font(ShuttlXFont.cardCaption)
                        .foregroundStyle(ShuttlXColor.textSecondary)

                    Spacer()

                    if let next = planManager.nextWorkout(for: progress) {
                        Text("Week \(next.week), Day \(next.day)")
                            .font(ShuttlXFont.cardCaption)
                            .foregroundStyle(ShuttlXColor.accentText)
                    }
                }
            }
            .padding(.vertical, 4)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(plan.name), \(Int(planManager.completionPercentage(for: progress) * 100)) percent complete")
    }
}

#Preview {
    ProgramsTabView()
        .environmentObject(PlanManager())
        .environmentObject(TemplateManager())
}

private extension View {
    /// V1.1: a 4 pt colour bar at the leading edge of the row (the watch Mixed list does the same).
    func programBar(_ color: Color) -> some View {
        listRowBackground(
            Color(.secondarySystemGroupedBackground)
                .overlay(alignment: .leading) { color.frame(width: 4) }
        )
    }
}
