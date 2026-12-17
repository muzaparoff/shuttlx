---
globs:
  - "**/Views/**"
  - "**/Components/**"
  - "**/Theme/**"
---

# Design System Rules

All new UI code must follow these conventions. Existing code should be migrated when touched.

## Signature Shape DNA

Each theme owns ONE signature shape, reused across surfaces so the whole app feels themed without redesigning every screen per theme:

| Theme | Signature shape |
|---|---|
| Clean | soft glass ring |

**Shared ring** (`Shared/GlassRing.swift`, Wave 4 D1): one static `Canvas` view with three uses: a progress arc (widgets W1/W3, iOS Today), coloured arcs (run/walk/cycle parts, for the watch summary), a track only. iOS Today shows the week as `WeekRing` (`TodayTimeline.swift`): "N of 150 min" from `WeekMinutes.total` (Shared, Monday-first week like the strip, imported sessions count, `duration` is active time). Never red, never "behind"; past the goal the ring is full and the number keeps counting. One a11y element ("This week", "92 of 150 minutes"); from `.xxLarge` the words sit below the ring. `TodayEmptyState` uses the same ring at 0. Also shown in Simple mode (owner decision, Nov 2026): between the Start card and the three tiles, same component and a11y. Widgets keep their workout-count goal.

Reuse as: chart frame, progress indicator, summary medal, empty/loading state. `GlassRing` (`Shared/GlassRing.swift`, static) is used by: iOS widgets, iOS Today week ring, watch summary (parts arcs around the time), watch Home (week ring around Start). One parametric `Canvas` per theme — never N illustrations per state.

### Themed vs Neutral Surfaces

- **Themed** (must carry full identity, dispatch on `themeManager.current.id`): dashboard hero, analytics data-viz, workout summary/celebration, empty states, watch home, timer
- **Neutral** (theme colors only — keep legible): forms, settings rows, sign-in, paywall, plan/template editors, maps (accent polyline only), modal sheets
- **Anti-goals**: no idle animations (watch battery), no per-theme icon sets (SF Symbols + tint), Clean stays the calm cardiac-patient accessibility baseline, chrome never competes with data
- Raw semantic fonts (`.font(.body)`, `.font(.headline)`) are violations on themed surfaces — they block per-theme typography; use `ShuttlXFont.*`

## Theme System

- 1 theme: **Clean** (October 2026 deleted Mixtape; the July 2026 reduction deleted Synthwave, Arcade, Classic Radio, Neovim, FM Tuner and VU Meter). The system still supports adding themes — register in `AppTheme.all` and `ThemeID.valid`. Saved/synced ids outside `ThemeID.valid` fall back to `clean`
- `ThemeManager.shared` is the `@Observable` singleton — injected via `.environment(ThemeManager.shared)` at app root
- **Theme switching**: always call `ThemeManager.shared.selectTheme(id)` — never set `selectedThemeID` directly
- `current` is a stored `@Observable` property (not computed) — ensures SwiftUI re-renders on theme change
- Views can access theme via `@Environment(ThemeManager.self) var themeManager` then `themeManager.colors.*`, `themeManager.fonts.*`
- `ShuttlXColor.*` and `ShuttlXFont.*` enums **bridge** to `ThemeManager.shared` — existing code is automatically theme-aware
- Theme files: `ShuttlX/Theme/` (iOS) and `ShuttlX Watch App/Theme/` (watchOS) — mirrored
- Theme ID persisted in App Group UserDefaults, synced to Watch via WCSession

## Screen Backgrounds

- Use `.themedScreenBackground()` on every major screen's outermost container (NavigationStack, ScrollView, List, TabView)
- Switches automatically per active theme: mesh gradient (Clean)
- Background modifier: `.cleanMeshBackground()` (called directly by `.themedScreenBackground()` while there is a single theme)
- `MeshGradient` is iOS-only — watchOS Clean theme uses `LinearGradient` fallback
- All background overlays use `.allowsHitTesting(false)` and `.ignoresSafeArea()`

## Cards & Containers

- Flat screens (Today, History, Trends and its detail screens, Session detail, `MetricCard`) use `.timelineCard()` + `.timelineScreenBackground()` (`Theme/TimelineStyle.swift`); `.themedCard()` remains for the glass look elsewhere
- Use `.themedCard()` for all card containers — adapts per theme via `ThemeEffects.CardStyle`: `.glass` (Clean)
- `.glassBackground(cornerRadius:)` still available as a fallback for Clean-only contexts
- Never use `Divider()` between list items — use vertical spacing (`LazyVStack(spacing: 12)`)
- Standard card padding: `.padding(16)`

## Colors

