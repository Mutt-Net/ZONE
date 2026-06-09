# SURVEY 07: Economy & Loot Systems

The death loot pipeline is one of the most heavily-patched systems in GAMMA (5+ mods monkey-patch `death_manager.create_release_item`).

---

## 7.1 Architecture Overview

```
itms_manager.script (1,534 lines) — Central item registry
  │ Loads: itms_manager.ltx, arty_container.ltx, parts.ltx,
  │        craft.ltx, death_generic.ltx, item_rewards.ltx
  │ Registers 8 engine callbacks
  │ Provides: ini_death reference, item spawning, booster gate
  ▼
death_manager.script (1,075 lines) — NPC death loot spawning
  │ create_release_item(npc) — THE main loot spawner
  │ Monkey-patched by haru_skills.script
  │     └── called from: xr_corpse_detection, xr_motivator, player corpse search
  ▼
death_generic.ltx (759 lines) — Drop condition tables
  │ weapon_drop_condition, outfit_drop_condition by rank
  │ item_count (300+ items with min/max stacks)
  │ keep_items (50+ quest items protected)
  │ spawn_by_story_id (3 story-triggered spawns)
  │ #include death_items.ltx (4,070 lines)
  ▼
death_items.ltx (4,070 lines) — Per-faction per-rank loot tables
  │ per-faction tables: stalker, army, bandit, monolith, etc.
  │ per-rank variants: novice, experienced, veteran, master, legend
  │ private items: faction-specific gear
  │ Progressive inheritance: stalker_legend:stalker_master,private_experienced
  ▼
haru_skills.script (~500 lines) — Skill system
  │ Monkey-patches death_manager.create_release_item
  │ Adds scavanger_effect: duplicate or remove items based on scavenging skill
  │ Monster loot: hunting_skill modifies monster loot tables
  ▼
grok_dynamic_despawner.script (318 lines) — NPC cap/despawn
  │ alife_release() called directly — BYPASSES death_manager loot!
  │ Loot loss on despawn (known issue, no integration with death pipeline)
```

---

## 7.2 itms_manager.script (1,534 lines)

### Configs Loaded
| Config | Purpose |
|--------|---------|
| `itms_manager.ltx` | Base item settings |
| `arty_container.ltx` | Artefact container definitions |
| `parts.ltx` | Weapon parts definitions |
| `craft.ltx` | Crafting recipes |
| `death_generic.ltx` | Death drop tables (shared) |
| `item_rewards.ltx` | Reward tables |

### Engine Callbacks Registered (8)
| Callback | Handler | Purpose |
|----------|---------|---------|
| `actor_on_item_before_use` | Booster gate | Block use if active effect is strictly stronger |
| `actor_on_first_update` | ItemProcessor init | Post-spawn item property application |
| `actor_on_item_drop` | Drop handler | Cleanup on item drop |
| `actor_on_item_use` | Use handler | Item consumption tracking |
| `actor_on_item_take` | Take handler | Item pickup processing |
| `ActorMenu_on_item_drag_drop` | Drag-drop handler | Inventory reorganization |
| `ActorMenu_on_item_focus_receive` | Focus handler | Compatibility highlighter |
| `save_state` | State save | Persist item manager state |

### Booster Gate (lines 107-201)
Compares active booster effects against new item — blocks use if new item is strictly weaker:
```lua
for _, effect in pairs(active_boosters) do
    if effect.stat == item.effect.stat and effect.value >= item.effect.value then
        return false  -- Block: current effect is already better
    end
end
```

### Compatibility Highlighter (lines 401-509)
Scans inventory for compatible ammo/scopes/parts/repair kits on focus receive:
- Ammo → highlight weapons that use it
- Scopes → highlight compatible weapons
- Parts → highlight damaged weapons that can use it

### ItemProcessor Class (lines 1131-1456)
Deferred post-spawn item modification applied on first update:
- Set condition (random range or fixed)
- Set uses count
- Set ammo count
- Used for world items and spawned items

### Mods That Replace itms_manager
| Mod | What It Overrides |
|-----|-------------------|
| Wildkins' Ammo Parts | Booster gate disabled |
| BHS (Body Health System) | Booster gate disabled |
| Starter items not broken | Booster gate disabled |

---

## 7.3 death_manager.script (1,075 lines)

### create_release_item(npc) — The Main Loot Spawner

Called when NPC dies and is first looted. If already looted (`death_dropped` flag), returns early.

Flow:
```
1. decide_items_to_keep(npc)
   For each item in NPC inventory:
   ├── keep_item(npc, item):
   │   ├── Check keep_items whitelist (quest items)
   │   ├── Release animation items
   │   ├── Adjust weapon condition by rank (set_weapon_drop_condition)
   │   ├── Adjust outfit condition by rank
   │   ├── Release excess ammo/grenades (> threshold)
   │   └── Enforce keep_one limit (1 per corpse for grenades etc.)
   │
2. spawn_by_story_id() — Story-triggered guaranteed spawns
3. dont_spawn_loot flag check
4. try_spawn_ammo(npc) — Ammo matching NPC's weapon
5. try_spawn_powders(npc) — Crafting powders (30%)
6. try_spawn_bullets(npc) — Crafting bullets (20%)
7. try_spawn_casings(npc) — Crafting casings (20%)
8. try_spawn_sin_artefacts(npc) — ~13% for Sin faction
9. spawn_cosmetics(npc) — Outfit/helmet from NPC visual
10. create_item_list(npc, community, rank, is_private) — Loot tables
```

