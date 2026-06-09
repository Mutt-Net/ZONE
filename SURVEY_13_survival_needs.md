# SURVEY 13: Survival & Needs System

---

## 13.1 Architecture Overview

GAMMA's survival system is **distributed** — not a single "Survival Mode" mod but ~20+ separate scripts with no central coordinator. Each subsystem (hunger, thirst, sleep, limb health, radiation, psy) operates independently via its own update timer, config, and save/load.

```
Engine conditions() — base hunger/satiety/thirst/sleep/radiation/temperature
  ├── actor_status_thirst.script     — thirst penalties
  ├── actor_status_sleep.script      — sleep penalties
  ├── zzz_player_injuries.script     — limb health (central mediator)
  │    └── grok_progressive_rad.script — exponential rad damage
  ├── arszi_psy.script               — psy-health damage track
  └── chem_damage.script             — chemical burn fields
```

---

## 13.2 Core Files

| File | Path | Lines | Role |
|------|------|-------|------|
| `zzz_player_injuries.script` | `184- Body Health System - Grokitach` | 5,986 | Central limb damage mediator |
| `zzz_player_injuries.script` | `G.A.M.M.A. Medications Balance` | ~5,986 | GAMMA override (damagescale=0.85, HUD toggle key) |
| `itms_manager.script` | `184- Body Health System - Grokitach` | 50,218 | Universal item use dispatcher |
| `actor_status_thirst.script` | `G.A.M.M.A. Sleep Balance` | ~150 | Thirst deprivation |
| `actor_status_sleep.script` | `111- Immersive Sleep - tkcrits` | ~250 | Sleep deprivation |
| `actor_status_sleep.script` | `G.A.M.M.A. Sleep Balance` | ~250 | GAMMA sleep values |
| `grok_progressive_rad_damages.script` | `G.A.M.M.A. Radiation Effects Overhaul` | ~500 | Exponential rad damage |
| `gamma_dynamic_radiation_areas.script` | `G.A.M.M.A. Radiation Dynamic Areas` | 12,550 | Per-smart dynamic radiation zones |
| `arszi_psy.script` | `G.A.M.M.A. Psy rework` | 15,414 | Psy-health, controller damage |
| `chem_damage.script` | `158- ABF - Jurkonov` | 47 | Acid field chemical burn |
| `grok_bleed_icon.script` | `G.A.M.M.A. Actor Damage Balancer` | 53 | 4-level bleed HUD indicator |
| `cozy_campfire.script` | `115- Campfire slowly regens life` | 40 | Campfire health regen |
| `actor_effects.script` | `G.A.M.M.A. 3D PDA and Headlamp` | ~2,000 | Visual/audio survival feedback |
| `hts_inventory_bars.script` | `164- Hunger Thirst Sleep UI` | 4,395 | Inventory hunger/thirst/sleep bars |
| `actor_status.script` | `345- HUD Icons Time` | 504 | HUD indicator system (radiation, hunger, weight) |
| `blood_pool.script` | `300- Blood pool with trails` | ~200 | Ground blood effects when bleeding |
| `arszi_mutant_bleeding.script` | `55- Mutants Bleeding - Arszi` | ~100 | Mutants inflict bleeding on hit |
| `fast_travel_limiter_mcm.script` | `204- Limited Fast Travel` | ~200 | Fast travel hunger/thirst cost |

---

## 13.3 Limb Health System (zzz_player_injuries.script)

### Damage Model
- Intercepts ALL hits via `actor_on_before_hit`
- Converts engine damage into per-limb damage
- 6 limb health pools: torso (100hp), head (50hp), arms (50hp each), legs (50hp each)

### Penalties
- **Leg damage**: movement speed penalty, stagger on low HP
- **Arm damage**: weapon sway, jamming chance increase
- **Head damage**: blur effect, O2 mask overlay
- **Torso damage**: health pool reduction

### Medical Item Routing
- Medkits → heal torso, minor limb heal
- Bandages → stop bleeding per-limb
- Surgical kits → restore limb max HP ("blue health")
- Antirad → reduce radiation per-limb

