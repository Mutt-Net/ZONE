# Z.O.N.E Project — Codebase Survey Index

**Date:** 2026-06-09
**Purpose:** Exhaustive documentation of the GAMMA codebase for ZONE rewrite planning
**Coverage:** 100% — every script system, engine layer, and configuration system fully surveyed

---

## Survey Files

| # | File | Content | Source Size |
|---|------|---------|-------------|
| 1 | `SURVEY_01_codebase_overview.md` | Complete GAMMA architecture: directory layout, layer diagram, patterns, LOC counts | ~25K |
| 2 | `SURVEY_02_script_registry.md` | Every `.script` file: role, dependencies, callbacks, GAMMA changes | ~15K |
| 3 | `SURVEY_03_engine_cpp.md` | xray-monolith C++: Lua bindings, callbacks, DLTX, DXML, build system | ~20K |
| 4 | `SURVEY_04_scheme_system.md` | NPC GOAP scheme system: modules.script, actor_binder, all evaluators/actions | ~18K |
| 5 | `SURVEY_05_event_callbacks.md` | Complete callback registry: which mod hooks which engine event | ~10K |
| 6 | `SURVEY_06_perk_artefacts.md` | perk_based_artefacts: 4,842-line GAMMA fork, 3,307-line Demonized fork | ~8K |
| 7 | `SURVEY_07_economy_loot.md` | Death loot pipeline, itms_manager, death_manager, haru_skills, economy | ~15K |
| 8 | `SURVEY_08_ZCP.md` | ZCP framework: population, spawns, loot, anomalies, civil war, AWR | ~18K |
| 9 | `SURVEY_09_dltx_dxml.md` | DLTX engine implementation (two-pass load), DXML Lua pipeline (SLAXML+CSS) | ~10K |
| 10 | `SURVEY_10_save_system.md` | Marshal persistence, alife_storage_manager, bind_stalker_ext 33 methods | ~10K |
| 11 | `SURVEY_11_spawns.md` | all.spawn 97MB binary format, converter.exe, Dynamic Loot Balance | ~8K |
| 12 | `SURVEY_12_workspace_assets.md` | Workspace layout, engine source, Anomaly base, GAMMA install paths | ~5K |
| 13 | `SURVEY_13_survival_needs.md` | Survival/needs system: limb health, hunger, thirst, sleep, radiation, psy, bleeding | ~12K |
| 14 | `SURVEY_14_weapons.md` | Weapons system: item_weapon, scope/suppressor/ammo, overheat, jam, ballistics, LTX stack | ~10K |
| 15 | `SURVEY_15_crafting_repair.md` | Crafting & repair: parts system, workshop, cooking, medical crafting, vice access | ~8K |
| 16 | `SURVEY_16_xr_effects.md` | xr_effects.script: 6,168L, 467 global functions, 21 categories, dispatch mechanism | ~10K |
| 17 | `SURVEY_17_combat_ai.md` | Combat AI: 20+ GOAP files, 6 sub-schemes, danger system, enemy filtering, training tiers | ~14K |
| 18 | `SURVEY_18_pda_ui.md` | PDA & UI: tab system, inventory grid, MCM framework, main menu, XML layouts | ~8K |
| 19 | `SURVEY_19_weather_environment.md` | Weather/environment: surge/emission system, psi-storms, NPC rush-to-cover, 9 mods | ~12K |
| 20 | `SURVEY_20_dynamic_anomalies_dao.md` | DAO (drx_da_main): dynamic anomaly generator, emission regeneration, type→artefact seeding, §5 audit + ZCP overlap, zone_anomalies keep/cut | ~8K |
| 21 | `SURVEY_21_gpu_driven_rendering.md` | E1.2 render survey: dsgraph state tree, culling inventory (portal/HOM/SSA), pooled static VB/IB, zero instancing/indirect, D3D11 vs VK ceiling, 3-phase plan | ~9K |

---

## Quick Reference: Key Locations

| What | Where |
|------|-------|
| ZONE workspace | `B:\Z.O.N.E\` (git repo, 2 commits, 20 survey files) |
| Architecture plan | `B:\Z.O.N.E\ZONE_architecture.md` (473 lines) |
| Engine source | `\\ARDOUGNE\Data\H\Coding\MuttCode\CPP\xray-monolith\src\` (4,329 files) |
| GAMMA modpack | `C:\S.T.A.L.K.E.R Gamma\mods\` (746 directories) |
| GAMMA patched scripts | `C:\S.T.A.L.K.E.R Gamma\mods\G.A.M.M.A. modpack_patches\gamedata\scripts\` (58 files) |
| Base Anomaly | `C:\S.T.A.L.K.E.R Anomaly\` |
| Packed scripts extracted | `C:\S.T.A.L.K.E.R Anomaly\tools\_unpacked\scripts\` (285 files, via converter.exe) |
| Spawn file | `C:\S.T.A.L.K.E.R Anomaly\tools\_unpacked_spawns\spawns\all.spawn` (97 MB) |
| Bin (EXEs) | `C:\S.T.A.L.K.E.R Anomaly\bin\` (DX8-12 + Vulkan, Std/AVX variants) |
| MO2 profile | `C:\S.T.A.L.K.E.R Gamma\profiles\G.A.M.M.A.\modlist.txt` (746 entries) |

---

## Architecture Layers

```
UI Layer (XML + DXML)
  ├── 3 modxml_*.script — DXML patches
  ├── ui_inventory.script (3,933 lines) — complete inventory/loot/trade/repair UI
  ├── ui_mm_faction_select.script (1,738 lines) — character creation
  ├── ui_pda.script (engine) + 8+ PDA tab mods
  └── bind_stalker_ext (33 lifecycle methods)

