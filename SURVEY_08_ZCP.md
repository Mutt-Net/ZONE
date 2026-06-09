# SURVEY 08: ZCP (Zone Customization Project) Framework

28 scripts across 3 mod directories, ~430 KB total. Originally "Survival Mode Remade" (`smr_` prefix).

---

## 8.1 Mod Directories

| Mod | Path | Role |
|-----|------|------|
| ZCP 1.5d | `C:\S.T.A.L.K.E.R Gamma\mods\ZCP 1.5d\` | Base framework |
| 257- ZCP | `C:\S.T.A.L.K.E.R Gamma\mods\257- Zone Customization Project (ZCP)\` | Active instance (nearly identical to 1.5d) |
| G.A.M.M.A. ZCP 1.4 Balanced Spawns | `C:\S.T.A.L.K.E.R Gamma\mods\G.A.M.M.A. ZCP 1.4 Balanced Spawns\` | GAMMA-specific overrides |

---

## 8.2 Complete File Inventory

### Script Files (28)

| File | Size | Role |
|------|------|------|
| `smart_terrain.script` | 60,269B | Smart terrain & gulag job system (core engine integration) |
| `ui_mm_faction_select.script` | 59,520B | Character creation UI (faction/loadout/mode selection) |
| `sim_squad_scripted.script` | 48,900B | Simulation squad class (ALife squad behavior) |
| `pda.script` | 35,504B | PDA system (glitched tab, messages) |
| `tasks_fetch.script` | 23,080B | Fetch task system |
| `bind_anomaly_field.script` | 19,013B | Dynamic anomalies + "The Pulse" anomaly |
| `game_setup.script` | 16,028B | World item randomization, object cleanup |
| `smr_pop.script` | 15,804B | **Core population/spawn logic** |
| `bind_awr.script` | 15,324B | Advanced Workshop Repair (vice access) |
| `sim_board.script` | 14,220B | Simulation board (smart terrain registry) |
| `smr_loot.script` | 13,100B | Stash/NPC extra loot system |
| `smr_civil_war.script` | 8,382B | Civil war mode (all-against-all relations) |
| `faction_expansions.script` | 6,738B | Faction profiles (for warfare mode) |
| `dph_debug_log.script` | 5,986B | Debug logger utility |
| `smr_stalkers_mcm.script` | 3,807B | MCM config for stalker settings |
| `smr_mutants_mcm.script` | 3,548B | MCM config for mutant settings |
| `smr_spawn_template.script` | 3,328B | Spawn template system |
| `smr_spawns_mcm.script` | 2,766B | MCM config for spawn templates |
| `smr_loot_mcm.script` | 2,574B | MCM config for loot settings |
| `smr_squad.script` | 2,353B | Squad size adjustment & variant replacement |
| `smr_amain_mcm.script` | 2,215B | Main MCM config |
| `smr_zombies_mcm.script` | 1,899B | MCM config for zombies |
| `smr_config.script` | 1,766B | Persistent config save/load |
| `smr_zzintegration_mcm.script` | 1,385B | Integration settings |
| `smr_utils.script` | 1,325B | Utility functions |
| `smr_anomalies_mcm.script` | 1,173B | MCM config for anomalies |
| `ui_pda_glitched_tab.script` | 971B | Glitched PDA tab UI |
| `smr_monkey_glitch_tab.script` | 280B | Monkey glitch tab extras |

### Config Files
| File | Size | Role |
|------|------|------|
| `configs/plugins/zcp/squads_by_type.ltx` | 2,437B | Mutant → squad section mapping |
| `configs/plugins/zcp/spawn_templates/balanced.ltx` | 17,834B | Per-level weighted spawns (balanced) |
| `configs/plugins/zcp/spawn_templates/default.ltx` | 1,799B | Per-level spawns (default) |
| `configs/plugins/zcp/spawn_templates/all.ltx` | 5,187B | Per-level spawns (all variants) |
| `configs/plugins/zcp/spawn_groups/balanced.ltx` | 5,669B | Weighted spawn groups (balanced) |
| `configs/plugins/zcp/spawn_groups/default.ltx` | 21,134B | Weighted spawn groups (default) |
| `configs/misc/sim_smr_*.ltx` | ~40,000B | 4 population presets |
| `configs/text/eng/ui_st_smr_*.xml` | ~30,000B | MCM UI strings |

---

## 8.3 Eight Major Systems

### A. Population Control (smr_pop.script, 15,804B)
- Stalker/mutant population factors (0-3x sliders)
- 13 faction toggles (stalker, bandit, csky, duty, freedom, merc, army, ecolog, monolith, renegade, greh, isg, zombied)
- 21+11 monster type toggles (21 regular + 11 "unused" rare variants)
- Squad size control (0.1x-5x with variance)
- Random stalker squads (replaces factions at configurable chance)
- Zombie invasion (replaces squads with zombies at configurable chance)
- 4 population presets controlling which smart terrains are base vs. spawn

### B. Spawn Templates (smr_spawn_template.script, 3,328B)
- Per-level, per-tier weighted mutant spawn tables
- Three templates: `all.ltx`, `balanced.ltx`, `default.ltx`
- Spawn groups with `*groupname*section` syntax
- 4-week time progression with tier weight sliders
- Weighted random selection from configurable pools

### C. Loot System (smr_loot.script, 13,100B)
- **Stash box extra loot**: repair kits (4 tiers), ammo (3 tiers + bad), medical (4 tiers), useful (4 tiers), lootboxes, magazines
- **NPC extra loot**: chance to spawn additional items on NPC death
- **PDA messages**: optional news when finding loot
- Integrations: glowsticks, mags redux, artefact lootboxes

### D. Civil War (smr_civil_war.script, 8,382B)
- All stalkers become enemies of each other
- Factions turned hostile to all other factions
- Bases excluded from civil war (optional)
- Monolith can be allied or enemy to itself
- Reputation rewards for killing neutral/friendly stalkers

### E. Dynamic Anomalies (bind_anomaly_field.script, 19,013B)
- Spawns random anomaly fields from config-defined positions
- **The Pulse** — weather-triggered electro-psy lightning strike
- Anomaly type filtering (electric, chemical, thermal, gravitational, radioactive)
- Configurable activation chance (35% default)
- Shuffles on emissions

### F. Dynamic World Items (game_setup.script, 16,028B)
- Randomizes world item spawns on new game
- Controls item condition/uses/ammo count
- Cleanup of broken vanilla objects
- Multiplier controlled by `random_items` slider

### G. Respawn Control (smr_pop.script)
- Configurable respawn idle timer (3 hours to 2 weeks, or disabled)
- Override for `smart_can_respawn` engine hook

### H. Workshop Repair (bind_awr.script, 15,324B)
- Vice access control tied to mechanic NPCs being alive
- Dead mechanics = unlimited workshop access
- Lamp indicators for workshop availability

---

## 8.4 Engine Callback Usage

| Callback | Used By | Purpose |
|----------|---------|---------|
| `save_state` | smr_config, smr_loot, smr_civil_war, bind_anomaly_field, bind_awr, game_setup | Persist ZCP state |
| `load_state` | smr_config, smr_loot, smr_civil_war, bind_anomaly_field, bind_awr, game_setup | Restore ZCP state |
| `actor_on_first_update` | smr_pop, smr_loot, bind_anomaly_field, bind_awr, game_setup | One-time init after load |
| `actor_on_update` | bind_anomaly_field, game_setup | Per-frame (Pulse, cleanup) |
| `actor_on_interaction` | bind_anomaly_field | Emission-end anomaly shuffle |
| `actor_on_item_take` | game_setup | Track pickup & respawn |
| `physic_object_on_use_callback` | smr_loot, bind_awr | Stash opening, workshop vice |
| `npc_on_death_callback` | smr_loot, bind_awr | NPC death loot, mechanic death |
| `squad_on_npc_creation` | sim_board (patched) → smr_civil_war | Squad member created |
| `squad_on_npc_death` | smr_civil_war | Reputation tracking |
| `option_change` | smr_debug | Debug logging toggle |
| `fill_start_position` | sim_board | Pre-population callback |
| `anomaly_on_before_activate` | bind_anomaly_field | Block non-bolt activation |

---

## 8.5 ZCP Population Flow

```
simulation_board:fill_start_position()     [engine hook]
  │
  ├── smr_civil_war.setup_factions_relation()
  │
  └── For each smart terrain in population preset:
       └── For each squad section:
            └── smr_pop.smr_handle_spawn(squad_section, smart)
                 │
                 ├── [Zombie invasion check] — chance to replace with zombies
                 ├── [Mutant squad handling]
                 │   ├── smr_spawn_template.get_random_squad_for_smart(smart)
                 │   └── smr_pop.get_random_enabled_mutant_squad()
                 └── [Stalker squad handling]
                     └── try_spawn_faction() [faction filter + random stalkers]
  │
  └── SIMBOARD:create_squad(smart, final_squad_section)  [engine call]
       │
       ├── alife_create + create_npc
       ├── smr_civil_war.setup_civil_war_squad()
       │
       [GAMMA-specific post-processing:]
       ├── remove_disabled_mutants_from_squad()  ← GAMMA only
       ├── replace_mutant_variants_in_squad()    ← GAMMA only
       └── adjust_squad_size()                  ← GAMMA only
