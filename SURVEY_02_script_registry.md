# SURVEY 02: Complete Script Registry

All `.script` files across GAMMA modpack_patches, base Anomaly (unpacked), and major mods.

---

## 2.1 GAMMA modpack_patches (58 Scripts)

From `C:\S.T.A.L.K.E.R Gamma\mods\G.A.M.M.A. modpack_patches\gamedata\scripts\`:

```
aaaa_script_fixes_mp.script     609L  Central monkey-patch hub (10+ mod fixes)
arma_ammo_belt.script                 Ammo belt system
axr_main.script                 398L  Alundaio callback manager
axr_trade_manager.script              NPC trading/upgrade AI
bind_anomaly_field.script             Dynamic anomaly fields (ZCP)
bind_awr.script                 15,324B  Workshop repair (ZCP)
bind_stalker.script             498L  actor_binder (Tactical Compass)
callbacks_gameobject.script     523L  30+ engine→Lua callbacks
death_manager.script            1,075L  NPC death loot spawning
dxml_core.script                1,037L  DXML engine (SLAXML + DOM)
dynamic_item_spawn.ltx                Dynamic world loot tables
faction_expansions.script             Warfare faction profiles
game_setup.script                     World item randomizer (ZCP)
grok_dynamic_despawner.script   318L  NPC despawn system
haru_skills.script              ~500L  Skill system
itms_manager.script             1,534L  Item use/spawn/combine pipeline
item_weapon.script              1,059L  Scope attach/detach, ammo wheel, overheat
modxml_inject_keybinds.script         DXML: keybinding injection
modxml_lua_fatal_window.script        DXML: fatal error UI
modxml_test.script                    DXML: version string patch
perk_based_artefacts.script     4,842L  GAMMA fork (100+ perk tables)
pda.script                            PDA system (ZCP)
sim_board.script                      Simulation board (ZCP)
sim_squad_scripted.script             Simulation squads (ZCP)
slaxml.script                    ~550L  Pure-Lua XML parser
smart_terrain.script                  Smart terrain (ZCP)
smr_*.script                    18 files  ZCP population, loot, civil war, MCM
socket.lua                            149L  LuaSocket TCP (unused)
tasks_fetch.script                    Fetch tasks (ZCP)
ui_inventory.script              ~3,933L  Inventory UI
ui_mm_faction_select.script     1,738L  New game character creation
xr_corpse_detection.script      665L  NPC corpse looting scheme
xr_effects.script               6,168L  Dialog effects, rewards, cutscenes
```

---

## 2.2 Base Anomaly Scripts (Extracted from scripts.db0)

From `C:\S.T.A.L.K.E.R Anomaly\tools\_unpacked\scripts\` (285 files, 227 .script):

### Core System Files
```
_g.script                       3,453L  205+ globals, callbacks, inis, math, alife
axr_main.script                   398L  Callback manager (alundaio)
alife_storage_manager.script      312L  Marshal save/load system
callbacks_gameobject.script       523L  30+ engine→Lua callbacks
modules.script                    293L  Scheme module registry
xr_logic.script                    ~500L  Scheme activation/dispatch
xr_actions_id.script              122L  Action ID definitions
xr_evaluators_id.script           110L  Evaluator ID definitions
xr_conditions.script                     Condlist evaluation
xr_state.script                          State management
```

### NPC Scheme Scripts
```
xr_meet.script                    ~400L  NPC meeting/talk scheme
xr_wounded.script                 ~300L  Wounded NPC behavior
xr_danger.script                  ~500L  Danger perception scheme
xr_abuse.script                         Abuse scheme
xr_gather_items.script                  Item gathering scheme
xr_help_wounded.script                  Help wounded scheme
xr_corpse_detection.script       642L   Corpse looting scheme (base)
xrs_facer.script                        Melee/punch scheme
xrs_kill_wounded.script                 Kill wounded scheme
```

### Active Scheme Scripts
```
xr_walker.script                        Walker scheme
xr_remark.script                        Remark scheme
xr_cover.script                         Cover scheme
xr_sleeper.script                       Sleeper scheme
xr_camper.script                        Camper scheme
xr_combat.script                        Combat scheme
xr_death.script                         Death scheme
xr_hit.script                           Hit scheme
xr_combat_ignore.script                 Combat ignore scheme
xr_combat_zombied.script                Zombie combat scheme
xr_patrol.script                        Patrol scheme
xr_smartcover.script                    Smart cover scheme
xr_companion.script                     Companion scheme
xr_animpoint.script                     Animation point scheme
xr_reach_task.script                    Reach task scheme
```

### Monster Schemes
```
mob_remark.script, mob_walker.script, mob_combat.script,
mob_death.script, mob_jump.script, mob_home.script,
mob_trader.script, mob_trade.script
```

### State Manager
```
state_mgr.script                 621L   GOAP sub-planner
state_mgr_animation.script       520L   Animation state class
state_mgr_animation_list.script  1,034L  Animation definitions
state_mgr_action.script                Action implementations
state_mgr_animation_combat.script      Combat animations
state_mgr_animation_idle.script        Idle animations
```

### UI Scripts
```
ui_inventory.script                    Base inventory (overridden by GAMMA)
ui_pda.script                          Base PDA (NOT overridden)
ui_mm_main.script                      Main menu
ui_mm_faction_select.script            Base faction select (overridden by ZCP)
ui_customization.script                Character customization
ui_keybinding.script                   Keybinding UI
```

### Other Engine Scripts
```
bind_stalker.script                    Original actor_binder (overridden)
bind_heli.script                       Helicopter binder
bind_physic.script                     Physics object binder
bind_car.script                        Vehicle binder
bind_anomaly_field.script              Anomaly field binder
item_weapon.script                     Weapon item script
item_device.script                     Device item script
item_money.script                      Money item script
utils_ui.script                        UI utility functions
utils_item.script                      Item utility functions
utils_data.script                      Data utility functions
inventory_upgrades.script              Weapon/outfit upgrade system
trade_manager.script                   NPC trading AI
```

---

## 2.3 GAMMA Mod Scripts by Category

### Economy/Loot (12 mods)
| Script | Source Mod | Lines | Role |
|--------|-----------|-------|------|
| itms_manager.script | Body Health System | 1,534 | Item combine/use/spawn |
| death_manager.script | G.A.M.M.A. Economy | 1,075 | Death loot spawning |
| death_generic.ltx | G.A.M.M.A. Economy | 759 | Drop condition tables |
| death_items.ltx | G.A.M.M.A. Economy | 4,070 | Per-faction loot tables |
| death_outfits.ltx | G.A.M.M.A. Economy | ~500 | Outfit drop visuals |
| haru_skills.script | Skill System | ~500 | Skill/perk system |
| dynamic_item_spawn.ltx | Dynamic Loot Balance | 1,300+ | World loot positions |
| grok_dynamic_despawner.script | Dynamic Despawner | 318 | NPC cap/despawn |
| item_rewards.ltx | Economy | ~200 | Reward tables |
| craft.ltx | Economy | ~200 | Crafting recipes |
| parts.ltx | Economy | ~200 | Weapon parts |
| arty_container.ltx | Economy | ~100 | Artefact containers |

### Perk System (2 forks)
| Script | Source | Lines | Role |
|--------|--------|-------|------|
| perk_based_artefacts.script | GAMMA fork | 4,842 | 100+ perk tables, polled + event |
| perk_based_artefacts_mcm.script | GAMMA fork | ~200 | MCM config |
| perk_based_artefacts_item_properties.script | GAMMA fork | ~300 | Tooltip injection |
| perk_based_artefacts_bone_mapper.script | GAMMA fork | ~200 | 102 artefact→bone mappings |
| perk_based_artefacts.script | Demonized fork | 3,307 | Legacy variant |

### Effects/Quests
| Script | Source | Lines | Role |
|--------|--------|-------|------|
| xr_effects.script | Various | 6,168 | Dialog effects, rewards |
| xr_effects_anomaly.script | Engine | 6,157 | Base effects (included from) |

### ZCP Framework (28 scripts)
| Script | Size | Role |
|--------|------|------|
| smart_terrain.script | 60,269B | Smart terrain & gulag jobs |
| ui_mm_faction_select.script | 59,520B | Character creation |
| sim_squad_scripted.script | 48,900B | Squad management |
| pda.script | 35,504B | PDA system |
| tasks_fetch.script | 23,080B | Fetch tasks |
| bind_anomaly_field.script | 19,013B | Dynamic anomalies |
| game_setup.script | 16,028B | World item randomizer |
| smr_pop.script | 15,804B | Population control |
| bind_awr.script | 15,324B | Workshop repair |
| sim_board.script | 14,220B | Simulation board |
| smr_loot.script | 13,100B | Extra loot system |
| smr_civil_war.script | 8,382B | Civil war mode |
| faction_expansions.script | 6,738B | Faction profiles |
| smr_mutants_mcm.script | 3,548B | MCM mutant config |
| smr_stalkers_mcm.script | 3,807B | MCM stalker config |
| smr_spawn_template.script | 3,328B | Spawn templates |
| + 12 more smr_*.script files | various | MCM, utils, debug |

### Major UI Scripts
| Script | Source | Lines | Role |
|--------|--------|-------|------|
| ui_inventory.script | G.A.M.M.A. UI | 3,933 | Inventory/loot/trade/repair UI |
| ui_pda.script | Engine (not overridden) | ~2,000 | Base PDA |
| ui_pda_glitched_tab.script | ZCP | 971 | ZCP glitched tab |
| ui_pda_npc_tab.script | Engine + crash fix | ~800 | NPC info tab |
| ui_pda_taskboard_tab.script | PDA Taskboard | ~500 | Task board |
| ui_haru_skills.script | Skill System | ~500 | Skills UI |
| aaaa_script_fixes_mp.script | modpack_patches | 609 | Central monkey patches |

---

## 2.4 Callback Registration Map

| Engine Event | Registered By | Handler Function(s) |
|-------------|---------------|---------------------|
| `actor_on_init` | bind_stalker_ext | Multiple mods add to table |
| `actor_on_first_update` | itms_manager, alife_storage_manager, ZCP, bind_awr, game_setup | Initialize systems |
| `actor_on_update` | xr_effects, perk_based_artefacts, haru_skills, ZCP | Per-frame processing |
| `actor_on_before_hit` | _g.script (engine export), perk_based_artefacts, haru_skills | Hit processing |
| `actor_on_hit_callback` | bind_stalker_ext → xrs_facer, perk_based_artefacts | Post-hit effects |
| `actor_on_death_callback` | bind_stalker_ext | Death handling |
| `actor_on_item_use` | itms_manager, bind_stalker_ext | Item consumption |
| `actor_on_item_drop` | itms_manager, bind_stalker_ext | Item dropping |
| `actor_on_item_take` | bind_stalker_ext, game_setup | Item pickup |
| `npc_on_before_hit` | _g.script (engine export), haru_skills | NPC hit processing |
| `npc_on_death_callback` | xr_corpse_detection, smr_loot, bind_awr | Corpse looting + rewards |
| `monster_on_death_callback` | xr_corpse_detection, haru_skills | Monster loot + XP |
| `save_state` | alife_storage_manager, ZCP (8 scripts), haru_skills, bind_stalker_ext | State persistence |
| `load_state` | alife_storage_manager, ZCP (8 scripts), haru_skills, bind_stalker_ext | State restoration |
| `on_game_start` | axr_main (auto-discovery), alife_storage_manager | Initialization |
| `on_xml_read` | DXML (3 modxml_*.script) | XML patching |

---

## 2.5 Cross-Script Dependency Graph

```
_g.script (global base)
 ├── axr_main.script (callback manager)
 │    ├── alife_storage_manager.script (save/load)
 │    ├── itms_manager.script (item pipeline)
 │    ├── death_manager.script (death loot)
 │    ├── haru_skills.script (skills) ← monkey-patches death_manager
 │    ├── perk_based_artefacts.script (perks)
 │    ├── xr_effects.script (dialog effects)
 │    ├── ZCP/* (all ZCP scripts)
 │    ├── bind_stalker_ext (actor binder)
 │    └── dxml_core.script ← monkey-patches RegisterScriptCallback
 │
 ├── bind_stalker.script (actor_binder, via Tactical Compass)
 │    └── bind_stalker_ext (33 hooks, 5 mods add methods)
 │
 ├── modules.script (scheme registry)
 │    ├── xr_logic.script (scheme activation)
 │    │    ├── xr_meet.script, xr_danger.script, xr_wounded.script
 │    │    ├── xr_corpse_detection.script, xr_gather_items.script
 │    │    ├── xrs_facer.script, xrs_kill_wounded.script
 │    │    ├── xr_combat_camper.script
 │    │    ├── axr_npc_vs_heli.script, axr_npc_vs_box.script
 │    │    ├── axr_turn_on_campfire.script, rx_ff.script
 │    │    └── state_mgr.script + state_mgr_animation*.script
 │    │
 │    └── active schemes: xr_walker, xr_combat, xr_camper, etc.
 │
 └── ui_*.script (UI layer)
      ├── ui_inventory.script → itms_manager, axr_companions, inventory_upgrades
      ├── ui_pda.script (engine, not overridden)
      └── ui_mm_faction_select.script → axr_main.config, alife_storage_manager
```