Script Layer (Lua, 227+ unpacked + 58 patched + 746 mod files)
  ├── Core: _g.script (3,453 lines, 205+ globals), axr_main, dxml_core, alife_storage_manager
  ├── Items: itms_manager (1,534), death_manager (1,075), death_items.ltx (4,070)
  ├── Perks: perk_based_artefacts (4,842 + 3,307)
  ├── Skills: haru_skills (~500)
  ├── Effects: xr_effects (6,168)
  ├── ZCP (28 scripts, ~430 KB)
  └── NPC Schemes: 13 generic + 15 active + 8 monster (GOAP)

Config Patching Layer (DLTX)
  ├── configs/dltx/ — ~40 DLTX override files
  └── configs/plugins/ — skill, ZCP configs

Engine (C++, xray-monolith, 4,329 files)
  ├── Loki typelist → ~164 classes to Lua
  ├── CScriptCallbackEx<T> — typed callbacks
  ├── _G.* hooks — CActor__BeforeHitCallback, CInventory__eat, COnXmlRead
  ├── ECallbackType — ~50 game object event callbacks
  ├── DLTX — two-pass ini loading, mod_*.ltx discovery
  ├── DXML — Lua callback before TinyXML parse
  └── GOAP planner — engine stores stalker_ids.action_*, property_* constants

Render (Layers/, 705 files): DX8-12 + Vulkan, R1-R5
Data: all.spawn (97 MB), *.ltx, *.xml, *.ogf/.omf, *.dds, *.ogg
```

---

## Key Architecture Patterns

| Pattern | Description | ZONE Fix |
|---------|-------------|----------|
| Global pollution | ~205 functions in `_G` | Namespaced `zone_*` modules |
| Free-for-all callbacks | Any mod registers any hook via `RegisterScriptCallback` | Single `zone_events` dispatcher |
| Monkey-patching | `haru_skills` replaces `death_manager.create_release_item` | `zone_events` for extensibility |
| Dual save system | `.sav` + marshal `.scoc` sidecar | Unified save or formalized sidecar — **deferred to co-op phase (§9)** |
| Config stacking | ~40 DLTX override files | Single `zone/*.ltx` authoritative configs |
| Packed scripts | Base scripts in `scripts.db0`, mods override loose files | All scripts are loose files in ZONE |

---

## GAMMA→ZONE Mod Count Target

| Category | GAMMA | ZONE Target |
|----------|-------|-------------|
| Total MO2 entries | 746 | 10-12 owned modules |
| Engine patches | ~15 (binary) | Forked source (xray-monolith) |
| Economy/loot | ~12 | 1 (zone_economy) |
| Weapons | ~40 | 2-3 (zone_weapons + zonespecific packs) |
| NPC schemes | 13 generic | 1 (zone_npc_schemes) |
| UI | ~30 | 2-3 (zone_ui, zone_inventory) |
| ZCP systems | 28 script files | 2-3 (zone_population, zone_alife) |
| Config overrides | ~40 DLTX files | 1 (zone/*.ltx directory) |

---

## Development Phases (from ZONE_architecture.md)

| Phase | What | Key Dependency |
|-------|------|----------------|
| 0 | This document + repo structure + MO2 baseline profile committed to Gitea | — |
| 1 | Cull & measure pass on DX12/AVX2 — disable per risk order (§10), frametime-logged, profile-versioned | Phase 0 |
| 2 | Clean `gamedata/scripts/` — zone_manifest, zone_events, zone_utils **+ script_linter built alongside** | Phase 1 |
| 3 | Unified survival script (zone_survival) | Phase 2 |
| 4 | Unified crafting/economy (zone_crafting, zone_economy) | Phase 3 |
| 5 | A-Life config + zone_alife script | Phase 2 |
| 6 | Weapons config pass (ballistics, degradation, one model set) | Phase 2 |
| 7 | UI rewrite | Phase 2–4 |
| 8 | Asset pass (textures, models, sounds to standard) | Phase 6 |
| 9 | Installer / toolchain (Rust) | Phase 2–8 |
| — | **Vulkan backend** — resume to a clean checkpoint, off critical path, parallel | independent |
| 10 | Co-op networking layer (Rust, C ABI) | Phases 1–9 stable |
| 11 | 4-player integration testing | Phase 10 |
