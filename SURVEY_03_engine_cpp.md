# SURVEY 03: xray-monolith Engine C++ Architecture

Source: `\\ARDOUGNE\Data\H\Coding\MuttCode\CPP\xray-monolith\` (4,329 C/C++ files)

---

## 3.1 Build System

| Aspect | Detail |
|--------|--------|
| Toolchain | CMake >= 3.20 |
| Project name | "Anomaly" (X-Ray Monolith Edition) |
| Targets | `Anomaly.DX<VER>` (DX9/10/11/12 + Vulkan) |
| Presets | MSVC, Clang, GCC; Verified / Profiled / Release / RelWithDebInfo |
| AVX variants | AVX and AVX2 presets exist |
| Unity builds | Yes (Jumbo) for compile speed |
| Module system | Custom `add_module()` macro in `CMake/XRay.Modules.cmake` |

---

## 3.2 Lua Binding Architecture

### Registration Mechanism (Loki Typelist)

Classes are exported to Lua via a **compile-time typelist** system using Loki:

```cpp
// script_export_space.h
#define DECLARE_SCRIPT_REGISTER_FUNCTION \
    public: static void script_register(lua_State *);
```

Each class declares `DECLARE_SCRIPT_REGISTER_FUNCTION` in its header. Registration is accumulated via:

```cpp
#define add_to_type_list(type) \
    typedef Loki::Typelist<type, script_type_list> TypeList_##type;
#define save_type_list(type)   TypeList_##type
```

The final `export_classes()` in `script_engine_export.cpp`:
```cpp
template <typename TList>
struct Register {
    static void _Register(lua_State* L) {
        Register<typename TList::Tail>::_Register(L);
        TList::Head::script_register(L);
    }
};
void export_classes(lua_State* L) {
    Register<script_type_list>::_Register(L);
}
```

### Classes Exported (~164 total)

| Category | Count | Examples |
|----------|-------|----------|
| Server entities (CSE_*) | 48 | CSE_ALifeObject, CSE_ALifeCreatureActor, CSE_SmartCover |
| Game objects | 20+ | CScriptGameObject, CActor, CLevel, CCar, CHolderCustom |
| Weapons | 20+ | CWeaponAK74, CWeaponShotgun, CWeaponKnife, CWeaponSSRS |
| Items/Inventory | 10+ | CInventoryItem, CArtefact, CMedkit, CEatableItem, CWeaponAmmo |
| Equipment | 4 | CCustomOutfit, CStalkerOutfit, CHelmet, CTorch |
| AI/Planner | 20+ | CScriptEntityAction, CActionBase, CActionPlanner, CCoverPoint |
| UI classes | ~20 | CUIWindow, CUIStatic, CUIPdaWnd, CUIActorMenu |
| Utility | 13 | CScriptIniFile, CScriptNetPacket, CScriptFvector |
| Physics | 7 | CPhysicsShellScripted, CPhysicsJointScripted |
| Online/GameSpy | 11 | login_manager, account_manager, profile_store |

`CScriptGameObject` is the primary Lua `game_object` type, exported across **16 separate `.cpp` files**:
`script_game_object.cpp`, `script_game_object_script.cpp`, `script_game_object_use.cpp`, `script_game_object_trader.cpp`, etc.

---

## 3.3 Callback System Architecture

### A. CScriptCallbackEx<T> — Typed Callbacks

```cpp
// script_callback_ex.h
template<typename TResult>
class CScriptCallbackEx {
    luabind::functor<TResult> m_functor;
    luabind::object m_object;
    TResult operator()(Args&&... args);
};
```

Used for **named callback points** stored as member variables. Lua registers by global string lookup.

### B. _G.* Global Hooks (Engine→Lua Entry Points)

| C++ File | Lua Hook | Purpose |
|----------|----------|---------|
| `Actor.cpp:671` | `_G.CActor__BeforeHitCallback` | Intercept hits to actor; can cancel |
| `ActorInput.cpp:239` | `_G.CInventory__eat` | Intercept item consumption |
| `Inventory.cpp:1128` | `_G.CInventory__eat` | Intercept item usage from inventory |
| `ScriptXMLInit.cpp:58` | `_G.COnXmlRead` | DXML: modify XML pre-parse |

Pattern:
```cpp
luabind::functor<bool> funct;
if (ai().script_engine().functor("_G.CMyCallback", funct)) {
    if (!funct(args...)) return; // cancel operation
}
```

### C. GameObject::ECallbackType — Enumerated Callbacks (~50 types)

Defined in `game_object_space.h`, registered via `game_object::set_callback()`.
Conditionally compiled with feature flags (`#ifdef EXTENDED_WEAPON_CALLBACKS`, etc.).

Key callback types exported to Lua:
```
trade_start, hit, death, use_object, weapon_fired,
actor_before_death, on_item_take, on_item_drop,
hud_animation_end, on_foot_step, weapon_jammed,
weapon_zoom_in, weapon_zoom_out, weapon_magazine_empty,
weapon_lowered, weapon_raised, weapon_no_ammo,
item_to_belt, item_to_slot, item_to_ruck,
on_attach_vehicle, on_detach_vehicle, on_use_vehicle,
key_press, key_release, key_hold, map_location_added
```

### D. Callback Priority System (PR #339, 2025-08-23)

