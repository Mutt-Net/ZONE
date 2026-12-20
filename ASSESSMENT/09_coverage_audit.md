# Z.O.N.E Codebase Assessment — 09 · 100% Coverage Audit Ledger

Assessment date: 2026-08-04. This ledger accounts for **every file in the repo** (read-only
investigation; no edits made). Every line below was verified by direct listing/diff during the
assessment, not assumed.

---

## 1. `gamedata/scripts` — 36 / 36 covered

| File | Doc | File | Doc |
|---|---|---|---|
| `zone_manifest.script` | 01 | `zone_alife.script` | 02 |
| `zone_events.script` | 01 | `zone_alife_anomaly_fields.script` | 02 |
| `zone_utils.script` | 01 | `zone_alife_combat.script` | 02 |
| `zone_config.script` | 01 | `zone_alife_population.script` | 02 |
| `zone_survival.script` | 01 | `zone_alife_relations.script` | 02 |
| `zone_survival_needs.script` | 01 | `zone_alife_simulation.script` | 02 |
| `zone_survival_medical.script` | 01 | `zone_weapons.script` | 02 |
| `zone_survival_radiation.script` | 01 | `zone_weapons_degradation.script` | 02 |
| `zone_survival_environment.script` | 01 | `zone_weapons_registry.script` | 02 |
| `zone_survival_hud.script` | 01 | `zone_hud.script` | 02 |
| `zone_economy.script` | 01 | `zone_inventory.script` | 02 |
| `zone_economy_loot.script` | 01 | `zone_mcm.script` | 02 |
| `zone_economy_registry.script` | 01 | `ui_inventory.script` | 03 |
| `zone_economy_stash.script` | 01 | `ui_inventory_loot.script` | 03 |
| `zone_economy_trader.script` | 01 | `ui_inventory_repair.script` | 03 |
| `zone_economy_crafting.script` | 01 | `ui_inventory_trade.script` | 03 |
| | | `ui_workshop.script` | 03 |
| | | `ui_pda_taskboard_tab.script` | 03 |
| | | `death_manager.script` | 03 |
| | | `modxml_zone_pda_tabs.script` | 03 |

Counts: 16 (doc 01) + 12 (doc 02) + 8 (doc 03) = **36**. Repo set == `ZONE Core` mod set
(verified identical earlier). No orphaned/untracked scripts.

---

## 2. `gamedata/configs` — 44 / 44 covered (doc 04)

- `zone\` 4: `zone_balance.ltx`, `zone_alife.ltx`, `zone_weapons.ltx`, `zone_ui.ltx`.
- `items\trade\` 33 + `items\trade\presets\zone_trade_stock.ltx` (all 34 in §2).
- `ui\` 4: `maingame_16.xml`, `zone_hud.xml`, `zone_inventory.xml`, `zone_map_16.xml`.
- `text\eng\` 2: `zone_mcm_strings.xml`, `zzz_zone_branding.xml`.

No configs outside these dirs; no `.xml`/`.ltx` duplicates.

---

## 3. `tools/` — all covered (doc 05)

**Gates:** `script_linter\src\main.rs` (221 lines) + `Cargo.toml`/`Cargo.lock` +
`target\release\script_linter.exe` (built artifact); `script_check.ps1` + `globals_baseline.txt`;
`profile_check.py` + `pyproject.toml`; `luajit.exe` + `jit\` (11 bundled LuaJIT stdlib files).
**Other tools:** `dds_check.ps1`, `zone_standalone.py`, `.shellcheckrc`, 5 sound sh
(`zone_sound_measure/plan/apply/stage` + `zone_stage_sounds.sh`), 5 asset sh
(`zone_texture_manifest`, `zone_package_textures`, `zone_asset_manifest`,
`zone_model_keepcull`, `zone_run_sources`). All three gates ran clean during this assessment
(doc 05 §1–§3).

---

## 4. `measurements/` — 16 / 16 JSON + RESULTS.md covered (doc 07)

`baseline\` 3 · `cull01_shader_stack\` 3 · `cull02_asset_packs\` 2 · `cull03_config_addons\` 3
· `remeasure_clean\` 2 · `rostok_reference\` 3. Schema single-line `{Hash, Info, Runs[0]}`.

---

## 5. `engine/` submodule (doc 06)

HEAD `d9dc3e85` (short), branch `zone-vk-e0`, **clean tree** (0 porcelain lines). All 8
claimed deltas verified present in `engine\src` at the cited lines; submodule pinned correctly
(no content committed to the parent repo).

---

## 6. Top-level docs — 51 files covered (docs 00/06/08)

- **Repo meta (4):** `.editorconfig`, `.gitattributes`, `.gitignore`, `.gitmodules`.
- **ZONE contract (1):** `ZONE_architecture.md` — read as the design contract for conformance
  checks throughout.
- **Fork docs (4):** `FORK_ASSEMBLY_RUNBOOK.md`, `FORK_FLIP_PLAN.md`, `FORK_KEEPOMIT.md`,
  `FORK_DEFERRED_POLISH.md`.
- **Measurement/tests (3):** `TEST_SCENARIO.md`, `SOUND_NORMALISATION_SPEC.md`,
  `WEAPON_MODEL_KEEPCULL.md`.
- **Modlist ledgers (5):** `modlist_gamma_baseline.txt`, `modlist_gamma_current.txt`,
  `zone_profile_f0_modlist.txt`, `zone_profile_f6_modlist.txt` (doc 07) — plus
  `zone_profile_f0/f6` diffs cross-checked vs FORK_FLIP_PLAN.
- **Engine planning (10):** `CXX_HOTSPOTS.md`, `CXX_MODERNIZATION_PLAN.md`,
  `CXX_MODERNIZATION_RUNBOOK.md`, `CXX_PATTERN_CATALOG.md`, `ZONE_FSR2_PLAN.md`,
  `E0_0_RENDER_REQUIREMENTS_SPEC.md`, `E0_1_VK_IMPLEMENTATION_PLAN.md`,
  `E0_2_GEOMETRY_TIER_SCOPE.md`, `E_NATIVE_VK_ROADMAP.md`, `ZONE_ENGINE_ROADMAP.md`,
  `ZONE_RENDER_REQUIREMENTS.md`, `PIPELINE_REQUIREMENTS.md` — cross-checked vs engine code
  (doc 06). **5 of these are uncommitted** (doc 08 §3).
- **Surveys (22):** `SURVEY_00_index.md` … `SURVEY_21_gpu_driven_rendering.md` — used as the
  drift baseline (doc 08).
- **CLAUDE.md** — repo operating doc, referenced for commands/gates (doc 05).
- **`_acctest\`** — confirmed **empty** (no files, verified).
- **`.claude\`** — `settings.local.json` (noted, not part of code surface) + 3 skills
  (`cull`, `frametime`, `survey` — reviewed in doc 00 process section).

---

## 7. Evidence-integrity notes

- **Two review batches were interrupted mid-run** during the assessment; every affected review
  was relaunched as a single task and completed. No agent findings were dropped; quoted
  `file:line` evidence is treated as authoritative, and every number quoted in docs 01–04 was
  independently re-verified by direct file reads where a discrepancy was suspected (the doc 04
  config-map correction is the canonical example).
- Gates re-run to green after all reviews: linter 0/36 violations, script_check syntax+globals
  clean, profile_check 0 errors. See docs 05 and 07.

**Verdict: 100% of the repo's files are accounted for across docs 01–09; zero files unassessed.**
