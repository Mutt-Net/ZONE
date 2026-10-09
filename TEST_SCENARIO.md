# Phase 1 Fixed Test Scenario

> **2026-10-09:** for engine work this manual CapFrameX protocol is superseded by the
> automated harness in `tools/harness` (see its README): `Invoke-FrametimeTest.ps1` keeps
> the same rules (fresh launch per run, warm-up, 3 runs, band vs band) using the engine's
> own per-frame recorder on the pinned real save `zone-harness-bunker`, and
> `Invoke-SameSessionAB.ps1` handles A/B questions smaller than session-to-session drift.
> `test-rostok-hardsave` below no longer loads on the current profile (`CXML_IdToIndex`
> "item not found, id tor"). The protocol stays the reference for the script-side cull series.

**Date pinned:** 2026-06-10
**Purpose:** The single fixed scenario for the entire cull & measure series, per `ZONE_architecture.md` §10.4 — same save, same path, every run, or the numbers are noise.

---

## The Save

**Steps 1–3 + clean remeasure** used `dembe - quicksave_1` (Pripyat, indoors, mid-emission; 2026-04-01). **Retired as of step 4** — it references `153- More Dynamic Tasks` sections cut in commit c89a7d9; loading it on the current profile is the §10.3 crash trap. Backup lives in `Documents\ZONE_save_backup\`; re-enable the step-4 mods to revisit it.

**Step 4 onward:**

| | |
|---|---|
| Save | `test-rostok-hardsave` (`.scop` + `.scoc`, 2026-06-10 15:04) |
| Location | `C:\S.T.A.L.K.E.R Anomaly\appdata\savedgames\` |
| Situation | Rostok, fresh game started on the step-4 profile (51 mods disabled) |

Created *after* the step-4 cuts, so nothing in it references removed systems. Protect and back it up like its predecessor (backup: `Documents\ZONE_save_backup\`).

**The run (pinned 2026-06-10):** load `test-rostok-hardsave` → F11 on control → walk the Bar, through to the Arena → F11. ~90 s. Reload the save fresh for every run; all other protocol rules (warm-up, 10s trim, 3 runs) unchanged.

**Reference band (2026-06-10, 54 mods disabled, default brightness, rebuilt shader cache):** avg 35.0–37.8 · 1% low 13.9–15.1 · 0.1% low 9.1–10.9 · σ 12.0–13.4 ms. Captures: `measurements/rostok_reference/`. All future work (Phase 2 script changes, engine work) measures against this band.

## The Engine

`AnomalyDX12AVX2.exe` launched through MO2 (executable entry #5), every run — §10.1 baseline is DX12 + AVX2 + MT. MO2 does not pin a selected executable; verify the dropdown before each session.

## The Run

1. Load `dembe - quicksave_1` — spawn indoors, emission in progress.
2. **Start CapFrameX capture** the moment player control is gained.
3. Head outside into the storm.
4. Engage and kill the two dogs.
5. **Stop capture** when the second dog dies. Test over.

## Why this spot

Deliberately callback-dense: an active emission drives the surge/weather pipeline and screen-effect callbacks (SURVEY_19), NPC/mutant combat exercises the GOAP scheme stack (SURVEY_17), and Pripyat is heavy level geometry. This is the per-frame handler pileup §10.4 wants visible.

## Measurement Protocol

- **3 runs per measurement point** (baseline, and after each cull step). Compare with `/frametime` — 1% / 0.1% lows and frametime stddev are the verdict; average FPS is not (§10.4).
- **Warm-up rule**: after every game boot, do one *unrecorded* pass of the run first (cold shader/asset caches contaminate the first run — observed 2026-06-10: first run after boot read 40 avg FPS with 165 ms stddev vs ~17.5 FPS / ~27 ms on the two runs after it). Start the capture at the same beat every run: the moment player control is gained.
- Captures are CapFrameX **JSON** files (default `CaptureFileMode: Json`) in `Documents\CapFrameX\Captures\` — `/frametime` reads them directly.
- **Trim rule**: discard the first 10 seconds of every capture before computing stats. Hotkey timing jitters relative to the load settling; a fixed trim makes runs comparable without depending on perfect F11 timing. Applies identically to baseline and post-cull captures.
- Valid captures for each measurement point are archived in `measurements/` — comparisons run against the repo copies, not the live Captures folder.
- **Brightness settings: defaults** (`r__gamma 1.0`, `r2_tonemap_middlegray 0.5`). A max-gamma compensation was used briefly during step 3 (2026-06-10) against severe darkness, but the darkness turned out to be a **stale shader cache** (see below), not lighting — settings were reset to defaults once the cache was cleared.
- **Shader-cache rule (learned 2026-06-10):** after any change to shader-bearing mods, delete `appdata\shaders_cache` before testing. The engine served June-3 compiled shaders for every step 1–3 run — old-stack shader code sampling textures the cull had removed — rendering the screen near-black and contaminating those measurements. Baseline is unaffected (its mod set matched the cache).
- **Reload rule:** every recorded run starts from a fresh load of `dembe - quicksave_1`. Back-to-back captures in one continuous session are not protocol runs — after the first pass the dogs are dead and scenario state has drifted (observed 2026-06-10: three captures 72 s apart, discarded).

---

## Baseline Results (2026-06-10)

Four runs captured; first discarded (cold boot after install, no warm-up — 28 avg FPS / 208 ms stddev even after trim, not the same experiment). The three valid runs, 10s-trimmed, archived in `measurements/baseline/`:

| Run | Avg FPS | 1% low | 0.1% low | Frametime σ |
|---|---|---|---|---|
| T167 | 17.9 | 4.6 | 4.2 | 22.6 ms |
| T1727 | 18.1 | 4.8 | 3.8 | 21.9 ms |
| T11312 | 16.8 | 13.0 | 3.8 | 16.6 ms |

**Baseline band: avg 16.8–18.1 FPS; 1% low median 4.8; worst frames ~250 ms in every run.** The 1% low spread (4.6–13) is hitch-count sensitivity on ~45 s captures — a couple of 200 ms hitches either fire or don't. Verdicts are therefore band-vs-band: a real improvement means all three post-cull runs clear the baseline band, not one median beating another.
- A-Life nondeterminism is reduced by the fixed save but not eliminated — if a run diverges wildly (dogs flee instead of engage, extra squad wanders in), discard and re-run rather than averaging in an incomparable capture.
- On any crash: the tail of `appdata\logs\xray_<user>.log` carries the script stack — attribute before re-running (§10.4).
