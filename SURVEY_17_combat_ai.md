# SURVEY 17: Combat AI System

---

## 17.1 Architecture Overview

The Anomaly GOAP combat AI is split across ~20+ script files forming a layered system:

```
modules.script → Generic Scheme Registry
  ├── xr_combat.script (112L) — Combat scheme dispatcher
  │    ├── xr_combat_camper.script (182L) — Hold position, shoot from cover
  │    ├── xr_combat_monolith.script (273L) — Aggressive advance, close distance
  │    └── xr_combat_zombied.script (296L) — Relentless advance
  ├── xr_danger.script (913L) — Danger detection & response
  ├── xr_combat_ignore.script (447L) — Enemy filtering & overrides
  ├── xr_cover.script (183L) — Standalone cover-seeking
  ├── xr_camper.script (591L) — Patrol/sniper pre-combat
  └── axr_fight_from_cover.script (384L) — Cautious cover-fighting

Engine:
  ├── post_combat_idle.script (233L) — 20-25s cooldown after enemy lost
  ├── cover_manager.script (195L) — Squad cover coordination
  ├── xr_hit.script (60L) — Hit event → scheme transition
  └── xr_death.script (63L) — Death event → info callbacks

GAMMA Rework:
  ├── schemes_ai_gamma.script (324L) — Training tiers + dumb NPC system
  ├── xr_danger.script (985L) — Actor-specific detection, torch/weight
  └── xr_combat_camper.script (188L) — 3s forget time, no look_around

Useful Idiots (Mod 450):
  ├── illish/patches/xr_combat.lua (261L) — 4 custom combat modes
  ├── illish/patches/xr_danger.lua (168L) — Danger fixes + companion control
  ├── illish/lib/combat.lua (366L) — Combat utilities
  └── idiots_combat_*.script (4 files) — Assault, support, snipe, guard
```

---

## 17.2 GOAP Combat Flow

```
1. Engine detects enemy → best_enemy() is set
2. xr_combat_ignore.is_enemy() filters validity
3. xr_combat.evaluator_check_combat checks script_combat_type
4. If script type set → combat_planner activates sub-scheme
   ├── "camper"    → xr_combat_camper (shoot from cover, hold)
   ├── "monolith"  → xr_combat_monolith (advance, close, fight)
   ├── "zombied"   → xr_combat_zombied (relentless advance)
   ├── Custom (UI) → assault / support / snipe / guard modes
5. If no script type → engine default combat behavior
6. post_combat_idle → 20-25s cooldown when enemy lost
```

### State Manager Cross-Link
```
action_combat_planner (ID 89) requires evaluator_state_mgr_idle (state_mgr+1) = true
→ NPCs cannot enter combat unless state manager permits
→ GAMMA models set anim states: assault, hide_fire, threat, raid, search
```

---

## 17.3 xr_combat.script (112 lines)

### Scheme Registration
- Registered as generic scheme via `modules.script:setup_generic_scheme`
- Stub file — delegates to sub-schemes

### Function: `set_combat_type(npc, actor, t)`
Reads `combat_type` condlist from ini; stores in storage: `"camper"`, `"monolith"`, `"zombied"`, or nil

### Evaluators
| Evaluator | ID | Logic |
|-----------|----|-------|
| `evaluator_check_combat` | `script_combat` | alive + enabled + best_enemy + script_combat_type not nil |
| `evaluator_enemy` | `property_enemy` (engine) | `best_enemy() ~= nil` |

### Precondition System
- Sets `world_property(script_combat, false)` on engine's `action_combat_planner`
- Script combat gate: `evaluator_check_combat` must return true for script combat to run

---

## 17.4 xr_danger.script (Base: 913 lines / GAMMA: 985 lines)

### Danger Types (from danger_object constants)
| Type | Default Inertion (ms) |
|------|----------------------|
| grenade | configurable |
| entity_corpse | configurable |
| entity_attacked | configurable |
| attacked | configurable |
| bullet_ricochet | configurable |
| enemy_sound | configurable |
| attack_sound | configurable |
| entity_death | configurable |
| hit | configurable |
| sound | configurable |
| visual | configurable |

