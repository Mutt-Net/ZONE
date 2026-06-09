# SURVEY 15: Crafting & Repair System

---

## 15.1 Architecture Overview

GAMMA's crafting system spans multiple mods, with the core in `itms_manager.script` (50,218L), `item_cooking.script` (~16,879L), `bind_campfire.script` (~9,242L), and the workshop repair system via `bind_awr.script` (15,324B).

```
Crafting Pipeline
├── Parts system (itms_manager → parts.ltx)
│   ├── Weapon part condition per weapon
│   ├── Field strip, detail cleaning, full repair
│   └── Barrel condition → jamming probability
├── Repair system (bind_awr + item_repair)
│   ├── Vice access (mechanic NPC alive = locked)
│   ├── Repair kit system (tiers per weapon class)
│   └── Upgrades via inventory_upgrades
├── Cooking (item_cooking + bind_campfire)
│   ├── Cooking UI via cook.ltx recipes
│   ├── Campfire tier system
│   └── Rain extinguishing logic
└── Medical crafting (itms_manager)
    ├── Bandage, medkit, antirad crafting
    ├── Surgical kit repair
    └── Booster gate for consumables
```

---

## 15.2 Config Files

| Config | Lines | Purpose |
|--------|-------|---------|
| `parts.ltx` | ~500 | Weapon part definitions (barrel, receiver, stock, etc.) |
| `craft.ltx` | ~500 | Crafting recipes (6 sections) |
| `item_rewards.ltx` | ~200 | Reward tables |
| `arty_container.ltx` | ~100 | Artefact container definitions |
| `itms_manager.ltx` | ~200 | Base item settings |
| `cook.ltx` | ~500 | Cooking recipes |
| `death_generic.ltx` | 759 | Death drop tables (includes repair items) |
| `death_items.ltx` | 4,070 | Per-faction loot tables with repair items |

---

## 15.3 Weapon Parts System

### Parts Definition (parts.ltx)
Each weapon has a `con_parts_list` defining its parts:
```
[wpn_ak74]
con_parts_list = barrel, receiver, stock, magazine, sights, trigger_group
```

### Part Condition
Each part has independent condition derived from weapon condition:
- Part condition = weapon condition * part-specific multiplier
- Parts degrade at different rates (barrel degrades fastest from firing, stock from melee, etc.)

### Repair Actions (zzzz_arti_jamming_repairs.script, ~28K chars)
| Action | Tool | Effect |
|--------|------|--------|
| Field strip | No tool | Clean weapon, minor condition restore to barrel |
| Detail cleaning | Cleaning kit | Moderate restore to all parts |
| Full repair | Toolkit (tiered) | Full restore to all parts |
| Part replacement | Specific part item | Replace broken part at full condition |
| Spray/oil | Spray/oil item | Reduce friction, temporary jam reduction |

### Barrel Condition → Jamming
```
jam_probability = base_jam_chance * (1.0 - barrel_condition)
```
Lower barrel condition = exponentially higher jam probability.

---

## 15.4 Workshop Repair (bind_awr.script, 15,324 bytes)

### Vice Access System
- Mechanic NPCs (e.g., Petrenko, Hawaiian, Cardan) own vices
- Vice access = mechanic NPC is alive
- Dead mechanic = unlimited workshop access (no NPC to guard it)
- Lamp indicator shows workshop availability

### Repair Kit Tiers
```
repair_type (weapon class → repair kit tier):
  pistol_1, pistol_2     → knife/basic
  rifle_3, rifle_4       → multitool
  rifle_5, rifle_6       → advanced kit
  shotgun_*, smg_*       → varies
```

### Upgrade System (inventory_upgrades.script)
- `inventory_upgrades` class handles weapon/outfit upgrade installation
- Upgrades are per-weapon defined in `w_*_up.ltx` files (138 files)
- Upgrade effects modify: `ammo_mag_size`, `hit_power`, `bullet_speed`, `rpm`, etc.

### Engine Callbacks
| Callback | Used By | Purpose |
|----------|---------|---------|
| `physic_object_on_use_callback` | bind_awr | Vice/stash opening |
| `npc_on_death_callback` | bind_awr | Track mechanic death |
| `save_state` / `load_state` | bind_awr | Persist workshop state |
| `actor_on_first_update` | bind_awr | Init workshop state on load |

---

## 15.5 Cooking System (item_cooking.script, ~16,879 lines)

### Cooking UI
- Extends `item_cooking` Lua class with `CUIDialogWnd`
- XML: `ui_cooking.xml`
- Recipe selection from `cook.ltx`
- Ingredients consumed on craft