### Config Files
- `body_health_system.ltx` — damage scaling, regeneration rates
- `limbs_settings.ltx` — per-limb HP thresholds, penalty severity

### GAMMA Medications Balance Changes
- `damagescale = 0.85` (easier vs original 1.0)
- Adds `hud_toggle_key_bind = DIK_H`
- Adds antirad boost/cooldown limb status tables

### Save/Load
- Saves `head_tbl` (limb health state) via `save_state(m_data)` / `load_state(m_data)`

---

## 13.4 Thirst System (actor_status_thirst.script)

| Parameter | GAMMA Value |
|-----------|-------------|
| `up_drink` | 30 (drink = 30% thirst recovery) |
| `in_hour` | 600 (thirst increases 600/h = 1% per 6s) |
| `force` | 9000 (thirst damage force multiplier) |
| Caffeine limit | 3 drinks |
| Die chance | 5% (if thirst maxed) |

- Registers `actor_on_update`, `actor_on_item_use`, `actor_on_sleep`
- Saves `last_drink`, `last_drink_chk`, `pwr_chk` via closure captures
- Register indicator "Thirst" via `actor_status.add_indicator()`

---

## 13.5 Sleep System (actor_status_sleep.script)

| Parameter | GAMMA Value |
|-----------|-------------|
| `up_sleep` | 30 (sleep = 30% recovery) |
| `in_hour` | 750 (sleepiness increases 750/h) |
| `eat_sleepiness_mul` | 2000 (food-based sleepiness multiplier) |
| `force` | 9000 (sleep deprivation damage) |

### Sleep UI (ui_sleep_dialog.script, ~12,787 lines)
- `UISleep` class extending `CUIScriptWnd`
- 24-hour selection wheel
- Bedroll/comfort system (sleep quality affects recovery)
- Ironman mode limitation
- XML: `ui_sleep_dialog.xml`

---

## 13.6 Radiation System

### Progressive Rad Damage (grok_progressive_rad_damages.script)
- `life_remove = 0.0024 * rad^4` — exponential curve
- Coughing at `rad > 0.35`
- Stamina cap at 20% when rad > threshold
- Registers `actor_on_update`, `actor_on_before_hit`

### Dynamic Radiation Areas (gamma_dynamic_radiation_areas.script, 12,550L)
- Per-smart terrain dynamic radiation zones
- Blacklisted safe areas (traders, quest hubs)
- Random radiation values per level per playthrough
- Global tables: `ENABLE_DYNAMIC_RADIATION_ZONES`, `blacklisted_smarts`, `map_smarts`

---

## 13.7 Psy System (arszi_psy.script, 15,414 lines)

- Psy-health regen: `0.0005/sec`
- Controller damage reduction per meter from source
- PPE effects: blur, sound shock, radiation visual, alcohol visual
- Zombiefication tracking (prolonged high psy = zombie conversion)
- Sound effects: whispers, death scene audio
- Saves `psy_table`

---

## 13.8 Chemical Burns (chem_damage.script, 47 lines)

- Acid field chemical burn damage (3 tiers)
- `hit_interval=9000ms`, `hit.chemical_burn` damage type
- Registers `actor_on_before_hit`, `on_game_start`
- Global state: `tg`, `hit_time`, `hit_callback`

---

## 13.9 Item Manager Integration (itms_manager.script, 50,218 lines)

**The universal item use dispatcher.** Routes ALL item use:
- Medical (medkits, bandages, antirad, surgical kits) → `zzz_player_injuries` limb system
- Food → engine `satiety` via `eat()` method
- Drinks → engine `thirst` via `drink()` method + thirst system
- Containers → loot generation
- Batteries → device power
- Multi-use item separation → split stacks

### Configs Loaded
| Config | Purpose |
|--------|---------|
| `itms_manager.ltx` | Base item settings |
| `arty_container.ltx` | Artefact container definitions |
| `parts.ltx` | Weapon parts definitions |
| `craft.ltx` | Crafting recipes |
| `death_generic.ltx` | Death drop tables |
| `item_rewards.ltx` | Reward tables |

