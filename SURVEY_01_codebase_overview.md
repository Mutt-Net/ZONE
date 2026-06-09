# SURVEY 01: GAMMA Codebase Overview

## 1.1 Physical Layout

### ZONE Workspace (B:\Z.O.N.E)
```
B:\Z.O.N.E/
├── .git/                      # Fresh empty repo (no commits, no remotes)
├── ZONE_architecture.md       # 473-line master planning document
├── SURVEY_00_index.md
├── SURVEY_01_codebase_overview.md
├── SURVEY_02_script_registry.md
├── SURVEY_03_engine_cpp.md
├── SURVEY_04_scheme_system.md
├── SURVEY_05_event_callbacks.md
├── SURVEY_06_perk_artefacts.md
├── SURVEY_07_economy_loot.md
├── SURVEY_08_ZCP.md
├── SURVEY_09_dltx_dxml.md
├── SURVEY_10_save_system.md
├── SURVEY_11_spawns.md
└── SURVEY_12_workspace_assets.md
```

### Engine Source (xray-monolith)
```
\\ARDOUGNE\Data\H\Coding\MuttCode\CPP\xray-monolith/
├── CMakeLists.txt             # CMake 3.20+, project "Anomaly"
├── CMake/                     # 19 CMake module files
├── Externals/                 # luabind (non-Boost C++17), LuaJIT, lua-marshal,
│                              # luasocket, imgui, TinyXML, OpenAL, fastdelegate
├── src/                       # 4,329 C/C++ files
│   ├── xrGame/                # 2,704 files — gameplay, AI, weapons, UI, scripting bindings
│   ├── xrServerEntities/      # 162 files — server objects, script engine exports
│   ├── xrCore/                # 195 files — CInifile, DLTX, string ops, FS
│   ├── xrEngine/              # 194 files — application, device, console, input
│   ├── Layers/                # 705 files — DX9/10/11/12, Vulkan renderers
│   ├── xrPhysics/             # 151 files — ODE physics wrapper
│   ├── xrSound/               # 41 files — OpenAL
│   ├── xrCDB/                 # 26 files — collision database
│   ├── xrNetServer/           # 20 files — network server
│   ├── xrCPU_Pipe/            # 15 files — CPU SIMD pipeline
│   ├── xrParticles/           # 16 files — particle system
│   └── xrXMLParser/           # 4 files — TinyXML wrapper + DXML hook
├── gamedata/                  # Packaged scripts, configs
├── sdk/                       # SDK includes
├── docs/                      # DXML.md, README
└── compressor/                # Data compression tool
```
Git: active development, ~10 recent commits (DX12/Vulkan fixes, SIMD audit, MCM overhaul).

### GAMMA Modpack (C:\S.T.A.L.K.E.R Gamma)
```
C:\S.T.A.L.K.E.R Gamma/
├── ModOrganizer.exe
├── profiles/G.A.M.M.A./       # 746-entry modlist.txt (the cull record)
├── mods/                      # 746 directories
│   ├── G.A.M.M.A. modpack_patches/    # 58 patched scripts (survey target)
│   ├── G.A.M.M.A. Economy/            # death_manager, death_generic/death_items
│   ├── G.A.M.M.A. Alife fixes/        # alife_storage_manager
│   ├── G.A.M.M.A. Skill System Balance/ # haru_skills balance
│   ├── G.A.M.M.A. ZCP 1.4 Balanced Spawns/ # ZCP population override
│   ├── G.A.M.M.A. UI/                 # ui_inventory replacement
│   ├── 49- Skill System - Haruka/     # Base skill mod
│   ├── 52- Perk-Based Artefacts/      # 4,842-line perk system
│   ├── 231- More Aggressive NPC Looting/
│   ├── 257- ZCP/                      # 28 scripts
│   ├── 420- Tactical Compass/         # bind_stalker.script (actor_binder)
│   └── ...
├── overwrite/
└── .claude/                   # Engine dev changelog
```

