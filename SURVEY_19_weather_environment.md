# SURVEY 19: Weather, Environment & Emissions

---

## 19.1 Architecture Overview

Three core managers + 9+ mods that monkey-patch them.

```
Engine Core (C:\S.T.A.L.K.E.R Anomaly\tools\_unpacked\scripts\)
  ├── surge_manager.script (1,432L) — CSurgeManager: emissions/blowouts
  ├── psi_storm_manager.script (~700L) — CPsiStormManager: Jupiter psi-storms
  └── level_weathers.script (~800L) — WeatherManager: weather cycles/FX

Mod 265: "NPCs Die in Emissions for Real" — FULL REPLACEMENT of surge_manager
  ├── surge_manager.script (1,843L) — 11-condition NPC death filter
  ├── surge_manager_faster_emissions.script — timing override
  ├── surge_manager_tb_covers.script — K-D tree cover detection
  ├── surge_manager_ignore_npc.script (~22K chars) — master immunity list
  ├── zz_surge_manager_npc_die.script — psi-storm death patch
  ├── surge_rush_scheme_common.script (~9K chars) — NPC rush-to-cover GOAP
  ├── surge_rush_scheme_evaluator_inside.script — in-cover evaluator
  ├── surge_rush_scheme_evaluator_outside.script — out-of-cover evaluator
  └── beh_surge.ltx — behavior config for surge NPCs

Other Mods:
  ├── 450- Useful Idiots — companion surge integration (3 files)
  ├── 426- Dynamic Emission Cover — dynamic raycast cover detection
  ├── 331- Barrier Defense Fix — re-enables emissions after barrier quest
  ├── 11- Preblowout Murder — presurge timing variant
  ├── G.A.M.M.A. Short Psi Storms — accelerated psi-storm
  ├── 19- Horror Overhaul — horror-themed psi-storm replacement
  └── 399- Surge Crow Killer Fix — fixes crow death on emission
```

---

## 19.2 Core Engine: surge_manager.script (1,432 lines)

### Class: CSurgeManager (Singleton)
- `get_surge_manager()` → `CSurgeManager`
- Main loop via `main_loop()` → `update()` every ~1 real second

### Timing
- `time_factor = 6` (in-game seconds per real second)
- `normal_time_factor = 10`
- During surge: `surge_time_factor = 10` (faster time)
- Timers run in **real seconds** (`time_global()`)

### State Machine
`started` / `finished` flags + versioned save/load (versions 1, 2, 3)

### PPEffects
| Effector | ID |
|----------|----|
| surge_shock | 1 |
| earthquake_cam | 2 |
| sleep_cam | 3 |
| sleep_fade | 4 |

### Cover Detection: `pos_in_cover()`
Checks underground zones, building zones, and TB covers.

### Task System
- `give_surge_hide_task()` generates quest markers
- Targets nearest cover via `GetEvent("nearest_safe_cover")`
- `get_task_descr()` / `get_task_target()` for quest log

### NPC Death
- `kill_objects_at_pos()` — kills NPCs in radius
- `explode()` — body_tear particles + sound
- `convert_to_zombie()` — spawns zombie variant

### Callback
- `SendScriptCallback("on_before_surge", flags)` — mods can set `flags.allow = false` to skip

---

## 19.3 Core Engine: psi_storm_manager.script (~700 lines)

### Class: CPsiStormManager (Singleton)
- `get_psi_storm_manager()` → `CPsiStormManager`
- Random delta from `ui_options.get("alife/event/psi_storm_frequency")`

### Maps Affected
Jupiter-related maps only: Jupiter, Zaton, Pripyat, outdoor industrial areas

### Vortex System
- Spawns vortex particle systems
- `vortex_index`, human particles, smoke rings/vortexes
- NPC death via `kill_objects_at_pos()` near psi-vortex positions

---

## 19.4 Core Engine: level_weathers.script (~800 lines)

### Class: WeatherManager
- Reads `dynamic_weather_graphs.ltx` (cycles: clear, partly, cloudy, rain, storm, foggy)

### Big Maps (dynamic weather)
jupiter, zaton, pripyat, l12_stancia, l12_stancia_2, k00_marsh

### Weather Transitions
- `level.set_weather_fx()` — set weather FX
- `level.set_weather()` — set weather cycle

### Special: `cycle_pre_blowout`
Weather section used just before emissions (`w_cloudy2_dark`)

### Custom Modifiers
Brightness (bright/medium/slight/dark), fog, rain, sky, sun colors

### Lifecycle
- `on_level_change()` — resets weather on level transition
- `on_game_load()` — restores weather state

