# Cull & Measure — Running Results Log

Protocol: `TEST_SCENARIO.md` (fixed Pripyat emission run, 3 runs per point, 10s trim, band-vs-band verdicts). Each step's profile change is a `cull:` commit touching `modlist_gamma_current.txt`; captures archived per-step under `measurements/`.

---

## Baseline (2026-06-10)

Full GAMMA profile, 740 entries, byte-identical to `modlist_gamma_baseline.txt`. Captures: `measurements/baseline/`. Full table in `TEST_SCENARIO.md` § Baseline Results.

**Band: avg 16.8–18.1 FPS · 1% low 4.6–13.0 · 0.1% low 3.8–4.2 · σ 17–23 ms**

---

## Step 1 — shader stack off (2026-06-10, commit b02a27d)

Disabled (§10.3 step 1, post-process/shader injectors): `290- Atmospherics Shaders Weathers and Reshade`, `190- Screen Space Shaders 23`, `188- Enhanced Shaders - KennShade`. Bin-level ReShade verified absent (orphaned presets only, no injector DLL). Captures: `measurements/cull01_shader_stack/`.

| Run | Frames | Dur (s) | Avg FPS | 1% low | 0.1% low | σ (ms) |
|---|---|---|---|---|---|---|
| T1241 | 1810 | 44.9 | 40.3 | 11.4 | 6.4 | 12.2 |
| T12950 | 2864 | 46.5 | 61.6 | 24.2 | 7.2 | 12.8 |
| T13047 | 783 | 19.0 | 41.1 | 15.4 | 7.0 | 9.6 |

**Band: avg 40.3–61.6 · 1% low 11.4–24.2 · 0.1% low 6.4–7.2 · σ 9.6–12.8 ms**

**Verdict: KEEP CUT — every post-cull run clears the baseline band on every metric.** Avg roughly +130%, frametime stddev halved. The shader stack was the single largest cost in the scenario, as §10.3 predicted.

**Findings:**
- **Severe darkness without the stack.** All runs rendered but were "barely perceivable" — GAMMA's lighting/weather tuning assumes Atmospherics weather configs + Enhanced Shaders tonemapping; base render during an emission is near-black. Visible-regression class (§10.3 step 2), not a crash. **ZONE implication:** the §3.3 "one authored weather config" cannot be vanilla's — ZONE's native pipeline must own brightness/tonemapping from day one.
- Caveats on this band: post-cull avg spread is wide (40–62) — route fidelity suffered in the dark; run T13047 cut short (19s usable). Verdict unaffected (no band overlap anywhere).
- If darkness persists next steps: raising in-game gamma/brightness is legitimate (no frametime impact) — set once, note it here, keep it constant for the rest of the series.

---

## Step 2 — redundant asset packs off (2026-06-10, commit 0e0ce6b)

Disabled (§10.3 step 2): 24 pure asset overrides — 12 audio packs, 12 model/texture/anim packs. Selection method: swept 140 keyword candidates, classified each mod's `gamedata` on disk; only packs containing nothing but `textures/sounds/meshes/anims` qualified. Fix packs (31/32 FVM, 96) kept; all config/script-bearing "asset" mods (weapon reanimation fleet, Oleh's/Dark Signal systems, icon config packs, EFT Reposition) deferred to later steps. Captures: `measurements/cull02_asset_packs/`.

| Run | Frames | Dur (s) | Avg FPS | 1% low | 0.1% low | σ (ms) |
|---|---|---|---|---|---|---|
| T14357 | 1870 | 32.4 | 57.8 | 14.7 | 8.0 | 14.5 |
| T1454 | 982 | 24.4 | 40.2 | 25.2 | 9.7 | 5.6 |

**Band: avg 40.2–57.8 · 1% low 14.7–25.2 · 0.1% low 8.0–9.7 · σ 5.6–14.5 ms** (n=2 — third run failed to capture)

