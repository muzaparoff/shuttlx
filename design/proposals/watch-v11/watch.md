# Watch V1.1 (V1 Rings + 12 audit fixes) — implementation spec

Owner approved on 2026-12-17: build V1.1 with all 12 fixes, outlined status capsules, white numbers on Always-On, no zone capsule on Controls, summary title bar (clock-overlap fix option 1).

Review pages: V1 all screens https://claude.ai/artifact/ArGHHGPmwRuzJ4dCNPQaAY · V1.1 audit https://claude.ai/artifact/F9cWbHTgvaefrUfnuFL6az

## Scope

This step is the restyle plus the 12 fixes. It changes how existing data is drawn: no model, sync, persistence, haptic or wording change (one subtitle shortened, below).

Not in this step (the "NEW" items of the V1 page, each its own later commit after the owner picks them): Home "LIMIT 170 · today" line, Mixed "Last: 2 days ago", More "THIS PART" clock and average pace, heart-limit "above limit 0:42", summary story line, summary "Under your limit N %" + peak.

Included although they were drawn as NEW, because fixes I7 and I8 are built on them and they only redraw data the page already has: interval step dots (replace the step bar) and gym rest rings (replace the 1:00 / 2:00 chips).

## Tokens (one colour per metric, everywhere)

| Token | Hex | Used for |
|---|---|---|
| time | #FFD60A | total time, countdown on More, summary time |
| distance | #64D2FF | distance; rest step; HR drop in the rest rings |
| pace | #30D158 | pace, run / work step, Start / Pause / Save buttons |
| speed | #0A84FF | cycling speed |
| heartRate | #FF453A | BPM |
| calories | #FF6AB0 | calories |
| warning (existing amber) | #FF9F0A | paused, walk tag, instructions ("Ease off", no-HR banner) |

Add the new metric tokens to the watch `ThemeColors` / `CleanTheme` and mirror the same names in the iOS theme files (theme files are mirrored; iOS does not have to use them yet). Zone colours stay as they are (EASY pale green, STEADY green, HARD orange).

Font: `.fontDesign(.rounded)` on the workout root and the other watch screens. Keep the one-numeral-font rule (D2): system font + `.monospacedDigit()`, now rounded. Solvers keep 0.62 em per glyph as the upper bound; re-check nothing clips.

## The 12 fixes

