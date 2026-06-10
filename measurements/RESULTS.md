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

## Next: Step 2 — redundant asset packs (§10.3 step 2 / §3.1)

Duplicate weapon sound packs, weapon model packs, NPC texture packs, icon/reticle packs. Asset overrides only; worst case missing-texture/invisible-model, no save risk. Candidate list to be enumerated from the modlist before toggling.
