# Z.O.N.E Codebase Assessment — 03 · Adopted & Legacy Lua (`ui_inventory*` · `ui_workshop` · `ui_pda_taskboard_tab` · `death_manager` · `modxml_zone_pda_tabs`)

Assessment date: 2026-08-04. Scope: the 8 files in `gamedata/scripts` that are
**adopted-and-trimmed** from GAMMA/base Anomaly (carry an ADOPTED provenance header) or are
owned-DXML files. They are linter-exempt from the `zone_*` namespace rule via the linter's
`ADOPTED` list (`ui_inventory`, `ui_pda_taskboard_tab`, `ui_workshop`, `death_manager`).
Line numbers as of the assessment.

**Engine context that makes these safe to co-exist:** the engine loads each script into its
own namespace table (`setfenv(1, this)` + `__index = _G`, `script_storage.cpp:50–70`), so
the same-named module globals (`GUI`, `start`, `on_game_start`, `get_ui`) in different
files do **not** collide. `on_game_start` in 5 files runs independently via base
`axr_main.script:285–322` discovery. `modxml_zone_pda_tabs` is the only owned DXML file
(`RegisterScriptCallback("on_xml_read", ...)` is the sanctioned §5.3 DXML exemption).

---

## 1. `ui_inventory.script` (3,206 lines, 106 KB) — adopted inventory core

**Purpose/role:** the Anomaly player inventory window — a `CUIScriptWnd` subclass and the
canonical merge winner of GAMMA's four-mod override stack. Handles all four inventory modes
(inventory/loot/trade/repair) via one `UIInventory` class; loot/trade/repair mode bodies were
moved verbatim into the three sub-files (adopt-and-trim step 2, 2026-06-11).

**Provenance header (lines 1–14, verbatim):** "Canonical merge of GAMMA's four-mod override
stack, adopted verbatim (verified cumulative: each layer re-shipped its predecessor + delta):
base Anomaly → 166 New sorting tabs (+18/-16) → 167 htsb patch (+26/-2) → G.A.M.M.A. UI
(+185/-14) → Accurate Defense Values (+173/-39). This file == the ADV copy, the stack's winner."

**Verified against the GAMMA install:** the file is the GAMMA "Accurate Defense Values"
copy (4,068 lines) minus the 896-line mode split, minus ~22 trimmed comment lines, plus 38
ZONE-added lines (header, `itms_manager` shim, `grok_actor_damage_balancer` guard, zone
survival thirst/sleep reads, sub-file force-load).

**Function inventory** (every method in file order; the `UIInventory` class):
`InvRoundStats`(86) · `keybind_pass`(91) · `init_mode`(100) · `on_key_press`(107) ·
`on_key_release`(113) · `on_game_start`(119) · `start`(131) · `__init`(176) · `__finalize`(336,
stub) · `InitControls`(339) · `InitCallbacks`(556) · `Reset`(569) · `ParseInventory`(648) ·
`ParseInventory_Companion`(681) · `IsMode`(723) · `Item_On_Mode`(735) · `CheckItem`(740) ·
`GetPartner`(754) · `ValidOwner`(760) · `IsInvOwner`(774) · `InitProperties`(779) ·
`Discard`(853) · `Name_Equip/UnEquip/Attach/Move/Custom`(859–916) ·
`Mode_Custom/Cont_Custom/DB_Custom`(934–969) · `Cond_Childs/Cond_Use/Cond_Move/Cond_Quest/
Cond_NotQuest/Cond_Attach/Cond_Equip/Cond_Unload/Cond_Detach_Silencer/Scope/GL`(976–1131) ·
`Action_Use`(1139) · `Action_Donate`(1157) · `Action_Move`(1168) · `Action_Move_All`(1207) ·
`Action_UnEquip`(1217) · `Action_Equip`(1227) · `Action_Attach`(1271) · `Action_Custom`(1295) ·
`Action_Detach_*`(1312–1330) · `Action_Unload`(1339) · `Action_Drop(_All)`(1349–1357) ·
`UpdateInfo`(1374) · `ShowFaction`(1419) · `ArrayHasValue`(1436) · `ShowRank`(1470) ·
`supply_level`(1494) · `UpdateCharacter`(1513) · `UpdateWeight`(1557) ·
`UpdateInventories`(1622) · `UpdateItems`(1634) · `UpdateSlots`(1647) · `UpdateBelt`(1679) ·
`UpdateQuick`(1700) · `UpdateStats`(1715) · `On_Sort`(1996) · `Highlight`(2056) ·
`UnHighlight_All`(2072) · `highlight_section_in_slot`(2082) · `Picker_Refresh`(2088) ·
`Picker_Toggle`(2126) · `Picker_Ownership`(2244) · `Picker_OwnerCell`(2257) ·
`Picker_IsFocused`(2263) · `Picker_Update`(2274) · `IMode_Init`(2316) ·
`IMode_ResetInventories`(2334) · `IMode_RefreshInventories`(2339) · the 12 engine-callback
methods `actor_item_to_ruck`…`actor_on_net_destroy`(2361–2478) · `On_CC_DragDrop`(2487) ·
`On_CC_Hover`(2599) · `On_CC_Mouse1`(2702) · `On_CC_Mouse1_DB`(2724) · `On_CC_Mouse2`(2834) ·
`On_CC_Add/Remove/Trasfer`(2854–2868) · `On_Item_Exchange`(2883) · `On_Item_Update`(2889) ·
`PlaySND`(2899) · `SetHint`(2913) · `Update`(2942) · `update_gui`(3019) · `OnKeyboard`(3030) ·
`Close`(3133) · `Print`(3147, **empty stub**) · plus module functions `func_index`(3154),
`overrides`(3158), `hide_actor_menu`(3176), `hide_inventory`(3189), `change_last_mode`(3195),
`is_enabled`(3199), and the force-load line(3206).