```

**GAMMA-specific spawn flow adds 3 post-processing steps** after every squad creation:
1. Remove disabled mutant types (respects MCM toggles)
2. Replace standard mutants with "unused" variants (zombie_babka, gigant_jumper, etc.)
3. Resize squad (applies squad size multiplier)

---

## 8.6 GAMMA-Specific ZCP Overrides (1440 lines)

### Weighted Per-Level Mutant Spawn Tables
Hardcoded lookup table in `smr_pop.script`:
```lua
mutant_spawn_per_level = {
    ["l01_escape"] = { flesh = 100, boar = 80, cat = 80, chimera = 1, ... },
    ["l03_agroprom"] = { flesh = 60, boar = 70, dog = 40, controller = 3, ... },
    ...
}
```
~30 levels defined including underground areas.

### Additional Functions
| Function | Purpose |
|----------|---------|
| `balanced_mutants` MCM option | Toggles between weighted and vanilla random |
| `get_random_enabled_mutant_squad(smart)` | Level-aware weighted selection |
| `remove_disabled_mutants_from_squad()` | Runtime filter of disabled types |
| `replace_mutant_variants_in_squad()` | Replace with rare variants |
| `adjust_squad_size()` | Mandatory post-process size adjustment |

---

## 8.7 ZONE Implications

| ZCP System | ZONE Plan |
|------------|-----------|
| Population control | Keep, rewrite as `zone_population` with config-driven factors |
| Spawn templates | Keep, merge into `zone_alife.ltx` |
| Loot system | Merge into `zone_economy` |
| Civil war | **CUT** — not in ZONE design (Section 3.2) |
| Dynamic anomalies (field placement + Pulse) | Keep, fold into `zone_alife` as `anomaly_fields.script`. NOTE: distinct from Demonized's Dynamic Anomalies Overhaul (mod 234), which becomes the separate `zone_anomalies` module — do not conflate the two |
| Dynamic world items | Keep as part of `zone_economy` |
| Respawn control | Keep in `zone_alife` |
| Workshop repair | Keep as `zone_crafting` |
| GAMMA balanced spawns | Keep level-weighting, remove hardcoded table → config |
| 28 individual files | Consolidate to 3-4 modules + configs |