- Always use `ShuttlXColor.*` constants or `theme.colors.*` — never hardcoded `Color.green`, `Color.red`, etc.
- `ShuttlXColor.*` bridges to the active theme automatically
- Activity colors: `.running`, `.walking`, `.heartRate`, `.steps`, `.calories`, `.stationary`
- Sport colors: `.cycling`, `.swimming`, `.hiking`, `.elliptical`, `.crossTraining`
- CTA colors: `.ctaPrimary`, `.ctaDestructive`, `.ctaWarning`
- Text colors: `.textPrimary`, `.textSecondary`
- Surface colors: `.background`, `.surface`, `.surfaceBorder`
- Metric colours (one colour per metric, everywhere; watch and iPhone V1.1, 2026-12-17; tokens in `ThemeColors` on both targets, bridged as `ShuttlXColor.metric*`): `metricTime` #FFD60A (total time, countdown, summary time), `metricDistance` #64D2FF (distance, rest step, HR drop in the rest rings), `metricPace` #30D158 (pace, run / work step; buttons keep `ctaPrimary` / `ctaDestructive`), `metricSpeed` #0A84FF (cycling speed), `metricHeartRate` #FF453A (BPM), `metricCalories` #FF6AB0 (calories). Warning stays `ctaWarning` (amber, system orange on the watch; paused, walk tag, instructions). Zone colours are unchanged (EASY pale green, STEADY green, HARD orange).
- iPhone text variants (`Theme/TimelineStyle.swift`, for text on light backgrounds; fills keep the metric token): `timeText` #7A5E00 / dark #FFD60A, `distanceText` #006A8E / #64D2FF, `paceText` = `accentText` / #30D158, `speedText` #0060C7 / #0A84FF, `heartText` #C4251B / #FF453A, `caloriesText` #B3237A / #FF6AB0. `warningText` dark is #FF9F0A. Light values are at least 4.8:1 on #F2F2F7.
- Units take their number's colour at 70 % opacity (`KM`, `/KM`, `BPM`, `KCAL`, `KM/H`), not grey.
- `stepRest` is cyan #64D2FF on both targets (`CleanTheme`). The watch / iOS divergence is closed.

## Accessibility colour and motion (Oct 2026)

- Green TEXT and thin icons on light backgrounds use `ShuttlXColor.accentText` (about 5.3:1 on white, darker with Increase Contrast, system green in dark mode). System green (`ctaPrimary`, `running`) stays for fills, dots and bars, where it carries `iconOnCTA` text.
- Text tokens (`Theme/TimelineStyle.swift`): `accentText` (green), `walkingText` (orange), `warningText` (amber, was `Color.yellow` / `ctaWarning` as text), `heartText` (BPM, one colour; replaces the graded `hrText(bpm)`, which has no callers), `activityText(_)`, plus the metric text tokens above. Zone/step/activity fills never carry text. Live card and iPhone timer use them.
- Run vs walk is never told by colour alone: ribbons of 14 pt or more always carry the activity glyph (smaller ones when Differentiate Without Colour is on), the week strip dots carry it, the live card tag is glyph + word, legends use the activity symbol, calendar day labels name the activities.
- Animations go through `Animation.ifAllowed(_:)` / `withAnimation(.ifAllowed(...))` (nil while Reduce Motion is on). `microLabel` is `.caption2` (scales with Dynamic Type), not a fixed 9 pt. At accessibility sizes the History calendar shows the day list instead of the 7-column grid.
- Ribbons 14 pt or taller always carry the run/walk/cycle glyph (not only with Differentiate Without Colour); `SessionPartRow` pairs the glyph with the word. Today's date in the History calendar uses `accentText`.
- Session detail HR chart: y axis, dashed `ctaWarning` limit line, part above it shaded, verdict "Under your limit N% of the time" (`Shared/LimitVerdict.swift`, rounds down; shown only when a limit is in force).
- Trends hero is active minutes + "vs last period" (same elapsed span of the previous period); distance is a second line. Athlete metrics (Recovery "Fatigued", Fitness/Fatigue/Form, VO2max) live behind the default-off `showAthleteMetrics` toggle and never show in Simple mode.
- Onboarding: no pager (pages change by buttons only), "Step N of 4" on every page, the estimate is the default limit choice, last button is "Start your first walk" (opens `shuttlx://start-freerun`, which still asks for confirmation) only when a paired watch has the app.
- Touch targets are at least 44 pt (Today banner, live card pills, Live Activity buttons).

## Simple mode (Oct 2026)

- `SimpleMode` (`ShuttlX/Models/SimpleMode.swift`): App Group Bool `simpleMode`, default OFF. Views read it with `@AppStorage(SimpleMode.key, store: SimpleMode.store)`. It hides, never deletes; heart-safety items (limit banner, alerts, live card) are never hidden. Watch unchanged.
- Today: Start card + `WeekRing` + three `SimpleTile`s (time, distance, heart; label left / number right, stacks at large text); other cards, week strip, Fix a part banner and the Programs row are hidden (Programs via "Other workouts"). History hides Map. Settings hides Sync Debug. Toggle: Settings first row, last onboarding page.

## Session detail, zone words, empty state (Nov 2026)

