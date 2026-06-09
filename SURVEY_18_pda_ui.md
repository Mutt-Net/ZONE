# SURVEY 18: PDA & UI System

---

## 18.1 Architecture Overview

GAMMA's UI is layered across base Anomaly engine UI classes, DXML-patched XML layouts, and Lua UI scripts.

```
Engine C++ UI Classes (exported to Lua):
  ├── CUIDialogWnd — base dialog
  ├── CUIScriptWnd — scriptable window (pda, inventory, sleep)
  ├── CUIStatic — static image/text element
  ├── CUIButton — button element
  └── CUIXml — XML-based layout loader

Lua UI Scripts:
  ├── pda.script — PDA tab system
  ├── ui_inventory.script — inventory/loot/trade
  ├── ui_mm_faction_select.script — character creation
  ├── ui_main_menu.script — main menu
  ├── ui_mcm.script — Mod Configuration Menu
  ├── ui_wpn_params.script — weapon stat display
  ├── ui_sleep_dialog.script — sleep UI
  ├── ui_cooking.script — cooking UI
  ├── ui_workshop.script — repair/upgrade UI
  └── ui_*.script (misc)

XML Layouts:
  ├── pda.xml — PDA window
  ├── ui_inventory.xml — inventory grid
  ├── mm_main_menu.xml — main menu
  ├── ui_mcm.xml — MCM window
  ├── ui_sleep_dialog.xml — sleep UI
  └── ui_wheel_ammo.xml — ammo selection

GAMMA Patches:
  ├── 3 modxml_*.script — DXML patches to XML files
  ├── G.A.M.M.A. UI — ui_inventory, actor_status_sleep, actor_status_thirst overrides
  ├── G.A.M.M.A. MCM Groups — re-sorts MCM into 6 categories
  ├── 8+ PDA tab mods — glitched, taskboard, NPC info
  └── 166- New sorting tabs — ui_inventory sorting overrides
```

---

## 18.2 PDA Tab System (pda.script)

### Tab Dispatch
PDA tabs are dispatched via **hardcoded if-else chain** in `pda.script.set_active_subdialog(section)`:
```lua
if section == "eptTasks" then
    self:RegisterSubdialog("ui_pda_tasks", ...)
elseif section == "eptContacts" then
    self:RegisterSubdialog("ui_pda_contacts", ...)
elseif section == "eptEncyclopedia" then
    ...
```

### How Tabs Connect to XML
Each PDA tab button in `pda.xml` has:
```xml
<btn name="btn_tasks" />
```
The button's `on_action` callback calls `pda:set_active_subdialog("eptTasks")` which maps to a hardcoded section string.

### Adding a New PDA Tab Requires:
1. Edit `pda.script` — add new `elseif` branch to `set_active_subdialog`
2. Edit `pda.xml` — add new button element
3. Create new tab class script (e.g., `ui_pda_glitched_tab.script`)

### GAMMA PDA Tab Mods
| Tab Mod | File | Purpose |
|---------|------|---------|
| Glitched PDA | `ui_pda_glitched_tab.script` (ZCP) | Extra info from SMR system |
| NPC Info | `ui_pda_npc_tab.script` (engine + crash fix) | NPC reputation/details |
| Task Board | `ui_pda_taskboard_tab.script` | Quest board view |
| PDA Messages | `pda.script` (ZCP) | Message system integration |
| Map | `ui_pda_map.script` | Map tab |

### ZCP PDA Changes
`pda.script` from ZCP adds `eptNPC` section + glitched PDA guard for SMR integration.

---

## 18.3 Inventory System

### ui_inventory.script (~3,933 lines, G.A.M.M.A. UI)
- Extends `CUIDialogWnd`
- XML: `ui_inventory.xml`
- Handles: inventory grid, loot windows, trade UI, repair UI, container UI

### Key Functions
| Function | Purpose |
|----------|---------|
| `overrides()` | Central config — GAMMA UI replaces this entirely |
| `ActorMenu_on_item_drag_drop` | Drag-drop routing (ammo injection, scope attach, part swap) |
| `ActorMenu_on_item_focus_receive` | Compatibility highlighter — shows compatible ammo/scopes/parts |
| `ActorMenu_on_item_after_move` | Post-move processing (ammo aggregation) |

### Inventory Grid (utils_ui.script)
Pure-Lua item cell/container system:
| Class | Inherits | Purpose |
|-------|----------|---------|
| `UICellItem` | `CUIStatic` | Single inventory cell (icon, count, condition bar) |
| `UICellContainer` | `CUIWindow` | Grid layout of UICellItems |
| `ui_item_info_box` | `CUIWindow` | Item detail tooltip |
| `ui_upgrade_info_box` | `CUIWindow` | Upgrade info tooltip |

### GAMMA Inventory Mods
| Mod | File | Change |
|-----|------|--------|
| G.A.M.M.A. UI | `ui_inventory.script` | Full replacement (grid layout, icon styling) |
| Accurate Defense Values | `ui_inventory.script` | Defense % display on armor tooltips |
| New Sorting Tabs | `ui_inventory.script` | Category-based sorting tabs |

---

## 18.4 MCM (Mod Configuration Menu)