- **I1 Status tag on the clock line.** RUN / WALK tag (free run, heart-limit page), program name (interval), gym state (`● SET n` / `● REST m:ss` / `● READY`, amber `⏸︎ PAUSED`), page titles "Mixed" and "Summary" go to the left of the system time via `.toolbar { ToolbarItem(placement: .topBarLeading) { … } }`. The stacks then solve without the tag row. **Spike first** on the Run/Walk page in the simulator (40 mm + 46 mm): does the item render inside the workout page TabView, is it left of the clock, does it survive page swipes and Always-On. If it does not work, keep the tag row as today and do every other fix.
- **I2 Filled = button, outlined = status.** New `StatusCapsule(text:color:)` in `Components/WatchScreenParts.swift`: colour at ~18 % fill + 1.5 pt stroke + coloured text, rounded heavy. Used for the zone word (EASY / STEADY / HARD), the interval step ("RUN 4/8", "REST 5/8") and anywhere V1 drew a filled status capsule. Filled colour stays only for buttons and safety instructions ("Ease off — HR high" pill, no-HR banner).
- **I3 Units take their number's colour** at ~70 % opacity (`KM`, `/KM`, `BPM`, `KCAL`, `KM/H`) instead of grey.
- **I4 Weight hierarchy.** Hero number `.heavy`, other numbers `.bold`, labels `.bold` small caps (10 pt floor).
- **I5 Nothing clips on 40 mm.** Mixed list subtitles fit one line ("Heart Recovery" subtitle becomes "Sets + rest checks"; template rows keep "5× · 11m"); More page rows solved with `fittedMetricSize` for their labelled rows; gym rest rings in a fixed row.
- **I6 Safety pill full size** on the heart-limit page: full-width pill, `bannerSize` text at the label size (15 pt mockup px), about 2× text height tall. Outlined amber "Near your limit" (90 % to the limit), filled amber "Ease off — HR high" above. Bar stays pt(9). Bottom row unchanged: yellow timer left, `LIMIT N` right.
- **I7 Gym page keeps total time, stable layout.** Rows: [total time pt(16) yellow + zone StatusCapsule] → HR hero (red, solved, cap pt(50)) → two rest rings (`GlassRing`, pt(34), line pt(4)), always shown: empty grey track with "1:00" / "2:00" inside before a rest; during a rest they fill in distance cyan; a completed ring shows the HRR drop ("−24") inside and "BPM · 1 MIN" under it, neutral cyan, never green / red → spacer → set button (unchanged, ≥ 44 pt). Hidden while a banner shows, as the chips are today.
- **I8 Interval progress.** Program name on the clock line (I1). Step StatusCapsule "RUN 4/8" above the countdown, which gets the full width (cap pt(64)). Step dots replace the step bar: one dot per step, pt(6) tall, width min(14, fit), 4 pt gap; done grey, current in the step colour, left dim; a gap above "NEXT · WALK 3:00". When there are many steps (more than fit at 6 pt wide), fall back to the existing bar.
- **I9 Always-On.** Numbers white at ~78 % opacity; only the cue line (zone word / step) keeps its colour. Still static, no capsules.
- **I10 Controls.** Circles grow to `(width − 8) / 2` within the height left under the header (40 mm about 69 pt, was 58), glyph + word ("Pause" / "Resume", "End"). Header unchanged in content, V1 colours (time yellow, BPM red). No zone capsule.
- **I11 Summary title bar.** `.navigationTitle("Summary")` (or the equivalent leading title) replaces the "WORKOUT COMPLETE" caption, so the scrolled splits pass under a system bar instead of under the clock (fixes the bug seen in `40-summary-bottom`). Time yellow pt(32) cap, ring pt(54), km cyan + avg bpm red beside it. Done stays above the fold on 40 mm.
- **I12 Effort.** The 11-segment bar becomes a white `GlassRing` around the number, filled to the answer; the Borg word in white. Amber stays for instructions only. Keep the VoiceOver adjustable element as it is.

## Per screen (V1 restyle under the fixes)

- **Home**: week ring thicker (V1 weight, green), caption "THIS WEEK · N of 150 min". Start circle, Mixed row unchanged.
- **Mixed list**: a colour bar at the leading edge of each row (Heart Recovery red, templates by first work step colour or green).
- **Run/Walk Workout page**: centered even stack: time yellow (hero) / distance cyan / pace green (speed blue while cycling) / BPM red + zone StatusCapsule. Banner and toast slots as today.
- **More page**: centered, every row gets a small label (`LAST KM 3`, `CALORIES`, `BPM`), V1 colours. Content unchanged.
- **Interval More**: time / distance / pace / calories / BPM + zone capsule, V1 colours, centered.
- **Prompts** (end, discard, unusual HR, auto-paused, safety): rounded font, time yellow / distance cyan in the end card; buttons and wording unchanged.

## Rules that still bind

Sizes solved, never scaled (no `minimumScaleFactor`); 10 pt text floor; 44 pt targets; HR and the safety banner never leave the screen; no idle animations; Always-On static; `.notification` haptic for safety only; bottom inset `max(10, h × 0.055)`.

## Verification

Snapshot harness on SE 40 mm and Series 46 mm, every screen and state above: free run (STEADY, 1 h+ miles HARD, no-HR + toast, paused cycling), More, Controls, heart-limit (near, above), interval (work, rest, AOD), Interval More, gym (idle, work, rest), AOD, Mixed, Home, summary (top, bottom, gym, Health fail), effort, end / discard, unusual, auto-paused.