- Session detail story (Wave 5 R2, `Shared/WorkoutStory.swift`): one line under the title, "32 min, mostly walking (24 min), 9.80 km." from stored duration, effective segments and distance in the user's unit; "mostly X" at >= 60 % of the parts' time ("all X" at 100 %), else the top two ("walking 18 min and running 14 min"); rest is never listed; no segments, no activity part; distance left out for gym recovery, elliptical, cross-training and when 0. It shows at once; "Under your limit N% of the time." is appended when the Health readings have loaded and a limit is in force (same number as the chart card). Describe only, no adjectives.
- Time in zone (Wave 5 R3, `Shared/ZoneTime.swift`): one stacked bar + words ("Easy 18 min · Steady 11 min · Hard 3 min") under the HR chart, from the raw Health readings (`HeartRateSeries.samples`, memory only). Split 70 % / 90 % of TODAY's limit, caption "with your current limit"; hidden without a limit or readings. A reading counts until the next one (or the session end); a gap over 60 s counts in no zone. Pause spans are not stored in a session, so paused time that has readings still counts (open). Colours: Easy pale green, Steady green, Hard orange, never red; one VoiceOver element reads the three times. DEBUG: `SHUTTLX_SCROLL_ZONES=1`, demo readings with `SHUTTLX_DEMO_HR=1`.
- Session detail groups the metrics as rows (label left, number right) under Heart / Movement / How it felt. Effort is a white `GlassRing` around the number with the Borg CR10 word, tappable to change (`DataManager.applyEffort`); hidden without an effort; never to Health or telemetry.
- `ZoneWordsPreview` (HelpView.swift) is a drawn watch screen teaching EASY / STEADY / HARD (70 % / 90 % of the limit) on onboarding step 4 and in Help > Heart limits. No limit: words only, no bpm numbers.
- Simple mode sets a Dynamic Type floor (`.xLarge`) in `ContentView`; larger system sizes still win.
- Today empty state: ring at 0, "Your first walk", one Start button (the same start-on-watch confirmation).
- Copy rules: `.claude/rules/wording.md`.

## Typography

- Always use `ShuttlXFont.*` constants or `theme.fonts.*` — never raw `.font(.system(size:))`
- `ShuttlXFont.*` bridges to the active theme automatically
- Key fonts: `.metricLarge`, `.metricMedium`, `.metricSmall`, `.timerDisplay`, `.sectionHeader`, `.cardTitle`, `.cardSubtitle`, `.cardCaption`

## Numerics

- All numeric displays must use `.monospacedDigit()` for stable layout
- Watch numerals: system font, rounded design (`.fontDesign(.rounded)`), `.monospacedDigit()`; hero numbers `.heavy`, other numbers `.bold`, small labels `.bold` small caps (V1.1)
- iPhone numerals: rounded design plus `.monospacedDigit()`; `.fontDesign(.rounded)` is set once at the `ContentView` root. No `design: .monospaced` on the timer, Today or Live Activity.

## Status capsules (watch and iPhone V1.1, 2026-12-17)

- `StatusCapsule(text:color:size:)` (`ShuttlX Watch App/Components/WatchScreenParts.swift`) is the watch status read-out: colour at 18 % fill, 1.5 pt stroke, coloured heavy text. Used for the zone word and the interval step ("WORK 3/8", "REST 4/8").
- `StatusCapsule(title:color:textColor:font:)` and `StatusCapsule(zoneWord:title:font:)` (`ShuttlX/Components/StatusCapsule.swift`) are the iPhone version. The zone-word init maps EASY / STEADY / HARD (never red). `textColor` is the darker light-mode text colour. Used for zone words, the interval step, gym state, the Live card and the session time-in-zone legend.
- Filled colour is for buttons and safety instructions only ("Ease off — HR high", the no-HR banner). Outlined = status, filled = action.

## Accessibility

- Every interactive element needs `.accessibilityLabel()`
- Use `.accessibilityElement(children: .combine)` for composite rows
- Add `.accessibilityHint()` for non-obvious actions

## Reusable Components

- `MetricCard` — standard metric display (icon, value, label, color, compact flag)
- `ActivityBadge` — activity type pill (activity, duration)
- `StreakBadge` — streak display
- `ElevationProfileView` — elevation chart from route data
- `ActivityRibbon` / `SessionPartRow` — per-part timeline ribbon and row (`ShuttlX/Components/DayRibbon.swift`), used on Today cards and SessionDetailView

## Layout Patterns

- Standard scrollable screen:
  ```swift
  NavigationStack {
      ScrollView {
          VStack(spacing: 16) { ... }
              .padding(.horizontal)
              .padding(.top, 8)
      }
      .navigationTitle(...)
  }
  ```
- Metric grid: `LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10)`

## Per-theme Timer Hero

No theme currently ships a custom hero: Clean is the minimal, calm accessibility baseline and both timers render the shared layout (iOS `standardTimerBody`, watch `IntervalPage`). If a theme adds one later, dispatch on `themeManager.current.id` (iOS in `iPhoneWorkoutTimerView`, watch in `WorkoutMainPage`), keep the hero in its own file under `Theme/Themes/`, reuse the same `controller` / `workoutManager` data, and mark overlays `.allowsHitTesting(false)`.

## iOS Timer Screen

- Rounded heavy countdown in the step colour with `.monospacedDigit()`, step capsule above, step dots below, HR in `heartText` with a zone capsule, no graded arc, no emoji/icons

## Watch Controls

- Circular buttons (green=pause, red=stop)
