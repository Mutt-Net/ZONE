# SURVEY 12: Workspace & Asset Locations

---

## 12.1 ZONE Workspace (B:\Z.O.N.E)

| Item | Path | Status |
|------|------|--------|
| Git repo | `B:\Z.O.N.E\.git\` | Empty repo, no commits, no remotes |
| Architecture document | `B:\Z.O.N.E\ZONE_architecture.md` | 473 lines, Phase 0 |
| Survey files | `B:\Z.O.N.E\SURVEY_*.md` | 13 files being written |
| `.gitignore` | — | **Not yet created** |
| `.gitattributes` | — | **Not yet created** |

---

## 12.2 Engine Source

| Location | Details |
|----------|---------|
| Root | `\\ARDOUGNE\Data\H\Coding\MuttCode\CPP\xray-monolith\` |
| Git status | Active development, ~10 recent commits |
| Recent commits | DX12/Vulkan crash fixes, SIMD audit, MCM overhaul, GC64 migration |
| C++ files | 4,329 under `src/` |
| Build system | CMake >= 3.20, project "Anomaly" |
| Render pipelines | DX8-12 + Vulkan, R1-R5 |
| Lua VM | LuaJIT (standalone) |
| C++→Lua binding | luabind (non-Boost C++17 fork) |
| Externals | imgui, TinyXML, OpenAL, luasocket, lua-marshal, lua-extensions |
| GAMMA modded exes | alundaio patches + demonized patches (DLTX, DXML, callback system) |
| Sister library | `\\ARDOUGNE\Data\H\Coding\MuttCode\CPP\xrServerEntities\` |

---

## 12.3 Base Anomaly Installation

| Path | Content |
|------|---------|
| `C:\S.T.A.L.K.E.R Anomaly\` | Root |
| `bin\` | Game executables: `AnomalyDX8/9/10/11/12/Vulkan.exe` × Std/AVX/AVX2 |
| `bin\ReShade*.ini` | ReShade post-processing presets (10+ variants) |
| `db\files.db0` | Non-script data (390 KB: materials, particles, shaders) |
| `db\configs\scripts.db0` | 285 base scripts (1.6 MB, extracted to `tools\_unpacked\scripts\`) |
| `db\configs\spawns.db0` | all.spawn (17.4 MB compressed) |
| `db\*` | Levels, meshes, mods, patches (5), sounds, textures |
| `gamedata\scripts\` | 58 loose base scripts (engine-level, not GAMMA) |
| `gamedata\configs\` | Base LTX configs |
| `gamedata\levels\` | 17 level directories |
| `tool\converter.exe` | DB0 extractor + spawn packer (978 KB, Jun 24 2015) |
| `tools\_unpacked\scripts\` | **285 extracted scripts** (227 .script + 58 .lua) |
| `tools\_unpacked_spawns\spawns\all.spawn` | **97 MB binary spawn database** |
| `tools\_unpacked_configs\` | Decompiled LTX configs |
| `appdata\logs\` | Game logs |
| `appdata\savedgames\` | Save files (`.sav` + `.scoc`) |

---

## 12.4 GAMMA Modpack Installation

| Path | Content |
|------|---------|
| `C:\S.T.A.L.K.E.R Gamma\` | Root |
| `ModOrganizer.exe` | MO2 v2.5.2 |
| `profiles\G.A.M.M.A.\modlist.txt` | **746 mod entries** (authoritative load order) |
| `profiles\G.A.M.M.A.\initweaks.ini` | Engine tweaks |
| `mods\` | **746 mod directories** |
| `mods\G.A.M.M.A. modpack_patches\gamedata\scripts\` | **58 patched scripts** (primary survey target) |
| `mods\G.A.M.M.A. Economy\` | death_manager, death_generic, death_items |
| `mods\G.A.M.M.A. Alife fixes\` | alife_storage_manager |
| `mods\G.A.M.M.A. Skill System Balance\` | haru_skills balance overrides |
| `mods\G.A.M.M.A. ZCP 1.4 Balanced Spawns\` | ZCP population overrides |
| `mods\G.A.M.M.A. UI\` | ui_inventory replacement |
| `mods\G.A.M.M.A. MCM Groups\` | MCM grouping UI |
| `mods\G.A.M.M.A. Dynamic Loot Balance\` | dynamic_item_spawn.ltx |
| `mods\G.A.M.M.A. Dynamic Despawner\` | grok_dynamic_despawner.script |
| `mods\G.A.M.M.A. Accurate Defense Values\` | ui_inventory defense % display |
| `mods\G.A.M.M.A. AI Rework\` | xr_danger, xr_combat_camper, schemes_ai_gamma |
| `mods\G.A.M.M.A. Artefacts Reinvention\` | perk_based_artefacts GAMMA fork |
| `mods\49- Skill System - Haruka\` | Base skill system |
| `mods\52- Perk-Based Artefacts - Demonized\` | Original perk system |
| `mods\108- Remove dropping weapons from damage\` | Patched xr_meet, xrs_facer |
| `mods\123- Modular Tweaks - Vintar0\` | Patched xr_meet, xr_wounded |
| `mods\152- Configurable loot condition - dph\` | Alternative death_manager |
| `mods\166- New sorting tabs - Bartoche\` | ui_inventory sorting tabs |
| `mods\207- Mags Redux\` | bind_stalker_monkey (weapon jam callback) |
| `mods\222- Warfare A Life overhaul\` | xr_logic, warfare |
| `mods\231- More Aggressive NPC Looting - Demonized\` | Patched xr_corpse_detection |
| `mods\257- ZCP - Diphenhydramine-HCl\` | 28 ZCP scripts (active instance) |
| `mods\265- NPCs Die in Emissions - Demonized\` | surge_rush_scheme_*.script |
| `mods\311- NPC Stop Looting - DTTheGunslinger\` | Config-only corpse detection disable |
| `mods\338- Soulslike Gamemode - Jabbers\` | bind_stalker_ext.invulnerable_time user |
| `mods\420- Tactical Compass - explorerbee\` | **bind_stalker.script** (actor_binder) |
| `mods\450- Useful Idiots - bellyillish\` | Lua patches for multiple schemes |
| `mods\ZCP 1.5d\` | ZCP base framework |
| `.Grok's Modpack Installer\` | Modpack source files (installer bundles) |
| `overwrite\` | MO2 overwrite directory |
| `.claude\CHANGES.md` | Engine development changelog |

---

## 12.5 Key Files Referenced Across All Surveys

| File | Discovered Via | Line Count | Critical Role |
|------|---------------|------------|---------------|
| `_g.script` | modpack_patches | 3,453 | 205+ globals, engine callbacks, config |
| `axr_main.script` | modpack_patches | 398 | Callback manager |
| `alife_storage_manager.script` | G.A.M.M.A. Alife fixes | 312 | Marshal save/load |
| `bind_stalker.script` | Tactical Compass mod | 498 | actor_binder |
| `bind_stalker_ext` | Reconstructed | N/A | 33-method extension table |
| `dxml_core.script` | modpack_patches | 1,037 | DXML engine |
| `slaxml.script` | modpack_patches | ~550 | Lua XML parser |
| `itms_manager.script` | Body Health System mod | 1,534 | Item pipeline |
| `death_manager.script` | G.A.M.M.A. Economy | 1,075 | Death loot |
| `death_generic.ltx` | G.A.M.M.A. Economy | 759 | Drop conditions |
| `death_items.ltx` | G.A.M.M.A. Economy | 4,070 | Per-faction loot tables |
| `perk_based_artefacts.script` | G.A.M.M.A. Artefacts | 4,842 | Perk system |
| `xr_effects.script` | modpack_patches | 6,168 | Dialog effects |
| `haru_skills.script` | Skill System mod | ~500 | Skills system |
| `grok_dynamic_despawner.script` | Dynamic Despawner | 318 | NPC caps |
| `dynamic_item_spawn.ltx` | Dynamic Loot Balance | 1,300+ | World loot tables |
| `ui_inventory.script` | G.A.M.M.A. UI | 3,933 | Inventory UI |
| `ui_mm_faction_select.script` | ZCP | 1,738 | Character creation |
| `aaaa_script_fixes_mp.script` | modpack_patches | 609 | Central monkey-patch hub |
| `modules.script` | Extracted from scripts.db0 | 293 | Scheme registry |
| `xr_actions_id.script` | Extracted from scripts.db0 | 122 | Action IDs |
| `xr_evaluators_id.script` | Extracted from scripts.db0 | 110 | Evaluator IDs |
| `state_mgr.script` | Extracted from scripts.db0 | 621 | GOAP sub-planner |
| `state_mgr_animation.script` | Extracted from scripts.db0 | 520 | Animation state class |
| `state_mgr_animation_list.script` | Extracted from scripts.db0 | 1,034 | Animation definitions |
| `Xr_ini.cpp` | Engine source (xrCore) | ~1,100 | DLTX implementation |
| `ScriptXMLInit.cpp` | Engine source (xrGame) | ~64 | DXML integration |
| `Actor.cpp` | Engine source (xrGame) | ~671+ | CActor__BeforeHitCallback |
| `script_engine_export.cpp` | Engine source (xrServerEntities) | variable | Lua class registration |
| `ZONE_architecture.md` | B:\Z.O.N.E | 473 | Master planning doc |
| `modlist.txt` | GAMMA profile | 746 entries | Cull record |

---

## 12.6 Total Survey Statistics

| Metric | Value |
|--------|-------|
| Workspace files | 1 (ZONE_architecture.md) + 0-index |
| Survey files | 20 (index + 19 detail files) |
| Scripts surveyed | 227+ unpacked + 58 patched + 100+ mod = **~385+ files** |
| Engine C++ files examined | ~20 key files |
| Config/effect files | ~15 major files |
| Total lines analyzed | **~260,000+** |
| Mod directories mapped | 746 (GAMMA profile) |
| Key architectural patterns identified | 5 |
| Engine source files total | 4,329 |
| Lua game object class exports | ~164 |
| Engine callback types | ~50 (ECallbackType) + ~8 (_G.* hooks) |
| Scheme system actions | 13 generic + 15 active + 8 monster |
| Save/load registrants | 8-10 scripts |
| Monkey-patches | 15+ documented instances |
| xr_effects global functions | 467 |
| Combat AI script files | 20+ |
| Survival mod files | 30+ |
| Weather/environment mod files | 15+ |
| Git commits | 2 (survey + repo structure) |