### Engine Callbacks
| Callback | Purpose |
|----------|---------|
| `actor_on_item_before_use` | Booster gate (block weaker effects) |
| `actor_on_item_use` | Route item to correct subsystem |
| `actor_on_item_drop` | Cleanup on drop |
| `actor_on_item_take` | Pickup processing |
| `ActorMenu_on_item_drag_drop` | Inventory drag-drop |
| `ActorMenu_on_item_focus_receive` | Compatibility highlighter |
| `actor_on_first_update` | Post-spawn item property application |
| `save_state` / `load_state` | Persist item manager state |

---

## 13.10 HUD Indicators

| Script | Indicators |
|--------|-----------|
| `actor_status.script` (345-) | Radiation (4-level), Hunger (4-level), Overweight (4-level), Booster timers (HpRestore, BleedingRestore, RadiationRestore, MaxWeight, PowerRestore, RadiationProtection, TelepaticProtection, ChemicalBurnProtection) |
| `grok_bleed_icon.script` | 4-level bleed (>1.5, >1.0, >0.5, >0) |
| `hts_inventory_bars.script` | Inventory bars for `get_satiety_val()`, `get_thirst_val()`, `get_sleep_val()` |
| `actor_effects.script` | Radiation PPE at rad>0.45, bleeding PPE at bleed>0.5 or health<0.21, breathing sounds |

---

## 13.11 Save/Load — Fully Decentralized

| Subsystem | What's Saved | Mechanism |
|-----------|-------------|-----------|
| `zzz_player_injuries` | `head_tbl` (limb health) | `save_state(m_data)` / `load_state(m_data)` |
| `actor_status_thirst` | `last_drink`, `last_drink_chk`, `pwr_chk` | Closure captures |
| `actor_status_sleep` | `last_sleep`, `last_sleep_chk`, `pwr_chk`, `comfy` | Closure captures |
| `arszi_psy` | `psy_table` | Native persistence |
| `itms_manager` | Inventory state | `save_state()` / `load_state()` |
| `death_manager` | `item_by_story_id`, `keep_one` | `save_state()` / `load_state()` |

No centralized save coordinator. Each script independently persists its state.

---

## 13.12 Engine Callback Usage

| Callback | Registrants |
|----------|-------------|
| `actor_on_update` | zzz_player_injuries, actor_status_thirst, actor_status_sleep, grok_bleed_icon, grok_progressive_rad, cozy_campfire, actor_effects, actor_status |
| `actor_on_first_update` | grok_bleed_icon, actor_status |
| `actor_on_before_hit` | zzz_player_injuries, grok_progressive_rad, chem_damage |
| `actor_on_item_use` | itms_manager, item_cooking, actor_status_thirst, actor_status_sleep, actor_effects |
| `actor_on_sleep` | actor_status_thirst, actor_status_sleep |
| `on_key_release` | zzz_player_injuries, actor_effects |
| `save_state` / `load_state` | zzz_player_injuries, itms_manager, death_manager |
| `on_game_start` | itms_manager, cozy_campfire, chem_damage, actor_status |

**Potential issue:** `actor_on_update` registered by 8+ mods. Execution order depends on filesystem load order. The `zzz_` prefix on `zzz_player_injuries.script` ensures it runs last.

---

## 13.13 ZONE Implications

| Issue | ZONE Plan |
|-------|-----------|
| No central survival controller | Single `zone_survival` module loads 5 internal sub-files: needs, medical, radiation, environment, status_hud |
| 10+ independent save points | Single `zone_survival.save()` / `zone_survival.load()` via `zone_events` |
| Distributed `actor_on_update` registrants | Single `zone_events.dispatch("survival_update")` in `zone_survival` |
| zzz_ prefix load order hack | Deterministic load order via `zone_manifest.script` dependency graph |
| Limb health formulas | Extract to `zone_survival.ltx` config |
| Psy system (15,414 lines) | Simplify: psy-health as radiation-like stat with PSA-like effects, not 15K lines |
| Dynamic radiation areas (12,550 lines) | Single `zone_alife.ltx` config, not 12K lines of Lua tables |
| Monster bleeding, blood pools | Merge into `zone_survival` medical module |
| Cooking (16,879 lines not yet surveyed) | Merge into `zone_economy` |