### Danger Level Calculation
1. **Inertion**: if `time_global() < danger_time + inertion`, keep current danger
2. **Ignore Distance**: `danger_in_radius()` checks if danger position < ignore_distance
3. **is_danger() filter chain**:
   - Heavy wounded NPCs never react
   - Hostages never react
   - Grenade: only if has dependent_object (thrower), not zombied
   - Corpse: same faction, known killer alive, death within 12,000s
   - Other: relation >= 2 (hostile), excludes corpse_detection/help_wounded NPCs
   - Script danger: from `npc_on_hear_callback`, 7,000ms inertion

### GOAP Structure
| Evaluator | ID | Logic |
|-----------|----|-------|
| `evaluator_danger` | `property_danger` | inertion + `is_danger()` |
| `evaluator_check_danger` | 188113 | alive + stalker + danger_flag + type in {attacked, corpse, grenade} |

| Action | ID | Stages |
|--------|----|--------|
| `action_danger` | 188113 | Stage 1-6: flees grenade, investigates corpse, seeks cover on attacked |

### GAMMA AI Rework Changes
- Actor-specific `DangerInertionActor` / `DangerIgnoreActor` tables
- `npc_on_update` callback — torch/weight detection (disabled by default)
- `npc_on_hit_callback` **commented out** — buggy in base
- Relation check: always react to actor danger
- Corpse investigate: reduced to stage >= 2 (vs stage >= 4)
- Added `world_property(property_anomaly, false)` precondition

---

## 17.5 Combat Sub-Schemes

### xr_combat_camper.script (Base: 182L / GAMMA: 188L)
| Evaluator | Logic |
|-----------|-------|
| `evaluator_combat_camper` | `script_combat_type == "camper"` |
| `evaluator_see` | alive + best_enemy + see(enemy) |

| Action | Preconditions | Behavior |
|--------|--------------|----------|
| `action_shoot` | alive, enemy, script_combat, camper_enable, see | `hide_fire` state |
| `action_look_around` | script_combat, camper_enable, NOT see | `hide` state, 90s forget |

**GAMMA changes:** forget_time 30s→3s, change_dir_time 15s→1.5s, **removed look_around action** (comment-only reg)

### xr_combat_monolith.script (273 lines)
| Action | Preconditions | Behavior |
|--------|--------------|----------|
| `action_fight_close` | see + close (20-35m) | `hide_fire` |
| `action_fight_far` | see, NOT close | `assault_fire` + move toward |
| `action_look_around` | on_pos, NOT see | 30s forget, random direction |
| `action_go_to_pos` | NOT on_pos | `assault` toward last seen pos |

### xr_combat_zombied.script (296 lines)
| Action | Preconditions | Behavior |
|--------|--------------|----------|
| `action_zombie_shoot` | alive, zombied, script_combat, enemy | Chase, `raid_fire` if seen, `threat_fire` if <3m |
| `action_zombie_go_to_danger` | alive, zombied, NOT enemy, danger | Move toward danger |

---

## 17.6 Enemy Filtering — xr_combat_ignore.script (447 lines)

### `is_enemy(obj, enemy, no_memory)` — Main Gate
Returns false for:
- Crows, dead entities
- Critically wounded NPCs
- Bribed factions
- Companions in stealth
- Surge shelter-guarding NPCs
- NPCs in safe zones
- Distance-limited stalkers (night/rain range limits)
- Monsters beyond 70m or vertical diff >30m

### Range Limits
| Condition | Range |
|-----------|-------|
| Night/rain vs actor | 100m |
| Stalker-stalker at night | 75m |
| Heavy rain | 60m |
| Cordon military vs stalker | 60m |
| Monster range | 70m |
| Vertical difference | 30m |

### Memory Time
- Non-actor: 60s
- Actor: 120s
- Negative memory also expires

### GAMMA Stealth Overhaul
- Randomized patience: `rnd = 180-480s`, `dist_rnd = 18k-33k`
- Variable "patience" makes NPC combat behavior less predictable

---

## 17.7 GAMMA Scheme Decision (schemes_ai_gamma.script, 324 lines)

### Training Tables
| Category | Factions |
|----------|----------|
| `trained_f` | merc, duty, freedom, military |
| `untrained_f` | stalker, bandit, ecolog, csky, renegade |
| `antagonist_f` | monolith, sin, unisg |

### `scheme_camper(enemy, npc, actor)`
Determines if NPC uses `"camper"` combat type:
- Faction training table lookup
- Rank-based "dumbness" chance (1/5 random)
- Ranged weapon check
- Distance bands: core 2-15m, long >15m
- Memory time factor
- NPC/enemy health check