### ui_mcm.script (~6,300 lines)
- Extends `CUIScriptWnd`
- XML: `ui_mcm.xml` (or `ui_mcm_improved.xml`)
- **Option gathering**: at main menu init, scans all `*mcm*.script` files for `on_mcm_load(options)` function
- Each MCM mod calls `on_mcm_load()` to register its options into a tree structure

### How a Mod Registers MCM Options
```lua
-- In any *mcm.script file:
function on_mcm_load(options)
    options:add_option({
        id = "my_mod_option",
        name = "My Option",
        section = "my_mod_section",
        key = "option_key",
        type = "boolean",
        default = true
    })
end
```

### MCM Option Types
| Type | UI Control |
|------|------------|
| `boolean` | Toggle |
| `number` | Slider (min/max/step) |
| `string` | Text input |
| `choice` | Dropdown list |
| `color` | Color picker |
| `keybind` | Keybind selector |

### GAMMA MCM Groups
`G.A.M.M.A. MCM Groups` re-sorts all MCM options into 6 categories:
1. Stalkers (population)
2. Mutants (population)
3. Spawns (templates)
4. Loot
5. Anomalies
6. Integration

### MCM GAMMA Mods (230+ registrant files)
Every mod that needs configuration has a `*_mcm.script` file. Examples:
- `perk_based_artefacts_mcm.script`
- `smr_stalkers_mcm.script`, `smr_mutants_mcm.script`
- `zzz_player_injuries_mcm.script`
- `fast_travel_limiter_mcm.script`
- `dynamic_emission_cover_mcm.script`

---

## 18.5 Main Menu & Character Creation

### Main Menu (ui_main_menu.script)
- Extends `CUIScriptWnd`
- XML: `mm_main_menu.xml`
- Shniaga spiral background animation
- MCM button injected on main menu (GAMMA MCM Groups)

### Faction Select (ui_mm_faction_select.script, ZCP)
- Extends `CUIDialogWnd` (1,738 lines)
- XML: `mm_faction_select.xml`
- Handles: faction selection, loadout pick, game mode options
- Modes: survival, warfare, ironman, etc.
- ZCP version is GAMMA's default, replaces base Anomaly version

---

## 18.6 bind_stalker.script UI Integration

### actor_binder UI Callbacks
From `bind_stalker.script:reinit()`:
| Callback | Delegation |
|----------|------------|
| `inventory_info` | `bind_stalker_ext.actor_on_info_callback` |
| `on_item_take` | `bind_stalker_ext.actor_on_item_take` |
| `on_item_drop` | `bind_stalker_ext.actor_on_item_drop` |
| `key_press` | `bind_stalker_ext.on_key_press` |
| `key_release` | `bind_stalker_ext.on_key_release` |
| `key_hold` | `bind_stalker_ext.on_key_hold` |
| `trade_sell_buy_item` | `bind_stalker_ext.actor_on_trade` |
| `take_item_from_box` | `bind_stalker_ext.actor_on_item_take_from_box` |

### UI Actor Menu (actor_menu.script)
- `actor_menu` class manages inventory UI lifecycle
- `on_item_drag_drop` — routes to itms_manager and item_weapon
- `on_item_focus_receive` — compatibility highlighter

---

## 18.7 XML Layout Files

| XML | Purpose | DXML Patched? |
|-----|---------|---------------|
| `pda.xml` | PDA window layout | No |
| `ui_inventory.xml` | Inventory grid | No (replaced by GAMMA UI) |
| `mm_main_menu.xml` | Main menu | No |
| `ui_mcm.xml` | MCM window | No |
| `ui_sleep_dialog.xml` | Sleep time selector | No |
| `ui_wheel_ammo.xml` | Ammo wheel overlay | No |
| `ui_cooking.xml` | Cooking/recipe UI | No |
| `message_box.xml` | Message dialogs | Yes (modxml_lua_fatal_window) |
| `ui_keybinding.xml` | Keybind settings | Yes (modxml_inject_keybinds) |

---

## 18.8 keybinding.script

- Manages keybind configuration
- `kCUSTOM13` used by item_weapon.silencer toggle
- `kIRONSIGHT` / `kWPN_NEXT` used by ammo wheel
- XML: `ui_keybinding.xml`

---

## 18.9 ZONE Implications

| System | ZONE Plan |
|--------|-----------|
| PDA tab registration (hardcoded if-else) | Replace with tab registry: `zone_ui.register_tab(id, name, script, icon)` |
| Inventory (3 competing overrides) | Single `zone_inventory` — owned UI definition |
| MCM (230+ registrant files) | Single `zone_mcm` aggregator — mods register via `zone_manifest` |
| Main menu / faction select | Keep ZCP version, clean up |
| 8+ PDA tab mods | Merge into 3-4 `zone_pda` sub-tabs: tasks, contacts, map, encyclopedia |
| DXML patches (3 modxml_*) | Keep — essential for keybinding and error UI |
| XML layouts | Single owned `ui/*.xml` set — no more conflicting overrides |
| utils_ui.script cell/container classes | Keep — engine UI classes are stable and well-designed |
| actor_menu / bind_stalker_ext UI hooks | Route through `zone_events` |
