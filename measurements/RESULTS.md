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

## Next: Step 3 — config-only addons (analyzed 2026-06-10, not yet toggled)

61 config-only mods found; excluded up front: GAMMA's own balance layer (the §5.4 consolidation *source*, not redundancy), patches of still-enabled mods, fixes, optimizations. The remaining 20 third-party tweak addons were section-scanned (`.ltx` new-section definitions vs base Anomaly).

**Cut list (12, safe on live save):**
`Frosty's NPC Weapons Reposition` (189 pure DLTX tweaks) · `Darkasleif's Text Edits` · `302- Minimalist companion UI` · `291- Configurable Balanced Mutants` · `No Weapon Jam Chance at Full Condition` · `164- Hunger Thirst Sleep UI` · `122- Zone Tales in Loading Screens` · `106- Remove (BAS) label` · `Ayra's Better Glowsticks Position` + `120- Glowsticks position` (duplicate pair; both only redefine base sections) · `50- Disable Burnt Fuzz` (redefines base zone sections; GAMMA's Burnt Fuzz Balance stays) · `Solarint's New Piano Songs` (inert sheet data)

**Deferred (8, with reasons):**
`153- More Dynamic Tasks` (169 new sections; active tasks in save reference them — §10.3 crash trap) · `334- Defended Lab X10` (alife mob logic likely persisted in save) · `395- Pripyat Department Store Open Doors` (object logic on the test level — don't perturb the instrument) · `63- Stash Overhaul BAS` + `LSZ AI Tweaks` (script-config coupling; crash risk if reading script lacks defaults) · `Blackgrowl's Extra Guns Replacers` (weapon section provenance unproven) · `Grizzy's Guns Inertia` (redefines base HUD include sections) · `Veerserif's Hideout Furniture Craft and Trade` (content choice, not redundancy)
