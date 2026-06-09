# SURVEY 14: Weapons System

---

## 14.1 Architecture Overview

```
item_weapon.script (1,059L) — Central weapon Lua class
  ├── Scope system — attach/detach via alife_clone_weapon
  ├── Suppressor system — toggle via kCUSTOM13
  ├── Ammo system — aggregation, injection, unload
  ├── Ammo wheel UI — UIWheelAmmo (12 types)
  └── Overheat system — threshold=100, max=150

xr_weapon_jam.script — NPC weapon jam (per-rank probability)
  └── xr_weapon_jam.ltx — jam config per rank

Engine binding — 12 weapon callbacks via bind_stalker_ext
  ├── actor_on_weapon_fired, zoom_in/out, lowered/raised
  ├── actor_on_weapon_jammed, magazine_empty, reload
  └── CActor_Fire (can block), hud_animation_end

LTX config stack (~138 weapon files)
  ├── w_*.ltx — per-weapon definitions
  ├── weapon_upgrades.ltx — upgrade section templates
  ├── weapon_sounds.ltx (1,904L) — all weapon sounds
  ├── weapon_scopes.ltx — scope definitions
  ├── weapon_silencers.ltx — silencer modifiers
  ├── weapon_ammo.ltx (5,232L) — all ammo types
  ├── weapon_addons.ltx — addon table mapping
  └── w_*_up.ltx (138 files) — per-weapon upgrade configs
```

---

## 14.2 item_weapon.script — Three Versions

| Version | Path | Lines |
|---------|------|-------|
| Base | `C:\S.T.A.L.K.E.R Anomaly\tools\_unpacked\scripts\item_weapon.script` | 1,022 |
| Modded | `C:\S.T.A.L.K.E.R Anomaly\tools\_unpacked_modded\scripts\item_weapon.script` | 1,059 |
| Deployed | `C:\S.T.A.L.K.E.R Anomaly\gamedata\scripts\item_weapon.script` | 1,059 (identical to modded) |

Modded adds ~37 lines: enhanced `ammo_aggregation` (deferred single-box merging via closure), `move()` callback captures `obj:id()` and `npc_id`. Otherwise structurally identical.

---

## 14.3 Scope System (lines 16-163, by Darryl123)

### Data
- `scopes_table` — populated from `addons_table` section in `ini_sys`
- Per-weapon `scopes` list in weapon LTX (e.g., `scopes = 1p29, kobra, ps01`)

### Functions
| Function | Purpose |
|----------|---------|
| `check_scope(addon_sect, weapon_sect)` | Validates addon against weapon's scopes list |
| `attach_scope(item, weapon)` | Uses `alife_clone_weapon()` to replace weapon with `parent_section_scope` variant; destroys addon item |
| `detach_scope(weapon)` | Reverse: creates addon item in inventory, clones weapon back to parent section |
| `menu_scope(weapon)` | Context menu string ("Detach Scope") |
| `menu_scope_inv(weapon)` | Inventory context menu string |
| `func_scope(weapon)` | Called from menu, calls `detach_scope` |

### Triggering
- `ActorMenu_on_item_drag_drop` callback (drag scope onto weapon)
- `actor_on_item_use` callback (use scope item with weapon equipped)

---

## 14.4 Suppressor System (lines 165-242, by TKGP/Tronex)

### Keybind
- `kCUSTOM13` — toggle suppressor

### Flow
```
test_silencer() → triggered by keypress
  → checks silencer status (attached/detached)
  → hides weapon
  → toggle_silencer()
    → weapon_addon_attach(suppressor) or weapon_addon_detach(section, true)
    → plays attach/detach sounds (inv_attach_addon / inv_detach_addon)
    → CreateTimeEvent(1500ms, re-equip)
```

### Parameters
- `sil_delay = 1500ms` — delay before weapon re-equip after toggle

---

## 14.5 Ammo System (lines 244-549)

### Constants
- `_NO_DAMAGED_AMMO = true` — converts `verybad` → `bad` quality ammo

### Functions
| Function | Purpose |
|----------|---------|
| `relocate_ammo_to_actor(actor, npc, section, amount)` | Creates ammo in actor inventory from NPC |
| `relocate_ammo_from_actor(actor, npc, section, amount)` | Transfers ammo from actor to NPC (handles partial boxes via `alife_process_item`) |
| `ammo_aggregation(obj, npc)` | Sorts/merges ammo boxes; replaces damaged ammo; fills full boxes, drops remainder |
| `ammo_aggregation_full(npc_id)` | Aggregates ALL ammo types for an NPC |
| `ammo_injection(obj_1, obj_2, sec_1, sec_2)` | Drag-drop ammo into weapon: unloads old type, changes ammo type, fills magazine, plays reload effects |
| `unload_all_weapons()` | Forced unload of all weapons in ruck |
| `remove_extra_ammo(npc_id)` | Cleans duplicate ammo boxes on NPC (keeps 1 per type) |