### Base Anomaly (C:\S.T.A.L.K.E.R Anomaly)
```
C:\S.T.A.L.K.E.R Anomaly/
├── bin/                       # EXEs: DX8/DX9/DX10/DX11/DX12/Vulkan × Std/AVX
├── db/                        # Packed databases
│   ├── files.db0              # Non-script data (materials, particles, shaders)
│   ├── configs/scripts.db0    # 285 base scripts (extracted via converter.exe)
│   └── ... (levels, meshes, textures, sounds)
├── gamedata/                  # Loose scripts (58 base .script), configs, levels
├── tools/
│   ├── converter.exe          # DB0 extractor + spawn packer/unpacker
│   ├── _unpacked/scripts/     # 285 extracted base scripts (227 .script + 58 .lua)
│   ├── _unpacked_spawns/spawns/all.spawn  # 97 MB binary
│   └── _unpacked_configs/     # Decompiled LTX
└── appdata/                   # Logs, saves, shader cache
```

---

## 1.2 Layer Diagram

```
┌─────────────────────────────────────────────────────────────┐
│                     GAMMA MODPACK                            │
│          (746 MO2 entries, ~310 unique mods)                 │
├─────────────────────────────────────────────────────────────┤
│                                                              │
│   ┌─────────────────────────────────────────────────────┐   │
│   │  UI Layer (XML + DXML + Lua)                       │   │
│   │  ├── Base UI XMLs — inventory, PDA, dialogs, MCM  │   │
│   │  ├── 3 modxml_*.script — DXML patches             │   │
│   │  ├── ui_inventory.script (3,933L) — Full inventory│   │
│   │  ├── ui_mm_faction_select.script (1,738L)         │   │
│   │  ├── 8+ PDA tab mods (glitched, taskboard, NPC)   │   │
│   │  └── bind_stalker_ext — 33 actor binder hooks     │   │
│   └─────────────────────────────────────────────────────┘   │
│                                                              │
│   ┌─────────────────────────────────────────────────────┐   │
│   │  Script Layer (Lua)                                 │   │
│   │                                                     │   │
│   │  Core Utility (6 files, ~6,500 lines)              │   │
│   │  ├── _g.script (3,453L) — 205+ globals             │   │
│   │  ├── axr_main.script (398L) — Callback manager      │   │
│   │  ├── dxml_core.script (1,037L) — DXML engine        │   │
│   │  ├── alife_storage_manager.script (312L) — Save    │   │
│   │  ├── callbacks_gameobject.script (523L)             │   │
│   │  └── aaaa_script_fixes_mp.script (609L) — Patches  │   │
│   │                                                     │   │
│   │  Gameplay Systems                                   │   │
│   │  ├── itms_manager.script (1,534L) — Item pipeline  │   │
│   │  ├── death_manager.script (1,075L) — Death loot    │   │
│   │  ├── death_generic.ltx (759L) + death_items.ltx (4,070L) │
│   │  ├── haru_skills.script (~500L) — Skill system     │   │
│   │  ├── perk_based_artefacts.script (4,842L) — Perks  │   │
│   │  ├── xr_effects.script (6,168L) — Dialog effects   │   │
│   │  ├── dynamic_item_spawn.ltx (1,300+L) — Loot       │   │
│   │  └── bind_awr.script — Workshop repair             │   │
│   │                                                     │   │
│   │  ZCP Framework (28 scripts, ~430 KB)                │   │
│   │  ├── smr_pop.script — Population control            │   │
│   │  ├── smr_spawn_template.script — Spawn templates   │   │
│   │  ├── smr_loot.script — Extra loot system           │   │
│   │  ├── bind_anomaly_field.script — Dynamic anomalies │   │
│   │  ├── smr_civil_war.script — Civil war mode          │   │
│   │  ├── game_setup.script — Random world items        │   │
│   │  └── sim_board.script — Smart terrain registry     │   │
│   │                                                     │   │
│   │  NPC Scheme System (GOAP)                           │   │
│   │  ├── modules.script (293L) — Scheme registry        │   │
│   │  ├── xr_logic.script — Scheme activation            │   │
│   │  ├── xr_corpse_detection.script — Corpse looting   │   │
│   │  ├── xr_combat_camper.script — Combat behavior     │   │
│   │  ├── xr_danger.script — Danger perception          │   │
│   │  ├── xrs_facer.script — Melee/punch               │   │
│   │  ├── xr_meet.script — NPC meetings/talk           │   │
│   │  ├── xr_wounded.script — Wounded behavior          │   │
│   │  ├── xr_gather_items.script — Item gathering       │   │
│   │  └── state_mgr.script (621L) + anim layers (~1,500L) │
│   └─────────────────────────────────────────────────────┘   │
│                                                              │
│   ┌─────────────────────────────────────────────────────┐   │
│   │  Config Layer (DLTX)                                │   │
│   │  ├── ~40 DLTX override files in configs/dltx/      │   │
│   │  ├── configs/items/settings/ — Economy configs     │   │
│   │  ├── configs/plugins/ — Skill + ZCP configs        │   │
│   │  └── configs/ui/ — UI layouts                      │   │
│   └─────────────────────────────────────────────────────┘   │
│                                                              │
├─────────────────────────────────────────────────────────────┤
│                   MODDED EXES ENGINE                         │
│              (xray-monolith fork)                            │
├─────────────────────────────────────────────────────────────┤
│                                                              │
│   Lua Integration (src/xrGame + src/xrServerEntities)       │
│   ├── Loki Typelist → ~164 C++ classes to Lua               │
│   ├── CScriptCallbackEx<T> — typed function callbacks       │
│   ├── _G.* hooks — CActor__BeforeHitCallback, CInventory__eat│
│   └── ECallbackType — ~50 game object event callbacks       │
│                                                              │
│   Config Systems (src/xrCore)                                │
│   ├── CInifile::Load() — Two-pass DLTX loading              │
│   │   └── Auto-discovers mod_<name>_*.ltx files             │
│   └── DXML — XMLLuaCallback() before TinyXML parse          │
│                                                              │
│   Game Logic (src/xrGame, 2,704 files)                      │
│   ├── Actor — movement, health, inventory, hit callbacks    │
│   ├── Weapons — firing, jamming, attachments, ammo          │
│   ├── AI/GOAP — NPC planner, 37+ engine action IDs          │
│   ├── UI — inventory, PDA, dialogs, HUD                    │
│   ├── Server entities — ALife sim, 48 CSE_* classes         │
│   └── Physics — collision, joints, ragdolls                 │
│                                                              │
│   Render (Layers/, 705 files)                                │
│   └── DX8/DX9/DX10/DX11/DX12/Vulkan × R1/R2/R3/R4/R5       │
│                                                              │
├─────────────────────────────────────────────────────────────┤
│                      ASSET LAYER                             │
├─────────────────────────────────────────────────────────────┤
│   all.spawn (97 MB) — 17 levels × spawn points, NPCs, items │
│   *.ltx — weapon, item, artifact, faction, economy configs  │
│   *.xml — UI layouts, dialogs, localization strings         │
│   *.ogf/*.omf — 3D models and skeletal animations           │
│   *.dds — textures (BC7, 2048×2048 standard)               │
│   *.ogg — sounds                                            │
└─────────────────────────────────────────────────────────────┘
```

