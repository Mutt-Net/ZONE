# SURVEY 09: DLTX & DXML Config Patching Systems

---

## 9.1 DLTX (Dynamic LTX) — Engine Level

**Source:** `src/xrCore/Xr_ini.cpp` (lines 192-1010) in xray-monolith

### Two-Pass Loading

The same file is read twice (see SURVEY_03 §3.4 for the `LTXLoad` calls):

```
Pass 1 (bOverridesOnly=true):
  Collect override directives into the OverrideData map.
  This is the full DLTX override grammar, NOT just !/@ —
  it includes [section:parent], @[section], !![section],
  !key, >key, and <key line edits (see syntax table below).

Pass 2 (bOverridesOnly=false):
  Load the base [name] sections into the BaseData map.

Merge:
  OverrideData is applied ON TOP of BaseData
  Key collisions → OverrideData wins
```

### Auto-Discovery of Mod Files (lines 426-457)
After root file is read, engine scans for `mod_<FileName>_*.ltx` in the same directory:
```ini
; Example: weapons.ltx is loaded
; Engine automatically finds and applies:
;   mod_weapons_boomsticks.ltx
;   mod_weapons_EFT.ltx
;   mod_weapons_gamma_balance.ltx
```

### DLTX Syntax Reference

| Syntax | Effect | Example |
|--------|--------|---------|
| `[section:parent]` | Override section, inherit from parent | `[wpn_pm:wpn_default_pistol]` |
| `[section:*]` | Inherit from whatever base has | `[wpn_pm:*]` |
| `[section:.]` | No inheritance override | `[wpn_pm:.]` |
| `!key` | Delete key | `!cost` |
| `>key = val` | Append to list | `>ammo_class = ammo_9x19_pmm` |
| `<key = val` | Remove from list | `<ammo_class = ammo_9x18_pm` |
| `@[section]` | Safe create-or-override | `@[new_section]` |
| `!![section]` | Delete entire section | `!![obsolete_section]` |
| `+key = val` | Append to array | `+inv_box_size = 2` |

### Query Functions (for debugging)
```cpp
DLTX_print(sec, line);                     // Dump to log
DLTX_getFilenameOfLine(sec, line);         // Which file defined this key?
DLTX_isOverride(sec, line);                // Is this from a mod file?
```

### GAMMA DLTX Usage Pattern
Files in `configs/dltx/` with numeric prefix for load ordering:
```
00_base_dltx.ltx          — Core overrides
01_weapons_dltx.ltx       — Weapon stat patches
02_armors_dltx.ltx        — Armor patches
03_artefacts_dltx.ltx     — Artefact patches
04_traders_dltx.ltx       — Trader inventory
05_crafting_dltx.ltx      — Crafting recipes
06_survival_dltx.ltx      — Hunger/thirst/bleed
07_alife_dltx.ltx          — A-Life spawn/eco
08_mcm_dltx.ltx           — MCM defaults
09_ui_dltx.ltx            — UI layout
10_faction_dltx.ltx       — Faction relations
```

Lower number = loaded first = base patches
Higher number = loaded last = authoritative overrides

### ZONE Recommendation (from ZONE_architecture.md Section 5.4)
> GAMMA uses ~40 addons purely to change `.ltx` values. Replace with a single tuning layer:
```
gamedata/configs/zone/
├── zone_balance.ltx       — Economy/survival
├── zone_weapons.ltx       — Weapon stats
├── zone_alife.ltx         — A-Life population/spawn
└── zone_ui.ltx            — UI layout parameters
```

Keep DLTX engine code active (zero runtime cost when no DLTX files present). Use DLTX only for optional/experimental patches; all ZONE-owned configs go in `zone/` directory.

---

## 9.2 DXML (Dynamic XML) — Lua Level

**Source:** `dxml_core.script` (1,037 lines) + `slaxml.script` (~550 lines) in GAMMA scripts

### Architecture

```
C++ CXml::Load() reads XML file, resolves #include directives
  │
  ▼
XMLLuaCallback(filename, xml_string)     [ScriptXMLInit.cpp:55-64]
  │ calls _G.COnXmlRead(filename, xml_string)
  │
  ▼
DXML Lua Pipeline (dxml_core.script):
  1. Filter: skip locale files outside eng/rus, skip character_desc_general
  2. Check cache: if cached, return immediately
  3. Parse: SLAXML:simple_dom(xml_string) → Lua DOM table
  4. Wrap: xml_object(filename, string, table) — DOM API
  5. Dispatch: xmlDispatch(filename, xml_obj, flags) — fire callbacks
  6. Serialize: SLAXML:simple_xml(xml_table) → modified XML string
  7. Cache: if flags.cache = true, store for next time
  │
  ▼
C++ m_xml.LoadFromString(modified_xml_string)
  │
  ▼
TinyXML parses final result
```

