# SURVEY 10: Save/Load System

GAMMA uses a **dual save system**: engine binary packets + marshal `.scoc` sidecar files.

---

## 10.1 alife_storage_manager.script (312 lines)

The persistence backbone of GAMMA. Provides marshal-library-based serialization that replaces engine's built-in packet-based object storage for dynamic data.

### Save Path
```
Engine triggers save
  → CALifeStorageManager_before_save(fname)
    [Guard: returns if USE_MARSHAL is nil/false]
    1. m_data.GAME_VERSION = GAME_VERSION
    2. SendScriptCallback("save_state", m_data)
       → All consumers inject their state into m_data:
         ZCP (8 scripts), haru_skills, bind_stalker_ext, itms_manager, bind_awr
    3. Harvest pstor: copy db.storage[id] into m_data.game_object[id]
    4. Remove empty game_object subtables
    5. marshal.encode(m_data) → binary blob
    6. Write to {save_name}.scoc (replacing .sav suffix)
```

### Load Path
```
Engine loads save
  → CALifeStorageManager_load(fname)
    [Guard: returns if USE_MARSHAL is nil]
    1. Read {fname_without_.sav}.scoc from saves directory
    2. marshal.decode(data) → restore m_data table
    3. on_before_load_state() — version migration
    4. SendScriptCallback("load_state", m_data)
       → All consumers restore state from m_data
    5. Deferred: on_after_load_state() on first actor update
       → PDA migration, item parts migration, detector replacement
```

### Migration Hooks
`on_before_load_state()` (runs before consumers read):
- Detects version mismatch via `m_data.GAME_VERSION`
- Migrates `comp_mule.assigned_items` → `companion_assigned_items`

`on_after_load_state()` (runs after first actor update):
- NPC PDA migration (re-create PDA objects with info data)
- Item parts migration (write via `se_save_var`)
- Disguise outfit patch migration
- Detector replacement (legacy → fresh detectors)

### m_data Table Structure
```lua
m_data = {
    se_object = { [id] = { ...custom per-object keys... } },
    game_object = { [id] = { pstor_all = {...}, pstor_ctime = {...} } },
    actor_contacts = { ... },           -- PDA contacts
    GAME_VERSION = "1.5.2",
    
    -- GAMMA mode flags:
    enable_azazel_mode = bool,
    enable_survival_mode = bool,
    enable_conditions_mode = bool,
    enable_timer_mode = number,
    enable_campfire_mode = bool,
    enable_warfare_mode = bool,
    ironman = { uuid = "..." },
    
    -- Added by any script via save_state callback:
    default_faction = "string",
    diff_game = number,
    diff_eco = number,
    start_wpn_ammo = { [id] = "section" },
    trader_buy_condition_override = number,
    jobs_guide = { ... },
    player_created_stashes = { ... },
    ...
}
```

### Key Functions
| Function | Purpose |
|----------|---------|
| `on_game_start()` | Register `on_pstor_load_all`, `actor_on_first_update` callbacks |
| `CALifeStorageManager_before_save(fname)` | Collect state, encode, write `.scoc` |
| `CALifeStorageManager_save(fname)` | Post-save (no-op) |
| `CALifeStorageManager_load(fname)` | Read `.scoc`, decode, dispatch `load_state` |
| `get_state()` | Return `m_data` (read/write) — global mutable state! |
| `get_game_object_state(obj, create)` | Per-game-object state subtable |
| `get_se_obj_state(se_obj, create)` | Per-server-object state subtable |
| `on_before_load_state()` | Pre-load migration |
| `on_after_load_state()` | Post-load migration (PDA, parts, detector fixups) |
| `on_pstor_load_all(obj, packet)` | Restore pstor from marshal state on online |

---

## 10.2 bind_stalker.script — Dual Save/Load Paths

The actor_binder implements TWO save/load mechanisms.

### Path A: Binary Packet (standard save/load)
Used for normal game saving (when `USE_MARSHAL` is falsy).

| Function | Fields Saved |
|----------|-------------|
| `save(packet)` | game_difficulty (u8), disable_input_time (CTime), pstor data, psy_antenna, simulation_started (bool), sound_state, game_statistics, task_manager state, active_slot (u8), achievement timers |
| `load(reader)` | Same fields in order + backward-compat guards + difficulty validation |

