# iPhone V1.1 — implementation spec

Owner approved on 2026-12-17 (the lead's recommended picks). Review page: https://claude.ai/artifact/3v423WiiVSY2sPpS12Bo95. Watch reference: `design/proposals/watch-v11/watch.md` (shipped in 109f235).

Decisions:

1. Numbers take their metric colour on the iPhone too, like the watch.
2. `pace` changes from purple to green everywhere.
3. Interval countdown: in the step colour (work green, rest cyan), same as the shipped watch (it kept the step colour), rounded heavy, no monospaced design.
4. Bugs: the lead's picks (below).
5. Built now, on top of the watch release.

## Tokens

The metric tokens already exist in `ShuttlX/Theme/ThemeColors.swift` / `ShuttlXTheme.swift` (`metricTime`, `metricDistance`, `metricPace`, `metricSpeed`, `metricHeartRate`, `metricCalories`, added with the watch). Add light/dark text variants next to `accentText` in `ShuttlX/Theme/TimelineStyle.swift`:

| Text token | Light | Dark |
|---|---|---|
| `timeText` | #7A5E00 | #FFD60A |
| `distanceText` | #006A8E | #64D2FF |
| `paceText` | existing `accentText` (#1F7A33 family) | #30D158 |
| `speedText` | #0060C7 | #0A84FF |
| `heartText` | #C4251B | #FF453A |
| `caloriesText` | #B3237A | #FF6AB0 |
| warning (existing `warningText`) | #8A5300 | #FF9F0A |

All light values measured ≥ 4.8:1 on #F2F2F7 and ≥ 5.4:1 on white. Fills (bars, rings, dots) use the metric token itself. Remap `pace` to green and `calories` to pink in `CleanTheme`; `stepRest` to cyan (the watch already did; this removes the mirror divergence). Graded `hrText(bpm)` is replaced by the single `heartText` where it colours the number.

## Components

- `StatusCapsule` for iOS (new file `ShuttlX/Components/StatusCapsule.swift`, needs a pbxproj entry): text + colour, ~18 % fill, 1.5 pt stroke, rounded heavy; a separate text colour for light mode contrast. Zone words (EASY pale green, STEADY green, HARD orange, never red), step labels, gym state (READY grey, SET n green, REST cyan, PAUSED amber).
- `MetricCard`: unit in the number colour at 70 %; drop `minimumScaleFactor(0.7)` only if the layout still fits at large Dynamic Type (else keep and note it).
- `.fontDesign(.rounded)` once at the `ContentView` root. Remove `design: .monospaced` from the iPhone timer, Today and Live Activity; use `.rounded` + `.monospacedDigit()`.

## Screens

- **Today** (`TodayTimeline.swift`): week ring caption "THIS WEEK" under the ring, ring a little thicker, never red; tiles: distance `distanceText`, active `timeText`, energy `caloriesText`, units in the number colour at 70 %. Simple mode tiles the same colours.
- **Live card** (`LiveWorkoutCard.swift`): time `timeText`, BPM `heartText`, distance / pace / kcal in their colours, zone word as `StatusCapsule`. Pause / End & Save unchanged (buttons). Tag keeps glyph + word.
- **History** list rows: distance `distanceText`, duration `timeText`. Ribbons, calendar, map unchanged.
- **Session detail** (`SessionDetailView.swift`): headline numbers coloured, "Limit N bpm" `warningText`, "Peak N" `heartText`; time-in-zone legend as capsules with times; metric rows coloured (bpm, pace, kcal; steps / cadence stay primary); effort = white `GlassRing` around the number + Borg word, tap-to-change and VoiceOver unchanged, never to Health / telemetry. Splits: pace format and colour (bug B6).
- **Trends**: hero time `timeText`, distance `distanceText`, "vs last period" neutral with an arrow; activity bars unchanged. Records: fastest km pace, longest run distance, longest time time, highest avg HR heart (`AnalyticsView.swift` ~518-548). HR zone detail: bug B3. Compare: bug B4. Elevation: bug B5.
- **iPhone timer** (`Views/Workout/iPhoneWorkoutTimerView.swift`): countdown rounded heavy in the step colour; step `StatusCapsule` ("WORK 3/8") above it; step dots under it (fall back to the bar when too many steps); HR `heartText` + zone capsule, graded arc removed (bug B7); DIST `distanceText`, PACE `paceText`, TIME `timeText`; steps secondary. Gym: "STATION n" becomes "SET n" (text and VoiceOver), outlined state capsule, rest length in cyan (not graded). Buttons unchanged. Free-run clock `timeText`.
- **Programs** (`ProgramsTabView.swift`): leading colour bar per row (Run/Walk green, Gym Recovery red, plans cyan, intervals yellow) like the watch Mixed list.
- **Onboarding step 4 / Help** (`OnboardingView.swift`, `HelpView.swift` `ZoneWordsPreview`): zone words as capsules; the drawn watch shows the V1.1 Run/Walk page (yellow time, cyan distance, red BPM + outlined STEADY).
- **Live Activity + Dynamic Island** (`ShuttlXLiveActivity/LockScreenView.swift`, `ShuttlXLiveActivity.swift`): one local hex table with the six values (the extension cannot import the theme), time yellow, BPM #FF453A, distance cyan, zone as an outlined capsule (HARD orange), rounded, units at 70 %. Behaviour unchanged.
- **Widgets** (`ShuttlXWidgets/Shared/WidgetTheme.swift`): the metric palette becomes the six V1.1 values. Weekly goal ring stays green.
- Settings, Heart & alerts, Help lists, editors: rounded font only.

## Bugs (owner picked the lead's options)

| # | Fix |
|---|---|
| B1 | Simple mode: smaller week ring so Time, Distance and Heart tiles show above the tab bar on first view (iPhone 16). |
| B2 | Future session under "EARLIER": reproduce with real (non-demo) data first. Only if the app itself lists a session that starts after now, leave it out of Earlier. If it is demo data, no app change; report. |
| B3 | Trends HR zone detail: replace "Zone N" and the pace zones with EASY / STEADY / HARD from `ZoneTime` / today's limit (capsules, never red); pace bands in shades of pace green. If no limit or no data: hide the card. |
| B4 | Compare: change percentages neutral (secondary text) with an arrow, never red / green. |
| B5 | Records: one "Elevation" heading (drop the chart's). |
| B6 | Splits: pace formatter (6'50"), pace colour. |
| B7 | Timer HR: one heart colour + zone capsule, no graded arc. |
| B8 | Onboarding buttons: black text on green (`iconOnCTA`), "Skip for Now" in secondary text. |
| B9 | Dark blocks in timer tiles / black shape in backgrounds: reproduce without the snapshot harness first. Fix only if it reproduces; else report as a harness artifact. |
| B10 | Map km label 20'33"/km on a 10'00"/km walk: check the demo data generator first; fix only an app bug. |
| B11 | VoiceOver: spoken pace labels ("6 minutes 19 seconds per kilometre") on Records; chart bins read as "week of 13 December". |
| B12 | DEBUG `SHUTTLX_ONBOARDING_STEP` off by one: fix the mapping to match its comment. |

Root-cause rule: B2, B9, B10 need reproduction evidence before any change.

## Wording

Describe, never diagnose. Run `grep -rniE "cardiac rehab|detects|abnormal|safe for your heart|recovered" ShuttlX fastlane/metadata` after.

## Verification

Screenshot pass with the DEBUG hooks (iPhone 16, iOS 27), dark and light: Today (normal, empty, Simple, live), History list, Session detail (top, zones, splits, effort), Trends (week, HR zones, more, records), timer (interval, gym, free run if reachable), Programs, onboarding 4, Help. Check contrast, clipping, Dynamic Type xxLarge on Today and Session detail.