---

## 1.3 Five Key Architecture Patterns

### Pattern 1: Global Function Pollution
GAMMA places ~205 utility functions in `_G` (Lua global table). Any script can call any function without import. This is convenient but:
- No dependency tracking
- No namespace isolation
- Every global lookup hits Lua VM's global table
- **ZONE fix**: Namespace into `zone_utils`, `zone_math`, `zone_items`, `zone_level`, `zone_config`

### Pattern 2: Free-for-All Callback Registration
Any mod can call `RegisterScriptCallback("actor_on_before_hit", handler)` and hook into hit processing. `axr_main` dispatches in priority order, but:
- Registration order is MO2 load-order dependent
- Any mod can process or cancel any event
- Debugging requires checking 10+ handlers
- **ZONE fix**: Single `zone_events` dispatcher owns ALL registrations

### Pattern 3: Monkey-Patching
- `haru_skills` replaces `death_manager.create_release_item`
- `dxml_core` replaces `_G.RegisterScriptCallback`
- `_g.script` adds methods to `ini_file` metatable
- `aaa_script_fixes_mp.script` replaces functions in 10+ mods
- **ZONE fix**: `zone_events` dispatcher + extension points instead of replacement

### Pattern 4: Dual Save System
GAMMA uses both engine binary packets AND marshal `.scoc` sidecar files:
- `.sav` — core engine state (positions, inventory, health)
- `.scoc` — marshal-encoded Lua state (skill levels, mode flags, quest progress)
- Risk: `.scoc` can desync from `.sav`, silently loses data if missing
- **ZONE fix**: Merge into single file or formalize the sidecar contract with checksums — **decision deferred to the co-op phase (Phase 10, §9)**, since co-op's event-sourced/join-replay model drives the choice. Until then, keep the dual save as-is and only namespace the marshal keys.

