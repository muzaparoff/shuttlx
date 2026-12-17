import SwiftUI
import HealthKit
import WatchConnectivity
import ShuttlXShared

struct OnboardingView: View {
    @EnvironmentObject var dataManager: DataManager
    @Binding var isFirstLaunch: Bool
    @State private var currentPage = 0
    @State private var heart = HeartSafetySettings.loadForEditing()
    @State private var doctorLimit: Int?
    @State private var age: Int?
    @State private var askAge = false
    @State private var limitHint: String?
    @State private var ageHint: String?
    @State private var finishing = false
    @State private var betaChoice: BetaChoice?
    @State private var limitChoice = LimitChoice.doctor
    @State private var medicineText = ""
    @State private var doseText = ""
    @AppStorage(SimpleMode.key, store: SimpleMode.store) private var simpleMode = false

    init(isFirstLaunch: Binding<Bool>) {
        _isFirstLaunch = isFirstLaunch
        let h = HeartSafetySettings.loadForEditing()
        _heart = State(initialValue: h)
        _betaChoice = State(initialValue: h.onBetaBlocker.map { $0 ? .yes : .no })
        _medicineText = State(initialValue: h.medicineName ?? "")
        _doseText = State(initialValue: h.dailyDose ?? "")
        _doctorLimit = State(initialValue: h.upperLimit)
        _age = State(initialValue: DeviceManager.shared.userAge)
        _askAge = State(initialValue: DeviceManager.shared.userAge == nil)
        // The estimate is the default, so Done is enabled as soon as the age is known; a saved own limit wins.
        _limitChoice = State(initialValue: h.effortOnly ? .effortOnly : h.upperLimit != nil ? .doctor : .estimate)
        #if DEBUG
        // Screenshot seam: SHUTTLX_ONBOARDING_STEP=1...4 opens "Step N of 4" directly (page index N - 1, B12).
        if let raw = ProcessInfo.processInfo.environment["SHUTTLX_ONBOARDING_STEP"], let step = Int(raw) {
            _currentPage = State(initialValue: min(max(step - 1, 0), 3))
        }
        // Screenshot seam: SHUTTLX_DEMO_LIMIT=<bpm> pre-fills the doctor limit.
        if let raw = ProcessInfo.processInfo.environment["SHUTTLX_DEMO_LIMIT"], let v = Int(raw) {
            _doctorLimit = State(initialValue: v)
            _limitChoice = State(initialValue: .doctor)
        }
        #endif
    }

    var body: some View {
        // No pager: pages change only through their buttons, so nobody swipes past a decision.
        ZStack {
            switch currentPage {
            case 0: welcomePage
            case 1: healthPage
            case 2: medicationPage
            default: limitPage
            }
        }
        .transition(.opacity)
        .onChange(of: currentPage) { _, page in
            // Health may have supplied the age on page 1; ask for it on the limit page only if still unknown.
            guard page == 3 else { return }
            age = DeviceManager.shared.userAge
            askAge = askAge || age == nil
        }
        .timelineScreenBackground()
        .accessibilityElement(children: .contain)
    }

    // MARK: - Page 1: Welcome

    private var welcomePage: some View {
        scrollingPage {
            stepLabel(1)
            Spacer()

            Image(systemName: "figure.walk")
                .font(ShuttlXFont.onboardingIcon)
                .foregroundStyle(ShuttlXColor.walking)
                .symbolEffect(.bounce, value: !UIAccessibility.isReduceMotionEnabled && currentPage == 0)
                .accessibilityHidden(true)

            Text("Welcome to ShuttlX")
                .font(ShuttlXFont.metricLarge)
                .accessibilityAddTraits(.isHeader)

            Text("Move at your own pace,\nguided by your heart rate")
                .font(ShuttlXFont.sectionHeader)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Spacer()

            Button {
                withAnimation(.ifAllowed(.default)) { currentPage = 1 }
            } label: {
                Text("Get Started")
            }
            .buttonStyle(ShuttlXPrimaryCTAStyle())
            .accessibilityHint("Proceed to health integration setup")

            Spacer().frame(height: 40)
        }
    }

