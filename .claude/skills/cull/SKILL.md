---
name: cull
description: Record a Phase 1 cull step — snapshot GAMMA's MO2 modlist into the repo, diff against the previous step and the baseline, and commit the audit record.
disable-model-invocation: true
---

Record a cull step per `ZONE_architecture.md` §10. $ARGUMENTS is the step label (e.g. "reshade stack off"); ask if empty.

## Steps

1. Read `C:\S.T.A.L.K.E.R Gamma\profiles\G.A.M.M.A.\modlist.txt`. **Never write to anything under the GAMMA install** — the user toggles mods in MO2; this skill only records the result.

2. Copy its contents to `modlist_gamma_current.txt` in the repo root (created on first run; overwritten every step — git history is the audit trail).

3. Diff and report:
   - vs the last committed version (`git diff -- modlist_gamma_current.txt`) — this step's change
   - vs `modlist_gamma_baseline.txt` — cumulative since baseline
   - Modlist semantics: `+name` = enabled, `-name` = disabled, entries ending `_separator` are MO2 separators (ignore). Report which mods flipped state, with counts (e.g. "12 newly disabled, 0 re-enabled; 89 disabled total vs baseline").

4. Sanity-check before committing — flag, don't block:
   - Entries *removed from the list entirely* (not just toggled) → violates §10.2 "disable, don't delete"; ask the user to confirm before committing.
   - Gameplay-system mods flipping (Warfare, companions, MagsRedux, Combine-all-items — §3.2) → remind: test on a **fresh save**, never the baseline save (§10.3 step 4).

5. Commit **only** `modlist_gamma_current.txt`: subject `cull: <label>`, body listing the flipped mods and counts.

6. Close by restating the loop (§10.5): run the fixed scenario, log a CapFrameX CSV, check the tail of `xray_<user>.log` on crash; if broken, re-enable and bisect *within* the category. `/frametime` compares the before/after captures.
