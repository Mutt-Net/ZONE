# SURVEY 05: Complete Callback Registry

Every engine→Lua callback point and which mods register handlers.

---

## 5.1 Engine Export Hooks (_G.*, C++ → Lua)

Called directly from engine C++ code via `functor("_G.<name>")` lookup.

| Hook | C++ Source | Consumed By | Purpose |
|------|-----------|-------------|---------|
| `CActor__BeforeHitCallback` | Actor.cpp | _g.script (invulnerability), perk_based_artefacts, haru_skills | Hit can be cancelled before processing |
| `CInventory__eat` | Inventory.cpp | itms_manager (booster gate) | Item use blocking |
| `CActor__HitArtefactsOnBelt` | Actor.cpp | perk_based_artefacts | Adjust belt artefact resistance |
| `COnXmlRead` | ScriptXMLInit.cpp | dxml_core → modxml_*.script | XML pre-processing (DXML) |

---

## 5.2 Registered Script Callbacks (via RegisterScriptCallback)

These flow through `axr_main.make_callback()` with priority-sorted dispatch.

### Actor Lifecycle
| Callback | Registrants | Priority |
|----------|-------------|----------|
| `actor_on_init` | bind_stalker_ext (mods add methods) | N/A |
| `actor_on_net_spawn` | bind_stalker_ext | N/A |
| `actor_on_net_destroy` | ui_inventory, bind_stalker_ext | N/A |
| `actor_on_reinit` | bind_stalker_ext | N/A |
| `actor_on_first_update` | alife_storage_manager, itms_manager, ZCP (smr_pop, smr_loot, bind_anomaly_field, bind_awr, game_setup) | Ordered |
| `actor_on_update` | xr_effects, perk_based_artefacts, haru_skills, ZCP (bind_anomaly_field, game_setup) | Ordered |

### Hit/Damage
| Callback | Registrants | Notes |
|----------|-------------|-------|
| `actor_on_before_hit` | perk_based_artefacts, haru_skills | Passed from _G.CActor__BeforeHitCallback |
| `npc_on_before_hit` | haru_skills | Passed from _G.NPCActor__BeforeHitCallback |
| `monster_on_before_hit` | haru_skills | Passed from _G.Monster__BeforeHitCallback |
| `actor_on_before_hit_belt` | perk_based_artefacts | Artefact belt hit adjustment |
| `actor_on_hit_callback` | perk_based_artefacts, xrs_facer | Post-hit effects |

### Death
| Callback | Registrants | Notes |
|----------|-------------|-------|
| `actor_on_death_callback` | bind_stalker_ext | Death handling |
| `npc_on_death_callback` | xr_corpse_detection, smr_loot, bind_awr | Corpse loot + rewards |
| `monster_on_death_callback` | xr_corpse_detection, haru_skills | Monster loot + skill XP |
| `actor_on_before_death` | bind_stalker_ext | Pre-death event |

### Items
| Callback | Registrants | Notes |
|----------|-------------|-------|
| `actor_on_item_before_use` | itms_manager | Booster gate check |
| `actor_on_item_use` | itms_manager, bind_stalker_ext | Item consumption |
| `actor_on_item_drop` | itms_manager, bind_stalker_ext | Item dropping |
| `actor_on_item_take` | bind_stalker_ext, game_setup | Item pickup |
| `npc_on_item_take` | xr_corpse_detection | Track corpse loot |
| `npc_on_item_drop` | xr_corpse_detection | Update valuable loot flag |
| `ActorMenu_on_item_drag_drop` | itms_manager | Inventory drag-drop |
| `ActorMenu_on_item_focus_receive` | itms_manager | Compatibility highlighter |

