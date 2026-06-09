# SURVEY 16: xr_effects.script — Dialog Effects System

---

## 16.1 Overview

| Aspect | Value |
|--------|-------|
| Base version | 6,157 lines at `C:\S.T.A.L.K.E.R Anomaly\tools\_unpacked\scripts\xr_effects.script` |
| GAMMA version | ~6,200 lines at `G.A.M.M.A. Quests Rebalance\gamedata\scripts\xr_effects.script` |
| Addon router | 60 lines at `xr_effects_addon.script` |
| Total global functions | **~467** |
| Companion file | `xr_effects_anomaly.script` (6,157 lines) — NOTE: NOT found at that path, only `xr_effects_addon.script` exists |
| Engine callbacks | **None** — entirely passive, triggered from dialog condlists |
| Config loading | **None** — defines logic functions only |
| Save/load | `save_var(db.actor, key, value)` / `load_var(db.actor, key, default)` — built-in portable storage API |

---

## 16.2 Dispatch Mechanism

### Entry Point (xr_effects_addon.script, 60 lines)
```
function xr_effects.script(a,b,c)
    parses condlist string: %=script(somescript:somefunc:arg1:arg2:...)%
    → routes to _G[somescript][somefunc](a, b, {arg1, arg2, ...})
end
```

- `a` = first speaker (npc), `b` = second speaker (actor)
- `c` = table of colon-delimited tokens
- Additionally defines: `xr_effects.release_item()`, `xr_effects.inc_goodwill()`, `xr_effects.dec_goodwill()`

Called from dialog condlist syntax:
```ini
%=script(xr_effects:some_function:arg1:arg2)%
```

### Key Architectural Observation
**No dispatch table exists.** All 467+ functions are globally addressable by name. Any function can be invoked from any dialog. There is no explicit registration or whitelist.

---

## 16.3 Function Categories (467 total)

### 1. Note/Document/Quest Item Management (13 functions)
`unlock_note_mysteries_of_the_zone`, `unlock_note_living_legend`, `unlock_note_mortal_sin`, `remove_quest_item`, `give_letter`, `spawn_strelok_notes`, `spawn_wpn_gauss_quest`, `spawn_x8_documents`, `spawn_monolith_shard`, `spawn_stitch_decoder`, `spawn_contact_lost_pda`, `gen_stitch_message`, `intercepted_transmission`

### 2. Item/Inventory Effects (23 functions)
`give_item`, `give_items`, `give_actor`, `remove_item`, `reward_item`, `reward_random_item`, `reward_money`, `reward_random_money`, `reward_random_money_by_dist`, `reward_stash`, `reward_item_cost_mult_and_remove`, `prepare_reward_money`, `prepare_reward_item`, `give_reward`, `spawn_item_at_pos`, `spawn_item_to_npc`, `give_money_to_npc`, `seize_money_to_npc`, `relocate_item`, `drop_actor_inventory`, `drop_npc_inventory`, `drop_npc_item`, `drop_npc_items`, `drop_object_item_on_point`, `relocate_actor_inventory_to_box`, `clear_box`

### 3. Reputation/Rank/Faction (24 functions)
`increase_rank`, `increase_rep`, `decrease_rank`, `decrease_rep`, `inc_faction_goodwill_to_actor`, `dec_faction_goodwill_to_actor`, `set_actor_faction`, `change_actor_community`, `set_faction_community_to_actor`, `set_factions_community`, `set_squad_community_goodwill`, `set_squad_goodwill`, `set_squad_goodwill_to_npc`, `set_npc_sympathy`, `set_friends`, `set_enemies`, `set_squads_enemies`, `reset_faction_goodwill`, `change_tsg`, `set_smart_faction`, `inc_goodwill_by_tasker_comm`, `inc_goodwill_by_tasker_id`, `dec_goodwill_by_tasker_id`, `fail_task_dec_goodwill`, `complete_task_inc_goodwill`

### 4. Task/Quest Management (18 functions)
`set_task_stage`, `inc_task_stage`, `dec_task_stage`, `give_task`, `set_active_task`, `set_task_completed`, `set_task_failed`, `open_route`, `reset_task_target_anomaly`, `setup_task_target_anomaly`, `reset_warfare_escort_task`, `create_special_task_squad`, `remove_special_task_squad`, `inc_counter`, `dec_counter`, `set_counter`, `remove_squad`, `purge_zone`

### 5. Teleport/Movement (11 functions)
`teleport_actor`, `teleport_npc`, `teleport_npc_lvid`, `teleport_npc_pos`, `teleport_squad_lvid`, `teleport_squad`, `teleport_npc_by_story_id`, `jup_teleport_actor`, `teleport_for_totaliz_out`, `sr_teleport`, `bar_arena_teleport`, `bar_arena_teleport_2`

