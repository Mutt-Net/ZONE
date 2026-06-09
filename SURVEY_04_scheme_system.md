# SURVEY 04: NPC Scheme/Action/Evaluator System

The Anomaly engine uses a **GOAP (Goal-Oriented Action Planning)** architecture for NPC behavior, organized through a hierarchical scheme system.

---

## 4.1 Architecture Overview

```
modules.script (Scheme Registry)
  │ LoadScheme("xr_meet", "meet", stype_stalker)
  │ LoadScheme("xr_wounded", "wounded", stype_stalker)
  │ LoadScheme("xr_danger", "danger", stype_stalker)
  │ ...
  ▼
xr_logic.script (Scheme Activator)
  │ initialize_obj() → configure_schemes() → activate_by_section()
  │ → calls _G[filename].set_scheme(npc, ini, scheme, section, gulag)
  │   → setup_generic_scheme() → xr_logic.assign_storage_and_bind()
  │     → add_to_binder() → registers evaluators + actions
  ▼
state_mgr.script (GOAP Sub-Planner)
  │ Manages NPC state transitions (idle_combat / idle_alife / logic_active)
  │ Cross-links to engine planners:
  │   stalker_ids.action_combat_planner (89)
  │   stalker_ids.action_danger_planner (91)
  │   stalker_ids.action_anomaly_planner (90)
  ▼
Engine GOAP Planner (C++ side)
  │ Evaluates properties → selects actions → executes
  │ stalker_ids provide 37+ engine action IDs + 8+ property IDs
```

---

## 4.2 Scheme Types (modules.script)

| Constant | Value | NPC Type |
|----------|-------|----------|
| `stype_stalker` | 0 | Human NPCs |
| `stype_mobile` | 1 | Monsters |
| `stype_item` | 2 | Physics items |
| `stype_heli` | 3 | Helicopters |
| `stype_restrictor` | 4 | Level restrictors |
| `stype_trader` | 5 | Traders |

### Generic Schemes (always active)
```
xr_meet              — NPC meeting/talk
xr_wounded           — Wounded behavior
xr_danger            — Danger perception
xr_abuse             — Abuse reaction
xr_gather_items      — Item gathering
xr_help_wounded      — Help wounded NPCs
xr_corpse_detection  — Corpse looting
axr_npc_vs_heli      — Attack helicopters
axr_npc_vs_box       — Attack boxes
axr_radio_in_heli    — Radio in heli
axr_turn_on_campfire — Campfire lighting
rx_ff                — Friendly fire
xrs_facer            — Melee/punch
xrs_kill_wounded     — Execute wounded
axr_fight_from_cover — Cover combat
```

### Active Schemes (activated by NPC logic section)
```
xr_walker, xr_remark, xr_cover, xr_sleeper, xr_camper,
xr_combat, xr_death, xr_hit, xr_combat_ignore,
xr_combat_zombied, xr_patrol, xr_smartcover,
xr_companion, xr_animpoint, xr_reach_task
```

### Monster Schemes
```
mob_remark, mob_walker, mob_combat, mob_death,
mob_jump, mob_home, mob_trader, mob_trade
```

---

## 4.3 Action ID Hierarchy (xr_actions_id.script)

Actions are organized in a **hierarchical block chain** with 1024-offset blocks:

```
global_actions           = stalker_ids.action_script  → 92
    ├── stohe_actions    = 312
    │   ├── stohe_meet_base          = 342
    │   ├── stohe_camper_base        = 402
    │   ├── animpoint_action         = 452
    │   ├── corpse_exist             = 142  (also: stalker_ids.action_script + 50)
    │   ├── wounded_exist            = 147  (also: stalker_ids.action_script + 55)
    │   └── sidor_actions = 1336
    │       ├── sidor_act_wounded_base = 1346
    │       └── chugai_actions = 2360
    │           └── zmey_actions = 3384
    │               └── jon_actions = 4408
    │                   └── narrator_actions = 5432
    │                       └── peacemaker_actions = 6456
    ├── state_mgr          = 192  (stohe_actions - 120)
    ├── state_mgr + 1      = 193  (idle_combat)
    ├── state_mgr + 2      = 194  (idle_alife)
    └── state_mgr + 3      = 195  (idle_items)
```