    /// Welcome and Health pages: a ScrollView so large text scrolls instead of clipping; the content still fills
    /// the screen (Spacers) when it fits.
    private func scrollingPage<C: View>(@ViewBuilder _ content: @escaping () -> C) -> some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 24, content: content)
                    .padding()
                    .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
        }
    }

    private func stepLabel(_ n: Int) -> some View {
        Text("Step \(n) of 4")
            .font(ShuttlXFont.cardSubtitle).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Page 2: HealthKit

    private var healthPage: some View {
        scrollingPage {
            stepLabel(2)
            Spacer()

            Image(systemName: "heart.fill")
                .font(ShuttlXFont.onboardingIcon)
                .foregroundStyle(ShuttlXColor.heartRate)
                .symbolEffect(.bounce, value: !UIAccessibility.isReduceMotionEnabled && currentPage == 1)
                .accessibilityHidden(true)

            Text("Health Integration")
                .font(ShuttlXFont.metricLarge)
                .accessibilityAddTraits(.isHeader)

            Text("Track heart rate, calories,\nand workout data")
                .font(ShuttlXFont.sectionHeader)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            HStack(spacing: 24) {
                OnboardingMetric(icon: "heart.circle", label: "Heart Rate", color: ShuttlXColor.heartRate)
                OnboardingMetric(icon: "flame.circle", label: "Calories", color: ShuttlXColor.calories)
                OnboardingMetric(icon: "location.circle", label: "Route", color: ShuttlXColor.running)
            }

            Spacer()

            Button {
                Task {
                    await dataManager.requestHealthKitPermissions()
                    withAnimation(.ifAllowed(.default)) { currentPage = 2 }
                }
            } label: {
                Text("Grant Health Access")
            }
            .buttonStyle(ShuttlXPrimaryCTAStyle())
            .accessibilityHint("Requests HealthKit permissions")

            Button {
                withAnimation(.ifAllowed(.default)) { currentPage = 2 }
            } label: {
                Text("Skip for Now")
                    .font(ShuttlXFont.cardSubtitle)
                    .foregroundStyle(ShuttlXColor.textSecondary)
                    .frame(minHeight: 44)
            }
            .accessibilityHint("Skip health access. Enable later in Settings.")

            Spacer().frame(height: 40)
        }
    }

    // MARK: - Step 3 of 4: Beta-blocker

    private var medicationPage: some View {
        // One List holds the header, rows and note so large Dynamic Type scrolls everything;
        // only the Continue button is pinned.
        List {
            introRows {
                HStack {
                    Text("Step 3 of 4").font(ShuttlXFont.cardSubtitle).foregroundStyle(.secondary)
                    Spacer()
                    Button("Skip") { withAnimation(.ifAllowed(.default)) { currentPage = 3 } }
                        .font(ShuttlXFont.cardSubtitle)
                        .frame(minHeight: 44)
                        .accessibilityHint("Skip. You can answer later in Settings.")
                }
                Text("Do you take a beta-blocker?")
                    .font(ShuttlXFont.metricMedium)
                    .accessibilityAddTraits(.isHeader)
                Text("Medicines like metoprolol or bisoprolol keep your heart rate lower. We then set your limit differently.")
                    .font(ShuttlXFont.cardSubtitle)
                    .foregroundStyle(.secondary)
            }

            // "Not sure" is stored as Yes (safe side).
            ForEach(BetaChoice.allCases, id: \.self) { choice in
                Button {
                    betaChoice = choice
                } label: {
                    HStack {
                        Text(choice.title)
                            .fontWeight(betaChoice == choice ? .semibold : .regular)
                            .foregroundStyle(ShuttlXColor.textPrimary)
                        Spacer()
                        if betaChoice == choice {
                            Image(systemName: "checkmark").fontWeight(.bold).foregroundStyle(.tint)
                                .accessibilityHidden(true)
                        }
                    }
                }
                .accessibilityLabel(choice.title)
                .accessibilityAddTraits(betaChoice == choice ? .isSelected : [])
            }

            Section {
                LabeledContent("Medicine") {
                    TextField("Metoprolol", text: $medicineText).multilineTextAlignment(.trailing)
                }
                LabeledContent("Daily dose") {
                    TextField("50 mg", text: $doseText).multilineTextAlignment(.trailing)
                }
            } header: {
                Text("Optional · stays on this phone")
            }

            introRows {
                Text("Not medical advice. Your doctor knows your safe limit best.")
                    .font(ShuttlXFont.cardCaption)
                    .foregroundStyle(.secondary)
            }
        }
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button {
                saveMedication()
                withAnimation(.ifAllowed(.default)) { currentPage = 3 }
            } label: {
                Text("Continue")
            }
            .buttonStyle(ShuttlXPrimaryCTAStyle(maxWidth: .infinity))
            .padding(.horizontal, 16)
            .padding(.bottom, 40)
            .padding(.top, 8)
            .frame(maxWidth: .infinity)
            .background(Color(.systemGroupedBackground))
        }
        .padding(.top, 8)
    }

    /// Plain text rows inside an onboarding List (no row chrome).
    private func introRows<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12, content: content)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
    }

    private func saveMedication() {
        switch betaChoice {
        case .no: heart.onBetaBlocker = false
        case .yes, .notSure: heart.onBetaBlocker = true
        case .none: break
        }
        heart.medicineName = medicineText.isEmpty ? nil : medicineText
        heart.dailyDose = doseText.isEmpty ? nil : doseText
        heart.saveForEditing()
    }

    // MARK: - Step 4 of 4: Heart limit

    /// What the chosen option would give right now; nil means Done stays disabled.
    private var chosenLimit: Int? {
        switch limitChoice {
        case .doctor: return doctorLimit
        case .estimate: return heart.estimatedUpperLimit(age: age)
        case .effortOnly: return nil
        }
    }

    private var canFinish: Bool { limitChoice == .effortOnly || chosenLimit != nil }

    private var limitPage: some View {
        let estimate = heart.estimatedUpperLimit(age: age)
        return List {
                introRows {
                    Text("Step 4 of 4")
                        .font(ShuttlXFont.cardSubtitle).foregroundStyle(.secondary)
                    Text("Your heart limit")
                        .font(ShuttlXFont.metricMedium)
                        .accessibilityAddTraits(.isHeader)
                    Text("The watch warns you when you reach it.")
                        .font(ShuttlXFont.cardSubtitle)
                        .foregroundStyle(.secondary)
                }
                if askAge {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Your age").fontWeight(.semibold)
                            Spacer()
                            CommitIntField(placeholder: "Age", value: age, range: HeartLimits.ageRange, unit: "years", hint: $ageHint) { v in
                                DeviceManager.shared.userAge = v
                                age = v
                            }
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                            Text("years").foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("Your age in years")
                        FieldHint(text: ageHint)
                    }
                    .padding(.vertical, 4)
                }
                limitRow(.doctor, title: "My doctor gave me a limit") {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            CommitIntField(placeholder: "125", value: doctorLimit, range: HeartLimits.upperRange, unit: "bpm", hint: $limitHint,
                                           onFocus: { limitChoice = .doctor }) { v in
                                doctorLimit = v
                            }
                            .font(ShuttlXFont.metricLarge.monospacedDigit())
                            .fixedSize()
                            .accessibilityLabel("Heart rate limit in beats per minute")
                            Text("bpm").font(ShuttlXFont.cardSubtitle).foregroundStyle(.secondary)
                        }
                        FieldHint(text: limitHint)
                    }
                }
                limitRow(.estimate, title: "Estimate it for me") {
                    VStack(alignment: .leading, spacing: 4) {
                        if let estimate, let age {
                            Text("\(estimate) bpm: 85% of the predicted maximum for age \(age)\(heart.onBetaBlocker == true ? ", lowered for a beta-blocker" : ""). An estimate, not a prescription.")
                                .font(ShuttlXFont.cardSubtitle).foregroundStyle(.secondary)
                            if heart.onBetaBlocker == nil {
                                Text("You skipped the beta-blocker question, so this assumes you do not take one. Go back to answer it.")
                                    .font(ShuttlXFont.cardCaption).foregroundStyle(ShuttlXColor.ctaWarning)
                            }
                        } else {
                            Text("Enter your age above to get an estimate.")
                                .font(ShuttlXFont.cardSubtitle).foregroundStyle(.secondary)
                        }
                    }
                }
                limitRow(.effortOnly, title: "Use effort only") {
                    Text("0–10 scale, no heart-rate limit.")
                        .font(ShuttlXFont.cardSubtitle).foregroundStyle(.secondary)
                }
                introRows {
                    ZoneWordsPreview(limit: limitChoice == .effortOnly ? nil : chosenLimit)
                }
                introRows {
                    Text("Effort 0–10 is always on with a beta-blocker. Heart rate and effort are used together.")
                        .font(ShuttlXFont.cardCaption)
                        .foregroundStyle(.secondary)
                }
        }
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 8) {
                Toggle("Keep it simple? You can change this in Settings.", isOn: $simpleMode)   // Simple mode (single row)
                    .font(ShuttlXFont.cardSubtitle)
                    .padding(.horizontal, 4)
                Button {
                    finish(startWalk: watchReady)
                } label: {
                    Text(watchReady ? "Start your first walk" : "Done")
                }
                .buttonStyle(ShuttlXPrimaryCTAStyle(maxWidth: .infinity))
                .disabled(!canFinish || finishing)
                .opacity(canFinish ? 1 : 0.4)
                .accessibilityHint(canFinish ? (watchReady ? "Finishes setup, then asks to start a free walk on your Apple Watch" : "Completes onboarding and opens the app")
                                             : "Enter a limit, or choose estimate or effort only, to continue")
                if watchReady {
                    Label("Apple Watch connected", systemImage: "checkmark.circle.fill")
                        .font(ShuttlXFont.cardCaption).foregroundStyle(ShuttlXColor.textSecondary)
                    Button("I'll do it later") { finish(startWalk: false) }
                        .font(ShuttlXFont.cardSubtitle)
                        .frame(minHeight: 44)
                        .disabled(!canFinish || finishing)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 40)
            .padding(.top, 8)
            .frame(maxWidth: .infinity)
            .background(Color(.systemGroupedBackground))
        }
        .padding(.top, 8)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
            }
        }
    }

    /// Done: the chosen option always yields a limit (or effort only); then the notification permission
    /// is asked once, here, so alerts can reach the phone later.
    private func finish(startWalk: Bool = false) {
        guard canFinish else { return }
        finishing = true
        heart.effortOnly = limitChoice == .effortOnly
        heart.upperLimit = limitChoice == .doctor ? doctorLimit : nil
        heart.saveForEditing()
        PhoneSyncCoordinator.shared.sendHeartSafetyToWatch(heart, age: age)
        Task {
            await PhoneSyncCoordinator.requestNotificationAuthorization()
            isFirstLaunch = false
            if startWalk {
                // Same path as the widget link: the app asks "Start ...?" before it touches the watch.
                try? await Task.sleep(for: .milliseconds(800))
                if let url = URL(string: "shuttlx://start-freerun") { await UIApplication.shared.open(url) }
            }
        }
    }

    /// The watch can start a walk only when it is paired with ShuttlX installed.
    private var watchReady: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.environment["SHUTTLX_ONBOARDING_WATCH"] == "1" { return true }
        #endif
        return WCSession.isSupported() && WCSession.default.isPaired && WCSession.default.isWatchAppInstalled
    }

    private func limitRow<Detail: View>(_ choice: LimitChoice, title: String,
                                        @ViewBuilder detail: () -> Detail) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).fontWeight(.semibold)
                Spacer()
                if limitChoice == choice {
                    Image(systemName: "checkmark").fontWeight(.bold).foregroundStyle(.tint)
                        .accessibilityHidden(true)
                }
            }
            detail()
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture { limitChoice = choice }
        .accessibilityElement(children: choice == .doctor ? .contain : .combine)
        .accessibilityLabel(title)
        .accessibilityAddTraits(limitChoice == choice ? .isSelected : [])
    }
}

private enum BetaChoice: CaseIterable {
    case no, yes, notSure
    var title: String { self == .no ? "No" : self == .yes ? "Yes" : "Not sure" }
}

private enum LimitChoice { case doctor, estimate, effortOnly }

// MARK: - Sub-components

private struct OnboardingMetric: View {
    let icon: String
    let label: String
    let color: Color

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(color)
            Text(label)
                .font(ShuttlXFont.cardCaption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label) tracking")
    }
}

#Preview {
    OnboardingView(isFirstLaunch: .constant(true))
        .environmentObject(DataManager())
}