**Direct engine registrations:** `ActorMenu_on_before_init_mode`, `on_key_press`,
`on_key_release` (122–124) + 12 self-registering methods (322–333). All linter-exempt ADOPTED.

**Coupling to zone_* (runtime, all guarded):** `zone_survival_needs.thirst/.sleep` (1942/1946);
`grok_actor_damage_balancer.get_protection` guard (1857, an *omitted* GAMMA domain mod);
`itms_manager.play_item_sound` no-op shim (33–36). **No `zone_events` usage yet** — the
header's stated future normalisation path.

**Key ZONE modifications vs ADV winner:**
- `itms_manager` shim (33–36) so omitted GAMMA mod 184 can't nil-deref.
- `grok_actor_damage_balancer` guard around the ADV protection-% block (1854–1932).
- thirst/sleep readouts read `zone_survival_needs` instead of the omitted `actor_status_*`
  (1939–1947).
- sub-file force-load (3203–3206).

**Tech debt / dead code / legacy:**
- **Global leak:** `InvRoundStats` assigns bare `rounded` (86–89).
- **Empty statement:** `if self.mode == "loot" and bag == "npc_bag" then end` (1345–1346).
- Dead methods: `ValidOwner`(760), `highlight_section_in_slot`(2082); `upgr_order` built in
  the repair sub-file but never read.
- Duplicated properties-evaluation loop in `InitProperties`(792–845) and `On_CC_Mouse1_DB`
  (2768–2830); duplicated `ResetInventories` patterns across I/L/T modes.
- **Duplicated wound block in `UpdateStats`** (1893–1901) — ADV-introduced copy-paste.
- `Print` stub (3147) makes ~60 `self:Print` debug calls silent no-ops (kept for provenance).
- Force-load idiom (3206): `ui_inventory_loot and ui_inventory_trade and ui_inventory_repair`
  **short-circuits** — if the loot file were absent, the other two are never evaluated.
- Magic numbers: NPC weight cap `30` (1618), `999999` money ellipsis (1537), `0.99999`
  repair (repair file 385), rank thresholds (1472–1479), `+10` near-overweight margin (1595).
- Hardcoded strings: `"esc_m_trader"`, `"m_lesnik"`, `"npcx_is_companion"`,
  `"st_haruka_sulpplies_level"` (sic), `"ui_inGame2_"` texture prefixes.

**Probable bugs:**
- **`ui_inventory.script:1762`** — helmet error path logs `outfit:name()` (wrong local);
  nil-deref when outfit-less actor has a helm failing `cast_Helmet()`.