### Campfire System (bind_campfire.script, ~9,242 lines)
- Campfire tier system (quality affects cooking speed/success)
- Rain extinguishing logic (`rain_pass()`)
- `campfires_all` table — dynamic campfire registry
- `get_nearby_campfire()` — proximity detection
- `turn_off_campfires_by_smart_name()` — smart terrain integration

### Cooking Callbacks
- `actor_on_item_use` — route food items through cooking system
- `actor_on_update` — campfire proximity checks

### Cooking Recipes (cook.ltx, ~500 lines)
Recipe sections organized by type:
```
[cook:brewing]          — coffee, tea
[cook:field_kitchen]    — soups, stews
[cook:preservation]     — canned food, preserves
[cook:distilling]       — vodka, moonshine
[cook:baking]           — bread, pastries
[cook:medicinal]        — herbal remedies
```

Each recipe defines:
```
[recipe_name]
ingredients = item_1, item_2, ...
result = item_section
result_count = number
craft_time = seconds
required_tool = tool_section
```

---

## 15.6 Medical Crafting (itms_manager.script)

### Craftable Items
| Item | Ingredients |
|------|-------------|
| Bandage | Fabric + alcohol |
| Army medkit | Bandage + antirad + stimulant |
| Antirad | Herbs + activated charcoal |
| Surgical kit | Advanced medical tools + bandages |
| Herbal tea | Wild herbs + water |

### Booster Gate
Compares active booster effects against new item — blocks use if new item is weaker:
```lua
for _, effect in pairs(active_boosters) do
    if effect.stat == new_item.stat and effect.value >= new_item.value then
        return false  -- Block: current effect already better
    end
end
```

### Multi-Use Items
Items with limited uses (e.g., multi-bandage, toolkit) have internal use counter managed by `itms_manager`. Uses decremented on each `actor_on_item_use`. When uses = 0, item is destroyed or converted to empty container.

---

## 15.7 Crafting Recipe Flow

```
Player opens crafting UI (campfire or inventory)
  → Reads cook.ltx / parts.ltx / craft.ltx for available recipes
  → Checks actor inventory for ingredients
  → If ingredients present, shows craftable highlight
  → On craft:
    → itms_manager:ConsumeIngredients(recipe)
    → alife():create(result_section) → move to actor inventory
    → If craft_time > 0: CreateTimeEvent(delay, delivery)
```

### Recipe Dependency Graph (craft.ltx)
```
craft.ltx[1] → base recipes (bandage, herbal tea)
craft.ltx[2] → intermediate (medkit, antirad, simple parts)
craft.ltx[3] → advanced (surgical kit, weapon parts)
craft.ltx[4] → expert (military medkit, advanced weapon mods)
craft.ltx[5] → master (unique items, rare crafts)
craft.ltx[6] → endgame (artefact containers, exclusive gear)
```

Each section has infoport unlocks that gate progression.

---

## 15.8 GAMMA-Specific Overrides

| Mod | What It Overrides |
|------|-----------------|
| `Wildkins' Ammo Parts on Hover` | `itms_manager.script` — different parts system |
| `G.A.M.M.A. Starter items are not broken` | `itms_manager.script` — starter items at full condition |
| `G.A.M.M.A. Cooking Overhaul` | `bind_campfire.script` + `item_cooking.script` |
| `G.A.M.M.A. Economy` | `death_generic.ltx` + `death_items.ltx` — loot tables |
| `152- Configurable loot condition` | `death_manager.script` — DPH loot condition MCM |
| `143- Keep Crafting Window Opened` | `zz_item_cooking_keep_crafting_window_open.script` |

---

## 15.9 ZONE Implications

| System | ZONE Plan |
|--------|-----------|
| 6 patch variants of `itms_manager` | Single `zone_economy` — no monkey-patching needed |
| Parts system (zzzz_arti_jamming_repairs ~28K) | Extract formulas to `zone_weapons_parts.ltx`, rewrite repair logic concisely |
| bind_awr vice system (15K) | Keep as `zone_economy.workshop` — but config-driven vice access |
| Cooking (16,879 lines) | Keep core mechanics, rewrite UI — bake into `zone_economy.crafting` |
| Campfire (9,242 lines) | Simplify — campfire tier system can be config-driven |
| Craft.ltx (6 sections) | Single `zone_crafting.ltx` with progressive unlock |
| 3+ competing itms_manager variants | Only one version exists — the one in ZONE |