### NPC Behavior
| Callback | Registrants | Notes |
|----------|-------------|-------|
| `npc_on_update` | grok_dynamic_despawner | NPC despawn check |
| `monster_on_update` | grok_dynamic_despawner | Monster despawn check |
| `squad_on_npc_creation` | sim_board (patched) → smr_civil_war | Squad setup |
| `squad_on_npc_death` | smr_civil_war | Reputation tracking |
| `on_pstor_load_all` | alife_storage_manager, xr_corpse_detection | State restore on online |

### UI
| Callback | Registrants | Notes |
|----------|-------------|-------|
| `npc_on_use` | ui_inventory | Opening loot/trade UI |
| `physic_object_on_use_callback` | smr_loot, bind_awr | Stash opening, workshop vice |
| `npc_on_get_all_from_corpse` | (xr_corpse_detection) | Per-item loot extraction |

### Anomalies
| Callback | Registrants | Notes |
|----------|-------------|-------|
| `anomaly_on_before_activate` | bind_anomaly_field (ZCP) | Prevent non-bolt anomaly activation |
| `actor_on_feeling_anomaly` | (engine callback) | Anomaly proximity |

### Animation/Sound
| Callback | Registrants | Notes |
|----------|-------------|-------|
| `actor_on_hud_animation_mark` | (engine callback) | HUD motion mark |
| `actor_on_hud_animation_play` | (engine callback) | HUD animation override |
| `actor_on_movement_changed` | (engine callback) | Movement state change |
| `actor_on_footstep` | haru_skills, bind_stalker_ext | Footstep → skill XP |
| `actor_on_jump` | (engine callback) | Jump detection |
| `actor_on_land` | (engine callback) | Landing detection |

### Weapons
| Callback | Registrants | Notes |
|----------|-------------|-------|
| `actor_on_weapon_before_fire` | (engine callback) | Block fire |
| `actor_on_weapon_fired` | bind_stalker_ext | Shot fired |
| `actor_on_weapon_jammed` | bind_stalker_monkey.script (Mags Redux) | Jam event |
| `actor_on_weapon_zoom_in/out` | bind_stalker_ext | Zoom state |
| `actor_on_weapon_magazine_empty` | bind_stalker_ext | Out of ammo |
| `actor_on_weapon_lowered/raised` | bind_stalker_ext | Weapon position |
| `actor_on_weapon_reload` | bind_stalker_ext | Reload start |

### Save/Load
| Callback | Registrants | Notes |
|----------|-------------|-------|
| `save_state` | alife_storage_manager, ZCP (8 scripts), haru_skills, bind_stalker_ext, itms_manager, bind_awr | State → m_data |
| `load_state` | alife_storage_manager, ZCP (8 scripts), haru_skills, bind_stalker_ext, itms_manager, bind_awr | State ← m_data |
| `on_game_start` | axr_main (auto-discovery), alife_storage_manager | Bootstrapping |
| `on_game_load` | haru_skills | Post-load init |
| `on_level_changing` | (alife_storage_manager) | Pre-level change |

### MCM
| Callback | Registrants | Notes |
|----------|-------------|-------|
| `on_option_change` | haru_skills, smr_debug | MCM config change |

### DXML
| Callback | Registrants | Notes |
|----------|-------------|-------|
| `on_xml_read` | 3 modxml_*.script (keybinds, fatal window, test) | XML patching |
| `on_specific_character_init` | (engine) | NPC character init |
| `on_specific_character_dialog_list` | (engine) | NPC dialog list |

---

## 5.3 GameObject ECallbackType (via set_callback)

These are registered by `bind_stalker.script:reinit()` → `self.object:set_callback(type, func)`.