### 6. Combat/Hit/Damage (17 functions)
`hit_npc`, `hit_obj`, `hit_obj_chemical`, `hit_obj_fire_wound`, `hit_by_killer`, `hit_npc_from_actor`, `hit_npc_from_npc`, `hit_actor`, `kill_npc`, `kill_actor`, `death_hit`, `bar_arena_hit`, `make_enemy`, `make_a_wish`, `sniper_fire_mode`, `kill_obj_on_job`, `damage_pri_a17_gauss`

### 7. Squad/Simulation (15 functions)
`create_squad`, `create_squad_member`, `add_squad_member`, `move_squad_member`, `remove_squad`, `kill_squad`, `heal_squad`, `update_squad`, `start_sim`, `stop_sim`, `clear_smart_terrain`, `flush_smart_terrain`, `update_faction_brain`, `set_script_danger`, `spawn_npc_at_position`

### 8. NPC Relationship/Visibility (14 functions)
`set_squad_enemy_to_actor`, `set_squad_friend_to_actor`, `set_squad_neutral_to_actor`, `set_speaker_as_enemy`, `actor_friend`, `actor_neutral`, `actor_enemy`, `set_gulag_relation_actor`, `make_actor_visible_to_squad`, `make_actor_visible_to_npc`, `show_freeplay_dialog`, `force_talk`, `unlock_smart`, `stalker_ceasefire`

### 9. Camera/UI/HUD (17 functions)
`run_cam_effector`, `stop_cam_effector`, `run_cam_effector_global`, `cam_effector_callback`, `run_postprocess`, `stop_postprocess`, `run_tutorial`, `run_tutorial_if_newbie`, `stop_tutorial`, `disable_ui`, `disable_ui_only`, `disable_ui_lite`, `disable_ui_lite_with_imput`, `disable_ui_inventory`, `disable_nv`, `enable_ui`, `enable_ui_lite`, `enable_ui_lite_with_imput`, `enable_nv_and_imput`, `enable_imput`, `enable_nv`

### 10. Sound (15 functions)
`play_sound`, `play_sound_on_actor`, `play_sound_by_story`, `stop_sound`, `play_sound_looped`, `stop_sound_looped`, `snd_volume_off`, `snd_volume_on`, `play_snd`, `play_snd_from_obj`, `reset_sound_npc`, `jup_b16_play_particle_and_sound`, `barrel_explode`, `play_inv_*` (18 inventory sound functions)

### 11. Animation/Physics (14 functions)
`anim_obj_down`, `anim_obj_up`, `anim_obj_stop`, `anim_obj_forward`, `anim_obj_backward`, `bridge_down`, `bridge_up`, `bridge_stop`, `set_force_sleep_animation`, `release_force_sleep_animation`, `set_monster_animation`, `clear_monster_animation`, `actor_punch`, `clearAbuse`

### 12. Map/Level (8 functions)
`add_map_spot`, `remove_map_spot`, `show_csky_squads_on_map`, `add_custom_static`, `remove_custom_static`, `enable_level_changer`, `disable_level_changer`, `scenario_autosave`

### 13. Weather/Environment (10 functions)
`set_weather`, `update_weather`, `clear_weather`, `start_surge`, `stop_surge`, `set_surge_mess_and_task`, `actor_surge_immuned`, `start_small_reject`, `start_full_reject`, `stop_full_reject`, `run_weather_pp`

### 14. Object/Level Element Manipulation (20 functions)
`turn_off`, `turn_on`, `turn_off_and_force`, `turn_on_and_force`, `turn_off_object`, `turn_on_object`, `turn_off_underpass_lamps`, `spawn_object`, `spawn_object_in`, `spawn_corpse`, `spawn_npc_in_zone`, `destroy_object`, `enable_anomaly`, `disable_anomaly`, `anomaly_turn_off`, `anomaly_turn_on`, `enable_collision`, `disable_collision`, `enable_actor_collision`, `disable_actor_collision`, `pick_artefact_from_anomaly`, `launch_signal_rocket`

### 15. NPC Logic/Visual (14 functions)
`update_npc_logic`, `update_obj_logic`, `set_new_scheme_and_logic`, `clear_logic`, `change_visual`, `update_visual`, `switch_offline`, `force_obj`, `set_torch_state`, `set_bloodsucker_state`, `set_visual_memory_enabled`, `disable_memory_object`, `heli_set_enemy_actor`, `heli_set_enemy`, `heli_clear_enemy`, `heli_start_flame`, `heli_die`

### 16. Game Flow/Endings (11 functions)
`game_disconnect`, `game_credits`, `game_over`, `after_credits`, `before_credits`, `on_tutor_gameover_stop`, `on_tutor_gameover_quickload`, `up_start`, `up_freeplay`, `premature_emission`, `exit_game`