- **`Cond_Move` loot matrix (1002–1008)** — a trivially always-false `elseif` branch; legacy
  logic, not a crash.
- **`On_CC_Mouse1_DB` (2724)** — custom action functors receive a numeric id, not an object;
  only works because `CheckItem` normalizes.
- **`update_gui` (3025)** dereferences global `hovered_obj` (base HUD); if ZONE's HUD work
  strips the base HUD, this could nil-deref at fork assembly.

---

## 2. `ui_inventory_loot.script` (223 lines) — loot mode

Moved verbatim from the ADV winner's `LMode_*` section. Methods attach to `UIInventory`.

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `LMode_Init` | 16 | `obj` | mode="loot", Reset, box-init, inventories, transfer-info, snd_open |
| `LMode_ResetInventories` | 46 | `reset_only` | picker off + reinit actor_bag + npc_bag (companion/dead/box) |
| `LMode_ResetNPCInventory` | 67 | — | reinit only npc_bag |
| `LMode_RefreshInventories` | 81 | — | delta add/remove both bags; box callbacks |
| `LMode_PutAll` | 127 | — | move all actor_bag → NPC, overweight guard |
| `LMode_TakeAll` | 174 | — | move all npc_bag → actor |
| `LMode_TransferInfo` | 202 | `npc` | corpse known_info → actor (`give_info`) |

**Findings:** `LMode_ResetNPCInventory` (67) **never called** — dead. Box-callback logic
duplicated with core's reset. Magic strings `"npcx_is_companion"`. No zone_* coupling.

---

## 3. `ui_inventory_repair.script` (391 lines) — repair/upgrade mode

`RMode_*` upgrade-tree/repair UI over the engine `inventory_upgrades` API.

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `RMode_Init` | 16 | `npc` | mode="repair", Reset, init item, UpdateInfo, snd |
| `RMode_InitElements` | 37 | — | 5×6 upgrade grid + `upgr_order` build |
| `RMode_InitItem` | 108 | `obj, bag, idx` | clear tree, set upgr state, populate grid |
| `RMode_InitItemIcon` | 182 | `obj` | upgrade icon from `upgr_icon_*` |
| `RMode_OnUpgrade` | 212 | `row, col, ii` | toggle → confirm box |
| `RMode_UpgradeYes` | 237 | — | `install_upgrade`, `effect_upgrade_item`, re-evaluate |
| `RMode_EvaluateUpgr` | 281 | `row, col, ii, info` | precondition eval → btn enable + prereq text |
| `RMode_EvaluateUpgrAll` | 332 | — | loop all cells |
| `RMode_OnRepair` | 343 | — | affordability + question box |
| `RMode_RepairYes` | 373 | — | `effect_repair_item` + `set_condition(0.99999)` |

**Findings:** `upgr_order` dead (84–105, ui_workshop has its own). `RMode_InitItem` indexes
`self.upgr_tree[row][col]` from row/col captured at confirm time — nil-index risk if the tree
is rebuilt between confirm and YES (legacy, low probability).

---

## 4. `ui_inventory_trade.script` (282 lines) — trade mode

`TMode_*`: sell/buy via 4 trade cell containers + `trade_manager`.

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `TMode_Init` | 22 | `npc` | mode="trade", profile, inventories, snd |
| `TMode_ResetInventories` | 41 | `only_bags` | reinit 4 containers |
| `TMode_RefreshInventories` | 53 | — | delta for 4 containers |
| `TMode_InitProfile` | 110 | `npc` | actor buy + NPC sell profiles |
| `TMode_UpdatePrice` | 168 | `ele_txt, ele_btn, bag` | sum `GetCellCost` → "N RU" |
| `TMode_Sell` | 186 | — | partner money check, exchange each, `give_money`, snd |
| `TMode_Buy` | 237 | — | mirrored (actor pays) |

**Findings:** price-loop duplicated 3× (177–180 / 204–208 / 251–255). `cond_factor` commented
out (135) → NPC sell profile has no condition factor (matches GAMMA; intentional-ish).
Hardcoded `" RU"` currency string.

---

## 5. `modxml_zone_pda_tabs.script` (49 lines) — owned PDA tab-strip (DXML)