### `scheme_mono(enemy, npc, actor)`
Returns true for antagonist factions.

### Dumb NPC System
Random 1/5 chance NPC is "dumb":
- Ignores combat at >250m distance
- Forgets enemy faster

---

## 17.8 Useful Idiots Combat (Mod 450)

### Patches Applied
| Patch | Effect |
|-------|--------|
| `xr_combat.lua` | Forces combat type re-evaluation every frame. Injects 4 custom combat modes. Fixes companion stuck combat. Custom weapon selection. |
| `xr_danger.lua` | Fixes danger type mappings. Rewrites `is_danger()` with fixes. Companion-only grenade/hit danger reaction. Prevents hear callback re-entry. |

### 4 Custom Combat Modes
| Mode | Behavior |
|------|----------|
| `idiots_combat_assault` | Aggressive advance, flank |
| `idiots_combat_support` | Follow assault, cover fire |
| `idiots_combat_snipe` | Stay back, precision fire |
| `idiots_combat_guard` | Protect position, hold fire until engaged |

### Companion-Specific Changes
- Companions only react to grenade and hit dangers
- Otherwise just look toward enemy but ignore danger
- Ammo preservation across inventory GUI operations
- Forced combat type re-evaluation (fixes stuck companions)

---

## 17.9 Additional Combat Files

| File | Lines | Purpose |
|------|-------|---------|
| `post_combat_idle.script` | 233 | 20-25s cooldown, walk to cover, contextual animations (hide, caution, raciya, give_orders) |
| `cover_manager.script` | 195 | Squad-level cover coordination via `find_best_cover()` |
| `axr_fight_from_cover.script` | 384 | Vertex reservation system for cover coordination |
| `xr_cover.script` | 183 | Standalone cover-seeking via `best_cover(rand_pos, enemy_pos, cover_dist, 1, 150)` |
| `xr_camper.script` | 591 | Patrol/sniper pre-combat scheme. Sniper scan table, cover-aware body states |
| `xr_hit.script` | 60 | Hit event → scheme transition (`try_switch_to_another_section`) |
| `xr_death.script` | 63 | Death event → info callbacks |
| `smart_covers_combat.script` | 879 | Combat smart cover loopholes |
| `smart_covers_combat_front.script` | ~200 | Front-only combat cover |
| `smart_covers_combat_prone.script` | ~200 | Prone combat cover |
| `smart_covers_loophole_*.script` | ~30 files | Individual loophole definitions |
| `sim_offline_combat.script` | ~300 | Offline combat simulation |
| `mob_combat.script` | ~200 | Monster combat |
| `heli_combat.script` | ~200 | Helicopter combat |
| `combat_restrictor.script` | ~100 | Combat area restriction |

---

## 17.10 Engine Callbacks

| Callback | Used By | Purpose |
|----------|---------|---------|
| `npc_on_hit_callback` | xr_danger, xr_combat_ignore | Track hits, create danger, check overrides |
| `npc_on_hear_callback` | xr_danger | Sound-based script danger |
| `npc_on_death_callback` | xr_danger, xr_combat_ignore | Store killer position, clean state |
| `npc_on_update` | xr_danger (GAMMA only) | Torch/weight detection |
| `squad_on_npc_death` | xr_combat_ignore | Clean squad entries |
| `on_game_load` | xr_combat_ignore | Initialize ignored zones |

---

## 17.11 ZONE Implications

| System | ZONE Plan |
|--------|-----------|
| 6 combat sub-schemes | Keep all as `zone_npc.combat_*` sub-modules |
| GAMMA AI Rework (3 files) | Merge into base — 3s forget, torch/weight, training tiers |
| Useful Idiots combat (4 modes) | CUT — companion system stripped for co-op (Section 9) |
| xr_combat_ignore (447L) | Keep base logic — enemy filtering is essential |
| post_combat_idle (233L) | Keep — prevent frozen NPCs |
| cover_manager + smart_covers | Keep — squad coordination |
| 5+ monkey-patches | Replace with `zone_events` dispatching `npc_combat_update` |
| Training tier system | Keep — config-driven via `zone_alife.ltx` |
| Danger inertion config | Move from LTX to `zone_alife.ltx` |