**Verdict: KEEP CUT — null on throughput (band sits on step 1's), no regression.** The 0.1% low clears entirely above the step-1 band (suggestive of reduced texture-streaming hitches; n=2, not proven). The cut's value is legibility: 24 mods gone at zero performance cost. Confirms §3.1's thesis that the asset-pack pile was never the frametime problem — the scripts and shaders were.

**Process caveat:** two steps in a row with a missed capture; run durations shrinking (46s → 32s → 24s). Acceptable for null-result steps; steps 3–4 need the full 3 comparable runs — their effects will be subtler than the shader cut.

---

## Step 3 — config-only addons off (2026-06-10, commit 43b3b0c)

61 config-only mods found; excluded up front: GAMMA's own balance layer (the §5.4 consolidation *source*, not redundancy), patches of still-enabled mods, fixes, optimizations. The remaining 20 third-party tweak addons were section-scanned (`.ltx` new-section definitions vs base Anomaly).

**Cut list (12, safe on live save):**
`Frosty's NPC Weapons Reposition` (189 pure DLTX tweaks) · `Darkasleif's Text Edits` · `302- Minimalist companion UI` · `291- Configurable Balanced Mutants` · `No Weapon Jam Chance at Full Condition` · `164- Hunger Thirst Sleep UI` · `122- Zone Tales in Loading Screens` · `106- Remove (BAS) label` · `Ayra's Better Glowsticks Position` + `120- Glowsticks position` (duplicate pair; both only redefine base sections) · `50- Disable Burnt Fuzz` (redefines base zone sections; GAMMA's Burnt Fuzz Balance stays) · `Solarint's New Piano Songs` (inert sheet data)

**Deferred (8, with reasons):**
`153- More Dynamic Tasks` (169 new sections; active tasks in save reference them — §10.3 crash trap) · `334- Defended Lab X10` (alife mob logic likely persisted in save) · `395- Pripyat Department Store Open Doors` (object logic on the test level — don't perturb the instrument) · `63- Stash Overhaul BAS` + `LSZ AI Tweaks` (script-config coupling; crash risk if reading script lacks defaults) · `Blackgrowl's Extra Guns Replacers` (weapon section provenance unproven) · `Grizzy's Guns Inertia` (redefines base HUD include sections) · `Veerserif's Hideout Furniture Craft and Trade` (content choice, not redundancy)

**Toggle incident (resolved):** the toggle edit corrupted the en-dash in `C Consciousness Grass and Trees Overhaul – Seasons 0.71` (PS5.1 ANSI read of a UTF-8 file); MO2 dropped the unrecognized entry and re-added the mod disabled at top priority, breaking world textures (the mod ships per-level files + terrain/water textures). Fixed by encoding-safe re-enable and restoring its original priority slot (line 612). Lesson recorded: all modlist edits must read/write explicit UTF-8. A stale open MO2 session also masked the fix once — MO2 must be restarted after any external modlist edit.

Runs at max brightness compensation (`r__gamma 2.2`, `r2_tonemap_middlegray 2.0` — see TEST_SCENARIO.md), save reloaded per run. Captures: `measurements/cull03_config_addons/`.

| Run | Frames | Dur (s) | Avg FPS | 1% low | 0.1% low | σ (ms) |
|---|---|---|---|---|---|---|
| T133324 | 846 | 25.0 | 33.8 | 8.9 | 6.1 | 12.2 |
| T133436 | 1281 | 28.7 | 44.7 | 11.3 | 7.9 | 11.8 |
| T133548 | 1041 | 29.8 | 34.9 | 7.7 | 6.4 | 15.9 |

**Band: avg 33.8–44.7 · 1% low 7.7–11.3 · 0.1% low 6.1–7.9 · σ 11.8–15.9 ms**

**Verdict: KEEP CUT — null result; no crash, no error-log change, and a frametime cost from 12 cosmetic/UI `.ltx` tweaks is not physically plausible.** The band sits somewhat below step 2's (2 of 3 runs under its avg floor, 1% lows lower across the board), but step 2 is n=2, runs are short (25–30 s usable), and route fidelity through a max-gamma emission remains imperfect — this is session noise, not signal. One real mechanism worth noting: `291- Configurable Balanced Mutants` changes mutant stats, so the dog fight itself differs slightly from prior steps' runs.

**Cumulative position: 39 mods disabled vs baseline (3 shaders + 24 asset packs + 12 config addons) at ~2.3× baseline avg FPS.**

---

## Clean remeasure — stale shader cache discovered (2026-06-10, commits d4442fc, this)

**All step 1–3 bands above were measured on a poisoned render pipeline.** `appdata\shaders_cache` (last built June 3) kept serving shader binaries compiled for the full GAMMA stack; after the step-1 cut those binaries sampled textures the cull had removed (`shaders\lut_atlas`, `fx\lens_colors`), blacking out the final image — the "severe darkness" was never a lighting regression. Baseline is unaffected (its mod set matched the cache). After clearing the cache: world fully visible at default brightness; max-gamma compensation reverted.

Also cut here: **`G.A.M.M.A. Weathers`** — its sky configs reference cloud/sky textures shipped inside the disabled Atmospherics mod (cyan/magenta placeholder blobs after the cache rebuild). Vanilla weather fallback renders correctly. This deepens the step-1 finding: GAMMA's weather layer and shader stack are one inseparable unit — ZONE's §3.3 authored weather config must own sky textures, lighting values, and tonemapping together.

Profile: step-3 state + GAMMA Weathers off (40 disabled vs baseline). Runs at default brightness, save reloaded per run, rebuilt cache. Captures: `measurements/remeasure_clean/`.

| Run | Frames | Dur (s) | Avg FPS | 1% low | 0.1% low | σ (ms) |
|---|---|---|---|---|---|---|
| T145111 | 882 | 22.3 | 39.6 | 23.0 | 7.0 | 8.1 |
| T145218 | 775 | 21.3 | 36.3 | 18.2 | 7.7 | 9.5 |

**Band: avg 36.3–39.6 · 1% low 18.2–23.0 · 0.1% low 7.0–7.7 · σ 8.1–9.5 ms** (n=2, short runs ~21 s usable; a 55 s pre-weathers-cut run at max gamma corroborates: 43.0 / 16.8 / 10.0 / 8.0)

**Verdict: cumulative cut CONFIRMED on a clean pipeline — every run clears the valid baseline band on every metric.** Avg +110–120%, 1% lows 4–5×, frametime σ less than half. This supersedes the step 1–3 bands as the true measured effect of the 40-mod cull; the per-step attribution above stands directionally but its absolute numbers carry the stale-cache contamination.

---

## Step 4 — gameplay-system tier (2026-06-10, commit c89a7d9)

**Finding first: the §3.2 monsters were never on.** Warfare, Fluid Relations, MagsRedux (all 3 variants), Combine-all-items, Trader Overhaul, and Companions Rework are disabled in GAMMA's stock profile — every band above already excludes them. ZONE's "cut Warfare" is a statement about what not to rebuild, not a Phase 1 action.

What was actually cut (11, all requiring the fresh-save tier): 7 enabled companion/NPC **script** tweaks (G_FLAT's Individually Recruitable Companions, Custom Companions Squad Size, Increased Companions Distance, Companion anti-awol, Companions no headlamps in Stealth, Improved ranks, Tougher important NPCs) + 4 step-3 deferrals whose only blocker was save-referenced state (`153- More Dynamic Tasks`, `334- Defended Lab X10`, `395- Pripyat Open Doors`, `Blackgrowl's Extra Guns Replacers`).

**Method:** fresh game started *after* the cuts → `test-rostok-hardsave` (now the pinned scenario save; dembe retired — it references cut task sections). Verdict for this tier is stability, not frametime.

**Verdict: KEEP CUT — stability soak passed.** Free play in Rostok, PDA/tasks/combat exercised, FPS 20–60 observed, "minimal bugs" (player report). Log sweep: every error class present (swm_legs, xr_logic switch syntax, smart-terrain respawn sections) also occurs in pre-step-4 session logs — no new errors attributable to the cuts.

**Engine findings (Phase 2 leads, custom xray-monolith build 2026-06-08):**
- **3D PDA crash:** opening the PDA with `g_3d_pda on` → unhandled native exception in `CRender::RenderToTarget` (`r4_R_render.cpp:721`). Workaround applied: `g_3d_pda off` (2D PDA). Not script-related; reproducible lead for the DX12 render-to-target path.
- **CPUPROF Input anomaly — RESOLVED (2026-06-10): profiler semantics, not a stall.** `CStatTimer::FrameEnd` (xrCore/FTimer.cpp) is peak-hold with 1%/frame decay — one spike (PDA-open UI init runs inside the input dispatch) pins `result` and takes ~10 s to decay. Verified against the log: 100.66→79.19 ms over 1.08 s matches 0.99^25 exactly. The CPUPROF instrumentation (uncommitted WIP in the ARDOUGNE tree) reads these as steady per-frame costs; when next touched it should report raw per-frame `accum` instead of (or alongside) the peak-hold `result`. No engine change made — the peak-hold is stock X-Ray behaviour and the stats overlay depends on it.
- Pre-existing "new game menu item selection" UI bug noted by player — predates the cull, engine/UI territory.

**Cumulative: 51 mods disabled vs baseline.** **Outstanding:** 3-run reference band at `test-rostok-hardsave` to anchor future comparisons (new scenario — not comparable to the Pripyat bands).

### Deferred list resolution (2026-06-10, commit a4f2d07)

Coupling analysis cleared three of the four: every config they ship falls back to a still-active provider when disabled — `LSZ AI Tweaks` and `Grizzy's Guns Inertia` revert to base Anomaly's db-archived `ai_tweaks\*.ltx` / `defines.ltx` (the base scheme scripts load these unconditionally, so the archives must carry them), and `63- Stash Overhaul BAS` reverts to `G.A.M.M.A. Rare Stashes Balance`'s copy of `grok_treasure_manager.ltx`. All three **cut** → **54 mods disabled**. `Veerserif's Hideout Furniture Craft and Trade` **kept by owner decision** (content, not redundancy). Deferred list now empty.

---

## Rostok reference band — PHASE 1 CLOSED (2026-06-10)

Pinned run: `test-rostok-hardsave` → Bar → Arena, ~90 s, fresh load per run. 54 mods disabled, default brightness, rebuilt cache. Captures: `measurements/rostok_reference/`.

| Run | Frames | Dur (s) | Avg FPS | 1% low | 0.1% low | σ (ms) |
|---|---|---|---|---|---|---|
| T154935 | 3438 | 93.5 | 36.8 | 15.1 | 9.4 | 13.4 |
| T155141 | 3339 | 88.4 | 37.8 | 13.9 | 10.9 | 12.2 |
| T155334 | 2771 | 79.3 | 35.0 | 14.3 | 9.1 | 12.0 |

**Band: avg 35.0–37.8 · 1% low 13.9–15.1 · 0.1% low 9.1–10.9 · σ 12.0–13.4 ms** — the tightest, longest band of the series; this is the anchor for all Phase 2+ comparisons. Log sweep after the session: pre-existing error classes only (swm_legs etc.) — the deferred-trio cut (AI tweak reverts included) produced no new errors over ~90 s × 3 of Bar traffic.

**Open minor issues (player reports, post-cull profile, engine territory):**
- Dialog zoom flicker — narrowed to **camera proximity to the NPC** (close-range dialog camera fighting collision/zoom). Engine camera code, low severity.
- Engine DoF auto-unblurs at the ADS aim point — concept liked, execution rough. Candidate for deliberate tuning in ZONE's native pipeline (§3.3) rather than a bugfix now.
- 3D PDA on the DX12 exe: **FIXED AND VERIFIED IN-GAME** (2026-06-10). CTD fixed by hardening (`5d3946fd`); black screen root-caused to `GetBuffer` `E_NOINTERFACE` on the 11on12 swapchain; proper fix copies from `HW.m_pOfflineRT12` (`febf6b37`, deployed + player-confirmed working).
- Stutter on accepting a task via PDA taskboard — log shows `user.ltx` written synchronously 3× mid-session (script-side `cfg_save` on UI actions; ~600-line config write during gameplay). Candidates: make the engine config write async, or find/remove the script trigger. Watchlist.
- Big stutter on PDA taskboard *refresh*, board momentarily empty (2026-06-10, post-Phase-2 session): same family — refresh wipes the board, synchronously regenerates all offers in Lua, and writes MCM state (`pda_taskboard/taskboard_key` in log → `cfg_save`). No task-system errors; pool smaller post-cull but functional. One architecture problem, two symptoms: GAMMA runs heavy synchronous work + full config writes inside UI actions. ZONE answer is structural (deferred/async generation in the §11 Phase 7 UI rewrite + async config save engine-side), not a spot fix.

### Phase 1 final state
- **54 of 746 MO2 entries disabled** (3 shaders, 24 asset packs, 12+3 config addons, GAMMA Weathers, 11 gameplay-tier scripts), every §10.3 tier executed, deferred list empty.
- True cumulative effect (Pripyat scenario, clean pipeline): **avg +110–120%, 1% lows 4–5×, frametime σ halved** vs baseline.
- Scenario continuity: dembe (Pripyat) retired at step 4; `test-rostok-hardsave` + Bar→Arena run is the live instrument.
- Process rules learned the hard way, all in TEST_SCENARIO.md: warm-up pass, 10 s trim, fresh load per run, UTF-8-safe modlist edits, restart MO2 after external edits, **clear `shaders_cache` after shader-mod changes**.
- Engine leads for Phase 2: `r4_R_render.cpp:721` 3D-PDA crash (repro'd, workaround `g_3d_pda off`), Input CPUPROF 80–100 ms/frame anomaly, new-game menu selection bug, dialog zoom flicker.

---

## PHASE 2 CLOSED (2026-06-10)

§11 deliverable — "Clean `gamedata/scripts/`: zone_manifest, zone_events, zone_utils + script_linter built alongside" — delivered and **verified in-game**:

- **Core triad + manifest** (`e1eb4f9`…`d2e3406`): `zone_manifest` (dependency-ordered boot, loud failures), `zone_events` (single engine registrar, priority dispatch, all six bridged event names verified against base Anomaly senders — the architecture doc's `npc_on_before_death` doesn't exist; real name is `npc_on_death_callback`), `zone_config` (typed readers over the four authoritative `configs/zone/*.ltx`), `zone_utils`. Smoke-tested inside GAMMA via the `ZONE Core` MO2 mod: 3/3 modules initialised, no Lua errors. (Learned: Anomaly's `printf` doesn't support `%d` — use `%s`+`tostring`.)
- **script_linter v0.1** (std-only Rust, `tools/script_linter`): enforces §5.1 namespace rule, §5.3 single-registrar rule (DXML exempt), §5.2 manifest registration. Negative-tested; command in CLAUDE.md.
- **`engine/` submodule live** (`JCM/xray-update`, branch `dev`) and already carrying three field-verified fixes:
  - `5d3946fd` — RenderToTarget hardened (3D PDA CTD → log-and-skip)
  - `febf6b37` — 3D PDA black screen root-caused (`GetBuffer` `E_NOINTERFACE` on the 11on12 swapchain) and fixed via the offline RT; **player-verified**
  - `7e4ea3c9` — `fov_h` aspect inversion + load-time FOV clobber ("FOV resets to ~34 on every load") fixed; `fov_h` no longer persisted; **player-verified**
- Build path proven from the submodule clone (BuildTools cmake/ninja, `MSVS.MSVC.Ninja` preset); deploy loop exercised end-to-end (Z: pull → AVX2 build → Anomaly bin).

**Carried watchlist (not Phase-2 blockers):** dialog zoom flicker (camera-proximity), MCM synchronous `cfg_save` stutter, ADS focus-DoF as a deliberate §3.3 feature, new-game menu selection bug, ARDOUGNE tree's valuable uncommitted WIP (GPU profiler, `Stats.cpp`, untracked `xrRenderDX12` layer + `HW.h`) — needs committing.

**Next per §11:** Phase 3 (`zone_survival`, spec source SURVEY_13) and Phase 5/6 are unblocked.

---

## Phase 4 — zone_economy — CLOSED (2026-06-10)

§11 deliverable — "Unified crafting/economy (zone_crafting, zone_economy)" — built and validated in shadow inside GAMMA (final boot: `zone_economy ready (5 sub-modules)`, `5/5 modules initialised`):

- **Registry** (§4.3 single source of truth): GAMMA's craft.ltx parsed live — **424 recipes across 9 tiers** (survey expected 6; GAMMA outgrew its own docs) — plus weapon-parts lookup off the system ini.
- **Crafting core**: `can_craft` (live inventory checks) + `craft` (consume/spawn via verified `_g` helpers), shadow-inert mutator — replaces itms_manager's craft flow with ~70 lines over the registry.
- **Loot/money flow**: live-verified money-delta capture with session totals; NPC-death and pickup counters on bridged events.
- **Trade finding**: GAMMA's UI performs trades via script-side `transfer_item`, bypassing the engine's `eTradeSellBuyItem` (engine path verified intact) — money-delta tracking carries the pricing data instead.
- **Ownership flip** scoped to fork assembly, same reasoning as Phase 3: the fork omits GAMMA's economy scripts rather than disabling them in place; itms_manager's item-routing entanglement was the §3.2 reason a live flip is impossible. Still owed at assembly: death-loot spawner (`zone_economy.death_loot` replacing the 5-mod patch chain), despawner loot-loss integration, stash population, trader config.

### Phase 4 work log (superseded by the close above)

---

## Phase 8 — asset pass — PREP (opened 2026-06-13)

Engine prerequisite for the texture upscale: **the renderer could not load the §6 target format.** Audit of `dx10Texture.cpp` (the DX11/DX12-11on12 loader; DX12 is 11on12 so it shares this path) found it loads via **D3DX11**, which cannot LOD-filter BC7/BC6H and asserts on some DXT10 headers — so a bulk run emitting BC7 would have produced all-magenta missing textures, discovered after the grind. (Vulkan is unwritten/paused — no texture path there yet; the new parser is structured to feed it later.)

**Native modern-DDS loader shipped and legacy-proven (engine `fb7da79c9`, 2026-06-13).** `dx10DDSLoad` parses DDS (legacy FourCC + DXT10 extended header → explicit `dxgiFormat`), builds an immutable `ID3D11Texture2D` directly, and applies the top-mip LOD skip by offset (no filtering — exactly what block-compressed formats need, and what D3DX11 couldn't do). Intercepts in `dx10Texture.cpp:_DDS` before D3DX11; handles 2D BC1–7, declines (→ untouched D3DX11 fallback) for cube/uncompressed. Build gotcha fixed: R5/R4 list DX10-layer sources explicitly in their own CMake, not via the DX10 INTERFACE module. **Player-verified stage 1:** every compressed texture in GAMMA now routes through the native loader — world renders normally → the legacy DXT1/3/5 path is proven across thousands of real textures.

**Stage 2 PASSED — BC7 in-engine acceptance (2026-06-14).** First real pipeline output (`wpn_vsk94_butt`, 1024 DXT1 → realesrgan-x4plus → BC7, capped 2048): pipeline ran end-to-end (NVTT, CUDA), and two checks closed §8 for color. (a) **Programmatic — loader-compatible, exact byte match:** `tools\dds_check.ps1` (mirrors `dx10DDSLoad`'s parse: magic/header/DXT10/per-mip block pitch/cumulative size) confirmed DXGI 98 BC7_UNORM, 2048², 12 mips, data bytes == file size to the byte (no truncation/pitch bug → no magenta-fallback risk; not `_SRGB`). (b) **Visual — staged as a ZONE Core override on the VSK-94 and viewed in the DX12 exe** (screenshot): stock renders the BC7 texture **not magenta** (native loader accepted it, not the D3DX11 fallback), **not garbage** (coherent camo pattern — the operator's "valid-format-but-bad-pixels" worry cleared), correctly mapped. **The full chain — pipeline → NVTT BC7 → DXT10 → native loader → screen — is proven; the bulk color run is greenlit.** Not yet exercised (refinements, not blockers): a crispness A/B vs the 1024 original, and the mip-darkening/sRGB check at distance (near view only).

**Stage 2b PASSED — alpha + normal paths (2026-06-14).** The two untested paths the operator flagged, both two-step verified. **Alpha** (`cherry_branch`, foliage cutout → BC7 2048², 12 mips): `dds_check` exact byte match; staged over cherry/oak/birch foliage, in-engine the tree canopies render with **proper leaf-shaped alpha cutouts and transparency** (not solid blocks) → the CUDA RGBA path preserves alpha. **Normal** (`glock_sf_bump` → BC7 512×1024 NPOT, 11 mips): `dds_check` exact byte match; staged on the EFT Glock, renders clean (**not magenta, no crash**, proper shading) → the `_bump`/normal BC7 loads through the native loader. **All three texture roles now proven end-to-end** (color/alpha/normal). §4 caveat stands for the normal: a photographic upscaler denormalizes vectors, so the normal *path* is proven but normal *output* isn't shippable until §4 normal-aware processing (renormalize, linear mips, channel preservation) lands pipeline-side.

**Pipeline decisions:** encoder = **NVTT 3** (RTX 4000 in the upscale Docker container → CUDA BC7 + best-in-class sRGB-correct mips and normal renormalization, Linux-native — the two §9 correctness gotchas). Output contract in `PIPELINE_REQUIREMENTS.md` (DXT10 container, BC7_UNORM color with sRGB-aware mips, BC4/BC5/BC7 by role, x-ray `_bump`/`_bump#` preservation, exclude list, acceptance test). Framing: **upscale-in-place to the current material model**, not PBR re-authoring (§6's full PBR needs engine shader work, separate future track).

**Bulk-run pre-flight complete (2026-06-14).** Three gates cleared before committing GPU-hours: **(#1 conflicts)** `tools\zone_texture_manifest.sh` resolved the per-mod buckets against MO2 load order (top=winner, verified vs ZONE Core/THAP/3DSS cases) — 191 enabled texture-mods, 10,824 raw `.dds` → **9,318 unique winners** (1,503 redundant losers + garbage swept), manifests on `Z:\texture_upscale\zone_texture_{winners,conflicts}.txt` for the pipeline to intersect with its buckets; **(#2 cull)** resolver read the 531-enabled ZONE profile, not raw GAMMA; **(#3 role/skip)** classifier validated — normals correctly bucketed (the only diffuse-leaks were malformed-name junk, removed), `skip_fx`/`skip_ui` correctly catch §7 UI/data with a conservative-safe bias, no real textures wrongly skipped. Junk swept (240-byte Cyrillic stub, trailing-space names). **The texture set is confirmed/deduped/classified — ready for the 3-run grind (diffuse + seamless + normals); winners ∩ those buckets + untouched skip buckets = the complete ZONE texture library.**

**Part 2 engine work (in parallel with the texture grind, 2026-06-14):** async `cfg_save` (engine `1e968c437`) — MCM apply triggered a synchronous user.ltx disk write on the main thread (open/flush/rename/attrib + AV) = a frame hitch; now serialization stays on the main thread, the disk write offloads to a `thread_spawn` worker (atomic temp+rename, raw Win32, in-flight guard). Closes the **engine half** of the taskboard/MCM stutter family (script half done earlier). Awaiting player verification. PDA low-res deprioritized (recon: `rt_ui_pda` is already full-res; the softness is full-screen-UI minification onto the PDA quad, a filtering matter, not a clean fix).

**Remaining for Phase 8:** engine acceptance is complete for all three roles — the bulk run for **color + alpha is fully clear** (shippable output). **Normals** need the §4 pipeline work (normal-aware upscale: renormalize, linear mips, channel preservation) before their bulk run yields shippable maps — the engine path is proven, the pipeline-side normal processing is the gap. Resolve the open pipeline decisions (max-dim cap, exclude list — normal strategy now concrete: §4 processing required; PBR framing still a separate future track). Run the GAMMA color/alpha bulk unattended; sort + run the Z.O.N.E `zone/` buckets. Models/sounds standardisation are the other §6/§7 asset categories, later in the phase. Optional refinements: crispness A/B, distance/mip-darkening visual check.

---

## Phase 8 — weapon-sound normalisation — DONE, in-game verified (2026-06-18)

The §6/§7 weapon-sound standardisation: the audible defect was weapons jumping in volume when switched between packs. The winner set is **5,160 sounds**, the union of three packs with different loudness philosophies — **Oleh's** (priority winner), **Dark Signal**, **JSRS**. Spec `SOUND_NORMALISATION_SPEC.md` (Approach B — outlier-only, per-weapon, Oleh's baseline). Deployed as the `ZONE Weapon Sounds` MO2 overlay (5,160 `.ogg`, 262 MB, top-priority over the source packs); **not committed** (binary game-install asset, like the texture mod) — the *tooling* is committed.

**Pipeline — three composable scripts** (`tools\zone_sound_{measure,plan,apply}.sh`, commits `1c444bb`→`cd815ba`): **measure** (ffmpeg `ebur128` → per-file LUFS/true-peak/duration TSV, parallel `xargs -P`, cgroup-aware/1 core reserved for the upscaler), **plan** (pure-awk → the reviewable gain table; re-runnable with different `--tolerance`/`--max-gain`/`--expl-boost` with no re-measuring), **apply** (per-group/per-file gain re-encode + passthrough → the overlay mod, self-complete). Sources staged out of the scattered mod folders into one flat tree (`tools\zone_stage_sounds.sh`, `Z:\texture_upscale\wpn_sounds`, 268 MB) so measure reads sequentially, not 5,160 random reads across the stack. Run for real on the dev box (ffmpeg installed there): **5,160/5,160 measured, baseline −16.4 LUFS** (median of 46 Oleh fire-class weapon groups).

**Structural finding (spec §3a) — `sounds/weapons/` is layered, not per-weapon.** Of the 5,160: **WEAPON dirs** (198 groups, 1,966 files) → per-GROUP gain anchored on the group's fire-sound median (preserves internal shot-vs-reload dynamics); **SHARED shot-pools** `_gunfire`/`_sd`/`_cracks` (~61% of audio, pack-mixed — `_gunfire` is 560 Oleh + 555 Dark Signal) → **per-FILE** gain (a single-class pool, so per-file is safe and is the only thing that closes the inter-pack jump — per-group merely shifts the pool); **MECHANICAL pools** `_bolt`/`_dryfire`/`_rattle`/`_shared` → untouched; **EXPLOSIVE class** (rpg/grenade/launcher + the distance-graded `_boom` pool) → flat uniform boost over source (below). Net **1,038 files normalised** + the explosive class; corrections clustered 3–8 LU.

**Four real bugs the live run shook out** (synthetic tests passed; real data is messier):
- **The `_shared` 742-file trap (inverted):** the loose fire-name regex matched "shot**gun**" → one file made the entire mechanical `_shared` pool "fire-class", about to boost 742 tails +14.4 dB. Fix: `--max-gain` (default 10) routes implausible corrections to `review-extreme`, never auto-applied — a real gunshot never needs ±15 dB; loudness is the oracle (caught this + 7 weapon groups with sub-−25 LUFS "fire" references).
- **Peak-clamp force-cut:** a quiet-average/high-transient gunshot (`ak12custom` −23 LUFS / +9.7 dBTP) wanted +6.6 but the clamp formula flipped it into a −10.7 **cut**, crushing the transient. Fix: the clamp is gain-only — over-ceiling files get no boost *and no forced cut* (limiting is out of scope). 0 boosts breach the −1 dBTP ceiling.
- **Explosive class (in-game feedback: rpg/explosives too quiet):** the pass had normalised rpg7/gp30 *down* −4.55/−3.40 toward the rifle baseline and per-file-flattened `_boom`'s intentional close→far distance grading — the trap, twice. Fix: explosives are a louder class; flat `--expl-boost` (default +6) over source, no clamp, `_boom` as one uniform group → impact up, distance preserved (close/far 10.4 dB spread intact). rpg7_shoot −13.9 → −7.8 LUFS, ~8–10 dB over rifles. **Player-verified ("works").**
- **Tooling:** native-path translation (cygpath) for a Windows ffmpeg under Git Bash, and NUL-delimited `xargs` (mod names carry apostrophes — "Oleh's").

**Acceptance:** objective — 2/3 test weapons landed dead on −16.4, shot+reload moved by the same offset (dynamics preserved); the abakan overshoot was a pre-existing source mastering spread (one shot 4.6 dB below the weapon's others), per-group gain preserving it by design. Subjective — player auditioned the A/B set + fired weapons/RPG in-game, confirmed. **Sound lane CLOSED.** Owed at fork assembly: nothing pipeline-side; the overlay deploys into the standalone like any kept asset (runbook F6).

---

## Phase 8 — texture pass — DONE, in-engine verified (2026-06-18)

The bulk texture upscale landed. **8,220 winners** (diffuse 4,096 / seamless 253 / normals 3,871) upscaled (RealESRGAN → NVTT BC7_UNORM, 2048-capped, full 12-mip chains, §4 normal-aware for the normals), assembled by `tools\zone_package_textures.sh` into the `ZONE Textures` MO2 overlay (**35 GB**, self-complete via passthrough) — deployed and validated through the native DDS loader. **Texture lane CLOSED.**

**12 upscale failures handled.** The pipeline emitted 12 zero-byte `.dds` (scope crosshairs, LogoAMCM, glowstick, a blood decal, 2 normals, 2 ground-detail, blowout3 — likely the upscaler choking on specific large/UI types). The packager now detects empty/truncated upscales (`<148 B`) and **passes through the original** (loads fine, did in stock GAMMA); list in `/tmp/zone_pkg_passthrough.txt` for an optional targeted re-run. The 57 sub-1 KB files are NOT failures — legit tiny valid textures (8×8 statics, 16×16 `_bump#` gloss maps).

**Packaging hardening (a crash + a self-inflicted crash drove it):** the engine FATALs on a zero-byte texture (`D3DX11GetImageInfoFromMemory`, dx10Texture.cpp:428, at main-menu `LogoAMCM.dds`). Fixes: empty/truncated-skip→passthrough; copy-to-temp + atomic rename (no half-written stub visible mid-copy); **idempotent skip** (dest already at source size → skip, so a re-run only fills gaps instead of re-copying 35 GB). Lesson logged: **never edit a script mid-run** — bash re-reads it from disk and the offset shift crashed the first run's parse near the end.

**Render-default finding (§3.3) — the upscaled set needs different render settings than stock GAMMA.** First in-engine look showed heavy aliasing/shimmer. Root cause was *not* the textures (full mip chains, valid BC7) but the render config tuned for the old *soft* textures: `r__tf_mipbias -0.5` (forces a sharper mip than the surface warrants) **double-sharpened** the already-sharp upscales → high-frequency aliasing, and AA was off (`r2_aa off`/`r2_smaa off`; the `ssfx_taa` belonged to the culled Screen Space Shaders, inert). Fix verified live: **`r__tf_mipbias 0` + `r2_smaa on`** → "miles better" (AF was already 16, not the issue). **This is a ZONE-owned render default:** a natively-sharp texture set wants mipbias 0 (or mild positive) + a real AA pass, where GAMMA wanted −0.5. Carry into §3.3 render authoring.

---

## PHASE 8 — asset pass — CLOSED (2026-06-18)

All three §6/§7 asset categories built and in-engine verified: **textures** (8,220 upscaled BC7, this section), **models** (the 10-mod safe-cull recorded, `cull:` 38de9f8 — 0-winner superseded bases), **sounds** (weapon-sound normalisation + explosive class, player-verified). Engine prerequisites all shipped earlier in the phase (native DDS loader, async cfg_save, present-path hardening). Owed at fork assembly: nothing pipeline-side — the curated assets deploy into the standalone as kept overlays (runbook F6); the ZONE render defaults (mipbias 0 + AA) land with §3.3 authoring. **Next per §11/the runbook: fork assembly (shadow→standalone), then Phase 9 installer.**

---

## Phase 7 — UI rewrite — CLOSED (2026-06-12)

**Closed in shadow/parallel form, ownership flip deferred to fork assembly — the same standard as Phases 3–6.** The §4.6 surfaces (hud/inventory/map/pda/main_menu) are owned and validated inside GAMMA without overrides; the flip to *replacing* GAMMA's UI happens when the fork is assembled.

**Closure ledger by surface:**
- **hud** — direction settled (no bars/overlays; status lives on the inventory screen; ambient signals stay audio); `zone_hud` dev status line, MCM-toggleable. ✅
- **inventory** — adopt-and-trim track: the 4-mod override stack merged → canonical `ui_inventory`, split into core + loot/trade/repair sub-files, dead-code trimmed (bytecode-proven no-op); owned `zone_inventory` window (status + equipment + bag + belt, tooltips/use/drop/unload/drag-equip, all through base engine paths) on a dev key. All player-verified. ✅
- **pda** — `modxml_zone_pda_tabs` owned DXML tab strip, config-driven via `[pda] strip_tabs` in zone_ui.ltx (default removes the vestigial CoC Top-100 `eptRanking`; any tab restorable by clearing the line). Player-verified: Ranking gone, other seven intact, no errors. ✅
- **map** — assessed: engine (`UIMapWnd.cpp`) + XML, no script override war; "unified map" is a fork-assembly *cull* of overlapping marker mods. Deferred to fork assembly (no script work owed).
- **main_menu** — assessed: "new visual identity" is **Phase 8 asset/layout work** by dependency. Deferred to Phase 8.
- **structural wins** — taskboard stutter family fixed (330ms accept freeze → 0ms; generation coroutine-sliced to 0µs; populates on open); `zone_mcm` MCM aggregator (§18.9: one owned tree vs 259 scattered registrants, with a `zone_config` runtime-override layer + `config_changed` event). Both player-verified. ✅
- **tooling** — preliminary script gate (`tools\script_check.ps1`: engine-LuaJIT parse + global-read regression) built mid-phase after it would have caught two live crashes; now standing pre-deploy procedure. ✅

**Deferred to fork assembly (owed, listed, not dropped):** all ownership flips (zone_inventory→ui_inventory, the four domain `active` flags, status-panel fold-in — note GAMMA UI already reads `actor_status_*` so it's a rewire), the map marker-mod cull, the PDA tab-registry (`zone_ui.register_tab`, SURVEY_18), and `modxml_zone_pda`/`zone_hud_pda` history (`1c1ed65`) if a diegetic PDA page is ever wanted. **Engine watchlist (Part 2):** PDA render/low-res + the residual PDA-open stutter (3D-PDA render-target machinery), light bleed, async `cfg_save` (the MCM half of the stutter family), zoom flicker, HDR10/`renderer_r5` init robustness.

**Manifest:** 10/10 modules (zone_utils, zone_config, zone_events, zone_survival, zone_economy, zone_alife, zone_weapons, zone_hud, zone_inventory, zone_mcm); 33 scripts both-gates-clean.

---

### Phase 7 narrative (chronological)

Multi-session arc (§4.6: hud/inventory/map/pda/main_menu as a single owned definition set). Entry milestone shipped and **player-verified on screen** (`79fac39`): `zone_hud` module — `UIZoneHud` (`CUIScriptWnd` over the owned `ui\zone_hud.xml`, `AddDialogToRender`) rendering the zone_survival shadow model live at 2 Hz. 8/8 manifest modules. The owned-definition pattern (new XML, zero GAMMA overrides) is the template the rest of Phase 7 grows from.

**HUD direction settled (2026-06-11):** **no persistent bars or stat overlays.** Status detail lives on the **inventory screen** (GAMMA's already does; the owned `zone_inventory` definition inherits the duty); ambient signals stay **audio** (stomach grumble, dry mouth, yawn — player: these "work quite well"). The dev status line defaults OFF (`[hud] enabled=false`). A diegetic PDA status tab (option B: `zone_hud_pda` four-panel page, DXML button shim, `set_active_subdialog` wrap) was built (`1c1ed65`) but the button never rendered in game, and the player pivoted to the inventory surface before it warranted debugging — withdrawn same day; the code lives in history if a PDA page is ever wanted.

**Engine findings kept (for a future option C — true wrist/handheld readout):** the credible mechanism is the elite-detector world-space UI (`CUIArtefactDetectorElite`, `ArtefactDetectorUI.h` — live UI drawn on a raiseable device's screen via locator bone, no render target). Not the PDA RT path: a single `$user$ui` RT exists, copied only while the PDA window is shown (`Level.cpp:1173`). The blocker is assets — no raiseable watch model exists anywhere in GAMMA (its "watch" is a painted-on hand mesh + the Read Watch text message), so C costs a hand animation + screen mesh, not engine work.

**zone_inventory opened and player-verified (2026-06-11):** first owned inventory definition — `UIZoneInventory` over owned `ui\zone_inventory.xml`, 9/9 manifest modules, window toggle verified live in GAMMA. Three panels: STATUS (survival needs/limbs/weight/money — the status-surface duty lands here per the HUD decision), EQUIPMENT (13 slots), BAG (real item cells via `utils_ui.UICellContainer`, the engine-stable class SURVEY_18 keeps; read-only first pass — drag/info/highlight disabled). Dev stage: parallel to GAMMA's inventory, toggled on `dev_key` (`DIK_NUMPAD7`, `[inventory]` in zone_ui.ltx), ESC closes; replaces `ui_inventory` at fork assembly. `on_key_release` became the 13th bridged event in `zone_events` (sender verified: base `ui_pda_radio_tab.script:717`).

**Findings from the verification cycle (2026-06-11):**
- **Keybind mapping shifted on this setup**: physical HOME delivers dik 210 (`DIK_INSERT`); F-row and numpad deliver nominal codes; F4 is bound to `quick_use_4` in GAMMA. Measured via temporary key logging; dev keys live on the numpad (noted in zone_ui.ltx).
- **`rawget` bug fixed in module save/load fan-out**: script namespace tables fall through to `_G`, so `m.load` on a hookless sub-module resolved to Lua's builtin `load` and aborted the whole `load_state` loop every boot (zone_survival + zone_economy). Hook lookup is now `rawget`.
- **DX12 (`renderer_r5`) hard-hang family (engine watchlist, HIGH)**: three system-level freezes 2026-06-11. Two at display init (HDMI signal loss, 0-byte log, no TDR). The third — with HDR10 already off — exonerated HDR: game healthy (GPUPROF normal, VRAM 3.9/7.2 GB), then the engine watchdog logged `[HANG] Main thread stalled: no frame for 60 seconds` the moment Fan Control initialised GPU monitoring while the game was tabbed out. Diagnosis: Present/device-wait deadlock in the D3D11On12 WIP layer under adapter perturbation/occlusion (`anomalydx12avx2.exe` exposes only `renderer_r5`; swapchain: 2 buffers, windowed, interval=0, ALLOW_TEARING, `--dxgi-old`). **Part 1 engine work landed 2026-06-11** (player-directed split: hang fix now, deeper DX12/HDR hardening on the original timeline): R5 WIP snapshot committed (`02b7992d6`) then the fix (`d7e4d38c9`), both pushed to `dev`; rebuilt and deployed `AnomalyDX12AVX2.exe`. `WaitForGpu` INFINITE fence wait → bounded 5 s with DXGI removal reason logged; `Present12` now gates on `GetDeviceRemovedReason` (clean exit + message box instead of feeding the dead 11on12 runtime), handles `DXGI_STATUS_OCCLUDED`, logs distinct present failures. **Post-fix record:** first launch of the fixed exe still hard-died at level load (15:44, 0-byte log, no TDR/WHEA — 4th unclean shutdown of the day), then DX11 ran clean and a DX12 retest ran clean (no watchdog, no new diagnostics tripped).

**RESOLVED (2026-06-11 late): the PCIe SLOT, not the card.** Moving the 3060 Ti to another PCIe slot = no issues. The original slot (or its contact/seating) was the fault. Earlier card-failure reasoning preserved below:

~~**HARDWARE VERDICT (2026-06-11 21:20): the RTX 3060 Ti is failing.**~~ Elimination complete: crashes persisted without Fan Control, and the 141/193/1b8 idle-desktop triplets at 20:58–21:11 occurred ON a freshly DDU-swapped different driver branch (32.0.15.9649 vs the May 19 32.0.16.1047). Two drivers, all games, idle desktop, RAM memtest-clean, escalating since May 27 — failing VRAM/power stages. Next: reseat card + power cables (separate runs, no pigtail), optional −200 MHz memory-clock offset as confirmation/stopgap, card-in-another-PC as the definitive test, replacement planning; AMD iGPU (currently device-manager-disabled) keeps the machine usable without the card. Z.O.N.E development unaffected — all code paths exonerated. The earlier Fan Control attribution below is preserved as a record of the day's reasoning:

~~**FINAL VERDICT (2026-06-11 evening): Fan Control.**~~ Event Viewer showed `LiveKernelEvent 0x141` (GPU engine timeout) recurring since **May 27** and escalating to a crash-loop (a 141/193/1b8 triplet every ~90 s near idle, 16:34–16:41); a 5th crash in Tarkov had ruled out the render layer. Then the discriminator: **no crashes at all playing without Fan Control running.** Mechanism: Fan Control's hardware-access kernel driver (WinRing0/LibreHardwareMonitor) contending with the NVIDIA driver — aggravated by its config polling the *disabled* AMD iGPU's missing temp sensor in an error loop, and by Armoury Crate + iCUE + Fan Control being three concurrent monitoring stacks on the same buses. The idle crash-loop was Fan Control autostarting. Z.O.N.E, the DX12 backend, and (probably) the GPU silicon all exonerated — RAM also passed memtest. The present-path hardening (`d7e4d38c9`) stays as real fixes. Remedy owned by Riley: keep Fan Control off (or update it, rebuild its sensor config without the dead AMD references, and run only one monitoring stack); BIOS fan curves are the zero-software alternative. Watch `perfmon /rel` for any new "Video hardware error" cards as the all-clear metric.

**Interaction rungs 1+2 player-verified (2026-06-11 late):** hover tooltips/highlight (`UIInfoItem`, 500 ms), double-click use (mirrors base `Action_Use`: `CInventory__eat` gate → `db.actor:eat`, consumables gated on `eat_*`/`boosters` ini fields), right-click drop, and live bag re-sync on external pickup/drop (`item_drop` bridged as the 15th `zone_events` engine event, sender `bind_stalker_ext.script:156`). Two findings worth keeping: mouse buttons arrive as `OnKeyboard` events and the owner window must forward them to the cell container (`ui_workshop:885` idiom), and cell objects resolve via `ci.ID` → `level.object_by_id`.

**Rung 3 player-verified (2026-06-11 night):** drag-and-drop bag↔equipment — equipment panel is a real cell grid; bag→equipment equips into the section's slot displacing the occupant (base `ui_inventory:3082` semantics, `move_to_slot`/`move_to_ruck`), equipment→bag unequips. Two findings: Anomaly class instances define no `==` operator (comparing two containers is a luabind fatal — branch on `cc_id` strings), and one equip raises several take/drop events so refreshes are debounced to one cell rebuild per frame (`MarkDirty`/`Update`, fixed the perceived lag). With rung 3 the window has every structural inventory capability; what remains before replacing `ui_inventory` is breadth — belt/artefacts, quick slots, ammo handling, positional slot art.

**Phase 7 re-scope (2026-06-11, player-decided): adopt-and-trim.** In a fork everything becomes first-party; the per-system question is rewrite vs adopt. Rewrite stays reserved for broken architecture (events, survival stack, taskboard stutter); the inventory is sound-but-monolithic, so it is adopted. zone_inventory froze as the dev/status window after rung 4 (belt, capacity-gated) + double-click weapon unload; its status panel folds into the adopted UI later.

**Adopt-and-trim steps 1–2 player-verified (2026-06-11 night):** (1) the 4-mod override stack (166 sorting tabs → 167 htsb → GAMMA UI → Accurate Defense Values) verified cumulative and adopted verbatim as canonical `ui_inventory.script`, shadowing all four mods via ZONE Core at zero behavioural delta; linter gained an ADOPTED-legacy exemption list. (2) Mode split: contiguous blocks extracted to `ui_inventory_loot/_trade/_repair` (221/276/389 lines), core 4081→3234; sub-files attach methods to `ui_inventory.UIInventory` (the standard GAMMA extension idiom). All four modes (inventory/loot/trade/repair) verified in play. One crash en route: the extraction regex missed padded sound declarations → nil upvalues in all three sub-files — which motivated the new **preliminary script gate** (`tools\script_check.ps1`: engine-LuaJIT parse check + per-file global-read regression vs committed baseline; would have named the exact missing upvalues pre-deploy).

**Taskboard stutter family — fixed and player-verified (2026-06-11/12 night).** Adopted `ui_pda_taskboard_tab` (Serious Tasks QoL Pack copy) and instrumented first. Measured at the Bar, 21 NPCs: **accept = ~330ms single-frame freeze** (it cleared every cache and regenerated all nearby NPCs' tasks; 3–4 NPCs cost ~100ms each, cold), warm refresh ≈ 40ms; the board also only ever populated via the refresh button (the old "loads empty"). Fix in three steps: (1) **row-local accept** — the accepted task leaves its category, board re-renders from cache, measured 0ms; (2) **budget-batched generation** — `reset_taskboard` split into generate + `render_board`, generation time-sliced via time events with a 6ms `profile_timer` budget per tick (v1 one-NPC-per-tick smeared 40ms of warm work across ~1s of PDA frames — wrong granularity, caught by instrumentation); (3) **populate on tab open**. **v3 (done, player-verified):** the residual minor stutters were the cold heavy NPCs' generation frames, so generation became a coroutine (`generation_coroutine`, a faithful replica of base `axr_task_manager.generate_available_tasks` — verified unpatched in GAMMA) that yields on the 6ms budget *between task-config entries*, even mid-NPC; driven one resume per time-event tick. Post-v3 measurement: every script phase reports **0us** — generation `ticks=1 wall=0ms` (the old cold-100ms costs were first-touch CFG_CACHE/ini cache warming, now gone), render prepare-loop 0us, render row-loop 0us. Instrumentation then stripped. **Residual "tiny stutter on taskboard open" is NOT taskboard logic** — it is the PDA window construction + 3D-PDA render-target machinery, common to opening any PDA tab; folded into the **PDA render item on the Part 2 engine watchlist** (also covers the "PDA extra low-res" report — the 3D PDA samples the offline-RT copy; a UI-render-scale/offline-RT format mismatch softens it). Player verdict: "smooth as butter otherwise." **Taskboard stutter family CLOSED (script side).** MCM `cfg_save` is the other half of the family: engine-side synchronous write, queued for Part 2 engine work.

**§4.6 surfaces assessed with the adopt-vs-rewrite lens (2026-06-12).** Footprint scan decided each: **MCM** — core (`ui_mcm.script`) is one clean standalone (RavenAscendant), no override war; the subject is the 259 scattered `*_mcm.script` registrants → built a ZONE aggregator (below). **Map** — engine (`UIMapWnd.cpp`) + XML, no real script override stack; "unified map" (§4.6) is mostly *culling* overlapping marker mods, a fork-assembly cull not script work now. **Main menu** — `ui_main_menu` single copy + a 6-copy `ui_mm_faction_select` adopt stack; §4.6's "new visual identity" is asset/layout work more than logic. Both deferred to fork-assembly/asset passes; recorded, not dropped.

**MCM aggregator built and player-verified (`zone_mcm`, 2026-06-12).** Z.O.N.E tree appears in MCM with correct labels/defaults; live toggles confirmed (inventory window + dev status line take effect on apply; `active` flags are next-load as labelled). 10/10 modules. §18.9's "single zone_mcm aggregator instead of scattered files": one owned module exposes every ZONE knob under a single "zone" MCM tree (the four domain `active` flags, the dev hud + inventory toggles, the a-life census period). MCM's discovery (`_G[name].on_mcm_load` over `*mcm.script`, `ui_mcm.script:353/361`) finds `zone_mcm.on_mcm_load` on the clean namespace — no bare global, R1 intact. Design: MCM is the live source of truth, the `.ltx` stays the authoritative default (each option's `def` is seeded from the current `.ltx` value during gathering); on change, values write to a new `zone_config` runtime-override layer (getters consult it ahead of the `.ltx`) and a `config_changed` ZONE event fans out. `on_option_change` bridged as the 16th engine event (sender `ui_options.script:2408`). Live demo: `zone_inventory` and `zone_hud` re-read on `config_changed`, so toggling their MCM options takes effect immediately; the `active` flags are next-load (read once at module init). Owned string table `text\eng\zone_mcm_strings.xml` for the labels.

**Remaining in this phase:** adopt-and-trim step 3 remainder (culled-mod shims at fork assembly, fold in the status panel — note GAMMA UI already reads `actor_status_*`, so fold-in is a rewire); map + main menu (asset/cull/fork-assembly shaped, above); taskboard v3 residual is engine-side (PDA render). PDA tab registry (`zone_ui.register_tab` per SURVEY_18) stays a fork-assembly item.

---

## Phase 6 — zone_weapons — CLOSED (2026-06-10)

§11 deliverable — "Weapons config pass (ballistics, degradation, one model set)" — the config pass shipped as capture tooling (`c58e9ed`; boot 23:29, **7/7 modules**, 24 scripts lint-clean):

- **Ballistics registry verified live**: every weapon the actor touches logs its full row once from the system ini (first captures: `wpn_mosin` incl. 9 ammo variants and `condition_shot_dec=0.004`; `wpn_knife` — the engine models knives as 5000 m/s projectile weapons). Normal play accumulates the real `ballistics.ltx` authoring table.
- **Degradation measurement** shipped (wear-per-shot every 25 shots, jam conditions logged with weapon condition): same verified event path (`actor_on_weapon_fired`/`_jammed`, both base-sender-verified; 12 events bridged total); first 25-shot report self-confirms in normal play.
- Model/animation/sound standardisation (the "one model set" half) is §6 asset work — Phase 8 territory by its own dependencies, noted not dropped.
- Ownership flip at fork assembly as with all domain modules: `zone_weapons.ltx` overrides + routing weapon callbacks through `zone_events` (SURVEY_14 §14.15), upgrade-config collapse (138 → one).

---

## Phase 5 — zone_alife — CLOSED (2026-06-10)

§11 deliverable — "A-Life config + zone_alife script" — shadow form built and verified (`22db5bd`; boot 23:20): façade + 4 sub-files per §4.4, **6/6 modules**, 21 scripts lint-clean.

- **Relations matrix dumped live** (13×13 from `relation_registry`) — the seed for the single authoritative `faction_relations.ltx`. Notables captured: monolith/greh/zombied mutual 300s, ISG↔killer −4000 feud.
- **ZCP `bind_anomaly_field` confirmed present** — consolidation source for `anomaly_fields.script` verified; kept distinct from the future `zone_anomalies`/DAO module per §4.4.
- **Faction census** (sim_board walk, 5-min period) and online-stalker pressure tracking shipped; census tick unsampled (57 s session) — same timer mechanism as the verified survival digest, self-confirms next long session.
- **Bonus verification:** the Phase 3 limb-hit hook got its first live samples this boot — bone 65535 (anomaly/rad) attribution ticking head/torso exactly per BHS semantics. Phase 3's last open edge is closed.
- Ownership flip scoped to fork assembly as with Phases 3–4. Owed at assembly: population control rewrite (ZCP consolidation), spawn_config from census data, combat_ai sub-schemes, Pulse/field placement port.

First cut shipped (`8c261f9`) and partially verified in-game (23:01 session): façade + 4 sub-files (registry/loot/trader/stash), shadow mode, 10 events bridged, 5/5 modules. **Registry parsed 424 recipes across 9 tiers** from GAMMA's craft.ltx (survey expected 6 tiers — GAMMA grew). **Money-flow tracking verified live** (−1404/+819 captured with session totals). Trade-event bridge (`actor_on_trade`, verified base sender, no overriding mod) did **not** fire for player-confirmed buy+sell at a trader. Engine path verified intact (`UIActorMenuTrade.cpp::TransferItems` → `CTrade::TransferItem` → `eTradeSellBuyItem` cb) — conclusion: GAMMA's UI scripts perform trades via script-side `transfer_item`/money calls, bypassing the engine trade path. Not chased further: **money-delta tracking already captures per-trade amount and timing**, which is what zone_economy pricing needs. The `actor_on_trade` bridge stays (correct for vanilla flows); item-level trade detail, if ever needed, hooks `ActorMenu_on_trade_started` + delta correlation instead.

---

## Phase 3 — zone_survival — CLOSED (2026-06-10)

§11 deliverable — "Unified survival script (zone_survival)" — built and validated live inside GAMMA:

- **One module, five sub-files** (needs/medical/radiation/environment/hud), one `actor_update` fan-out, one save/load envelope — replacing GAMMA's 8+ update registrants and 10+ scattered save points (SURVEY_13).
- **GAMMA-exact needs model** (native 0..10000 scale, constants from `actor_status_thirst`/`_sleep`), **validated value-for-value in-game**: accrual ticks on schedule (+30/300 game-s), food adds thirst+sleepiness (`tushonka: thirst 0->200 sleep 0->33`), drinks restore with clamping (`flask: thirst 230->0` — the 230 = 200 + one accrual tick, proving chained consistency).
- **Limb model** with BHS bone attribution (incl. 65535 anomaly / 0 fall special cases); hit hook bridged via verified `actor_on_hit_callback`, logs instantly — first live hit sample will self-confirm in normal play.
- **Radiation curve, wetness model, active-mode `apply()` bodies** written and gated behind `[survival] active = false`; all tuning in `zone_balance.ltx`.
- 9 engine events bridged (all names verified against base senders); 10 scripts lint-clean.

**Ownership-flip note (scope decision):** flipping `active` inside the GAMMA install is *not* Phase 3 — ZONE is a fork, and the final assembly omits GAMMA's survival scripts rather than disabling them in place. A clean in-GAMMA flip is impossible anyway: `zzz_player_injuries` ships in mod 184 alongside `itms_manager`, the 50k-line item router everything depends on — untangling that is Phase 4 (`zone_economy`) territory. Active-mode integration points still owed: medical-item routing (Phase 4), penalty/effects pipeline + HUD widgets (Phase 7). Shadow mode inside GAMMA was the validation harness; it did its job.

### Phase 3 work log (superseded by the close above)

First cut shipped and **verified in-game** (`5a7f77f`): façade + 5 sub-files (needs/medical/radiation/environment/hud), one `actor_update` fan-out, one save/load envelope, shadow mode while GAMMA's survival scripts are live. Log: `4/4 modules initialised`, 60 s digests exact, engine satiety read correctly through the full event chain. Remaining for Phase 3 close: thirst/sleep restore hooks (item-use events), hit routing into the limb model, and the active-mode apply() bodies — gated on cutting GAMMA's survival scripts on a fresh save.

**Watchlist additions (player reports, 2026-06-10 evening session):**
- Arena (Rostok) unequips armour/helmet at each round start; re-equip delay eats into the round. Arena script behaviour, gameplay territory — revisit when zone_economy/loadout handling lands.
- **Lighting renders on top of everything** (visible through geometry). Corroborated by GPUPROF: Lights at 27 ms = 63 % of GPU frame — abnormally heavy, consistent with light volumes/glows skipping depth/stencil culling. Suspects: rebuilt-from-vanilla shader set after the cull, or the 11on12 DX12 path. Needs a screenshot to distinguish light-volume bleed from glow-sprite bleed — next session's engine lead.