---

## 14.6 Ammo Wheel UI (lines 551-835, by Tronex)

### Trigger
- `kWPN_NEXT` keybind

### Class: UIWheelAmmo (extends CUIScriptWnd)
- XML: `ui_wheel_ammo.xml`
- Shows up to 12 ammo types with availability + counts
- `Reset(obj)` — reads weapon ammo list, iterates inventory for counts, highlights current type
- `SwitchNextAmmo()` — cycles to next available type; unloads magazine, sets new type, reloads
- `OnAmmo(n)` — direct selection; same unload/set/reload cycle
- `OnKeyboard()` — handles kWPN_NEXT (cycle), number keys (direct select), kQUIT/kUSE (close)

---

## 14.7 Overheat System (lines 838-933)

### Constants
- `can_overheat = true` (global toggle)
- `overheat_threshold = 100`
- `max_overheat = 150`
- `decrease_quant = 0.2` (below threshold) or `0.1` (above threshold)

### Flow
```
actor_on_update callback:
  → Resets overheat to 0 on weapon switch
  → Reads RPM from ui_wpn_params.GetRPM(wpn:section())
    → calculates time_quant = rpm / 100
  → Checks weapon_state == 5 (firing) via utils_stpk.get_weapon_data()
  → Accumulates: overheat = min(overheat + time_quant, max_overheat)
  → Above threshold: play industrial_particles\weapon_smoke at fire_bone
  → Decrease overheat by decrease_quant per frame
```

---

## 14.8 Weapon Jam System (xr_weapon_jam.script)

### Tracking
- `GUN_TRACKING[id]` table — counts `ammo_spent` per NPC weapon

### Jam Formula
```
chance = clamp(base_ch_rank * ammo_spent, 0, max_ch_rank)
```

### Per-Rank Config (xr_weapon_jam.ltx)
| Rank | Base Chance | Max Chance |
|------|------------|------------|
| Novice | 10 | 25 |
| Stalker | 8 | 20 |
| Veteran | 5 | 10 |
| Master | 2 | 2 |
| Legend | 1 | 1 |

### On Jam
- Weapon status set to jammed
- Magazine unloaded (simulating clearing)
- For actor: dispatches `actor_on_weapon_jammed` callback → `bind_stalker_ext`

---

## 14.9 Weapon Callbacks (via bind_stalker_ext)

| Function | Callback | Parameters |
|----------|----------|------------|
| `actor_on_weapon_fired` | `actor_on_weapon_fired` | `obj, wpn, ammo_elapsed, grenade_elapsed, ammo_type, grenade_type` |
| `actor_on_weapon_no_ammo` | `actor_on_weapon_no_ammo` | `wpn` |
| `actor_on_weapon_zoom_in` | `actor_on_weapon_zoom_in` | `wpn` |
| `actor_on_weapon_zoom_out` | `actor_on_weapon_zoom_out` | `wpn` |
| `actor_on_weapon_jammed` | `actor_on_weapon_jammed` | `wpn` |
| `actor_on_weapon_magazine_empty` | `actor_on_weapon_no_ammo` | `wpn, ammo_total` |
| `actor_on_weapon_lowered` | `actor_on_weapon_lower` | `wpn` |
| `actor_on_weapon_raised` | `actor_on_weapon_raise` | `wpn` |
| `actor_on_weapon_reload` | `actor_on_weapon_reload` | `wpn, ammo_total` |
| `actor_on_hud_animation_end` | `actor_on_hud_animation_end` | `item, section, motion, state, slot` |

### Engine Hook: CActor_Fire
`_g.script` exports `CActor_Fire()` which fires `actor_on_weapon_before_fire` — can block firing entirely.

---

## 14.10 Weapon LTX Config Template

From `defines.ltx` + `w_aks74u.ltx` (575 lines):

```
[wpn_ak74u:identity_immunities,weapon_probability,default_weapon_params,wpn_aks74u_sounds]
```