### 17. DRX Storyline (13 functions)
`drx_sl_meet_random_honcho`, `drx_sl_change_factions`, `drx_sl_setup_questlines`, `drx_sl_cancel_questlines`, `drx_sl_money_task_payment`, `drx_sl_find_wish_granter`, `drx_sl_reward_random_rifle`, `drx_sl_reward_random_artefact`, `drx_sl_reset_stored_task`, `drx_sl_unregister_task_giver`, `drx_sl_unregister_hostage_giver`, `drx_sl_decrease_sl_tasks_count`

### 18. LTTZ Storyline (20 functions)
`lttz_ll_take_*`, `lttz_ll_give_*`, `lttz_ms_take_*`, `lttz_oa_take_*`, `lttz_oa_give_*` — item transfer and story progression for Living Legend, Mortal Sin, Operation Afterglow

### 19. Bar Arena (16 functions)
`bar_arena_introduce`, `bar_arena_fight_begin`, `bar_arena_fight_10` through `bar_arena_fight_90` (9 progress stages), `bar_arena_check_lose`, `bar_arena_after_fight`, `bar_arena_actor_afraid`, `bar_arena_actor_dead`, `bar_arena_teleport`, `bar_arena_weapon_slot`, `bar_arena_teleport_2`

### 20. Cutscene/Cinematic (10 functions)
`create_cutscene_actor_with_weapon`, `stop_sr_cutscene`, `reset_dialog_end_signal`, `save_actor_position`, `restore_actor_position`, `jup_b219_opening`, `jup_b219_entering_underpass`, `jup_b219_save_pos`, `jup_b219_restore_gate`, various `*_hard_animation_reset`

### 21. Misc Utility (30+ functions)
`pstor_set`, `pstor_reset`, `se_clear_var`, `erase_pstor_ctime`, `send_tip`, `send_tip_task`, `set_tip_to_story`, `clear_tip_from_story`, `mech_discount`, `polter_actor_ignore`, `burer_force_gravi_attack`, `burer_force_anti_aim`, `get_best_detector`, `hide_best_detector`, `oasis_heal`, `get_stalker_for_new_job`, `switch_to_desired_job`, `obj_at_job_switch_section`, `set_game_time`, `forward_game_time`, `set_weather`, `run_weather_pp`, `disable_combat_handler`, `disable_combat_ignore_handler`, `set_smart_alarm_status`, `setup_base_defense_fail_conditions`, `awr_timer_msg_off`, `force_always_online`, `upgrade_hint`, `eat_vodka_script`

---

## 16.4 GAMMA Quests Rebalance Patch Differences

GAMMA version is structurally identical — same functions, same signatures. Content changes only:

| Location | Anomaly (Base) | GAMMA |
|----------|---------------|-------|
| `devushka_quest_one_reward` | `nomad_outfit`, `wpn_knife3`, `kit_hunt` | `itm_basickit` |
| `lttz_ll_take_strelok_notes` | `af_glass_af_aam` | `af_glass` |
| `lttz_ll_give_doctor_artefact` | `af_mincer_meat_af_aam` | `af_mincer_meat` |
| `reward_item_cost_mult_and_remove` | `cond*cond*cond*multi` | `cond*multi` |
| Bar arena fights 1-8 | Vanilla gear | GAMMA-ized gear (Colt1911, OC33, KS23, AEK, SR2 Veresk, Vintorez, M4 RU556) with helmets |
| Russian comments | CP1251 Cyrillic | Mojibake (encoding garbled) |

---

## 16.5 Save/Load

Uses `save_var(db.actor, key, value)` / `load_var(db.actor, key, default)` throughout — same as the engine's built-in portable storage API. No custom `RegisterScriptCallback("save_state", ...)` registrations.

### Variables Persisted
- DRX storyline state: current honcho, task numbers, task IDs, total task count, wish granter state
- Named counters (`p[1]` counters)
- PSTOR variables (`pstor_set`, `pstor_reset` via save_var/load_var)
- Level-specific state: `jup_b200_tech_materials_found_counter`, `base_defense_level`
- Surge immunity: `surge_immuned`

---

## 16.6 ZONE Implications

| Issue | ZONE Plan |
|-------|-----------|
| 467 global functions, zero namespacing | Group into logical modules: `zone_effects_quest`, `zone_effects_combat`, `zone_effects_item`, etc. |
| No dispatch table / whitelist | Single `zone_effects` dispatch with explicit effect registry (effect name → handler) |
| Passive — only called from dialogs | Keep this pattern but route through `zone_events` |
| Monolithic single file | Split into 5-6 files by category, loaded internally by `zone_quests` module |
| GAMMA patch is minimal (~40 lines changed) | Port changes forward — only item IDs and arena gear need updating |
| Not integrated with any other system | Standalone by design — no coupling issues |
| Bar arena functions can be cut | Not in ZONE design spec (Section 3.2) |