**Owned** (not adopted). DXML file (lives outside `zone_*` prefix by the DXML exemption).
Removes PDA tab buttons named in `[pda] strip_tabs` of `zone_ui.ltx` (default `eptRanking`).

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `strip_list` (local) | 16 | — | parse strip_tabs into id→true |
| `modxml_zone_pda_tabs.strip` | 27 | `xml_file_name, xml_obj` | remove matching `tab > button` from `ui\pda.xml`/`ui\pda_16.xml` |
| `on_xml_read` | 47 | — | `RegisterScriptCallback("on_xml_read", ...)` — sanctioned exemption |

**Findings:** L28 hardcodes two XML filenames — a GAMMA rename silently stops stripping.
`zone_utils.log` at xml_read time is unguarded (safe while zone_utils loads first; load-order
regression would nil-deref). Nil-safety otherwise correct (short-circuit `attrs and attrs.id`).

---

## 6. `ui_workshop.script` (2,122 lines, 64 KB) — adopted workshop UI

Base Anomaly Workshop UI (Repair / Upgrade / Craft), adopted verbatim so ZONE owns the craft
execution path (F1 keystone). The **only** ZONE edit is `UIWorkshopCraft:Craft()` delegating to
`zone_economy_crafting.execute_resolved()`.

**Provenance header (1–22):** "Base Anomaly workshop UI... adopted verbatim so ZONE owns the
craft execution path (F1 keystone, full takeover). The only ZONE edit is
UIWorkshopCraft:Craft() delegating its already-resolved ingredient selection to
zone_economy_crafting.execute_resolved()... mechanically identical to base, so this is
shadow-safe." Original Tronex author block (2019/2023, Last edit 2020/3/15).

**Function inventory (71 functions, key ones):** `get_workshop_ui`(50, factory + Register_UI) ·
`list_element:__init`(68) · `UIWorkshop:__init`(93) · `InitControls`(101) · `InitCallBacks`(154) ·
`Reset`(161) · `OnButton_{state,repair,upgrade,craft}`(186–216) · `Close`(226) ·
`UIWorkshopState` methods(249–334) · `UIWorkshopRepair` methods(355–866: `ListInventory`518,
`ListPartScheme`536, `ListSpareParts`608, `ReplacePart`658, `UpdateToolkits`713,
`Repair`793) · `UIWorkshopUpgrade` methods(891–1449: `ListUpgradeTree`1139,
`EvaluateUpgrades`1208, `EvaluateUpgrade`1247, `GetWorkshopkit`1318, `CollectUpgradekits`1328,
`SetkitInfo`1355, `DischargeKit`1369, `Upgrade`1399) · `UIWorkshopCraft` methods(1472–2064:
`LoadRecipes`1648, `ListRecipes`1725, `ListItems`1757, `UpdateItem`1866, `ShowComponents`2012,
**`Craft`2046**) · `SetTip`(2087) · `AdjustCon`(2106) · `print_ws`(2120).

**The ZONE seam (`Craft`, 2046–2062):**
```lua
function UIWorkshopCraft:Craft()
	if (not self.craft_allow_r) then return end
	-- ZONE F1 (full takeover): delegate the consume+spawn to zone_economy ...
	zone_economy_crafting.execute_resolved(self.craft_item, self.craft_item_remain, self.craft_item_r)
	actor_effects.play_item_fx("craft_dummy")
	self:Close()
end
```
Base's inlined release/discharge/spawn loop moved into `execute_resolved` (keeps
`game_statistics.increment_statistic("items_crafted")`, gates only ZONE accounting on
`is_active()`). The resolved-selection engine above the seam (`UpdateItem` 1866–2010) is
unchanged base: per-ingredient instance collection, full-ammo-box-only rule, partial-discharge
`craft_item_remain`, result `{sec, amount}`.

**Direct registrations:** none of `RegisterScriptCallback`/`on_game_start`; uses
`Register_UI`/`Unregister_UI` (58/234). External caller: `bind_awr.script:135`
(`get_workshop_ui`).

**Tech debt / bugs:**
- **`ui_workshop.script:655` — undefined global `pst`** (base-carried): `SetTip("repair_tip_3",
  "repair_warning_3", "repair_solution_3", sec_part, pst, ...)` — `pst` is never assigned
  anywhere; the success-tip branch never renders. Cosmetic.
