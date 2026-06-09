# SURVEY 11: Spawn File Format & Dynamic Loot

---

## 11.1 all.spawn Binary File

**Path:** `C:\S.T.A.L.K.E.R Anomaly\tools\_unpacked_spawns\spawns\all.spawn`
**Size:** 97,368,972 bytes (~97 MB)
**Source:** `C:\S.T.A.L.K.E.R Anomaly\db\configs\spawns.db0` (17.4 MB, compressed) — unpacked via `converter.exe`

### What It Contains
The X-Ray Engine's compiled spawn database — every static, pre-placed object in the game world:

- **Static world objects**: dropped items (ammo, medkits, weapons, food, artefacts) with exact world coordinates
- **NPC spawn points**: stalkers, mutants, zombies with faction, rank, AI profile
- **Story NPCs**: quest-givers, traders, mechanics, medics with character profile refs
- **Respawn definitions**: creatures that re-spawn (mutants, etc.)
- **Anomaly field positions**: static anomaly placements
- **Script restrictors**: quest area boundaries

### Internal Structure (from unpacked LTX)
Organized by **level name** (e.g., `[zaton]`, `[l08_yantar]`, `[l01_escape]`):
```ini
[zaton]
itm_zat_1 = food, -166.87, 1.54, -364.97, 42168, 5013
itm_zat_2 = ammo, -155.23, 1.12, -370.45, 42169, 5014
...
```

Format: `entry_name = category, x, y, z, game_id, level_vertex_id`

### Tools
| Tool | Path | Purpose |
|------|------|---------|
| `converter.exe` | `C:\S.T.A.L.K.E.R Anomaly\tools\converter.exe` (978 KB) | Pack/unpack spawn DB between binary `.spawn` and text `.ltx` |
| `db_unpacker.bat` | `C:\S.T.A.L.K.E.R Anomaly\tools\db_unpacker.bat` | Extracts configs.db0, scripts.db0 |
| `db_unpacker_all.bat` | `C:\S.T.A.L.K.E.R Anomaly\tools\db_unpacker_all.bat` | Extracts ALL .db* files |

**No SDK or level editor** is present in this Anomaly installation.

### Lua Interaction
Lua scripts do NOT directly read `all.spawn`. Interaction is through:
- `alife():create(section, pos, lvid, gvid)` — runtime item/NPC creation
- `alife():spawn_section(section)` — spawn from config-defined profiles
- `dynamic_item_spawn.ltx` — defines random loot spawn tables for world items

---

## 11.2 Dynamic Loot Balance (config-only mod)

**Mod:** Tronex's Dynamic Loot Balance  
**Files:** `dynamic_item_spawn.ltx` (~1,300+ lines)

### Mechanism
Replaces static world items (from `all.spawn`) with dynamic respawning items. When the player picks up an item, a replacement spawns elsewhere to maintain world loot count.

### Config Structure
```ini
[settings]
enabled = true

[categories]
food, drink, medical, ammo, misc, kit

[food]
protein = 5
canned_food = 4
...

[replace_items]
; 970+ static spawn entries to replace
itm_out_1 = food
itm_out_2 = medical
...

[levels]
[l01_escape]
itm_esc_1 = food, -100.5, 0.5, -200.3, 12345, 6789
...
```

### Parameters
- `[possible_uses]` — min/max uses for multi-use items (medkits 1-2, vodka 1-2, repair kits 1-3)
- **Rarity weights**: higher number = more common
- **970+ position entries** across all levels

### Integration
- Operates at **engine level**, not script level
- Independent of `itms_manager`
- Only affects world-spawned items (not NPC inventory)
- Compatible with `death_manager`

### ZONE Implication
- Low priority — pure data file
- Keep position data or replace with procedural distribution
- Position format tightly coupled to engine spawn system

---

## 11.3 ZONE Spawn Strategy

From ZONE_architecture.md Section 4.4:
> "The entire value of ZONE being a fork is inheriting a working renderer, A-Life sim, the X-Ray level/spawn format, asset loaders (.ogf/.omf), netcode, and ~two decades of baked-in bugfixes."

**Do NOT modify the spawn binary until Phase 10** (co-op networking):
- Phase 1-9: Use config-driven tuning (`zone_alife.ltx`, `zone_balance.ltx`)
- Phase 10: May need spawn changes for multiplayer sync

**A-Life tuning approach:**
- `alife/spawn_config.ltx` — zone-wide population density
- NPC rank/loadout changes via `spawn_sections_general.ltx` overrides
- Dynamic loot via updated `dynamic_item_spawn.ltx`
- No all.spawn modification required
