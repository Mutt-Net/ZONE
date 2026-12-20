# 07 — Measurements & Modlists Review

**Reviewer:** independent pass, read-only. **Date:** 2026-08-04.
**Scope:** `measurements/RESULTS.md` in full, the 16 CapFrameX JSON captures across six folders, and the four top-level modlist artifacts.

---

## 0. Headline

Two findings dominate this area, one strongly positive and one that should be escalated.

**Positive — the measurement chain is auditable and it audits clean.** I recomputed avg FPS, 1% low, 0.1% low and frametime σ directly from the raw capture JSONs, applying the documented 10-second head trim, and the numbers in `RESULTS.md` reproduce **to the decimal**. Example (`cull01_shader_stack`, run T1241): RESULTS.md:21 states `1810 frames / 44.9 s / 40.3 avg / 11.4 / 6.4 / 12.2 σ`; recomputation from `CapFrameX-AnomalyDX12AVX2.exe-2026-06-10T1241.json` gives `1809 / 44.9 / 40.3 / 11.4 / 6.4 / 12.2`. Same for the Rostok anchor (`36.8 / 15.1 / 9.4 / 13.4`, exact) and `remeasure_clean` (`39.7` vs the doc's `39.6`, a rounding-boundary difference). The single-frame delta is a trim-boundary inclusion, not an error. **The reported performance numbers are real, derived from the committed artifacts, and independently verifiable.** That is not the norm for modding-project performance claims.

**Escalate — the fork profile has quietly inverted direction.** `zone_profile_f0_modlist.txt` enables 72 real mods. `zone_profile_f6_modlist.txt` enables **427**. Between F0 and F6, **356 mods were re-enabled and exactly 1 was disabled.** See §3.

---

## 1. `measurements/RESULTS.md`

341 lines, structured as a reverse-chronological running log: Phase 1 cull steps 1–4 with per-step verdicts, a "clean remeasure" that retracts contaminated data, a pinned reference band, then Phase 2/3/4/5/6/7/8 closure records.

### What is strong

- **A retraction is published in-line, not quietly edited.** `RESULTS.md:81-96` states that "**All step 1–3 bands above were measured on a poisoned render pipeline**" (stale `appdata\shaders_cache` from June 3 serving binaries compiled for the pre-cull mod set), explains that this also invalidates the "severe darkness" finding recorded at `:30` as a lighting regression, and supersedes the affected bands with a clean remeasure — while explicitly leaving the original text standing. The same honesty appears at `:273-277`, where two superseded hardware diagnoses (Fan Control, then "the 3060 Ti is failing") are struck through rather than deleted, with the correct answer (a bad PCIe slot) on top. A log that records its own wrong turns is far more useful than one that reads as though every call was right.
- **Verdicts are stated against a decision rule, not vibes.** "Band vs band, no overlap" for the shader cut (`:27`); explicit *null-result* verdicts where the cut cost nothing but bought legibility (`:47`, `:75`); explicit "this is session noise, not signal" where the data mildly disagreed with the conclusion (`:75`).
- **Sample-size caveats are attached to the bands themselves,** not buried: `(n=2 — third run failed to capture)` at `:45`, `(n=2, short runs ~21 s usable)` at `:94`, and a standalone "Process caveat" at `:49` noting two consecutive missed captures and shrinking run durations.

### Findings

**M-1 (medium) — the log has become the project's system of record for far more than measurements.**
341 lines covering Phase 1 measurement bands, Phase 2–8 closure ledgers, engine bug diagnoses (`r4_R_render.cpp:721`), a GPU hardware-failure investigation, a PCIe slot fault, LuaJIT `printf` gotchas, keyboard scancode mappings on the dev machine, and a DX12 hang post-mortem. Everything in it is worth keeping; most of it is not a measurement. The file is doing the job of a project journal, and the actual measurement content — arguably the most reusable asset in the repo — is now diluted inside it. Suggest splitting the Phase-1 band data and protocol results from the phase-closure journal.

**M-2 (low) — per-step attribution for steps 1–3 is knowingly unsound but still tabulated as if not.**
`:96` is explicit that the clean remeasure "supersedes the step 1–3 bands" and that "the per-step attribution above stands directionally but its absolute numbers carry the stale-cache contamination". The step tables at `:19-25`, `:40-45` and `:67-73` carry no marker to that effect at the point of reading. A one-line `⚠ contaminated — see Clean remeasure` under each of the three tables would prevent a future reader lifting `61.6 avg FPS` out of context.

**M-3 (low) — the baseline band is not in this file.**
`:9` points to `TEST_SCENARIO.md § Baseline Results` for the full baseline table, giving only the band summary here. Every verdict in the document is stated relative to that baseline, so the anchor being one indirection away is a small readability cost.

---

## 2. The capture set

16 JSON files, CapFrameX 1.8.5.4, all captured 2026-06-10, ~100 KB each, plain-text tracked (not LFS — reasonable at this size).

| Folder | Captures | Raw duration range | Matches RESULTS.md table |
|---|---|---|---|
| `baseline/` | 3 | 48.2–56.1 s | table lives in `TEST_SCENARIO.md` |
| `cull01_shader_stack/` | 3 | 29.0–56.4 s | ✅ 3 rows |
| `cull02_asset_packs/` | 2 | 34.4–42.3 s | ✅ 2 rows, `n=2` disclosed |
| `cull03_config_addons/` | 3 | 35.0–39.9 s | ✅ 3 rows |
| `remeasure_clean/` | 2 | 31.3–32.3 s | ✅ 2 rows, `n=2` disclosed |
| `rostok_reference/` | 3 | 89.3–103.6 s | ✅ 3 rows |

Every folder's file count matches the number of runs tabulated in `RESULTS.md`. No orphan captures, no tabulated runs without a backing file. Schema is consistent across all 16: top-level `Hash` / `Info` / `Runs`, one run per file, `CaptureData` carrying `TimeInSeconds`, `MsBetweenPresents`, `MsInPresentAPI`, `MsBetweenDisplayChange`, `PresentMode`, `AllowsTearing`, `SyncInterval`, `Dropped`, `GpuActive`, `CpuActive`. `SensorData2` (GPU/CPU telemetry) is populated in all 16.

### Resolution — the direct answer

**Resolution is NOT recorded.** `Info.ResolutionInfo` is `null` in **all 16 captures**, without exception. Nor is it recorded anywhere else in the metadata: `Info.Comment` is also `null` in all 16, `Info.ApiInfo` is an empty string, and `Info.GpuCoreClock`/`GpuMemoryClock`/`GPUCount`/`DriverPackage` are null.

What *is* recorded, consistently and usefully: `Processor` (Ryzen 5 7600), `GPU` (RTX 3060 Ti), `GPUDriverVersion` (610.47), `SystemRam`, `Motherboard`, `OS` build, `ResizableBar`/`WinGameMode`/`HAGS` states, `PresentationMode` ("Fullscreen Optimized or Borderless"), and a precise UTC `CreationDate`.

**M-4 (medium) — no resolution, and no in-capture identification of which profile a capture belongs to.**
This is the most consequential gap in the measurement set. The entire Phase-1 argument is a chain of FPS comparisons across six profile states; resolution is the single largest confound in any FPS comparison, and it is not captured in the artifact. In practice the runs were almost certainly at a constant resolution — they are minutes apart on one machine and the doc never mentions a change — but that is inference, not evidence, and the artifacts cannot settle it. Combined with `Comment` being null, a capture file divorced from its folder carries **no** record of which cull step produced it. Provenance is folder-name-only and therefore lost on any file move.

Both are cheap to fix going forward: CapFrameX's `Comment` field accepts free text, so a convention of `Comment = "cull03_config_addons / 1920x1080 / 12 mods disabled"` at capture time would make each file self-describing. Worth adding to `TEST_SCENARIO.md`'s protocol before the fork's post-flip re-measure — `FORK_ASSEMBLY_RUNBOOK.md:137-139` commits to re-running the protocol against the Rostok anchor, and that comparison will be materially stronger if the new captures record what the old ones don't.

**M-5 (low) — the 10 s trim is applied at analysis time and left unrecorded in the artifact.**
Confirmed by recomputation: raw `cull01/T1241` is 1883 frames over 54.9 s; the reported row is 1810 over 44.9 s. The trim is documented as protocol in `RESULTS.md:3` and `TEST_SCENARIO.md`, and it is applied consistently — but there is no analysis script in the repo that performs it. The reduction from raw JSON to the published table is currently a manual step with no committed implementation, which means the reproduction I performed for this review is the only executable record of it. **Suggest committing the ~20-line analysis script** as `tools/capture_stats.py`; it would turn "the numbers reproduce" from a one-off audit finding into a standing gate.

**M-6 (informational) — `SensorData2` is captured but unused.**
Every capture carries GPU/CPU telemetry that `RESULTS.md` never cites. `RESULTS.md:340` reasons about GPU load ("Lights at 27 ms = 63 % of GPU frame") from a separate GPUPROF overlay rather than from this data. Not a defect — just a resource already on disk that could substantiate CPU-bound vs GPU-bound claims without new runs.

---

## 3. The modlists — the significant finding

| File | Lines | Separators | Enabled (real mods) | Disabled |
|---|---|---|---|---|
| `modlist_gamma_baseline.txt` | 740 | 29 | **556** | 155 |
| `modlist_gamma_current.txt` | 742 | 29 | **494** | 219 |
| `zone_profile_f0_modlist.txt` | 743 | 29 | **72** | 642 |
| `zone_profile_f6_modlist.txt` | 743 | 29 | **427** | 287 |

(Counts exclude MO2 `_separator` entries. `profile_check.py`'s independent read of f6 agrees exactly: `427 enabled mods`.)

The GAMMA baseline → current delta is 62 mods, consistent with `RESULTS.md:143`'s "54 of 746 MO2 entries disabled" plus the later Phase-8 weapon-model 10-cull — that reconciles.

### M-7 (HIGH) — F0 → F6 is a re-enablement of 356 mods, and no document says so

Diffing the two fork profiles by mod name:

- **Re-enabled in f6** (was `-` in f0, `+` in f6): **356**
- **Disabled in f6** (was `+` in f0, `-` in f6): **1** — `236- 1st Person Visible Body Ported from SWM`
- Mods present in one file but not the other: **0** (identical universe, pure toggle delta)

Sampling the re-enabled set shows it is not a narrow category: `G.A.M.M.A. New Main Menu`, `Serious Tasks QoL Pack`, `442- Expanded & Fixed Maps`, `437- Weighted NPC Random Loadouts`, `Anomaly 1.5.3 Shaders Fix`, `C Consciousness Grass and Trees Overhaul`, several `SaloEater's` QoL mods, `G.A.M.M.A. Deer Hunter as 338 Federal`, and a large weapon/animation block.

This matters because it runs opposite to the framing in every planning document:

- `ZONE_architecture.md:344` targets **~10–12** owned modules.
- `FORK_ASSEMBLY_RUNBOOK.md:61-65` defines the standalone as "base Anomaly **+ owned ZONE scripts/configs + curated kept assets + the engine fork**", with GAMMA's replaced scripts "simply absent".
- `FORK_KEEPOMIT.md:9-14` states the fork is "base Anomaly + an engine-stable SUBSTRATE + ZONE's owned modules/assets".
- `FORK_FLIP_PLAN.md:342-346` describes the profile as *growing a new OMIT batch each flip* — monotonically shrinking.

The artifact does the opposite. **f6 enables 427 of the 556 mods the GAMMA baseline enabled — 77%.** F0 was the lean 72-mod foundation the docs describe; F6 walked it back to near-GAMMA. The recent commit log corroborates that this was deliberate and incremental (`86feb5a fork-assembly F6: enable G.A.M.M.A. Starting Loadouts (restore GAMMA new-game gear table)`), i.e. each individual re-enable was a considered fix for a real gap — but the cumulative effect is a strategic reversal that no document acknowledges.

I want to be careful about what I am and am not claiming. I am **not** claiming this is wrong: re-enabling substrate the owned modules genuinely need is exactly what `FORK_KEEPOMIT.md`'s substrate principle allows, and 356 individually-justified re-enables can be entirely legitimate. What I am claiming is that **the gap between the documented target (~10–12) and the current artifact (427) is now large enough that it needs an explicit written position** — either "F6 is a temporary working profile en route to the omit target" or "the substrate turned out to be much larger than §7 assumed, and here is the revised target". Right now a reader of the docs and a reader of the profile would form very different pictures of where the fork stands.

### M-8 (medium) — `FORK_DEFERRED_POLISH.md` mischaracterises what f6 is

`FORK_DEFERRED_POLISH.md:156` and `:176` both describe `zone_profile_f6_modlist.txt` as the "F6 weapon/animation batch (**82 mods**)". The file enables 427. Whether 82 was the size of one specific batch within F6 or a stale figure, the doc as written tells a reader that applying `zone_profile_f6_modlist.txt` enables 82 weapon mods, and it does not.

### M-9 (low) — modlist encoding is now correct; the recorded lesson holds

`RESULTS.md:63` records a real incident where a PowerShell 5.1 ANSI read corrupted an en-dash in `C Consciousness Grass and Trees Overhaul – Seasons 0.71`, causing MO2 to drop and re-add the mod at wrong priority and break world textures. I verified all three current modlists: **all decode as valid UTF-8**, no BOM, and that specific entry's en-dash is intact in both fork profiles. The lesson took.

### M-10 (low) — "746" is an approximation carried everywhere

`CLAUDE.md:7`, `SURVEY_00_index.md:44/50/109` and `RESULTS.md:143` all use 746 MO2 entries. The baseline modlist holds 740 lines (711 non-separator entries); `C:\S.T.A.L.K.E.R Gamma\mods\` currently holds 749 directories. To the project's credit, `ZONE_architecture.md:348` **explicitly anticipates this**, reconciling 746 / ~310 / ~252 as "three framings of the same install, not a contradiction" and stating the ~10–12 target is measured against the ~252 category rollup. That note resolves the ambiguity well; the residual issue is only that none of the three figures matches the committed artifact exactly.

---

## 4. Recommendations, ranked

1. **M-7** — write down the current fork-profile position. This is the highest-value item in this document: the artifact and the plan have diverged by 415 mods and nothing records the decision.
2. **M-5** — commit the capture→table analysis script. It exists today only as an undocumented manual step; committing it makes the published bands re-derivable by anyone and turns this audit into a repeatable check.
3. **M-4** — add resolution and a profile-identifying `Comment` to the capture protocol in `TEST_SCENARIO.md` before the post-flip re-measure. The fork-vs-anchor comparison the runbook promises is worth more with them.
4. **M-8** — correct the f6 mod count in `FORK_DEFERRED_POLISH.md:156`.
5. **M-2** — mark the three contaminated step tables at the point of reading.
6. **M-1** — consider splitting the measurement record from the project journal.

## 5. Verdict

The measurement work is honest, reproducible, and better documented than the norm — the retractions in particular (stale shader cache; two withdrawn hardware diagnoses) are evidence of a log written to be *correct* rather than to look good, and the published numbers survived independent recomputation without adjustment. The two real gaps are on either side of the data: **resolution/profile provenance is missing from the captures going in**, and **the reduction script is missing coming out**. Both are small fixes.

The modlist finding is a different kind of issue and does not reflect on measurement quality: the fork profile has grown from 72 to 427 enabled mods while every planning document still describes a shrinking omit-driven assembly toward ~10–12. That needs a written decision, not a tooling fix.