Recent addition by Kutez: callbacks can be ordered by priority rather than firing in arbitrary registration order.

---

## 3.4 DLTX Implementation (Xr_ini.cpp)

File: `src/xrCore/Xr_ini.cpp` (lines 192-1010)

### Two-Pass Loading

```cpp
// Pass 1: Override data (bOverridesOnly=true)
LTXLoad(F, path, &OverrideData, &OverrideParentDataMap, true, true);
F->seek(0);
// Pass 2: Base data (bOverridesOnly=false)
LTXLoad(F, path, &BaseData, &BaseParentDataMap, false, true);
```

### Auto-Discovery of Mod Files (lines 426-457)

After root file is read, scans for `mod_<FileName>_*.ltx` in same directory:
```cpp
// e.g., mod_weapons_boomsticks.ltx patches weapons.ltx
```

### DLTX Syntax

| Syntax | Effect |
|--------|--------|
| `[section:parent]` | Override section, inherit from parent |
| `[section:*]` | Override, inherit from whatever base has |
| `[section:.]` | Override, no inheritance override |
| `!key` | Delete key from section |
| `>key = val` | Append to list value |
| `<key = val` | Remove from list value |
| `@[section]` | Safe create-or-override section |
| `!![section]` | Delete entire section |

### Query Functions (for debugging)
```cpp
DLTX_print(sec, line);                    // Dump section/line to log
DLTX_getFilenameOfLine(sec, line);        // Which file defined this?
DLTX_isOverride(sec, line);               // Is this from a mod file?
```

---

## 3.5 DXML Integration

Engine side: `xrXMLParser/xrXMLParser.cpp` + `xrGame/ScriptXMLInit.cpp`

### Flow

```
CXml::Load() reads file, resolves #include directives
  → XMLLuaCallback(m_xml, xml_string)   [line 145]
    → calls _G.COnXmlRead(filename, xml_string)
      → Lua DXML parses with SLAXML, dispatches callbacks, serializes back
    → m_xml.LoadFromString(modified_xml_string)
  → TinyXML parses final result
```

### XMLLuaCallback Implementation (ScriptXMLInit.cpp:55-64)
```cpp
void XMLLuaCallback(CXml &m_xml, LPCSTR xml_string) {
    luabind::functor<LPCSTR> funct;
    if (ai().script_engine().functor("_G.COnXmlRead", funct)) {
        LPCSTR res = funct(m_xml.m_xml_file_name, xml_string);
        m_xml.LoadFromString(res);
    }
}
```

Note: Lives in `xrGame/` (not parser) because it depends on `ai().script_engine()`.

---

## 3.6 Engine Side: stalker_ids (Engine-Provided GOAP Constants)

`stalker_ids` is **engine-provided** — defined in C++, accessible as a global Lua table.
The values are baked into `xrGame.dll`. Documented in `xrs_debug_tools.script:125-186`:

### Action IDs (stalker_ids.action_*)
```
action_dead = 0
action_dying = 1
action_gather_items = 2
action_no_alife = 3
action_smart_terrain_task = 4
action_solve_zone_puzzle = 5
action_reach_task_location = 6
action_accomplish_task = 7
action_reach_customer_location = 8
action_communicate_with_customer = 9
action_get_item_to_kill = 12
action_find_item_to_kill = 13
action_make_item_killing = 14
action_find_ammo = 15
action_aim_enemy = 16
action_get_ready_to_kill = 17
action_kill_enemy = 19
action_retreat_from_enemy = 20
action_take_cover = 21
action_look_out = 22
action_hold_position = 23
action_get_distance = 24
action_detour_enemy = 25
action_search_enemy = 26
action_sudden_attack = 28
action_kill_enemy_if_not_visible = 29
action_reach_wounded_enemy = 30
action_prepare_wounded_enemy = 32
action_kill_wounded_enemy = 33
action_post_combat_wait = 34
action_kill_if_player_on_the_path = 35
action_critically_wounded = 36
action_kill_if_enemy_critically_wounded = 37
action_alife_planner = 88
action_anomaly_planner = 90
action_combat_planner = 89
action_danger_planner = 91
action_danger_by_sound_planner = 73
action_danger_unknown_planner = 70
action_danger_in_direction_planner = 71
action_danger_grenade_planner = 72
action_script = 92
```

### Property IDs (stalker_ids.property_*)
```
property_alive
property_enemy
property_danger
property_anomaly
property_items
property_alife
property_smart_terrain_task
property_script
```

---

## 3.7 Source File Size Summary

| Subdirectory | Files | Description |
|-------------|-------|-------------|
| src/xrGame | 2,704 | Gameplay, AI, weapons, UI, scripting |
| src/Layers | 705 | Render backends (DX8-12, Vulkan, R1-R5) |
| src/xrCore | 195 | CInifile/DLTX, string, filesystem |
| src/xrEngine | 194 | App, device, console, input |
| src/xrServerEntities | 162 | Server objects, script engine exports |
| src/xrPhysics | 151 | ODE physics wrapper |
| src/xrSound | 41 | OpenAL |
| src/xrCDB | 26 | Collision database |
| src/xrNetServer | 20 | Network server |
| src/xrParticles | 16 | Particle system |
| src/xrXMLParser | 4 | TinyXML + DXML hook |
| src/xrCPU_Pipe | 15 | SIMD pipeline |
| **Total** | **4,329** | |