### keep_item() Logic
| Item Type | Treatment |
|-----------|-----------|
| Quest items (keep_items) | Always kept on corpse |
| Animation items | Released (no loot) |
| Weapons | Condition adjusted by rank (novice 5-25%, legend 30-75%) |
| Outfits | Condition adjusted by rank (novice 5-15%, legend 15-30%) |
| Ammo | Excess released (threshold by ammo type) |
| Grenades | max 1 per corpse (keep_one) |
| Other | Released as-is |

### Weapon Drop Condition by Rank
| Rank | Min Condition | Max Condition |
|------|--------------|--------------|
| Novice | 0.05 | 0.25 |
| Experienced | 0.10 | 0.30 |
| Veteran | 0.15 | 0.40 |
| Master | 0.30 | 0.70 |
| Legend | 0.30 | 0.75 |

These can be overridden by DPH Loot Condition MCM mod.

### Outfit Drop Condition by Rank
| Rank | Min Condition | Max Condition |
|------|--------------|--------------|
| Novice | 0.05 | 0.15 |
| Experienced | 0.05 | 0.15 |
| Veteran | 0.10 | 0.20 |
| Master | 0.15 | 0.30 |
| Legend | 0.15 | 0.30 |

### Community Loot Factors (get_comb_coeff)
| Community | Factor |
|-----------|--------|
| Stalker | 17 |
| Monolith | 30 |
| Bandit | 14 |
| Other | varies |

`comb_coeff = rank_factor * community_factor / max_factor`

---

## 7.4 Config Files

### death_generic.ltx (759 lines)
```
[weapon_drop_condition]
novice = 0.05, 0.25
experienced = 0.10, 0.30
...

[item_count]
ammo_9x19_fmj = 0, 8
bandages = 1, 1
...

[keep_one]
wpn_grenade_rgd5 = 1
wpn_grenade_f1 = 1
...

[keep_items]
quest_item_pda = 1
detector_compass = 1
...

[spawn_by_story_id]
enemy@sim_semenov = psy_helmet
doctor = key_doctor, inf_quest_item_pda
ghost_pda = inf_x16_doc
```

### death_items.ltx (4,070 lines)
Per-faction per-rank loot tables with inheritance:
```ini
[stalker_legend]:stalker_master,private_experienced,endgame_recipes
```

Key sections:
- `[base]` — Base loot pool (meds, food, tools, parts)
- `[base_experienced]`, `[base_veteran]` — Escalating loot quality
- `[stalker]`, `[army]`, `[bandit]`, `[monolith]` — Faction-specific
- `[stalker_private]`, `[army_private]` — Private items per faction
- `[endgame_recipes]` — Rare recipe drops

---

## 7.5 haru_skills.script (~500 lines) — Skill System

### Skills (from skill_haruka.ltx)
| Skill | Max | Base XP | Effect |
|-------|-----|---------|--------|
| Endurance | 15 | 750 | +speed, -power loss |
| Strength | 15 | 750 | +carry, +melee dmg |
| Survival | 15 | 750 | -dmg taken, +bleed restore, hunting skill |
| Scavenging | 15 | 750 | +loot quality/quantity |

### Monkey-Patch of death_manager
```lua
CreateReleaseItem = death_manager.create_release_item
function death_manager.create_release_item(npc)
    CreateReleaseItem(npc)  -- original loot generation
    CreateTimeEvent("haruka_scavenger", "haruka_scavanger", 0.1, function()
        scavanger_effect(npc)  -- skill-based loot modification
        return true
    end)
end
```

### scavanger_effect (lines 152-179)
When scavenging_skill > 0: Chance to DUPLICATE non-weapon/armor items
When scavenging_skill < 0: Chance to REMOVE items (protected by always_keep_item)

### Callbacks Registered (10)
`actor_on_footstep`, `actor_on_before_hit`, `npc_on_before_hit`, `monster_on_before_hit`, `monster_on_loot_init`, `save_state`, `load_state`, `actor_on_update`, `on_game_load`, `on_option_change`

---

## 7.6 grok_dynamic_despawner.script (318 lines)

### Mechanism
- `npc_on_update` every 30s: tracks NPCs within distance threshold
- `actor_on_update` every ~43 min: if NPCs > threshold (40), randomly removes excess
- `alife_release()` called directly — **bypasses death_manager loot**

### Protected NPCs (~170 in whitelist)
Named traders, mechanics, quest-givers, faction leaders across all levels.

### Known Loot Loss Issue
Because `alife_release()` is called without `create_release_item`, NPCs despawned by this system lose all their loot. The system was designed for performance at the cost of loot.

---

## 7.7 ZONE Implications

| System | ZONE Plan |
|--------|-----------|
| itms_manager | Rewrite as `zone_items` with config-driven item definitions |
| Booster gate | Keep, simplify |
| death_manager | Rewrite as `zone_economy.death_loot` |
| death_generic/death_items | Single `zone_economy.ltx` |
| haru_skills | Rewrite as `zone_skills` — event-driven via `zone_events` (no `death_manager` monkey-patch), config-driven XP curves |
| Dynamic Despawner | Rewrite to integrate with death_manager — spawn loot before release |
| Monkey-patching | Replace all monkey-patches with `zone_events` dispatcher hooks |
| 5+ patch chain | Single unified `zone_economy.create_release_item` |