---

## 19.5 Mod 265: NPCs Die in Emissions for Real

### surge_manager.script (1,843 lines) — Full Replacement

#### Enhanced NPC Death: 11-Condition Check
```
kill_objects_at_pos(pos, delay, hit_range):
  for each online stalker:
    1. IsStalker(npc)
    2. npc:alive()
    3. NOT monolith/zombied community
    4. NOT story NPC (no story ID info)
    5. Within hit_range of pos
    6. NOT actor (when actor immune)
    7. NOT in ignore_npc list
    8. NOT in cover (pos_in_cover check)
    9. NOT companion (via info portion check)
    10. NOT wounded
    11. Is online
    → kill(hit), explode(), or convert_to_zombie()
```

#### `convert_to_zombie()`
Spawns `sim_default_zombied_*` variants from zombie sim config.

#### `explode()`
body_tear particles + sound + releases NPC from squad.

#### Psi-Storm Collision Avoidance
`new_surge_time()` checks upcoming psi-storm and shifts surge by ±1 hour to prevent overlap.

#### Enhanced `presurge_played`
Uses 0-indexed floats instead of booleans (fixes engine bug).

### surge_manager_faster_emissions.script (56 lines)
Accelerated timing (~114 real seconds total):
| Phase | Time (s) |
|-------|----------|
| Siren | 15 |
| Blowout warning | 18 |
| Impact | 65 |
| Rumble | 69 |
| Earthquakes start | 73 |
| First wave | 90 |
| Second wave | 119 |
| End message | +14 after waves |

### surge_manager_tb_covers.script (~2K chars)
Builds K-D tree from `tb_tiny_cube` objects via `build_surge_covers()`.
Passes tree to `surge_rush_scheme_common.tb_covers`.

### surge_manager_ignore_npc.script (~22K chars)
Master immunity list — ALL important NPCs across every level:
Marsh, Escape, Agroprom, Dark Valley, Lab X-18, Bar, Garbage, Army Warehouses, Rostok, Wild Territory, Yantar, Red Forest, Jupiter, Zaton, Pripyat, Dead City, Limansk, Outskirts, Generators, Lost Zone, Darkscape, NRC, DLTX extras.

### zz_surge_manager_npc_die.script (~3K chars)
Monkey-patches `PsiStormManager.kill_objects_at_pos()` with the same 11-condition checks.
Stores killed NPCs in `sm.pending_dead_npcs[]` for delayed processing.

### surge_rush_scheme_common.script (~9K chars)
Core NPC rush-to-cover GOAP scheme:
- `get_cover_params()` / `set_cover_params()` / `reset_cover_params()` — per-NPC cover tracking
- `busy_lvids` table — occupied cover vertices
- `build_surge_covers()` — from TB zones
- Near/far cover search with configurable interaction distances
- `on_actor_on_teleport()` — delays teleport if actor in surge
- Party exclusion zone: NPCs within 30m of actor not teleported
- Debug-enabled with `try()` pcall wrapper

### surge_rush_scheme_evaluator_inside.script (~3K chars)
If NPC in cover: check if still safe. If not in cover or has best_enemy → rush outside.

### surge_rush_scheme_evaluator_outside.script (~3K chars)
If NPC outside and position in cover → stop rushing.

### beh_surge.ltx (73 lines)
Behavior config for NPCs during surge:
- `[beh@base]:beh@general` — default behavior
- `[beh@in_cover]:beh@general` — in-cover behavior
- Anim types: `hide` (wait), `rush` (walk/jog), `panic` (run/sprint), `wounded` variants
- Target: `surge_cover` → `surge_cover_random_lvid` once in cover

---

## 19.6 Three Cover Detection Methods

| Method | Source | Mechanism |
|--------|--------|-----------|
| **Static zones** | `surge_manager.CSurgeManager.pos_in_cover()` | Level geometry underground/building zones |
| **TB tiny cubes** | `surge_manager_tb_covers.script` | K-D tree from `tb_tiny_cube` objects |
| **Dynamic raycast** | `dynamic_emission_cover_mcm.script` | Raycasts from actor, sets `SetEvent("underground", true)` |

---

## 19.7 Additional Mods

### Useful Idiots — Surge Integration (Mod 450)
| File | Purpose |
|------|---------|
| `idiots_surge.script` (~5K chars) | Companion surge behavior: evaluator + action for companions |
| `patches/surge_manager.lua` (~3K chars) | Companion obfuscation: temporarily removes `npcx_is_companion` info to allow companion deaths during emissions |
| `lib/surge.lua` (197 lines) | Surge utility: `SURGE.isActive()`, `SURGE.isDynamicCover()` raycast (64m range, 360° arc), `SURGE.buildCovers()`, `SURGE.pickBestCover()` |

