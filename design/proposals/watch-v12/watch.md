# Watch V1.2: the remaining NEW items from the V1 page

Owner request (2026-12-18): implement every NEW idea from the V1 watch page (https://claude.ai/artifact/ArGHHGPmwRuzJ4dCNPQaAY) that V1.1 left out. Step dots, gym rest rings and the effort ring already shipped in V1.1 (v1.19.0). The iPhone page's NEW items all shipped with iPhone V1.1.

The zone capsule on the Controls page was not in the first V1.2 step (V1.1 decision was "no capsule on Controls"); see the note below.

**V1.2 note (2026-12-18, owner approved): Controls zone capsule.** The EASY / STEADY / HARD word as an outlined `StatusCapsule` centred under Pause / End, same size and heart reference as the free-run Workout page (`resolvedHeartLimit`, 70 / 90 %). The "Ease off" or no-HR banner takes the slot and hides it; no limit and no age, or effort-only: nothing; not on Always-On. Circles unchanged (68 / 86 pt). 40 mm: capsule y142 to y161 of 197 (36 pt free below); 46 mm: y180 to y203 of 248 (45 pt free).

All V1.1 rules stay binding (`.claude/rules/watchos.md`, `design/proposals/watch-v11/watch.md`): sizes solved, never scaled; 10 pt text floor; 44 pt targets; HR and the safety banner never leave the screen; no idle animations, Always-On static; bottom inset `max(10, h*0.055)`; one numeral font (system, rounded, `.monospacedDigit()`); describe, never diagnose (`.claude/rules/wording.md`).

## Items

1. **Home: limit line.** Under the Run/Walk caption: `LIMIT 170 · today` (small label, grey text, the number in heart red), from `resolvedHeartLimit` logic (synced limit, else the estimate from the Health age). No limit and no age, or effort-only: the line is hidden. Must fit on 40 mm without pushing the Mixed row below the fold; if it does not fit, put it in the caption line instead and report.
2. **Mixed list: "Last" line.** Each template row (and Heart Recovery) gets a second line `5× · 11m · Last: 2 days ago` (or `Last: today`, `Last: yesterday`, `Last: 12 Dec`), from the watch's own sessions (sessions.json + unsynced queue), matched by template id (gym recovery by session mode). Never done: no "Last" part. Read off the main thread, like `thisWeekMinutes()`. VoiceOver reads the full words.
3. **More page: part clock + average pace (free run).** Add `THIS PART` row: `WALK 2:14` (the current segment's activity word in its colour + elapsed in the part, via `WorkoutClockReader`, so only that row re-renders each second) and an `AVG PACE` row (total distance / active time, in the synced unit, "—" until the same guards as pace pass). Re-solve the row caps so everything fits on 40 mm, including with the "Ease off" / no-HR banner. If five rows do not fit, drop calories to the bottom and report the solved sizes.
4. **Heart-limit page: "above limit 0:42".** Under the pill while HR is above the limit: `above limit 0:42`, amber, small, counting the current continuous time above the limit (memory only, resets when HR falls to or below the limit; paused time does not count). Hidden at 90 %…limit ("Near your limit"). Not on Always-On.
5. **Summary: story line.** Under the ring: one line from `WorkoutStory` (Shared, the same text the iPhone shows, "mostly walking (20 min)"); gym: "4 sets, rest checks on 3" from the recovery report. Text floor 10 pt, at most 2 lines, Done stays above the fold on 40 mm.
6. **Summary below the fold: "Under your limit 94 % of time" + "Peak 161 BPM".** `LimitVerdict` (Shared) over the session's HR samples, which the watch keeps in memory for the running workout only (active time only, same pause rule as the average; never written to disk, never synced, gone after the summary). Hidden when no limit was in force or no samples. Peak = the session's `maxHeartRate`. Wording exactly as LimitVerdict / the iPhone.

## Verification

Snapshot SE 40 mm + Series 46 mm (watchOS 27 sim), with new DEBUG seeds where needed: Home (limit, no limit), Mixed (with and without Last), More free run (normal, banner, miles), heart-limit (near, above with the counter), summary top (run, gym) and bottom. Both platforms build. Update `.claude/rules/watchos.md`.