| Callback Type | bind_stalker_ext Method | GAMMA Handlers |
|--------------|------------------------|----------------|
| `inventory_info` | `actor_on_info_callback` | (mods via SendScriptCallback) |
| `on_item_take` | `actor_on_item_take` | itms_manager |
| `on_item_drop` | `actor_on_item_drop` | itms_manager |
| `task_state` | `actor_on_task_callback` | task_manager |
| `trade_sell_buy_item` | `actor_on_trade` | (record keeping) |
| `take_item_from_box` | `actor_on_item_take_from_box` | (notify) |
| `use_object` | `actor_on_item_use` | itms_manager |
| `hud_animation_end` | `actor_on_hud_animation_end` | (animation chain) |
| `hit` | `actor_on_hit_callback` | perk_based_artefacts |
| `key_press` | `on_key_press` | MCM, keybinds |
| `key_release` | `on_key_release` | MCM |
| `key_hold` | `on_key_hold` | MCM |
| `actor_before_death` | `actor_on_before_death` | (death handling) |
| `weapon_fired` | `actor_on_weapon_fired` | (ammo tracking) |
| `weapon_jammed` | `actor_on_weapon_jammed` | Mags Redux |
| `weapon_zoom_in` | `actor_on_weapon_zoom_in` | (UI) |
| `weapon_zoom_out` | `actor_on_weapon_zoom_out` | (UI) |
| `weapon_magazine_empty` | `actor_on_weapon_magazine_empty` | (reload) |
| `weapon_lowered` | `actor_on_weapon_lowered` | (dialog weapon lowering) |
| `weapon_raised` | `actor_on_weapon_raised` | (post-dialog) |
| `weapon_no_ammo` | `actor_on_weapon_reload` | (auto-reload) |
| `item_to_belt` | `actor_item_to_belt` | perk_based_artefacts |
| `item_to_slot` | `actor_item_to_slot` | (slot tracking) |
| `item_to_ruck` | `actor_item_to_ruck` | (inventory update) |
| `on_foot_step` | `actor_on_foot_step` | haru_skills |
| `map_location_added` | (direct: markers_utils) | Tactical Compass |

---

## 5.4 Callback Flow Examples

### Hit Processing Chain
```
C++ Engine: Actor takes damage
  → _G.CActor__BeforeHitCallback(actor, hit, bone_id)
    → _g.script: bind_stalker_ext.invulnerable_time check (cancels if invuln)
    → SendScriptCallback("actor_on_before_hit", ...)
      → axr_main: priority-sorted dispatch
        → haru_skills: grants endurance XP, applies damage resistance
        → perk_based_artefacts: artefact hit effects
  → (engine applies hit to health)
  → Engine: hit callback fires
    → actor_binder: hit callback → bind_stalker_ext.actor_on_hit_callback
      → SendScriptCallback("actor_on_hit_callback", ...)
        → perk_based_artefacts: post-hit artefact effects
        → xrs_facer: melee hitback check
```

### Death / Loot Chain
```
C++ Engine: NPC dies
  → _G.NPCActor__BeforeHitCallback (hit processing)
  → npc_on_death_callback
    → xr_corpse_detection: calls death_manager.create_release_item
      → haru_skills wrapper:
        → CreateReleaseItem (original):
          → decide_items_to_keep (release unwanted, adjust conditions)
          → try_spawn_ammo, try_spawn_powders/bullets/casings
          → spawn_cosmetics (outfit/helmet from visual)
          → create_item_list (community + private loot tables)
        → CreateTimeEvent(0.1s) → scavanger_effect:
          → grant scavenging XP
          → duplicate or remove items based on skill level
    → smr_loot: chance to spawn extra NPC loot
    → bind_awr: track mechanic death for workshop access
```

### Save Chain
```
Engine triggers save
  → CALifeStorageManager_before_save(fname)
    → SendScriptCallback("save_state", m_data)
      → ZCP smr_config: save population factors
      → ZCP smr_loot: save loot state
      → ZCP smr_civil_war: save civil war state
      → ZCP bind_anomaly_field: save anomaly state
      → ZCP bind_awr: save workshop/repair state
      → ZCP game_setup: save world item state
      → haru_skills: save skill levels
      → itms_manager: save item manager state
  → Marshal encode m_data → write .scoc file
```