### Parameter Categories
| Category | Example |
|----------|---------|
| **Identity** | `class=WP_AK74`, `slot=2`, `animation_slot=8` |
| **Inventory** | `inv_weight=2.48`, `cost=20870`, `repair_type=rifle_5` |
| **Ammo** | `ammo_class=...`, `ammo_mag_size=30`, `startup_ammo=90` |
| **Scopes** | `scopes=1p29,kobra,ps01`, `scope_status=0` |
| **Silencer** | `silencer_name=wpn_sil_pbs4`, `silencer_status=2` |
| **GL** | `grenade_class=...`, `grenade_launcher_status=0` |
| **Ballistics** | `hit_power=0.485`, `hit_impulse=24`, `bullet_speed=735`, `fire_distance=900`, `rpm=700` |
| **Accuracy** | `fire_dispersion_base=0.56`, `cam_dispersion=0.646`, `PDM_disp_*` |
| **Misfire** | `misfire_probability=0.005`, `misfire_start_condition=0.7`, `misfire_end_condition=0.1` |
| **Degradation** | `condition_shot_dec=0.0009`, `condition_queue_shot_dec=0.0009` |
| **Fire modes** | `fire_modes=1,-1` (single, auto) |
| **Variants** | Scope variants: `wpn_ak74u_kobra`, `wpn_ak74u_1p29`, `wpn_ak74u_ps01`; plus camo/custom/old/snag |

---

## 14.11 Weapon Upgrades (weapon_upgrades.ltx, 524 lines)

### Upgrade Sections
`upgrade_section_a` through `upgrade_section_j3`

### Modifiable Params
`cost`, `ammo_mag_size`, `hit_power` (multi-value for progressive), `bullet_speed`, `rpm`, `hit_impulse`, `ammo_limit`

### Per-Upgrade Fields
`scheme_index`, `effects`, `section`, `precondition_functor`, `effect_functor`, `prereq_functor`, `name`, `description`, `icon`

### Per-Weapon Upgrade Configs
138 files in `configs/items/weapons/upgrades/w_*_up.ltx`

---

## 14.12 Ballistics Pipeline

```
1. Weapon LTX: base hit_power (4-value vector), bullet_speed, fire_distance, hit_impulse
2. Ammo LTX: multipliers k_hit, k_impulse, k_ap, k_disp, k_air_resistance
3. game_difficulties.script: g_hit_pwr_modif difficulty modifier
4. Engine: cobj:GetHitPower() applies distance falloff
5. UI: ui_wpn_params.script normalizes: damage = normalize(k_hit * hit_power, 0, 1.5)
```

### Ammo Parameters (weapon_ammo.ltx, 5,232 lines)
```
[ammo_base] → [ammo_5.45x39_fmj]
k_hit=1.0          k_impulse=0.6
k_ap=0.4           k_disp=0.66
k_air_resistance=0.25
buck_shot          explosive          impair
tracer             tracer_color_ID    wm_size
box_size=15        tier=2
```

Quality variants: `_bad`, `_verybad` — degraded stats, lower cost, `_NO_DAMAGED_AMMO` converts `verybad→bad`.

---

## 14.13 Weapon Classes (from _g.script CLSID mapping)

```
WP_AK74, WP_BM16, WP_GROZA, WP_HPSA, WP_KNIFE, WP_LR300,
WP_PM, WP_RG6, WP_RPG7, WP_SHOTGUN, WP_AUTO_SHOTGUN,
WP_SVD, WP_SVU, WP_USP45, WP_VAL, WP_VINTOREZ, WP_WALTHER
```

---

## 14.14 NPC Weapon State (state_mgr_weapon.script)

GOAP-style evaluators for NPC weapon state:
- `eva_state_mgr_weapon` — strapped/unstrapped/fire/drop states
- `eva_state_mgr_weapon_locked` — locked state evaluator

Controls NPC weapon lowering/raising/holstering.

---

## 14.15 ZONE Implications

| Aspect | ZONE Plan |
|--------|-----------|
| item_weapon.script | Keep base logic, remove GAMMA-specific ammo aggregation changes |
| Scope system | Keep — clean, well-structured, engine-based |
| Suppressor system | Keep — sound + keybind independent |
| Ammo wheel | Keep — good UX, clean code |
| Overheat | Keep — but make config-driven (LTX params, not hardcoded constants) |
| Jam system | Keep — but move per-rank values to LTX |
| 138 upgrade configs | Collapse into single `zone_weapons_upgrades.ltx` |
| weapon_ammo.ltx (5,232L) | Keep as `zone_weapons_ammo.ltx` — data only |
| Ballistics pipeline | Keep — engine + LTX driven, no Lua changes needed |
| Weapon callbacks | Route through `zone_events` dispatcher instead of direct `bind_stalker_ext` |