Each XML file goes through **3 parses** when DXML is active:
1. TinyXML initial parse (wasted — exists as fallback)
2. SLAXML parse into Lua DOM
3. TinyXML final parse of modified string

### SLAXML Parser (slaxml.script, ~550 lines)
Pure-Lua XML parser by Gavin Kistner (Phrogz, v0.8 MIT), adapted for Anomaly by Demonized.

Key adaptations:
- `simple_dom()` — compact DOM: `{ el = "<tagname", kids = {}, parent = current }`
- `simple_xml()` — reverse serialization
- `sanitize()` — adds spaces between attributes, quotes to unquoted values (Anomaly XML often malformed)
- `parse_includes()` — recursively resolves `#include` directives
- DOM nodes: elements `{ el = "<tagname attr=val" }`, text `{ el = "#textcontent" }`

### xml_object DOM API

CSS-Query Selector Engine:
| Selector | Meaning | Example |
|----------|---------|---------|
| `name` | Match by tag name (any depth) | `menu_main` |
| `>` | Direct child | `player > money` |
| `+` | Next sibling | `btn + btn` |
| `~` | All following siblings | `btn ~ btn` |
| `[attr=val]` | Attribute equals | `btn[name=btn_mcm]` |
| `[a][b]` | Multiple attributes | `phrase[id=0][prev=1]` |
| ` ` (space) | Descendant (any depth) | `dialog phrase_list phrase` |

Manipulation Methods:
```lua
query(selector)           → table of matching elements
insertFromXMLString(xml)  → insert parsed XML into DOM
insertFromXMLFile(path)   → insert from file
getText(element)           → get text content
setText(element, text)     → set text content
setElementAttr(element, {attr=val})  → set attributes
getElementAttr(element)    → get all attrs
removeElementAttr(element, {"attr"}) → remove attrs
findElement(args)          → find by name/attr
removeElement(element)     → remove from DOM
insertElementBefore(args, el) → insert before sibling
insertElementAfter(args, el)  → insert after sibling
getRoot()                  → root element
```

### modxml_*.script Registration Pattern

Files named `modxml_<name>.script` are auto-discovered at load time:
```lua
-- dxml_core.script scans $game_scripts$ for modxml_*.script files
-- Sorts alphabetically, calls each file's on_xml_read()
```

Each must define:
```lua
function on_xml_read()
    RegisterScriptCallback("on_xml_read", function(xml_file_name, xml_obj)
        if xml_file_name ~= "ui\\ui_inventory.xml" then return end
        -- modify xml_obj via DOM API
    end)
end
```

Note: `RegisterScriptCallback("on_xml_read", ...)` is MONKEY-PATCHED by `dxml_core.script` to route into DXML's own dispatch, not `axr_main`'s.

### Active GAMMA DXML Patches (3 files)
| File | Patches | Changes |
|------|---------|---------|
| `modxml_inject_keybinds.script` | `ui_keybinding.xml`, `text/eng/rus/ui_st_keybinding.xml` | Adds UBGL switch keybind, ImGui Editor keybind |
| `modxml_lua_fatal_window.script` | `message_box_16.xml`, `message_box.xml` | Inserts `message_box_lua_fatal_error` UI element |
| `modxml_test.script` | `text/eng/_game_version.xml` | Appends modded exes version info |

### DXML vs DLTX

| Aspect | DXML | DLTX |
|--------|------|------|
| Target | XML files | LTX config files |
| What it patches | UI layouts, dialogs, translations | Item stats, weapon params, balance |
| Implementation | Lua (SLAXML + dxml_core) | C++ engine (CInifile) |
| Performance | Higher (3-parses) | Minimal |
| File naming | `modxml_<name>.script` | `mod_<root>_<name>.ltx` |
| Querying | CSS-like selector | Section/key-based targeting |
| Cache | Per-session, no invalidation | None (always recomputed) |
| GAMMA usage | 3 modxml_ patches | Hundreds of DLTX files |

### ZONE Recommendation
Keep DXML engine code active. ZONE will have fewer modxml_ patches (no need for 40 competing DLTX overrides). The `zone_events` dispatcher will not interfere with DXML's separate dispatch.