### Dynamic Emission Cover (Mod 426, ~13K chars)
- Raycasts from actor to detect shelter
- If overhead/side cover sufficient → `SetEvent("underground", true)`
- Monkey-patches `tb_coordinate_based_safe_zones.actor_on_update()`
- Monkey-patches `surge_manager.CSurgeManager.pos_in_cover()` to return true if dynamic cover found

### Barrier Defense Fix (Mod 331, ~700 chars)
- Monkey-patches `xr_effects.barrier_defense_news()` to re-enable emissions when barrier defense ends
- Fixes `tasks_defense.MDATA.allow_surge` staying false permanently

### Preblowout Murder (Mod 11)
- Modifies `presurge_played` to 6 entries with float presets (0h, 1h, 2h, 4h, 24h, 72h in-game)

### Short Psi Storms (GAMMA)
- Accelerated psi-storm timing
- Shorter vortex lifetime
- Faster kill cycle
- Custom delta randomization

### Horror Overhaul (Mod 19)
- Horror-themed psi-storm replacement
- Different siren sounds
- Altered visual effects
- More dramatic vortex behavior

### Surge Crow Killer Fix (Mod 399, 54 lines)
- Monkey-patches `CSurgeManager.kill_crows_at_pos()` and `CPsiStormManager.kill_crows_at_pos()`
- Adds bone parameter (`bip01_pelvis`) to crow hits so `Entity::HitSignal` engine callback executes
- Psi-storm version: 25m kill radius vs surge's z-axis comparison

---

## 19.8 xr_effects.script Weather Functions

| Function | Effect |
|----------|--------|
| `premature_emission()` | Sets `fx_surge_day_3_stancia` weather FX + earthquake |
| `start_small_reject()` | Sets `fx_surge_day_3` + vibros PP + earthquake |
| `start_full_reject()` | Sets `fx_surge_day_3` + removes vibros, adds earthquake cam |
| `run_weather_pp()` | Generic weather FX setter (defaults to `fx_surge_day_3`) |

---

## 19.9 Dynamic Music Integration (xrs_dyn_music.script, 435 lines)

| State | Music Behavior |
|-------|---------------|
| Surge + killing | Fade ambient back to full (dramatic) |
| Surge without killing | Fade ambient to 0 (silence) |
| Combat | 4 multi-part combat themes |

Uses `surge_manager.sound_started()` and `surge_manager.is_killing_all()`

---

## 19.10 Tasks Defense Integration (tasks_defense.script, 571 lines)

- Barrier defense quest sets `MDATA.allow_surge = false` (line 314/339)
- Barrier defense completion sets `MDATA.allow_surge = true` (line 344/380)
- Registers `skip_surge(t)` callback that sets `t.allow = false` when `MDATA.allow_surge == false`
- Also blocks psi-storms via same callback

---

## 19.11 Complete Callback Chain

```
CSurgeManager:start_sequence()
  → SendScriptCallback("on_before_surge", flags)
    → tasks_defense.skip_surge(t) — block if barrier defense active
    → Check level validity (weather valid, generators/hospital, arena, darkpath)
    → Check diff_sec > surge_time (skip if too much time passed)
    → Set started=true, begin stages
```

---

## 19.12 ZONE Implications

| System | ZONE Plan |
|--------|-----------|
| 9+ surge mods monkey-patching same code | Single owned `zone_environment` module — no monkey-patching |
| 11-condition NPC death filter | Keep — essential, config-driven in `zone_alife.ltx` |
| 3 cover detection methods | Merge into unified `zone_environment.cover_detection()` |
| surge_manager (1,843L) | Keep Mod 265's version as base — it has all the fixes |
| barrier defense surge suppression | Keep in `zone_quests` via `zone_events` |
| crow killer fix (54 lines) | Include — it's a necessary engine callback workaround |
| psi-storm | Keep, simplify timing to config in `zone_alife.ltx` |
| Dynamic emission cover (13K chars raycast) | Merge into `zone_environment` as optional cover method |
| NPC rush-to-cover (6 files, ~20K chars) | Keep as `zone_environment.npc_rush_scheme` |
| `presurge_played` bugfixes | Include from Mod 265 |
| Companion surge integration | CUT — companion system stripped for co-op |
| Dynamic music integration | Keep — it's just 3 condition checks in music system |