### Pattern 5: Config Stacking via DLTX
~40 addons exist purely to override LTX values via DLTX:
- Each provides a `mod_*_dltx.ltx` or file in `configs/dltx/`
- Load order is alphabetical (MO2 VFS merged view)
- Debugging which value wins requires checking all 40 files + base
- **ZONE fix**: Single `zone/*.ltx` directory: `zone_weapons.ltx`, `zone_balance.ltx`, `zone_alife.ltx`, `zone_ui.ltx`

---

## 1.4 Total Lines of Code Surveyed

| Category | Files | Lines | Source |
|----------|-------|-------|--------|
| Core scripts (_g, axr_main, alife_storage, dxml_core, callbacks_gameobject) | 6 | ~6,500 | modpack_patches |
| Items/economy (itms_manager, death_manager, death_generic, haru_skills) | 7 | ~9,000 | modpack_patches + mods |
| Perk system (perk_based_artefacts + variants) | 5 | ~8,000 | mods |
| Effects (xr_effects) | 1 | 6,168 | mods |
| ZCP framework | 28 | ~15,000 (est.) | mods |
| NPC schemes + state_mgr + anim | 10+ | ~8,000 | extracted base scripts |
| UI scripts (inventory, faction select, fixes) | 4 | ~6,500 | mods |
| Engine C++ (key files) | 20 | ~50,000 | xray-monolith source |
| Configs (death_items, death_generic, spawn templates) | 8 | ~25,000 | mods + unpacked |
| All extracted base scripts (scripts.db0) | 227 | ~30,000 | unpacked via converter |
| Unlocalizer (Lua) | 58 | ~2,000 | base Anomaly |
| **Total** | **~360+** | **~158,000+** | all sources |

---

## 1.5 GAMMA→ZONE System Mapping

| GAMMA System | ZONE Replacement | Phase |
|--------------|-----------------|-------|
| _g.script (205 globals) | zone_utils, zone_math, zone_config, zone_level, zone_items | 3 |
| axr_main callback manager | zone_events dispatcher | 4 |
| itms_manager + death_manager | zone_economy (single module) | 3-4 |
| perk_based_artefacts | zone_artefacts (config-driven, no 100+ perk tables) | 3 |
| haru_skills | zone_skills (rewrite: event-driven via zone_events, config XP curves, no death_manager monkey-patch) | 3-4 |
| 40 DLTX balance files | zone/*.ltx (5-6 authoritative files) | 5 |
| ZCP population + spawn templates | zone_alife + zone_population | 5 |
| ZCP civil war | CUT (not in ZONE design) | 2 |
| ZCP dynamic anomaly fields + Pulse | zone_alife (anomaly_fields.script) | 3 |
| Demonized DAO (mod 234, drx_da_main) | zone_anomalies (separate module) | 3 |
| ZCP loot (stash/NPC extra) | zone_economy (merged) | 3 |
| bind_stalker_ext (33 hooks) | zone_actor (consolidated) | 3 |
| bind_stalker.script (actor_binder) | zone_actor_binder | 3 |
| DLTX engine patch | Keep (zero-cost when unused) | 1 |
| DXML engine patch | Keep (UI modding essential) | 1 |
| all.spawn binary | Keep, do not touch until Phase 10 | 10 |
| ReShade | Evaluate asset standards, keep or replace | 6 |