### Path B: Marshal (level transitions)
Used when `USE_MARSHAL` is truthy (GAMMA default).

| Function | Fields Saved |
|----------|-------------|
| `save_state(m_data)` | game_difficulty, disable_input_time, simulation_started, active_slot, achievement timers, character_icon, psy_antenna, game_statistics, inventory_upgrades, sound_state, task_manager, weather_manager, surge_manager, psi_storm_manager |
| `load_state(m_data)` | Same fields with defaults for BC + pstor_all/pstor_ctime migration to db.storage[0] |

---

## 10.3 bind_stalker_ext — The 33-Method Extension Table

`bind_stalker_ext` is a plain Lua table where mods add methods to hook into actor lifecycle. Methods are either:

1. **Lifecycle hooks** (8) — called directly by actor_binder
2. **Engine callback delegations** (25+) — called by actor_binder via `set_callback`

### Lifecycle Methods
| Method | Called From | Purpose |
|--------|------------|---------|
| `actor_on_init(binder)` | `__init` | Construction |
| `actor_on_net_spawn(binder)` | `net_spawn` | Network spawn |
| `actor_on_net_destroy(binder)` | `net_destroy` | Network destroy |
| `actor_on_reinit(binder)` | `reinit` | Callback re-registration |
| `actor_on_first_update(binder, delta)` | `update` (first) | First frame init |
| `actor_on_update(binder, delta)` | `update` | Every frame |
| `actor_on_save(binder, packet)` | `save` | Binary save |
| `actor_on_load(binder, reader)` | `load` | Binary load |

### Engine Callback Delegations
All from `reinit()` → `self.object:set_callback(callback.type, bind_stalker_ext.method)`:
```
actor_on_info_callback, actor_on_item_take, actor_on_item_drop,
actor_on_task_callback, actor_on_trade, actor_on_item_take_from_box,
actor_on_item_use, actor_on_hud_animation_end, actor_on_hit_callback,
on_key_press, on_key_release, on_key_hold, actor_on_before_death,
actor_on_attach_vehicle, actor_on_detach_vehicle, actor_on_use_vehicle,
actor_on_weapon_fired, actor_on_weapon_jammed, actor_on_weapon_zoom_in,
actor_on_weapon_zoom_out, actor_on_weapon_magazine_empty,
actor_on_weapon_lowered, actor_on_weapon_raised, actor_on_weapon_reload,
actor_item_to_belt, actor_item_to_slot, actor_item_to_ruck,
actor_on_foot_step
```

### Invulnerability Field
`bind_stalker_ext.invulnerable_time` — global timestamp. Set by:
- Soulslike Gamemode (30s after respawn)
- perk_based_artefacts (10s for Seraphim godmode)
- Checked by `_g.script:CActor__BeforeHitCallback` — if not expired, hit is cancelled

---

## 10.4 Save Performance Issues

| Issue | Description |
|-------|-------------|
| `.scoc` sidecar | Separate from `.sav` — can be lost or desync |
| No checksum | If `.scoc` is missing, load silently continues with empty state |
| Global mutable state | `m_data` is shared — any script can read/write any key |
| No namespace isolation | `start_wpn_ammo` lives beside `jobs_guide` — convention only |
| Save-time coupling | All modules must be loaded before save/load — missing module = lost data |
| Version migration fragile | Manual migration hooks per version — easy to miss new fields |

---

## 10.5 ZONE Implications

| Issue | ZONE Fix |
|-------|----------|
| Dual save system | **Decision deferred to the co-op phase** (Phase 10, §9). The merge-vs-formalize-sidecar choice is driven by co-op's event-sourced / join-replay model, so it is not resolved during stabilization. Keep the current dual `.sav` + `.scoc` as-is until then; just add namespaced keys (below) so the eventual choice is clean. |
| Global mutable state | Namespaced state per module: `state.zone_economy`, `state.zone_alife`, etc. |
| Monkey-patching | `zone_events` dispatcher replaces direct function replacement |
| Binary save | Keep engine packet save for core data |
| Marshal save | Keep for script state, but formalize key namespacing |
| Version migration | Automatic schema migration (store schema version, migrate forward) |
| 8-10 save_state registrants | Single `zone_state` module coordinates saves |