- **`AdjustCon` (2106) is dead code** — only commented call sites (689/813).
- `--self:SetAutoDelete(true)` commented at 5 sites — window lifetime relies on Anomaly's default.
- **`UIWorkshopUpgrade:Update` 1024** — `v2.pic` dereferenced unconditionally (nil risk).
- **`1274` `self.upgr[row][col_g].section`** — asymmetric upgrade groups could nil-index
  (`col_g` flips parity); base code, edge-case.
- Hardcoded sounds `"interface\\items\\inv_items_cloth_" .. math.random(2,3)` (704/1818) —
  the "inv sound .ogg missing" family (see §9).
- Debug plumbing: `owner.dbg` → infinite toolkit uses / no discharge / no fx.

---

## 7. `ui_pda_taskboard_tab.script` (757 lines, 28 KB) — adopted taskboard tab

PDA Taskboard tab (nearby-NPC task list). Adopted verbatim from "Serious Tasks QoL Pack"
(the winner of *293- PDA Taskboard*). ZONE added three structural stutter fixes (measured at
the Bar, 20–23 NPCs): **row-local accept**, the **time-sliced `generation_coroutine`** (6 ms
budget), and **populate-on-open**. Diff vs source: 167 insertions / 16 deletions. Repo file ==
`ZONE Core` mod copy (empty diff).

**Provenance header (1–18)** documents the three fixes and the residual PDA render-target
stutter being engine-side.

**Function inventory (38):** `get_ui`(23) · `pda_taskboard_tab:__init`(33) · `InitControls`(39) ·
`ui_taskboard_row:__init`(60) · `reset_taskboard`(92) · `render_board`(128) · `prepare_task`(179) ·
`get_long_task_description`(198) · accept/next/previous callback factories + handlers
(209–293) · `refresh_tasks_factory`(294) · `clear_cached_data`(313) · `clear_taskboard_ui`(319) ·
`get_nearby_npcs`(326) · `generate_for_npc`(367) · `trigger_generate_available_tasks`(381) ·
`generation_coroutine`(394) · `get_prepared_task_data`(480) · `get_task_effect`(505) ·
`update_task_entry`(525) · `shuffle_string`(583) · `manage_accept_button`(598) ·
has_more/has_previous(612/618) · `get_igi_task_details`(624) · `get_more_task_details`(642) ·
`get_processed_tasks_with_no_info_count`(665) · `has_value`(677) · `get_sorted_keys`(687) ·
`normalize_task_effect`(705) · `load_defaults`(709) · `load_settings`(722) · `on_key_release`(731) ·
`on_game_start`(753).

**ZONE seams:** `get_ui` populates on open (23–30); the coroutine driver with `budget_spent()`
via `profile_timer` > 6000 µs (101–123, yields mid-NPC between task-config entries, resets
`currently_processed_npc_id` around yields); `accept_task` row-local remove + re-render (215–228).

**Direct registrations:** `on_game_start`(753) → `on_game_load`, `on_option_change`,
`on_key_release`.

**External deps — none ZONE-owned:** base `task_manager`, `axr_task_manager`, `dialogs`,
`xr_logic`, `xr_conditions`; **GAMMA-only** `a_taskboard_utils` (293 mod),
`z_taskboard_overrides` (293+Serious Tasks), `blacklist_helper` (Serious Tasks),
`pda_taskboard_mcm` (293), `igi_generic_task`/`igi_description` (IGI mods), `ui_mcm` (MCM 109),
`optimized_time_events` (293). **These must ship in the fork profile or the tab breaks.**

**Tech debt / bugs:**
- **Load-order fragility (probable bug): `config = load_defaults()` (720) dereferences
  `pda_taskboard_mcm.op` (711).** If the 293 mod loads after this file in the merge →
  `attempt to index nil value` at load.
- **Global `config` collision** — both this file (720) and `pda_taskboard_mcm.script`
  define global `config`; load order decides the winner.
- **Global `on_key_release` (731)** collides with base globals (`axr_keybind:58`,
  `bind_stalker_ext:255`, `ui_ctrl_lighting:20`); `ui_inventory:113` correctly uses `local`.
- **Nil-deref risk (probable bug): `update_task_entry` 535** — `level.object_by_id(...)` may
  be nil (NPC died during 0.05 s delayed render) → `stalker:character_community()` crashes.
  `next_task_in_category` guards nil; the render path does not.