### How This Maps to GOAP:

Each scheme registers its own set of evaluators (property conditions) and actions (operators). The engine's GOAP planner evaluates all registered evaluators, selects an action based on preconditions, and executes it. Schemes cross-link via `configure_actions()` — e.g., `xr_corpse_detection` adds `corpse_exist == false` as a precondition to `state_mgr + 2` and `alife` to prevent idle behavior while looting.

---

## 4.4 Evaluator ID Hierarchy (xr_evaluators_id.script)

```
id_start = stalker_ids.property_script

state_mgr             = id_start + 100
state_mgr + 1         = id_start + 101  (idle_combat evaluator)
state_mgr + 2         = id_start + 102  (idle_alife evaluator)
state_mgr + 4         = id_start + 104  (logic_active evaluator)

stohe_meet_base       = id_start + 1030
sidor_wounded_base    = id_start + 2010

corpse_exist          = id_start + 50
wounded_exist         = id_start + 55

combat_camper_base    = id_start + 3130
zmey_companion_base   = id_start + 4550
```

---

## 4.5 state_mgr.script — GOAP Sub-Planner (621 lines)

The state manager is the **NPC state machine that controls all behavior transitions**.

### Evaluators
| ID | Evaluator | Purpose |
|----|-----------|---------|
| state_mgr + 1 | evaluator_state_mgr_idle | True if combat/danger/anomaly planners inactive |
| state_mgr + 2 | evaluator_state_mgr_idle_alife | True if NPC should return to ALife |
| state_mgr + 4 | evaluator_state_mgr_logic_active | True if NPC has active logic section |
| state_mgr + 5 | evaluator_state_mgr_idle_items | True if items evaluator inactive |

### Actions
| ID | Action | Purpose |
|----|--------|---------|
| state_mgr + 1 | act_state_mgr_to_idle | Transition to idle (combat planner) |
| state_mgr + 2 | act_state_mgr_to_idle | Transition to idle (alife planner) |
| state_mgr + 3 | act_state_mgr_to_idle | Transition to idle (items) |

### bind_manager() — The Critical Cross-Link

`bind_manager()` adds preconditions to the engine's built-in action planners:

```lua
xr_actions_id.alife (88) requires evaluator_state_mgr_idle_alife (state_mgr+2) = true
stalker_ids.action_combat_planner (89) requires evaluator_state_mgr_idle (state_mgr+1) = true
stalker_ids.action_danger_planner (91) requires evaluator_state_mgr_idle (state_mgr+1) = true
stalker_ids.action_anomaly_planner (90) requires evaluator_state_mgr_idle (state_mgr+1) = true
```

This means: NPCs cannot enter combat/danger/anomaly mode unless the state manager permits it. Schemes like `xr_corpse_detection` can set `state_mgr+2 = false` to keep NPCs in looting mode.

### set_state/get_state Helpers
```lua
state_mgr.set_state(npc, state_name, ...)     — Set NPC animation state
state_mgr.get_state(npc)                      — Get current state name
state_mgr.is_npc_in_combat(npc)               — Combat check
```

---

## 4.6 state_mgr_animation.script (520 lines)

Animation class with IN/IDLE/OUT state machine:
- `prop` — timing: {`anim_end`, `anim_part`, `anim_interval`}
- `into` — transition-in animation sequences
- `idle` — loop animation
- `out` — transition-out animation sequences
- `rnd` — random variations (weighted selection)
- Special actions: attach/detach items, play sounds, apply hits, call functions (`func`)
- Weapon slot-aware animation selection

---

## 4.7 state_mgr_animation_list.script (1,034 lines)

Complete NPC animation state definitions. Key states:

| State | Purpose |
|-------|---------|
| `idle` | Standing idle |
| `idle_chasovoy` | Guard sentry |
| `caution` | Alert/cautious |
| `poisk` | Searching |
| `hide` | Taking cover |
| `play_guitar`, `play_harmonica` | Instrument playing |
| `hello`, `refuse`, `claim`, `backoff`, `punch` | Social interactions |
| `sleeping` | Sleep |
| `wounded`, `wounded_heavy_1/2/3`, `wounded_zombie` | Injury states |
| `binocular`, `salut`, `hands_up`, `raciya` | Special actions |
| `eat_*`, `smoking_*` | Consumable use |
| `field_dress`, `search_corpse` | Corpse looting |
| `cr_medical_1/2` | Medical treatment |
| `help_wounded` | Helping others |
| `light_campfire` | Campfire interaction |
| `prone`, `climb`, `barricade`, `sit_korta` | Movement states |
| `drunk_*` | Alcohol effects |

---

## 4.8 Scheme Lifecycle

### Registration Flow
```
1. modules.script: LoadScheme(filename, schemename, stype)
   → schemes[schemename] = filename
   → schemes_by_stype[stype][schemename] = true

2. NPC logic section activates scheme
   → xr_logic.activate_by_section(npc, ini, section)
     → calls _G[filename].add_to_binder(npc, ini, scheme, section, stype, temp)
       → evaluator = EvaluatorClass(scheme, stype)
       → action = ActionClass(scheme, stype)
       → npc:motivation_action_manager():add_evaluator(evaluator)
       → npc:motivation_action_manager():add_action(action)

3. configure_actions() called once per NPC after all schemes loaded
   → Sets preconditions on other actions to prevent conflicts
     e.g., corpse_exist == false required for alife action

4. Every frame: GOAP evaluates properties → selects best action → executes
```

### Generic Scheme Pattern (from xr_corpse_detection.script)
```lua
function add_to_binder(npc, char_ini, scheme, section, st, temp)
    -- Create evaluator
    local ev = evaluator_corpse("corpse_exist", st)
    npc:motivation_action_manager():add_evaluator(ev)
    
    -- Create action
    local act = action_search_corpse(name, "action_search_corpse", st)
    npc:motivation_action_manager():add_action(act)
    
    -- Set preconditions
    act:add_precondition(world_property(stalker_ids.property_alive, true))
    act:add_precondition(world_property(stalker_ids.property_enemy, false))
    act:add_precondition(world_property(stalker_ids.property_danger, false))
    act:add_precondition(world_property(evaluator_ids.corpse_exist, true))
    
    -- Set effect
    act:add_effect(world_property(evaluator_ids.corpse_exist, false))
end

function configure_actions(npc, ini, scheme, section, st)
    -- Cross-link: suppress alife while looting
    modules.add_common_precondition(scheme, action)
end
```

---

## 4.9 actor_binder (bind_stalker.script, 498 lines)

The `actor_binder` class (from Tactical Compass, overriding base Anomaly) manages all actor lifecycle hooks. It delegates 33 methods to `bind_stalker_ext`:

### Lifecycle Hooks (8)
```
actor_on_init(binder)
actor_on_net_spawn(binder)
actor_on_net_destroy(binder)
actor_on_reinit(binder)
actor_on_first_update(binder, delta)
actor_on_update(binder, delta)
actor_on_save(binder, packet)
actor_on_load(binder, reader)
```

### Engine Event Delegations (25)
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

### Mods That Implement bind_stalker_ext Methods
| Mod | Method(s) Added |
|-----|-----------------|
| aaaa_script_fixes_mp.script | `actor_on_item_before_pickup` |
| bind_stalker_monkey.script (Mags Redux) | `actor_on_weapon_jammed` |
| perk_based_artefacts.script | Reads/writes `invulnerable_time` |
| soulslike_scenarios.script | Reads/writes `invulnerable_time` |
| _g.script (Log spam remover) | Reads `invulnerable_time` in BeforeHit |
