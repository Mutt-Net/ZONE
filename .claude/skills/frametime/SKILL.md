---
name: frametime
description: Compare CapFrameX frametime captures (baseline vs test, JSON or CSV) and report avg / 1% low / 0.1% low deltas per the ZONE measurement protocol. Use after a cull-step test run to judge whether a cut helped or hurt.
---

Compare CapFrameX captures per `ZONE_architecture.md` §10.4 — frametime lows and variance are the metric, not average FPS. The protocol is 3 runs per measurement point (see `TEST_SCENARIO.md`), so a comparison is normally 3 baseline files vs 3 test files — compare the bands, not single runs.

$ARGUMENTS: capture paths, baseline first, test second. If missing, look for the newest captures under `~\Documents\CapFrameX\Captures\` and confirm the run-to-measurement-point grouping with the user before proceeding.

## Method

1. Parse each capture. This machine's CapFrameX uses the default **JSON** capture mode: frametimes are at `Runs[].CaptureData.MsBetweenPresents` (an array of ms values; a working parser exists at `%TEMP%\cx_band.ps1` — recreate from this pattern if gone). If given CSVs instead (PresentMon schema), the frametime column is `MsBetweenPresents` — skip metadata lines above the column-header row.
2. **Trim the first 10 seconds** of every capture before computing anything (TEST_SCENARIO.md trim rule — hotkey timing jitters against the load settling). Then compute per capture with a one-shot PowerShell or Python script (files can be tens of thousands of rows — don't read them into the conversation):
   - frame count and capture duration
   - avg FPS = 1000 / mean(ms)
   - **1% low** = 1000 / P99(ms); **0.1% low** = 1000 / P99.9(ms)
   - frametime stddev
3. Report a table: metric | baseline | test | delta (absolute and %). The verdict weighs the 1% / 0.1% lows and stddev. Explicitly call out the case where avg FPS improved but lows regressed — that is a stability loss dressed as a win.
4. Sanity-flag mismatched captures (wildly different duration or frame count): §10.4 requires the same save, same path, same scenario — incomparable runs are noise, say so rather than reporting deltas as fact.

Read-only: never modify or move the capture files.