- **`accept_task` 216–218** dereferences `current_board_state[row_index]` and
  `prepared_tasks_data[...]` unguarded.
- **Coroutine lifetime:** `zone_taskboard_gen` time-event only removed at `reset_taskboard`
  start (101); closing the PDA mid-generation leaves it resuming per-frame to completion
  (harmless — CUIScriptWnd not auto-deleted) then removing itself; rapid tab switching
  abandons the prior coroutine (GC).
- Dead: `get_processed_tasks_with_no_info_count` (665); `trigger_generate_available_tasks` (381).
- **No `cfg_save` anywhere in the file** — the taskboard only reads MCM state via `ui_mcm.get`
  and is re-seeded on `on_game_load`/`on_option_change`; persistence delegated to MCM.

---

## 8. `death_manager.script` (918 lines, 30 KB) — adopted corpse-loot manager

Base Anomaly's corpse-loot manager (Tronex). **F1.2 full takeover:** `create_release_item()`
delegates orchestration to `zone_economy_loot.spawn_corpse_loot()`, which invokes the
file-local spawn body (`zone_do_spawn`). Collapses GAMMA's 3 `death_manager` overrides
(Configurable loot condition, NPC Stop Looting, GAMMA Economy) + the Dynamic Despawner /
loot-claim chain.

**Provenance header (1–28):** "Base Anomaly corpse-loot manager, adopted so ZONE owns the
loot spawn... The only ZONE edit: create_release_item() delegates its orchestration to
zone_economy_loot.spawn_corpse_loot()... mechanically identical to base, so this is
shadow-safe." Tronex change-log block (2018–2019).

> **Lineage caveat (see ASSESSMENT/08):** the SURVEY_01/02 docs describe GAMMA's 1,075-line
> death_manager; the adopted file is the **base Anomaly** 918-line version. The fork's F1
> hand-off depends on which file ZONE owns — the base copy is what the header and the code
> actually use.

**Function inventory (25):** `SetDiffModifications`(53) · `init_drop_settings`(60) ·
`get_items_by_npc`/`set_items_by_npc`/`clear_items_by_npc`(172–178) · `zone_do_spawn`(198,
**local, the mechanical spawn body**) · `create_release_item`(259, **ZONE routing seam**) ·
`create_item_list`(268) · `create_item`(318) · `decide_items_to_keep`(392) · `keep_item`(405) ·
`try_spawn_ammo`(532) · `set_weapon_drop_condition`(577) · `get_comb_coeff`(651) ·
`get_outfit_by_npc_visual`(659) · `get_outfit_by_visual`(665) · `get_condition_by_rank`(670) ·
`validate_drop`(678) · `spawn_with_condition`(703) · `spawn_cosmetics`(725) ·
`save_state`(759) · `load_state`(766) · `on_before_level_changing`(773) · `on_game_start`(778) ·
`simulate_death_drops`(788).

**The ZONE seam (`create_release_item`, 255–264):**
```lua
function create_release_item(npc)
	if zone_economy_loot and zone_economy_loot.spawn_corpse_loot then
		return zone_economy_loot.spawn_corpse_loot(npc, zone_do_spawn)
	end
	return zone_do_spawn(npc)   -- nil-fallback: load-order hiccup never breaks corpses
end
```
Callers (base, unchanged): `xr_corpse_detection.script:504` (loot) and `xr_motivator.script:413`
(use). Drop-table init from `bind_stalker.script:53` → `init_drop_settings()`.

**Direct registrations:** `on_game_start`(778) → `save_state`, `load_state`,
`on_before_level_changing`.

**Tech debt / bugs:**
- **`death_manager.script:80` — global leak:** `result, id, value = death_ini:r_line_ex(...)`
  with no `local` (base-carried; every other loop uses `local result`).
- `local visuals = {}` (44) unused.
- `enble_trade_items` typo (34, base-carried).
- **Difficulty scaling disabled** (56–57): `cnt_multi_1/2` pinned to 1 (commented `diff`
  variants); `diff_multi` still scales community-item percent via `exclude_from_multi`.
- `keep_item` fallthrough is a deliberate no-op (non-classified items stay on corpse; final
  `alife_release` commented 525).
- `simulate_death_drops`(788) — console debug API, no repo callers, duplicates ~80 lines of
  `create_item_list`/`create_item` logic (can drift).
- **Story-id spawn runs before `dont_spawn_loot` guards** (220–238): a `dont_spawn_loot` NPC
  can still receive its story-id item. Base behaviour; flag.
- Magic numbers: `item_prop_table{cond_r={30,70}, cond_cr={0.5,0.75,1}}`(48),
  `o_cost_start=25000, o_rank_multi=20, o_helm_multi=3`(162–164), `math.random(75,85)/100`(740),
  `^0.44` coefficients(482/726), `shuffle_max=2`(43).

---

## 9. Cross-cutting: the "inv sound .ogg missing" family

The adopted UI expects GAMMA interface sounds the fork omits/re-encodes (deferred-polish,
`FORK_DEFERRED_POLISH.md`):
- `inv_move_all.ogg` / `inv_trade.ogg` not found; `inv_open/close/slot/ruck.ogg`
  "Invalid ogg-comment version" — logged, non-fatal.
- `ui_workshop` plays `interface\items\inv_items_cloth_2/3.ogg` directly; `itms_manager.play_
  item_sound` can hit `inv_items_cloth_1` when *303- Dark Signal UI Audio* ships a
  double-extension `inv_items_cloth_1.ogg.ogg` (missing file at load priority).
- Fix (polish pass): ship the interface sounds in ZONE Core or guard the `sound_object` calls.

---

## 10. Cross-cutting summary

**Global/collision risks (order-dependent, all inherited):**
| Symbol | Files |
|---|---|
| `on_game_start` | ui_inventory:119, zone_events:74, zone_manifest:79, death_manager:778, taskboard:753 (safe by per-file dispatch) |
| `on_key_release` | taskboard:731 (global) vs ui_inventory:113 (local) vs base globals |
| `config` | taskboard:720 (global) vs `pda_taskboard_mcm.script` (293 mod) |
| `get_ui` | taskboard:23 (standard PDA-tab idiom) |

**Deployment / ownership gaps (architectural):** 15 dependency scripts are **absent from the
repo** and satisfied only at runtime by the GAMMA profile merge (repo 36 scripts == ZONE Core
36 scripts, verified identical): `axr_task_manager`, `task_manager`, `dialogs`, `xr_logic`,
`itms_manager`, `utils_ui`, `utils_xml`, `utils_item`, `utils_obj`, `item_parts`,
`ui_pda_encyclopedia_tab`, `blacklist_helper`, `z_taskboard_overrides`, `a_taskboard_utils`,
`pda_taskboard_mcm`. Plus runtime XML: `ui_inventory.xml`, `ui_haruka_trade_stats.xml`,
`pda_taskboard.xml`. **These define the fork-assembly substrate list.**

**Probable bugs (highest confidence):**
| File:Line | Issue |
|---|---|
| `ui_workshop.script:655` | undefined global `pst` → success-tip never shows |
| `ui_workshop.script:2106` | `AdjustCon` dead code |
| `ui_pda_taskboard_tab.script:711/720` | load-time nil-index on `pda_taskboard_mcm.op`; global `config` collision |
| `ui_pda_taskboard_tab.script:535` | nil `stalker` → `character_community()` crash on delayed render |
| `ui_inventory.script:1762` | helmet error path logs `outfit:name()` (wrong local) |
| `ui_inventory.script:3206` | force-load short-circuit |
| `ui_inventory.script:86–89` | `InvRoundStats` global leak |
| `death_manager.script:80` | `result` global leak |
| `death_manager.script:220–238` | story-id spawn before `dont_spawn_loot` guards |

**Overall health:** the adopted stack is a faithful, provenance-documented verbatim carry
with minimal, surgical ZONE integration (three well-scoped seams: craft, corpse-loot, taskboard
stutter). The legacy surface is large (~7,000 lines) and carries base/GAMMA bugs by design —
acceptable for the adopt-and-trim track, but the eventual normalisation of the ~15 direct
`RegisterScriptCallback` sites through `zone_events` and the dead-code trims above are the
standing debt. The three seams are correctly shadow-safe and nil-fallback-protected.
