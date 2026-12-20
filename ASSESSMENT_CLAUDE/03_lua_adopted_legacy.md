# 03 — Adopted & Legacy Lua: Independent Code Assessment

**Scope.** Eight files in `B:\Z.O.N.E\gamedata\scripts\`: the four "adopted legacy"
files carried over from base Anomaly / GAMMA (`ui_inventory.script`,
`ui_workshop.script`, `ui_pda_taskboard_tab.script`, `death_manager.script`), the
three mode sub-files split out of the inventory (`ui_inventory_loot.script`,
`ui_inventory_repair.script`, `ui_inventory_trade.script`), and one owned DXML shim
(`modxml_zone_pda_tabs.script`). Together these are ~5,400 lines — roughly 70% of the
Lua surface in the repo, and the only part of it that ZONE did not author.

**Method.** Every file read in full. Each provenance header was treated as a claim and
checked against the code: the named seam function was located, its callee verified to
exist with the claimed signature, and its nil-safety and fallback behaviour assessed.
Dead-code claims were tested by grepping both `gamedata/scripts` (37 files) *and* base
Anomaly's 285 unpacked scripts at `C:\S.T.A.L.K.E.R Anomaly\tools\_unpacked\scripts\`,
because most of these files export an API that only the external substrate calls —
"no caller in this repo" is not the same as "dead". Global-leak findings were
cross-checked against the project's own `tools\globals_baseline.txt`, which is a
per-file *global-read* (LuaJIT `GGET`) set and therefore an independent witness.

**Headline.** The four ZONE seams are real, correctly placed, and three of the four are
nil-safe; the craft seam was verified line-by-line against base Anomaly and is
mechanically faithful. The serious findings are not in the seams. They are (a) two
hard *asset* dependencies that will fail at construction time in a standalone fork
(`ui_haruka_trade_stats.xml`, `pda_taskboard.xml`, plus the entire GAMMA-layer
`ui_inventory.xml` node set), (b) four runtime-substrate script modules that exist in
neither this repo nor base Anomaly, (c) a ZONE-introduced stale-render hazard in the
taskboard's re-entrant `render_board`, and (d) the fact that the `script_linter`'s R1
rule does not apply to any of these eight files, so their global leaks are structurally
invisible to the project's own gate.

---

## 1. `ui_inventory.script` (3,207 lines)

### 1.1 Provenance header — verification

The header (L1–14) claims this is the winner of a four-layer GAMMA override stack
(base Anomaly → *166 New sorting tabs* → *167 htsb patch* → *G.A.M.M.A. UI* →
*Accurate Defense Values*), adopted verbatim, with mode-split, dead-code-trim and
status-panel-fold as the remaining adopt-and-trim steps.

**Verified as far as it can be from this repo.** Base Anomaly's `ui_inventory.script`
is 3,736 lines against this file's 3,207 + ~900 in the three sub-files ≈ 4,100 — the
+380-line delta is consistent with a cumulative-override winner, and the layer
fingerprints are all present in the code:

| Claimed layer | Evidence in file |
|---|---|
| New sorting tabs (Bartoche70) | `for i=1,10 do` sorter loop (L498) vs base's `for i=1,8` (base L430); attribution comments at L164–166, L493–496, L3120 |
| G.A.M.M.A. UI | `community_overlay` / `rank_icon` element set (L352, L356, L380), `ShowFaction`/`ShowRank` (L1419, L1470) — none exist in base |
| Accurate Defense Values | `grok_actor_damage_balancer` protection block (L1857–1932), `explosion`/`strike`/`br_class` stats (L252–257), `InvRoundStats` (L86) |
| Haruka trader supply level | `haruka_xml` / `haruka_trader_supply_level` (L550–553), `supply_level()` (L1494) |

The mode-split step is **done** (three sub-files exist and are force-loaded at L3206).
The dead-code trim is **not** done — see §1.3. The status-panel fold is **not** done;
`zone_inventory.script` is a separate parallel implementation, as the header and
`zone_ui.ltx [inventory]` both say.

### 1.2 ZONE-owned edits — located and assessed

Four ZONE edits, all clearly marked. Three are guarded; one is inert.

**(a) `itms_manager` degradation stub — L33–36.**
```lua
local itms_manager = itms_manager or { play_item_sound = function() end }
```
The comment says `itms_manager` is "GAMMA BHS/economy, mod 184 — omitted". **This is
incorrect.** `itms_manager.script` is a *base Anomaly* module
(`…Anomaly\tools\_unpacked\scripts\itms_manager.script`, with `ini_parts` L29,
`ini_craft` L30, `ini_death` L31, `play_item_sound` L1099, `process_item` L1142). GAMMA
mod 184 *overrides* it, it does not introduce it. Consequences:

- The `or {…}` fallback never fires on any base-derived install, so the guard is dead
  code that gives false assurance.
- The stub covers only `play_item_sound`. Meanwhile `ui_workshop.script` reads
  `itms_manager.ini_parts` (L525, L566) and `itms_manager.ini_craft` (L1656), and
  `death_manager.script` reads `itms_manager.ini_death` (L62) and calls
  `itms_manager.process_item` (L484) — all completely unguarded. If `itms_manager`
  *were* actually absent, the stub would silently no-op the inventory while the
  workshop and loot manager hard-crashed. The guard is inconsistent with its siblings
  and protects the least important call site.

Recommendation: delete the stub and correct the header, or extend the same treatment to
the other two files. Half a guard is worse than none because it misdescribes the
dependency.

**(b) Protection-% display guard — L1854–1858, L1932.**
```lua
local get_protection = grok_actor_damage_balancer and grok_actor_damage_balancer.get_protection
if get_protection then
```
Correct and genuinely load-bearing. `grok_actor_damage_balancer` exists in neither this
repo nor base Anomaly, so on a standalone fork this branch is always skipped. Note the
consequence: the `acid` / `shock` / `fire` / `psi` / `wound` / `explosion` / `strike` /
`fire_wound` / `br_class` stat readouts are then **never written at all** — they render
whatever the XML default text is, not a computed zero. The guard prevents a crash but
leaves eight visibly blank stat fields. Flagged as a functional gap, not a bug.

**(c) Health readout simplification — L1826–1831.** Comment-only change; the code is a
plain `math.floor(health*100)`. Verified consistent with the claim.

**(d) Thirst / sleep from `zone_survival_needs` — L1939–1947.**
```lua
local z_thirst = (zone_survival_needs and zone_survival_needs.thirst) or 0
```
**Seam verified.** `zone_survival_needs.thirst` and `.sleep` are declared at
`zone_survival_needs.script:18–19` on exactly the 0..10000 scale the comment describes,
and are numbers from load (not nil-until-init), so the `or 0` is belt-and-braces rather
than load-bearing. Correct and nil-safe. Minor: the display inverts to "hydration
remaining %", which is opposite in sign to every other stat row on the panel — a UX
inconsistency, not a defect.

**(e) Sub-file autoload — L3203–3206.**
```lua
local _split = ui_inventory_loot and ui_inventory_trade and ui_inventory_repair
```
Relies on X-Ray's lazy script loading (touching a module-name global loads the file).
The sub-files in turn do `local UIInventory = ui_inventory.UIInventory` at their line
10, i.e. they read back into the *currently executing* `ui_inventory` chunk's namespace
table. This works only if the engine populates each script's namespace table
incrementally as the chunk runs, rather than after it returns. That is the documented
X-Ray behaviour and the file is reported working, but I could not verify the engine
mechanism from this repo — **unconfirmed**, and worth a comment at the call site since
it is a non-obvious ordering dependency.

### 1.3 Function inventory

Grouped by section; complete.

**Module-level (bare, in the `ui_inventory` namespace)**

| Line | Name | Behaviour |
|---|---|---|
| 86 | `InvRoundStats` | Round-half-up. **Leaks global `rounded`** (§4.1) |
| 91 | `keybind_pass` | 200 ms debounce so the open-keybind's release doesn't immediately close |
| 100 | `init_mode` *(local)* | `ActorMenu_on_before_init_mode` handler → `start()` |
| 107/113 | `on_key_press` / `on_key_release` *(local)* | Track shift state |
| 119 | `on_game_start` | Registers 3 engine callbacks + `overrides()` |
| 131 | `start(mode, obj)` | Singleton create + mode dispatch + `ShowDialog` |
| 1494 | `supply_level(npc, as_number)` | Haruka trader supply tier from trade cfg condlist. **Bare global, generic name** (§4.2) |
| 3019 | `update_gui(gui)` | Force info refresh. **Dead** — passes always-nil `hovered_obj` (§1.5) |
| 3154 | `func_index` | `spairs` comparator on `props.index` |
| 3158 | `overrides()` | Monkey-patches `_G.hide_hud_inventory`, `_G.GetActorMenu`, `actor_menu_inventory.CUIActorMenu_OnHideActorMenu`, `ui_companion_inv.start` (§4.3) |
| 3176/3189 | `hide_actor_menu` / `hide_inventory` | Close hooks used by the above |
| 3195 | `change_last_mode` | Proxy to `actor_menu.actor_menu_mode` |
| 3199 | `is_enabled` | Feature flag read — **called externally** by base `item_weapon.script` |

**`UIInventory` construction & lifecycle**

| Line | Name | Behaviour |
|---|---|---|
| 176 | `__init` | Builds `bag_id`, `slot_cell`, `stat_list`, `boost_id`, the 25-entry `properties` table; registers 12 object callbacks |
| 336 | `__finalize` | Empty |
| 339 | `InitControls` | Parses `ui_inventory.xml` + `ui_haruka_trade_stats.xml`; builds every widget (§5) |
| 556 | `InitCallbacks` | Wires sell/buy/put_all/take_all/repair + two message boxes |
| 569 | `Reset(obj)` | Per-mode show/hide. **Ordering defect at L575 vs L586** (§1.4) |
| 2942 | `Update` | Per-frame: info, stats cycle, box re-init, picker, info box, hint |
| 3030 | `OnKeyboard` | Sort-tab hotkeys, shift/ctrl state, F5 refresh, exit binds, PDA bind |
| 3133 | `Close` | Sound, hide, `change_last_mode(0)`, `Unregister_UI` |
| 3147 | `Print` | **No-op** — every one of the ~45 `self:Print(...)` calls in this file and the three sub-files evaluates its arguments (including `obj:name()`) and then discards them |

**Inventory model / helpers**

| Line | Name | Behaviour |
|---|---|---|
| 648 | `ParseInventory` | Iterate ruck / inventory / invbox, filtered by sorter kinds |
| 681 | `ParseInventory_Companion` | Companion variant: assigned + strapped items only |
| 723 | `IsMode` | Mode+bag predicate |
| 735 | `Item_On_Mode` | Property applies to this mode+bag |
| 740 | `CheckItem` | id→object coercion; `callstack()`+`printe` then **returns nil** on failure |
| 754 | `GetPartner` | Partner object from `npc_id` |
| 760 | `ValidOwner` | **Dead** — no caller in this repo or base Anomaly |
| 774 | `IsInvOwner` | `IsStalker(npc) or self.npc_is_not_npc` |
| 779 | `InitProperties` | Builds the right-click context menu from the `properties` table |
| 853 | `Discard` | No-op message-box handler |

**Property naming / preconditions / actions** — `Name_Equip` (859), `Name_UnEquip`
(876), `Name_Attach` (891), `Name_Move` (907), `Name_Custom` (916); `Mode_Custom` (934),
`Cont_Custom` (952), `DB_Custom` (969), `Cond_Childs` (976), `Cond_Use` (983),
`Cond_Move` (989), `Cond_Quest` (1042), `Cond_NotQuest` (1048), `Cond_Attach` (1054),
`Cond_Equip` (1080), `Cond_Unload` (1109), `Cond_Detach_Silencer/Scope/GL`
(1119/1125/1131); `Action_Use` (1139), `Action_Donate` (1157), `Action_Move` (1168),
`Action_Move_All` (1207), `Action_UnEquip` (1217), `Action_Equip` (1227),
`Action_Attach` (1271), `Action_Custom` (1295), `Action_Detach_*`
(1312/1321/1330), `Action_Unload` (1339), `Action_Drop` (1349), `Action_Drop_All`
(1357). `Name_Custom` and `Action_Custom` dispatch through `_G[mod][fn]` parsed from
`use<N>_functor` config strings — an arbitrary-global call surface that is the main
reason this file cannot be reasoned about statically.

**Display update** — `UpdateInfo` (1374), `ShowFaction` (1419), `ArrayHasValue` (1436),
`ShowRank` (1470), `UpdateCharacter` (1513), `UpdateWeight` (1557), `UpdateInventories`
(1622), `UpdateItems` (1634), `UpdateSlots` (1647), `UpdateBelt` (1679), `UpdateQuick`
(1700), `UpdateStats` (1715, ~280 lines — the largest function in the file),
`On_Sort` (1996), `Highlight` (2056), `UnHighlight_All` (2072),
`highlight_section_in_slot` (2082).

**Item picker** — `Picker_Refresh` (2088), `Picker_Toggle` (2126), `Picker_Ownership`
(2244), `Picker_OwnerCell` (2257), `Picker_IsFocused` (2263), `Picker_Update` (2274).

**Inventory mode** — `IMode_Init` (2316), `IMode_ResetInventories` (2334),
`IMode_RefreshInventories` (2339).

**Engine callbacks** — `actor_item_to_ruck` (2361), `actor_item_to_slot` (2375),
`actor_item_to_belt` (2397), `actor_on_item_drop` (2404), `actor_on_item_use` (2418),
`actor_on_item_put_in_box` (2425), `actor_on_item_take_from_box` (2435),
`npc_on_item_take` (2443), `npc_on_item_drop` (2458), `npc_on_use` (2465),
`physic_object_on_use_callback` (2471), `actor_on_net_destroy` (2478).

**UI callbacks** — `On_CC_DragDrop` (2487), `On_CC_Hover` (2599), `On_CC_Mouse1`
(2702), `On_CC_Mouse1_DB` (2724), `On_CC_Mouse2` (2834), `On_CC_Add` (2854),
`On_CC_Remove` (2861), `On_CC_Trasfer` (2868) *(sic — base's typo, preserved)*,
`On_Item_Exchange` (2883), `On_Item_Update` (2889), `PlaySND` (2899), `SetHint` (2913).

### 1.4 Findings

**F-INV-1 (high, inherited) — `GetCell_ID` nil-deref, three sites.**
`utils_ui.UICellContainer:GetCell_ID` returns `indx and self.cell[indx]` — i.e. `nil`
when the id is no longer in the container. Three call sites dereference it without a
check:
- `Cond_Childs` L979–980 → `ci.ID`
- `Action_Move_All` L1210–1211 → `ci.childs`
- `Action_Drop_All` L1360–1361 → `ci.childs`

Reachable whenever an item leaves the container between context-menu construction and
action execution (an NPC picks it up, a companion transfers it, a script releases it) —
in other words exactly the "nil callback / nil deref" crash class §5 of the architecture
doc names as the thing ZONE exists to kill. Present verbatim in base Anomaly, so
inherited rather than introduced, but it is squarely in scope for the adopt-and-trim
track and is a three-line fix.

**F-INV-2 (medium, inherited) — `Reset()` reads `npc_is_not_npc` one frame stale.**
L575 computes `to_show = obj and self:IsInvOwner(obj)`; `IsInvOwner` (L774) reads
`self.npc_is_not_npc`, which is not assigned until L586. So `to_show` is evaluated
against the *previous* dialog's value. Effect: for Sidorovich (`esc_m_trader`) and the
Forester (`m_lesnik`) — the two NPCs `npc_is_not_npc` exists for — the name / community
/ icon panel is hidden on the first open after any other partner. Confirmed present in
base Anomaly's `Reset` (base L: `local to_show` precedes the `npc_is_not_npc`
assignment identically), so inherited. Fix is to move L575 below L586.

**F-INV-3 (medium) — `SetHint` nil arithmetic on an uninitialised timer.**
`__init` sets `self.tg_hint = nil` (L204-ish); `SetHint(text, pos)` at L2920 does
`time_global() < self.tg_hint + self.tg_hint_step`. Any call with a non-nil `text`
before a `SetHint(false)` throws "attempt to perform arithmetic on a nil value". In
practice `Reset()` (L627) and `Update()` (L2964/3014) both call `SetHint(false)` early,
so the path is currently unreachable — but it is an ordering invariant with no
enforcement and no comment. Initialise `tg_hint = 0` in `__init`.

**F-INV-4 (low, ZONE-adjacent) — duplicated locals in `Reset`.**
L570–571 declare `mode`/`mT`, then L576/579 redeclare both. Harmless, but it is the
visible scar of the Haruka block (L573) having been inserted above the original
preamble. Worth cleaning during the trim step so future readers don't assume
significance.

**F-INV-5 (low, inherited) — dead conditional in `Action_Unload`.**
L1345–1346: `if self.mode == "loot" and bag == "npc_bag" then end` — an empty `if` with
no body. Base carries it too.

**F-INV-6 (low) — `CheckItem` returns nil after erroring.**
L740–752 logs a callstack and `printe`s on failure but still returns `obj` (nil). Every
one of ~30 callers immediately does `obj:section()` or `obj:id()`, so the error message
is always followed by a nil-index crash on the next line. The diagnostic is therefore
worthless — it never reaches the log before the crash overwrites the context. Either
make it raise, or make callers check.

### 1.5 Dead code (verified against both trees)

| Line | Symbol | Status |
|---|---|---|
| 760 | `UIInventory:ValidOwner` | **Truly dead** — defined-only in ZONE *and* in base Anomaly |
| 3017/3070/3085 | `show_full_stats` | **Write-only global** — three assignments, zero reads anywhere in either tree |
| 3019 | `update_gui` | Called only from the two `show_full_stats` sites; passes `hovered_obj`, which is **never assigned anywhere** (confirmed: `globals_baseline.txt` lists `hovered_obj` in ui_inventory's *read* set and no file writes it), so `item_info:Update(nil)` — a no-arg refresh |
| 1436 | `UIInventory:ArrayHasValue` | Live (used by `ShowFaction`) but duplicates `ui_pda_taskboard_tab.has_value` (L677) verbatim |

The `show_full_stats` / `update_gui` / `hovered_obj` trio is the residue of the
*Accurate Defense Values* layer's ctrl-to-expand feature, whose consumer did not survive
the merge. It is safe to delete all three.

`highlight_section_in_slot` (L2082) has no caller in this repo, but base
`itms_manager.script:503–507` calls it — **not dead**. Note the irony: its only caller
is the module this file stubs out at L36.

---

## 2. `ui_inventory_loot.script` (224 lines)

**Header claim:** verbatim move from `ui_inventory.script`, methods attach to the shared
`UIInventory` class, core force-loads it. **Verified** — `local UIInventory =
ui_inventory.UIInventory` (L10), seven `UIInventory:LMode_*` methods, no ZONE logic
edits. Correctly declares its own namespace table (L8) and re-declares the `snd_open`
sound object it needs as a file-local (L12) rather than relying on the parent's upvalue
— this is the `snd_open`-class refactor hazard the project's `script_check.ps1` was
built to catch, and it was handled correctly here.

| Line | Name | Behaviour |
|---|---|---|
| 16 | `LMode_Init` | Enter loot mode; special-cases invboxes that spawn contents after open |
| 46 | `LMode_ResetInventories` | Full rebuild of both bags (companion / corpse / box variants) |
| 67 | `LMode_ResetNPCInventory` | NPC-side-only rebuild — **truly dead** (defined-only in ZONE *and* base) |
| 81 | `LMode_RefreshInventories` | Incremental diff; fires `actor_on_item_put_in_box` / `take_from_box` for boxes |
| 127 | `LMode_PutAll` | Weight-checked bulk transfer to partner |
| 174 | `LMode_TakeAll` | Bulk transfer from partner |
| 202 | `LMode_TransferInfo` | Moves `known_info` portions from a corpse to the actor |

**F-LOOT-1 (low, inherited).** `LMode_TransferInfo` L214 destructures
`local result, id, value = char_ini:r_line(...)` but `value` is never used, and
`r_line` (not `r_line_ex`) is used here where the rest of the codebase uses `r_line_ex`.
Cosmetic.

**F-LOOT-2 (low).** `LMode_PutAll` L143–152 computes `tot_weight` by calling
`Cond_Move`, which has the side effect of firing the `ActorMenu_on_item_before_move`
callback (`ui_inventory.script:996`). The weight *probe* therefore broadcasts a
"before move" event for every item, then the real loop at L160 broadcasts it again.
Any subscriber that counts or vetoes moves sees each item twice. Inherited from base;
worth noting because ZONE's own event dispatcher will eventually sit behind that
callback.

---

## 3. `ui_inventory_repair.script` (392 lines)

**Header claim:** verbatim mode split. **Verified** — ten `UIInventory:RMode_*` methods,
no ZONE edits, own namespace (L8), own `snd_open` local (L12).

| Line | Name | Behaviour |
|---|---|---|
| 16 | `RMode_Init` | Enter repair/upgrade mode |
| 37 | `RMode_InitElements` | Lazily builds the 5×6 upgrade-cell grid and its per-cell callbacks |
| 108 | `RMode_InitItem` | Loads the upgrade tree + installed set for the selected item |
| 182 | `RMode_InitItemIcon` | Sets the `upgr_icon_*` texture rect |
| 212 | `RMode_OnUpgrade` | Confirmation dialog for one upgrade |
| 237 | `RMode_UpgradeYes` | Installs it (unloads magazine + clears ammo cache for weapons first) |
| 281 | `RMode_EvaluateUpgr` | Per-cell enable/disable: price, group exclusivity, parent-installed |
| 332 | `RMode_EvaluateUpgrAll` | Whole-tree pass |
| 343 | `RMode_OnRepair` | Affordability check + confirmation |
| 373 | `RMode_RepairYes` | Applies repair cost, sets condition 0.99999 |

**F-REP-1 (medium, inherited) — unguarded tree indexing in `RMode_UpgradeYes`.**
L258 `self.upgr_tree[row][col].section` and L231 `self.upgr_tree[row][col].name`. `row` /
`col` come from `upgr_last_row` / `upgr_last_col`, which are set at L227–229 but never
cleared when `RMode_InitItem` swaps to a different item (L117 clears `upgr_tree` via
`empty_table` but leaves `upgr_last_*` stale). Sequence: open the upgrade dialog on item
A, click a different item B in the bag *while the message box is up*, confirm → `row`/
`col` index into B's tree at A's coordinates. If B's tree is smaller, `[row]` or `[col]`
is nil → crash; if it is the same shape, the **wrong upgrade is installed silently**,
which is worse. `RMode_InitItem` should nil out `upgr_last_row/col/ii`.

**F-REP-2 (low, inherited).** L294–301, the group-exclusivity check, does
`self.upgr_tree[row][col_g].section` where `col_g = odd(col) and col+1 or col-1`. For a
non-`solo` upgrade whose partner cell is absent from the tree, this is a nil index. The
`not solo` guard is supposed to imply the partner exists; that is a config-integrity
assumption, not a code guarantee.

**F-REP-3 (low).** L45–81 builds all 5×6 cells on first use and never releases them
(`SetAutoDelete(false)` at L80), which is deliberate; but `RMode_InitElements` is
re-entered whenever `is_empty(self.upx)` (L112), and nothing ever empties `upx`. Benign
today; a latent leak if a future trim adds an `upx` reset.

---

## 4. `ui_inventory_trade.script` (283 lines)

**Header claim:** verbatim mode split. **Verified** — seven `UIInventory:TMode_*`
methods, no ZONE edits, own namespace (L8), own `snd_open`/`snd_trade` locals (L12–13)
and its own `in_actor_inv`/`in_npc_inv` aliases (L15–16).

| Line | Name | Behaviour |
|---|---|---|
| 22 | `TMode_Init` | Enter trade mode |
| 41 | `TMode_ResetInventories` | Rebuild the four trade containers |
| 53 | `TMode_RefreshInventories` | Incremental diff, with the trade-bag special case |
| 110 | `TMode_InitProfile` | Copies buy/sell condlists, condition factors and discounts onto each container |
| 168 | `TMode_UpdatePrice` | Sums `GetCellCost` for a container |
| 186 | `TMode_Sell` | NPC-affordability check, transfer items, transfer money |
| 237 | `TMode_Buy` | Actor-affordability check, transfer items, transfer money |

**F-TRD-1 (high, inherited) — money transfer is not atomic with item transfer.**
`TMode_Sell` L219–228: items are transferred in a loop, then money. `On_Item_Exchange`
(`ui_inventory.script:2883`) calls `npc_from:transfer_item(obj, npc_to)`, which can fail
silently (partner overweight, item destroyed, object gone offline). There is no
return-value check and no rollback, so a partial item transfer still pays the full
`tot_cost`. `TMode_Buy` has the mirror problem. This is the classic duplication /
free-money vector in Anomaly trade UIs and it will be *more* exposed under co-op
(§9.1 lists inventory mutations as hard-sync). Worth an explicit note on the co-op
backlog even if it is not fixed now.

**F-TRD-2 (medium) — `TMode_InitProfile` will crash on a nil partner.**
L113 `local id = npc:id()` with no guard, whereas every sibling (`TMode_Sell` L189–192,
`TMode_Buy` L240–243) checks `GetPartner()` first. Reached from `TMode_Init` (L31) with
whatever `start("trade", obj)` was handed. `start` does not validate `obj`.

**F-TRD-3 (low).** L135 leaves `cond_factor` commented out of the NPC profile while the
actor profile sets it (L120). Deliberate upstream, but the asymmetry is undocumented and
looks like a deletion accident.

**F-TRD-4 (low).** L145–164, a 20-line commented-out sample dump of a trade profile.
Dead weight; delete during trim.

---

## 5. `ui_workshop.script` (2,123 lines)

### 5.1 Provenance header — verification

Claims: base Anomaly workshop UI adopted verbatim; the **only** ZONE edit is
`UIWorkshopCraft:Craft()` delegating to `zone_economy_crafting.execute_resolved()`;
mechanically identical to base and therefore shadow-safe; engine callback registrations
are linter-exempt as adopted legacy.

**Two of three claims verified; one is false.**

- *"Only ZONE edit is `Craft()`"* — **verified.** A structural diff against base
  Anomaly's `ui_workshop.script` shows the same five classes, the same method sets and
  the same utility trio; the only substantive divergence is the `Craft()` body.
- *"Mechanically identical to base"* — **verified line by line.** Base's `Craft()`
  (extracted from `…Anomaly\tools\_unpacked\scripts\ui_workshop.script`) performs, in
  order: release each `craft_item[i][j]`; discharge `craft_item_remain[i]` `cnt` times;
  `alife_create_item` with `{ammo = count}` for ammo, else `count` separate items;
  `game_statistics.increment_statistic("items_crafted")`; `play_item_fx("craft_dummy")`;
  `Close()`. `zone_economy_crafting.execute_resolved` (`zone_economy_crafting.script:91–137`)
  reproduces steps 1–4 exactly, and the ZONE `Craft()` (L2046–2062) keeps steps 5–6
  locally. **The ZONE version is marginally safer than base**: base does
  `self.craft_item_remain[i].id` (nil-index if the slot was never populated) where ZONE
  does `local id_r = rem and rem.id` (`zone_economy_crafting.script:104–105`). Good.
- *"Engine callback registrations herein are linter-exempt"* — **false, vacuously.**
  This file contains **zero** `RegisterScriptCallback` calls (verified by grep across
  all eight files). It is nonetheless listed in the linter's `ADOPTED` array
  (`tools\script_linter\src\main.rs:29`). The exemption is inert and the header
  sentence appears to have been copy-pasted from `ui_inventory.script`'s header.
  Harmless, but it is a provenance header asserting something untrue about its own file,
  which is precisely the failure mode the header convention exists to prevent.

**Seam nil-safety — a gap.** L2056 calls `zone_economy_crafting.execute_resolved(...)`
**unguarded**. Compare `death_manager.script:260`, which does
`if zone_economy_loot and zone_economy_loot.spawn_corpse_loot then … else <base path> end`.
The workshop has no such fallback: if `zone_economy_crafting` fails to load (a syntax
error in the economy module, a load-order problem, a profile where ZONE Core loses
priority), *every craft in the game* raises "attempt to index a nil value" instead of
degrading. Given the header explicitly sells this as shadow-safe, the missing guard is
the single most important inconsistency in this file. Fix:

```lua
if zone_economy_crafting and zone_economy_crafting.execute_resolved then
    zone_economy_crafting.execute_resolved(self.craft_item, self.craft_item_remain, self.craft_item_r)
else
    -- base path, inline
end
```

### 5.2 Function inventory

**Module level** — `workshop_toolkits` table (L25), `get_workshop_ui` (L50, singleton
entry point; called externally by base `bind_awr.script` and `ui_debug_launcher.script`),
`SetTip` (L2087), `AdjustCon` (L2106), `print_ws` (L2120).

**`list_element` (L66)** — `__init` (68), `__finalize` (82). A trivial `CUIListBoxItem`
subclass. **Name collision — see §8.**

**`UIWorkshop` (L91)** — tab shell. `__init` (93), `__finalize` (98), `InitControls`
(101), `InitCallBacks` (154), `Reset` (161, computes `toolkits_state` from actor
inventory + workshop-provided kits), `OnButton_state/repair/upgrade/craft`
(186/196/206/216), `Close` (226).

**`UIWorkshopState` (L247)** — read-only toolkit/mechanic summary. `__init` (249),
`__finalize` (257), `InitControls` (260), `InitCallBacks` (284), `Reset` (289),
`Close` (330), `OnKeyboard` (334).

**`UIWorkshopRepair` (L353)** — parts-replacement repair.

| Line | Name | Behaviour |
|---|---|---|
| 355/374 | `__init` / `__finalize` | State: `parts`, `new_con`, `toolkit*` |
| 377 | `InitControls` | 6 part rows + result + required-toolkit widgets, 2 cell containers |
| 449 | `InitCallBacks` | cancel / repair / part-click / replace |
| 459 | `Reset` | Blank every row, re-list inventory |
| 483 | `Update` | Hover→info-box routing; tracks `highlight_btn` |
| 518 | `ListInventory` | Items that have a `con_parts_list` entry in `itms_manager.ini_parts` |
| 536 | `ListPartScheme` | Build the 6-part scheme + condition colours for the selected item |
| 608 | `ListSpareParts` | List matching spare parts; grey out ones no better than the installed part |
| 658 | `ReplacePart` | Record the chosen replacement, recompute total condition |
| 713 | `UpdateToolkits` | Resolve the right toolkit, count uses, reserve `num` of them |
| 776 | `On_CC_Mouse1` | Cell-click dispatch |
| 789 | `Close` | Delegate to owner |
| 793 | `Repair` | Release replacement parts, discharge tools, `set_condition`, `item_parts.set_parts_con` |
| 866 | `OnKeyboard` | ESC |

**`UIWorkshopUpgrade` (L889)** — upgrade tree. `__init` (891), `__finalize` (925),
`InitControls` (928), `InitCallBacks` (977), `Reset` (986), `Update` (999, with a
3-field hover cache), `On_CC_Mouse1` (1087), `LoadInventory` (1123), `ListUpgradeTree`
(1139), `EvaluateUpgrades` (1208), `EvaluateUpgrade` (1247, the 5-flag gate),
`GetWorkshopkit` (1318), `CollectUpgradekits` (1328), `SetkitInfo` (1355),
`DischargeKit` (1369), `Close` (1395), `Upgrade` (1399), `OnKeyboard` (1449).

**`UIWorkshopCraft` (L1470)** — recipes. `__init` (1472), `__finalize` (1511),
`InitControls` (1514), `InitCallBacks` (1596), `Reset` (1603), `Update` (1619),
`LoadRecipes` (1648, parses `itms_manager.ini_craft`), `ListRecipes` (1725),
`ListItems` (1757), `On_CC_Mouse1` (1792), `UpdateItem` (1866, ingredient availability
+ ammo-box handling + result gating), `ShowComponents` (2012), `Close` (2042),
**`Craft` (2046 — the ZONE seam)**, `OnKeyboard` (2064).

### 5.3 Findings

**F-WS-1 (high) — unguarded ZONE seam.** L2056, detailed above.

**F-WS-2 (medium, inherited) — `UpdateToolkits` returns two different things.**
L713–773: returns `toolkits_remain` (a count) on the happy path, `0` after the
`printe` at L770, and **`nil`** on the early return at L716 when no item is selected.
The caller at L563 does `local toolkits_num = self:UpdateToolkits(0)` and then
`if (toolkits_num > 0)` at L601 → nil comparison error. Reachable if the selection is
lost between `ListPartScheme` entry and the `UpdateToolkits` call (the function
re-reads `GetCell_Selected` rather than taking the already-resolved `obj`).

**F-WS-3 (medium, inherited) — `pst` is an undefined global.**
L655: `SetTip("repair_tip_3", "repair_warning_3", "repair_solution_3", sec_part, pst, self.info_text)`.
`pst` is never assigned anywhere. Confirmed independently: the project's own
`tools\globals_baseline.txt` lists `pst` in `ui_workshop`'s global-*read* set, and no
file writes it. It is always `nil`, so `SetTip`'s `pass` parameter is always false at
this call site and the tip branch (L2090) is unreachable — the spare-parts screen always
shows the warning text instead of the tip. Silent behavioural bug, trivially fixed by
deciding what was meant.

**F-WS-4 (medium, inherited) — `UIWorkshopRepair:Repair` divides by a possibly-zero count.**
L839 `local final_con = (cnt > 0) and (clamp(math.ceil(tot_con/cnt),1,100)/100)` guards
`cnt`, but L849 immediately does `result_part_tbl[sec] = math.ceil(tot_con/cnt)` with no
guard, and L695 in `ReplacePart` does `tot_con = clamp(math.ceil(tot_con/cnt),0,100)`
likewise. `cnt` is zero when every `parts[i].sec` is `"na"`. Division by zero in Lua
yields `inf`/`nan` rather than raising, so this writes `nan` into the persisted parts
table via `item_parts.set_parts_con` — a corrupt-state bug, not a crash, which is the
harder kind to trace.

**F-WS-5 (medium) — `LoadRecipes` runs in the constructor.**
`UIWorkshopCraft:__init` L1507 calls `self:LoadRecipes()`, which walks the entire
`itms_manager.ini_craft` file, and L1508 calls `SetTip`. Since `UIWorkshop:InitControls`
constructs all four tab dialogs eagerly (L130–148), the *first* `get_workshop_ui()` call
pays the full recipe parse synchronously. Given that this repo's headline Phase 7 work
was eliminating exactly this kind of single-frame stall in the taskboard (see §6), the
workshop's identical pattern is a conspicuous omission from the same pass. Unmeasured
here — flagged as a candidate, not a claim.

**F-WS-6 (low) — mojibake in user-facing strings.** L326 and L2088 contain a literal
`�` (a mis-encoded bullet, presumably `·` or `»` in CP1251). Renders as a replacement
glyph in the info panel.

**F-WS-7 (low) — `AdjustCon` (L2106) is dead.** No caller in this repo or in base
Anomaly; the only references are inside commented-out expressions at L689 and L813.
Delete.

**F-WS-8 (low) — debug switch is compile-time.** `enable_debug = false` (L34) makes
every `print_ws` a no-op, but the ~15 call sites still build their format arguments
(including `obj_part:section()` at L666). Same pattern as `UIInventory:Print`.

---

## 6. `ui_pda_taskboard_tab.script` (758 lines)

### 6.1 Provenance header — verification

Claims: adopted verbatim from *Serious Tasks QoL Pack*; three named ZONE structural
fixes to the stutter family (row-local accept, budget-sliced generation, populate on
open); residual stutter attributed to PDA render machinery.

**All three ZONE fixes located and verified in code:**

| Claimed fix | Code |
|---|---|
| Row-local accept (was: clear all caches + full regen) | `accept_task` L215–228: `table.remove(cat, entry_info.current_index)` then `render_board(pda_tab)` — no `clear_cached_data`, no `reset_taskboard` |
| Budget-sliced generation | `generation_coroutine` L394–471 + the `profile_timer` driver at L106–123; `budget_spent()` = `pt:time() > 6000` (µs → 6 ms); yields *inside* the `CFG_CACHE` loop at L454–458 |
| Populate on open | `get_ui` L23–30 calls `reset_taskboard(SINGLETON)` every time |

The `generation_coroutine` body is a faithful transcription of base
`axr_task_manager.generate_available_tasks` (I compared it against the base module's
control flow: `available_tasks[id]` reset, `dyn_quest_rand` 30% skip, `section_logic`
`task_section` lookup, `starts_with(task_id, sec)` filter,
`has_completed_task_prerequisites`, `sim_communities` gate, random pick). The comment at
L392–393 — *"defined after the `actually_is_sim` local so it captures it as an upvalue;
defined earlier it would silently read a nil global"* — is accurate and is exactly the
kind of note that should be in this codebase.

### 6.2 Function inventory

| Line | Name | Behaviour |
|---|---|---|
| 23 | `get_ui` | Singleton + populate-on-open |
| 32 | `class pda_taskboard_tab` | Tab window; `__init` (33), `InitControls` (39) |
| 59 | `class ui_taskboard_row` | One board row; `__init` (60) wires accept/next/prev per row |
| 92 | `reset_taskboard` | **ZONE**: clear UI, gather NPCs, kick the sliced generator |
| 128 | `render_board` | **ZONE**: render from `prepared_tasks_data` with no generation |
| 179 | `prepare_task` | Runs the task's `on_job_descr` condlist + fetch functor to populate details |
| 198 | `get_long_task_description` | Fetch vs job description, with the mechanic-task exception |
| 209/230/259 | `*_callback_factory` | Row-index-closing button handlers |
| 215 | `accept_task` | **ZONE**: give task, remove from category, re-render |
| 236/265 | `next/previous_task_in_category` | Step within a category; full reset if the giver despawned |
| 294 | `refresh_tasks_factory` | Refresh button with a 2 s debounce |
| 313 | `clear_cached_data` | Clear `z_taskboard_overrides` + both module caches |
| 319 | `clear_taskboard_ui` | `list:Clear()` + drop rows |
| 326 | `get_nearby_npcs` | Radius scan + Sid/Forester by story id |
| 367 | `generate_for_npc` | Single-NPC generation (non-sliced) |
| 381 | `trigger_generate_available_tasks` | **Dead** — kept for API compat per its own comment; no caller anywhere |
| 394 | `generation_coroutine` | **ZONE**: the sliced generator |
| 480 | `get_prepared_task_data` | Bucket available tasks by init-effect category |
| 505 | `get_task_effect` | Category resolution + override |
| 525 | `update_task_entry` | Render one row |
| 583 | `shuffle_string` | Fisher-Yates, for the "faulty task" easter egg |
| 598 | `manage_accept_button` | Accept vs limit-reached vs hidden |
| 612/618 | `has_more/previous_task_in_category` | Arrow visibility |
| 624 | `get_igi_task_details` | Optional IGI-task integration |
| 642 | `get_more_task_details` | Correlates task ids with override-captured detail records |
| 665 | `get_processed_tasks_with_no_info_count` | **Dead** — referenced only inside a comment at L651 |
| 677 | `has_value` | Linear search (duplicate of `UIInventory:ArrayHasValue`) |
| 687 | `get_sorted_keys` | Sorted key list |
| 705 | `normalize_task_effect` | Category aliasing via the `normalizer` table (L698) |
| 709/722 | `load_defaults` / `load_settings` *(local)* | MCM config |
| 731 | `on_key_release` | Taskboard hotkey |
| 753 | `on_game_start` | Registers 3 engine callbacks |

### 6.3 Findings

**F-TB-1 (high, ZONE-introduced) — `render_board` re-entry drops or staleness-renders.**
`render_board` (L128) does `clear_taskboard_ui` immediately, then schedules the actual
row build under `CreateTimeEvent("taskboard_delay_render", "taskboard_delay_render", 0.05, …)`
with `sorted_keys` captured in the closure. Base Anomaly's `CreateTimeEvent`
(`_g.script`) is:

```lua
if not (ev_queue[ev_id][act_id]) then  … end   -- duplicate (id, act_id) silently ignored
```

So a second `render_board` within the 50 ms window is **silently dropped**, and the
already-queued closure fires with the *previous* `sorted_keys` while
`prepared_tasks_data` and `current_board_state` have already been mutated by
`accept_task` (L226 `table.remove`). Result: rows indexed against a stale key list.
Two concrete triggers:

1. `accept_task` → `render_board` twice within 50 ms (double-click accept, or accept on
   two rows in quick succession).
2. `reset_taskboard` (L92) removes only `"zone_taskboard_gen"` (L101); a
   `"taskboard_delay_render"` left pending from a previous board open survives the reset
   and fires into the newly cleared UI.

This is a direct consequence of the ZONE change that made `accept_task` re-enter
`render_board` instead of going through the full `reset_taskboard` path — the old code
was slow but was serialised by the regeneration. The fix is small: `RemoveTimeEvent`
the render id at the top of `render_board`, or key the event id per invocation.

**F-TB-2 (medium, ZONE-introduced) — the sliced generator publishes a torn
`axr_task_manager.available_tasks`.**
L403 clears `available_tasks[id]`, then L432–459 repopulates it across *multiple frames*
(the `coroutine.yield()` at L456 is inside the `CFG_CACHE` loop). Between yields,
`axr_task_manager.available_tasks[id]` is globally visible in a half-built state. Base
`dialogs.script` and `dialog_manager.script` both read `available_tasks` — so an NPC
dialogue opened while the board is generating can see zero or partial jobs for that NPC.
The old one-frame implementation was atomic by construction; slicing traded a 330 ms
freeze for a cross-module visibility window. Mitigation: build into a scratch table and
assign `available_tasks[id]` in one statement at the end of each NPC.

**F-TB-3 (medium) — `load_defaults()` runs at file scope with no guard.**
L720 `config = load_defaults()` executes at script-load time; `load_defaults` L711 does
`local op = pda_taskboard_mcm.op` and then `ipairs(op.gr)`. `pda_taskboard_mcm` exists in
neither this repo nor base Anomaly. On a standalone fork this raises during script load —
before any callback can catch it — and takes the PDA tab with it. Contrast `load_settings`
(L722), which *does* guard `if ui_mcm then`. The guard is on the wrong function.

**F-TB-4 (medium, inherited) — `get_task_effect` returns one value on one branch.**
L508 `if task_category_override then return task_category_override end` returns a single
value where both other exits (L519, L521) return `(effect, has_details)`. Callers at L486
destructure two. On the override branch `has_details` is `nil`, so
`get_more_task_details` (L650) takes the `elseif igi_generic_task` path and, without IGI,
returns `false` — every task using `task_category_override` renders with no title, no
details and no icon. Since `task_category_override` is the documented extension point for
third-party task mods, this quietly breaks the feature it exists for.

**F-TB-5 (medium, inherited) — `get_igi_task_details` nil-indexes `prepared_tasks_data.rest`.**
L628 `prepared_tasks_data.rest[i] and …`. If no task fell into the `"rest"` category,
`prepared_tasks_data.rest` is `nil` and the `[i]` index raises before the `and` can
short-circuit. Only reachable with `igi_generic_task` installed.

**F-TB-6 (medium) — no cancellation on PDA close.**
`reset_taskboard` schedules `"zone_taskboard_gen"` and nothing removes it when the PDA
closes. The generator keeps burning its 6 ms budget every tick against a hidden window,
and eventually calls `render_board(pda_tab)` on a dialog that is no longer shown.
Functionally harmless today but it is per-frame work with no owner — precisely the
category the stabilisation phase is trying to eliminate.

**F-TB-7 (low) — unnamespaced `CreateTimeEvent` ids.**
`"taskboard_delay_render"`, `"next_task_delay"`, `"previous_task_delay"`,
`"reenable_refresh"` (L138, 245, 282, 299) are generic literals in a process-global
queue. The one ZONE added is correctly namespaced (`"zone_taskboard_gen"`). The four
inherited ones should be prefixed during trim.

**F-TB-8 (low) — `print()` used for diagnostics.**
L268 and L273 use bare `print("Warning: …", row_index)` where the whole codebase uses
`printf`/`printe`/`printdbg`. Multi-arg `print` does not format and will not appear in
the same log stream the crash-attribution protocol (§10.4) reads.

**F-TB-9 (low) — module-level XML parse, then re-parse.**
L19–20 parse `pda_taskboard.xml` at file-load scope into an upvalue; `InitControls` L43
parses the same file again into the same object. One of the two is redundant. The
file-scope parse also means a missing XML fails at load time rather than at open time —
see §9.

---

## 7. `death_manager.script` (919 lines)

### 7.1 Provenance header — verification

Claims: base Anomaly corpse-loot manager, adopted to collapse GAMMA's 5-mod loot patch
pile; the **only** ZONE edit is `create_release_item()` delegating to
`zone_economy_loot.spawn_corpse_loot()` with the spawn body kept local as
`zone_do_spawn`; drop tables still read base `death_ini`.

**Verified.** `zone_do_spawn` is `local` (L198) and closes over `cnt_multi_2` (L224) and
`enble_trade_items` (L247) exactly as the header says. `create_release_item` (L259–264):

```lua
if zone_economy_loot and zone_economy_loot.spawn_corpse_loot then
    return zone_economy_loot.spawn_corpse_loot(npc, zone_do_spawn)
end
return zone_do_spawn(npc)
```

**This is the correct pattern** — guarded, with a real base-behaviour fallback. It is
the model the workshop seam (F-WS-1) should follow. The callee
(`zone_economy_loot.script:66–74`) calls `do_spawn(npc)` first and only then does its
accounting, so ZONE bookkeeping can never suppress a loot spawn. Also verified:
`zone_economy_loot.spawn_corpse_loot` exists with the claimed `(npc, do_spawn)`
signature. The claim that drop tables still read base is true — `death_ini =
itms_manager.ini_death` (L62), i.e. `items\settings\death_generic.ltx`, with nothing
from `gamedata/configs/zone/`.

### 7.2 Function inventory

| Line | Name | Behaviour | Caller |
|---|---|---|---|
| 53 | `SetDiffModifications` | Read the `loots` economy difficulty factor | internal only |
| 60 | `init_drop_settings` | Parse the whole of `death_generic.ltx` into 7 module tables | base `bind_stalker.script` |
| 172/175 | `get_items_by_npc` / `set_items_by_npc` | Trade-item bookkeeping accessors | base `dialogs.script` |
| 178 | `clear_items_by_npc` | Release all temp trade items, wipe persisted state | internal (level change) |
| 198 | `zone_do_spawn` *(local)* | **The spawn body** — death-dropped guard, keep-decisions, story-id items, ammo, cosmetics, community + private lists | via `create_release_item` |
| 259 | `create_release_item` | **ZONE seam** | base `xr_motivator`, `xr_corpse_detection` |
| 268 | `create_item_list` | Roll one community/private drop table | internal |
| 318 | `create_item` | Roll and spawn N of a section, with note/upgrade/eatable/PDA suppression | base `dialogs`, `gamemode_azazel`, `warfare_faction_control` |
| 392 | `decide_items_to_keep` | Reset `keep_one`, iterate inventory through `keep_item` | internal |
| 405 | `keep_item` | Per-item keep/release/adjust decision | internal (iterator) |
| 532 | `try_spawn_ammo` | Ammo + GL ammo for each carried weapon; queues ammo aggregation | internal |
| 577 | `set_weapon_drop_condition` | Randomise weapon condition by rank; spawn matching ammo; trim magazine | internal |
| 651 | `get_comb_coeff` | Rank×community coefficient | internal |
| 659/665 | `get_outfit_by_npc_visual` / `get_outfit_by_visual` | Visual → outfit/helmet section | internal |
| 670 | `get_condition_by_rank` | Mean-random condition | internal |
| 678 | `validate_drop` | Progressive / full / off outfit-drop policy | internal |
| 703 | `spawn_with_condition` | Server-object create → patch condition in the packet → register | internal |
| 725 | `spawn_cosmetics` | Patch + outfit + helmet | base `gamemode_azazel`, `warfare_faction_control` |
| 759/766/773 | `save_state` / `load_state` / `on_before_level_changing` *(local)* | Persistence + level-change cleanup | callbacks |
| 778 | `on_game_start` | Registers 3 callbacks | engine |
| 788 | `simulate_death_drops` | Debug: roll every community×rank N times and print | base `axr_main.script` (console cmd) |

Note the pattern: **nine** of these have no caller inside `gamedata/scripts` but are
called by base Anomaly modules. Any "dead code" judgement on this file made without
checking the base tree would be wrong.

### 7.3 Findings

**F-DM-1 (high, inherited) — `set_weapon_drop_condition` nil-indexes on unknown ranks.**
L582: `math.random(weapon_drop_condition[rank][1], weapon_drop_condition[rank][2])`.
`weapon_drop_condition` is populated only from the `[weapon_drop_condition]` section of
`death_generic.ltx` (L128–137), and only `"novice"` gets a hard default (L138–140).
`rank` comes from `ranks.get_obj_rank_name(npc)`, which can return a rank absent from
that section. The zombied branch (L584) is safe because it always uses the defaulted
`"novice"`; the live-NPC branch is not. This fires on the very first corpse of an
unlisted rank. One-line fix: default the lookup.

**F-DM-2 (high, inherited) — `r_float_ex` compared against a number without a nil check.**
L554 and L614: `if (ini_sys:r_float_ex(itm:section(),"grenade_launcher_status") > 0)`.
`r_float_ex` returns `nil` for a missing key; `nil > 0` raises. Every base weapon defines
the key, so this is latent — but it makes the loot path hostile to any weapon added by a
config that omits it, and it is on the corpse-spawn hot path where a raise aborts the
rest of the drop. Both sites need `(… or 0) > 0`.

**F-DM-3 (medium) — bare global `result` leaked in `init_drop_settings`.**
L80: `result, id, value = death_ini:r_line_ex(x,i,"","")` — no `local`. Every *other*
`r_line_ex` loop in the same function declares it (`local result, id, value` at L98,
L111, L123, L130, L145, L157). This one is the odd one out, so it is a transcription
slip rather than intent. Impact is limited by X-Ray's per-script environment (it lands
in `death_manager`'s namespace table, not true `_G`), but it is a mutable module-level
name that shadows nothing and is written 200+ times per level load.

**F-DM-4 (medium) — `death_ini` is nil until `init_drop_settings` runs.**
`death_ini` is a file-local (L41) assigned only in `init_drop_settings` (L62). But
`get_outfit_by_visual` (L665–668) dereferences it, and is reached from
`spawn_cosmetics` → `get_outfit_by_npc_visual`, which base `gamemode_azazel.script` and
`warfare_faction_control.script` call **directly**, bypassing the corpse path. If either
of those runs before `bind_stalker` has called `init_drop_settings`, this raises. The
file has no lazy-init guard. `simulate_death_drops` (L790–792) *does* guard
(`if size_table(item_by_community) == 0 then init_drop_settings() end`) — the same guard
belongs in `get_outfit_by_visual`.

**F-DM-5 (medium) — the ZONE seam bypasses `enble_trade_items` accounting asymmetry.**
`zone_do_spawn` (L247) checks `items_by_npc[npc_id]` to avoid double-spawning when trade
items were already generated. `zone_economy_loot.spawn_corpse_loot` increments
`corpses_looted` unconditionally (`zone_economy_loot.script:69`) — including when
`zone_do_spawn` returned early at L209 because the corpse was already looted
(`death_dropped`). The counter therefore counts *loot-screen opens*, not corpses looted.
Diagnostics-only, and the header does say the counters are diagnostics, but the metric
does not mean what its name says.

**F-DM-6 (low) — unused local.** L179 `local sim = alife()` in `clear_items_by_npc`;
never used.

**F-DM-7 (low) — `spawn_cosmetics` return value discarded.** L244 assigns
`local outfit_id = spawn_cosmetics(...)` in `zone_do_spawn` and never reads it. The
function's own closing comment (L751) says "Confirm that an outfit is created" — the
confirmation was dropped somewhere in the override chain.

**F-DM-8 (low) — commented-out blocks.** L449–459, L461–465, L509–519, L521–523 in
`keep_item`; the function's final statement (L525 `--alife_release(se_item)`) is
commented out, meaning `keep_item` now falls through to *keeping* everything not
explicitly released. That is a real behavioural decision expressed as a commented-out
line with no note. It should be an explicit `return` with a comment, or the dead
alternatives should go.

---

## 8. `modxml_zone_pda_tabs.script` (49 lines)

**Not adopted — ZONE-owned.** The header explains the `modxml_` prefix as a DXML
requirement (DXML core discovers `modxml_*.script` files), placing it outside the
`zone_*` namespace convention deliberately. This is consistent with `ZONE_architecture.md`
§5.3's DXML exception and with `CLAUDE.md`'s "`on_xml_read` registrations are the one
exemption".

| Line | Name | Behaviour |
|---|---|---|
| 16 | `strip_list` *(local)* | Read `[pda] strip_tabs` from `zone\zone_ui.ltx` into a set |
| 27 | `modxml_zone_pda_tabs.strip` | On `ui\pda.xml` / `ui\pda_16.xml`, remove `tab > button` elements whose id is in the set |
| 47 | `on_xml_read` | DXML registration hook |

**Verified end to end.** `gamedata\configs\zone\zone_ui.ltx` has `[pda] strip_tabs =
eptRanking` with a comment listing the eight valid tab ids. The guard chain at L18
(`ini and ini:section_exist and ini:line_exist`) is complete, `r_string` is `or ""`-ed
(L21), and `if not next(strip) then return end` (L32) short-circuits the common case.
The reasoning in the header — that removing the button removes only the affordance
because `pda.set_active_subdialog` is only reached by a click — is sound.

This is the best-written file of the eight: correct namespace declaration (L14), a single
narrow responsibility, complete nil-guards, a documented reversal path, and a header whose
every claim checks out.

**F-XML-1 (low) — hard dependency on `zone_utils`.** L43 calls `zone_utils.log` with no
guard. `zone_utils` is a repo module so it will be present, but note that this file is
loaded by DXML at XML-read time, which is earlier than `zone_manifest`'s ordered module
init. It works because X-Ray lazy-loads on global read, not because the manifest
guarantees it — an implicit ordering assumption worth a comment.

**F-XML-2 (low) — `strip_list()` re-reads the .ltx on every matching XML.** Called once
per `pda.xml` and once per `pda_16.xml`. Negligible, noted only for completeness.

---

## 9. Cross-cutting: probable bugs

Severity: **H** = will crash or corrupt state on a reachable path; **M** = wrong
behaviour or crash on a narrow path; **L** = hygiene.

| # | File:line | Sev | Issue | Origin |
|---|---|---|---|---|
| F-INV-1 | `ui_inventory.script:979`, `:1210`, `:1360` | H | `GetCell_ID` returns nil; `ci.ID` / `ci.childs` dereferenced unguarded | inherited |
| F-TRD-1 | `ui_inventory_trade.script:219–228`, `:266–275` | H | Money transferred unconditionally after an unchecked item-transfer loop; no rollback | inherited |
| F-WS-1 | `ui_workshop.script:2056` | H | `zone_economy_crafting.execute_resolved` called unguarded — no base fallback, unlike the death_manager seam | **ZONE** |
| F-TB-1 | `ui_pda_taskboard_tab.script:138` | H | `render_board` re-entry: duplicate `CreateTimeEvent` id silently dropped → stale `sorted_keys` closure renders against mutated state | **ZONE** |
| F-DM-1 | `death_manager.script:582` | H | `weapon_drop_condition[rank]` nil for any rank absent from `death_generic.ltx` (only `novice` defaulted) | inherited |
| F-DM-2 | `death_manager.script:554`, `:614` | H | `ini_sys:r_float_ex(...) > 0` — nil comparison when `grenade_launcher_status` is absent | inherited |
| F-TB-3 | `ui_pda_taskboard_tab.script:711`, `:720` | M | `load_defaults()` at file scope indexes `pda_taskboard_mcm.op` with no guard → load-time raise if the addon is absent | inherited |
| F-TB-2 | `ui_pda_taskboard_tab.script:403–459` | M | Sliced generator leaves `axr_task_manager.available_tasks[id]` torn across frames; `dialogs`/`dialog_manager` read it | **ZONE** |
| F-TB-4 | `ui_pda_taskboard_tab.script:508` | M | Single-value return on the `task_category_override` branch → `has_details` nil → detail-less rows | inherited |
| F-TB-5 | `ui_pda_taskboard_tab.script:628` | M | `prepared_tasks_data.rest[i]` nil-indexes when no `rest` category exists | inherited |
| F-TB-6 | `ui_pda_taskboard_tab.script:109` | M | Generation time-event never cancelled on PDA close | **ZONE** |
| F-REP-1 | `ui_inventory_repair.script:231`, `:258` | M | `upgr_last_row/col/ii` not cleared by `RMode_InitItem` → wrong upgrade installed, or nil index, after mid-dialog item swap | inherited |
| F-WS-2 | `ui_workshop.script:716` vs `:563`/`:601` | M | `UpdateToolkits` returns nil on early exit; caller compares with `>` | inherited |
| F-WS-3 | `ui_workshop.script:655` | M | `pst` is an undefined global (confirmed via `globals_baseline.txt` read-set) → tip branch unreachable | inherited |
| F-WS-4 | `ui_workshop.script:695`, `:849` | M | `tot_con/cnt` unguarded where `cnt` can be 0 → `nan` persisted via `item_parts.set_parts_con` | inherited |
| F-INV-2 | `ui_inventory.script:575` vs `:586` | M | `to_show` reads `npc_is_not_npc` before it is assigned this frame | inherited |
| F-INV-3 | `ui_inventory.script:2920` | M | `self.tg_hint + …` with `tg_hint` nil from `__init` | inherited |
| F-TRD-2 | `ui_inventory_trade.script:113` | M | `npc:id()` unguarded where siblings check `GetPartner()` | inherited |
| F-DM-4 | `death_manager.script:666` | M | `death_ini` nil if `get_outfit_by_visual` is reached before `init_drop_settings` | inherited |
| F-DM-5 | `zone_economy_loot.script:69` | M | `corpses_looted` incremented even when `zone_do_spawn` early-returns on `death_dropped` | **ZONE** |
| F-INV-6 | `ui_inventory.script:740–752` | M | `CheckItem` logs then returns nil; every caller immediately dereferences | inherited |
| F-REP-2 | `ui_inventory_repair.script:296` | M | `upgr_tree[row][col_g].section` assumes the partner cell exists | inherited |
| F-WS-5 | `ui_workshop.script:1507` | M | Full `craft.ltx` parse in the constructor, on the first-open frame (unmeasured) | inherited |
| F-DM-3 | `death_manager.script:80` | M | Bare global `result` (all six sibling loops declare it `local`) | inherited |
| F-LOOT-2 | `ui_inventory_loot.script:148` | L | Weight probe fires `ActorMenu_on_item_before_move` a second time per item | inherited |
| F-TB-7 | `ui_pda_taskboard_tab.script:138`, `:245`, `:282`, `:299` | L | Unnamespaced `CreateTimeEvent` ids in a process-global queue | inherited |
| F-TB-8 | `ui_pda_taskboard_tab.script:268`, `:273` | L | Bare `print()` instead of `printf`/`printe` | inherited |
| F-DM-8 | `death_manager.script:525` | L | `keep_item`'s terminal `alife_release` commented out — a behaviour decision with no note | inherited |
| F-WS-6 | `ui_workshop.script:326`, `:2088` | L | Mojibake `\ufffd` in user-facing strings | inherited |
| F-INV-5 | `ui_inventory.script:1345` | L | Empty `if` body | inherited |
| F-DM-6 | `death_manager.script:179` | L | Unused `local sim` | inherited |
| F-DM-7 | `death_manager.script:244` | L | `spawn_cosmetics` return discarded despite its "confirm" comment | inherited |

**Origin summary: five of the 32 findings are ZONE-introduced** (F-WS-1, F-TB-1, F-TB-2,
F-TB-6, F-DM-5), and four of those five are in the taskboard/workshop seam work. The rest
came in with the adopted code. That ratio is the right shape for an adopt-and-trim
strategy — the seams are the thin part — but it also means the trim step has ~27
inherited defects still to work through, of which four are crash-class.

---

## 10. Cross-cutting: globals and collision risk

### 10.1 How to read this

X-Ray gives each `.script` its own environment table with `__index` falling back to `_G`.
Assignment to an undeclared name therefore lands in the *script's* namespace table, not
true `_G`. Consequence: **same-named bare globals in different files do not collide.**
`ui_inventory.start` and any other module's `start` are distinct. This is confirmed by
the project's own `tools\globals_baseline.txt`, which is keyed per file.

Three things *do* reach true `_G` and can collide:
1. `class "Name" (Base)` — luabind registers the class name globally.
2. Explicit `_G.name = …`.
3. Writes into *another module's* namespace table (`other_module.field = …`).

### 10.2 True `_G` collisions

| Symbol | Declared at | Also declared at | Assessment |
|---|---|---|---|
| `class "list_element"` | `ui_workshop.script:66` | base `ui_debug_item.script:397`, base `ui_debug_launcher.script:626`, base `ui_workshop.script:53` | **Real, pre-existing collision.** Three base modules declare the same `CUIListBoxItem` subclass name with *different* constructor signatures. Last loaded wins. ZONE inherits this by adopting `ui_workshop`. Low practical impact (the debug UIs construct their own instances immediately after their own declaration), but it is a genuine landmine and renaming ZONE's copy to `ws_list_element` costs nothing |
| `class "UIInventory"` | `ui_inventory.script:174` | base `ui_inventory.script:136` | Same class, same file identity — the adopted file *replaces* base by load priority. Correct by design. Note that `zone_inventory.script` correctly uses a distinct `UIZoneInventory`, so the two can coexist during the parallel-development phase |
| `class "UIWorkshop"`, `UIWorkshopState/Repair/Upgrade/Craft` | `ui_workshop.script:91/247/353/889/1470` | base equivalents | Same — replacement by priority, correct |
| `class "pda_taskboard_tab"`, `class "ui_taskboard_row"` | `ui_pda_taskboard_tab.script:32`, `:59` | none in base | Clean. Names are specific enough |
| `_G.hide_hud_inventory` | `ui_inventory.script:3160` | base defines it | Deliberate override, documented by the `overrides()` function name |
| `_G.GetActorMenu` | `ui_inventory.script:3164` | base defines it | Deliberate override |

### 10.3 Cross-module namespace writes (the real coupling)

These are writes into *another* file's table. Each is a hard dependency on that file
existing and on its shape, and each is invisible to the linter.

| Site | Writes into | Note |
|---|---|---|
| `ui_inventory.script:3161` | `actor_menu_inventory.CUIActorMenu_OnHideActorMenu` | Replaces a base method. Silently no-ops if `actor_menu_inventory` is absent — no, worse: raises |
| `ui_inventory.script:3171` | `ui_companion_inv.start` | Replaces the companion-inventory entry point |
| `ui_workshop.script:1424`, `:1429` | `inventory_upgrades.force_upgrade` | Sets and clears a global flag around the install loop. **Not exception-safe** — if `obj:install_upgrade` raises mid-loop, `force_upgrade` is left `true` for the rest of the session, disabling every upgrade precondition game-wide |
| `ui_pda_taskboard_tab.script:403` | `axr_task_manager.available_tasks[id]` | See F-TB-2 |
| `ui_pda_taskboard_tab.script:413`, `:440`, `:464`, `:466` | `db.storage[id].dyn_quest_rand` | Writes per-NPC persistent state from a coroutine that spans frames |
| `death_manager.script:192` | `alife_storage_manager.get_state().items_by_npc` | Direct save-state mutation |

`inventory_upgrades.force_upgrade` (row 3) is the one I would fix first: a single raise
inside `UIWorkshopUpgrade:Upgrade` permanently corrupts a global gameplay flag, and
nothing in the file or in base resets it.

### 10.4 Module-namespace leaks (not `_G`, but still uncontrolled mutable state)

| Symbol | Site | Note |
|---|---|---|
| `rounded` | `ui_inventory.script:87` | Written and read inside `InvRoundStats`; confirmed in the baseline's read set. Should be `local`. Not re-entrant |
| `quick_item` | `ui_inventory.script:2550` | Write-only; holds the return of `exec_console_cmd`. Should be `local` or dropped |
| `show_full_stats` | `ui_inventory.script:3017`, `:3070`, `:3085` | Write-only; dead (§1.5) |
| `hovered_obj` | `ui_inventory.script:3025` | **Read-only and never written anywhere** — always nil |
| `display_supply_level` | `ui_inventory.script:31` | Intentional module flag; fine, but undocumented |
| `GUI` | `ui_inventory.script:130`, `ui_workshop.script:49` | Intentional singletons, commented "don't touch" |
| `supply_level` | `ui_inventory.script:1494` | Bare global *function* with an extremely generic name, immediately shadowed by a local of the same name at L1516. Confusing; rename |
| `result` | `death_manager.script:80` | F-DM-3 |
| `pst` | `ui_workshop.script:655` | **Read-only and never written** — F-WS-3 |
| `currently_processed_npc_id` | `ui_pda_taskboard_tab.script:178` | Intentional — read by `z_taskboard_overrides` across the module boundary. Documented at the declaration |
| `normalizer`, `config` | `ui_pda_taskboard_tab.script:698`, `:720` | Intentional module state |
| `items_by_npc`, `item_by_story_id` | `death_manager.script:171`, `:39` | Intentional; read by base `dialogs.script` |
| `workshop_toolkits` | `ui_workshop.script:25` | Intentional; read by base `bind_awr.script` |

### 10.5 Linter coverage gap

`tools\script_linter\src\main.rs` gates R1 (bare global functions + namespace
declaration) on `stem.starts_with("zone_")` (L146, L180, L192). **None of these eight
files is `zone_*`**, so:

- R1 does not run on any of them — every bare global function above is invisible.
- R1 does not check global *variables* at all, in any file — it only pattern-matches
  `function name(`. So `rounded`, `quick_item`, `result` would be missed even in a
  `zone_*` file.
- R2's `ADOPTED` exemption (L29) lists four files. `ui_workshop` is on it but contains no
  `RegisterScriptCallback` (§5.1). The three `ui_inventory_*` sub-files are *not* on it,
  which is correct only because they happen not to register anything —
  `ui_inventory_loot.script:113`/`:121` call `SendScriptCallback`, which the linter does
  not match at all.
- R3 also gates on `zone_*`, so none of these files needs manifest registration. Correct
  per the architecture, but it means eight files and ~70% of the Lua are outside all
  three rules.

`script_check.ps1`'s `globals_baseline.txt` is the only mechanical check that sees these
files, and it catches *reads* of new globals, not writes. The write-only leaks
(`quick_item`, `result`, `show_full_stats`) are invisible to both gates. §10.6 of the
architecture doc says the linter exists so "the architecture cannot silently regress" —
for these eight files it currently cannot detect regression at all. Extending R1's
variable check and dropping the `zone_*` gate (with an explicit allowlist for
intentional module globals) would close this without touching the adopted code.

---

## 11. Must ship in a standalone fork

Everything below is referenced by these eight files and is **not** in
`B:\Z.O.N.E\gamedata\` (37 scripts, 4 configs, 4 UI XML). I checked each against base
Anomaly's unpacked tree to separate "base provides it" from "an addon must".

### 11.1 Base Anomaly modules — present, no action needed

Verified present in `…Anomaly\tools\_unpacked\scripts\`:
`actor_effects`, `actor_menu`, `actor_menu_inventory`, `alife_storage_manager`,
`axr_companions`, `axr_task_manager`, `dialogs`, `game_achievements`,
`game_difficulties`, `game_statistics`, `inventory_upgrades`, `item_device`,
`item_parts`, `item_weapon`, **`itms_manager`**, `ranks`, `story_objects`,
`task_manager`, `trade_manager`, `ui_companion_inv`, `ui_item`,
`ui_pda_encyclopedia_tab`, `ui_pda_npc_tab`, `utils_data`, `utils_item`, `utils_obj`,
`utils_stpk`, `utils_ui`, `utils_xml`, `xr_conditions`, `xr_logic`, plus the `_g.script`
helpers (`CreateTimeEvent`, `RemoveTimeEvent`, `starts_with`, `parse_list`, `str_explode`,
`dup_table`, `empty_table`, `size_table`, `clamp`, `odd`, `spairs`, `t2k_table`,
`k2t_table`, `invert_table`, `random_key_table`, `random_choice`, `shuffle_table`,
`is_empty`, `is_not_empty`, `printf`/`printe`/`printdbg`, `SCANNED_SLOTS`,
`CInventory__eat`, `GetItemList`, `IsItem`/`IsWeapon`/`IsOutfit`/`IsHeadgear`/
`IsArtefact`/`IsAmmo`/`IsStalker`/`IsInvbox`, `se_load_var`/`se_save_var`,
`alife_create*`/`alife_release*`, `Register_UI`/`Unregister_UI`, `Overlapped_UI`).

I spot-verified the specific APIs these files call, all present:
`trade_manager.get_trade_cfg` / `get_buy_discount` / `get_sell_discount`,
`dialogs.has_tasks_by_npc` / `_FETCH_TEXT`, `axr_task_manager.get_fetch_task_description` /
`get_task_job_description` / `trigger_fetch_func` / `CFG_CACHE` / `available_tasks`,
`xr_conditions.has_completed_task_prerequisites`, `axr_companions.is_assigned_item`,
`utils_item.get_upgrades_tree`, `item_parts.get_parts_con` / `set_parts_con`,
`item_weapon.ammo_aggregation_full`, `ui_pda_npc_tab.can_own_pda`,
`item_device.device_npc_pda`, `utils_data.mean_random`,
`game_difficulties.get_eco_factor`, `itms_manager.ini_parts` / `ini_craft` / `ini_death` /
`play_item_sound` / `process_item`.

Note `xr_motivator` and `xr_corpse_detection` are base and are the **callers** of
`death_manager.create_release_item` — the fork must not lose them or corpse loot silently
stops.

### 11.2 Addon modules — MISSING from both this repo and base Anomaly

| Module | Used by | Guarded? | Consequence if absent |
|---|---|---|---|
| `pda_taskboard_mcm` | `ui_pda_taskboard_tab.script:711` | **No** | **Load-time raise.** `config = load_defaults()` runs at file scope (L720). The PDA taskboard tab is dead and the error surfaces during script load, not at open |
| `z_taskboard_overrides` | `ui_pda_taskboard_tab.script:314`, `:643`, `:651`, `:658` | No | Refresh raises; every row's detail lookup raises |
| `blacklist_helper` | `ui_pda_taskboard_tab.script:155`, `:492` | No | `render_board` and `get_prepared_task_data` raise |
| `a_taskboard_utils` | `ui_pda_taskboard_tab.script:173`, `:248`, `:285` | No | Row layout raises after every render |
| `igi_generic_task`, `igi_description` | `ui_pda_taskboard_tab.script:625–629`, `:652`, `:659` | **Yes** (`if not igi_generic_task then return end`) | Feature silently off. Correct |
| `ui_mcm` | `ui_pda_taskboard_tab.script:724` | **Yes** (`if ui_mcm then`) | Defaults used. Correct |
| `grok_actor_damage_balancer` | `ui_inventory.script:1857` | **Yes** (ZONE-added) | Eight protection stat fields render blank (§1.2b) |

**The taskboard has four unguarded hard dependencies on addon scripts.** It cannot ship
standalone as written. Either those four modules join the fork, or the taskboard's calls
into them get the same guard treatment the ZONE seams got.

### 11.3 UI XML and textures — MISSING, and these fail at construction

| Asset | Referenced at | In base? | Consequence |
|---|---|---|---|
| `ui_haruka_trade_stats.xml` | `ui_inventory.script:551` (`InitControls`) | **No** — not in `…Anomaly\tools\_unpacked_configs\configs\ui\` | `CScriptXmlInit:ParseFile` on a missing file fails during `UIInventory:InitControls`. **The entire inventory fails to construct** — this is the single highest-impact standalone blocker |
| `pda_taskboard.xml` | `ui_pda_taskboard_tab.script:20` (file scope) **and** `:43` | **No** | Fails at *script load* time, not at open |
| `ui_inventory.xml` — GAMMA-layer nodes | `ui_inventory.script:339–553` | **Partially** — base has the file but not the nodes | Verified absent from base `ui_inventory_16.xml`: `community_overlay` (0 hits), `rank_icon` (0), `br_class_sensor` (0), `stats_bonus2` (0), `stats_bonus_regen` (0), `explosion_sensor` (0), `strike_sensor` (0), `thirst_sensor` (0), `sleep_sensor` (0), `btn_9` (0), `btn_10` (0). Present: `cont_picker` (2), `hint_wnd` (6). So the ADV/GAMMA-UI `ui_inventory.xml` + `ui_inventory_16.xml` **must ship with the fork** — the adopted script cannot run against base's XML |
| Rank icons `ui_rank_0` … `ui_rank_7` | `ui_inventory.script:1471–1490` | Not verified | `InitTexture` on a missing texture degrades to a missing-texture placeholder, not a crash |
| Faction overlays `ui_inGame2_<community>` | `ui_inventory.script:1420–1432` | Not verified | Same |
| `ui_workshop.xml` / `ui_workshop_16.xml` | `ui_workshop.script:109` | **Yes** — base has both | OK |

### 11.4 Config sections — MISSING

| Section | Read at | In base configs? | Consequence |
|---|---|---|---|
| `button_sort_tab_1` … `_10` | `ui_inventory.script:2011` | **No** — grep over the full base config tree returns zero hits | `parse_list` returns nil → falls back to `{["s_all"]=true}` (L2011), so **every sort tab shows every item**. Guarded, non-fatal, but the ten sorting tabs become decorative. Ships with the "New sorting tabs" addon |
| `items\settings\death_generic.ltx` | `death_manager.script:62` via `itms_manager.ini_death` | **Yes** (base) | OK. Note: still base, not `configs/zone/` — the header says re-grounding is a later pass |
| `items\settings\craft.ltx` | `ui_workshop.script:1656` via `itms_manager.ini_craft` | **Yes** (base) | OK |
| `items\settings\parts.ltx` | `ui_workshop.script:525` via `itms_manager.ini_parts` | **Yes** (base) | OK |
| `items\weapons\upgrades_properties.ltx` | `ui_workshop.script:894` | **Yes** (base) | OK |
| `zone\zone_ui.ltx` `[pda] strip_tabs` | `modxml_zone_pda_tabs.script:17–22` | **ZONE-owned, present** | OK |
| `zone\zone_balance.ltx` `[survival_needs]` | via `zone_survival_needs` | **ZONE-owned, present** | OK |
| `st_ui_workshop_*`, `st_upgr_*`, `st_pda_caption_*`, `st_haruka_sulpplies_level` string tables | throughout | Partly base; `st_haruka_*` is addon | Missing translations render as the raw key. `get_task_effect` L517 actually *depends* on this: it detects a missing translation by looking for `_` in the result |

### 11.5 DXML runtime

`modxml_zone_pda_tabs.script` requires `dxml_core` (which monkey-patches
`RegisterScriptCallback` and dispatches `on_xml_read`), and the `xml_obj` API it uses —
`query("tab > button")`, `getElementAttr`, `removeElement`. Not in this repo and not in
base Anomaly. Without DXML the file's `on_xml_read` never fires and PDA tab stripping
silently does nothing (no crash — `RegisterScriptCallback` with an unknown event name is
tolerated). Graceful, but it means the `strip_tabs` config would silently stop working.

### 11.6 Shipping checklist, ordered by blast radius

1. **`ui_inventory.xml` + `ui_inventory_16.xml` (GAMMA/ADV layer)** — without them the
   inventory does not construct.
2. **`ui_haruka_trade_stats.xml`** — same, one `ParseFile` away. If the Haruka feature is
   being cut, delete L550–553, L573, L1494–1521 and the `display_supply_level` global
   instead of shipping the XML.
3. **`pda_taskboard.xml`** — script-load failure.
4. **`pda_taskboard_mcm`, `z_taskboard_overrides`, `blacklist_helper`,
   `a_taskboard_utils`** — four unguarded script dependencies; the taskboard is
   non-functional without all four.
5. **`dxml_core`** — otherwise `strip_tabs` silently no-ops.
6. **`button_sort_tab_*` config sections** — otherwise sorting is decorative.
7. *Optional, guarded, safe to omit:* `grok_actor_damage_balancer` (blank protection
   stats), `igi_generic_task`/`igi_description`, `ui_mcm`.

---

## 12. Assessment

**What is good.** The seam design is right. Three of four seams are guarded with real
fallbacks, the delegate functions all exist with the claimed signatures, and the craft
seam is provably faithful to base — I diffed it against base Anomaly's `Craft()`
statement by statement and the ZONE version is if anything slightly safer. The
`death_manager` seam in particular is a model: `local` spawn body preserving its
closure, guarded delegate, fallback that is the exact base behaviour, and a header that
explains why. `modxml_zone_pda_tabs.script` is clean, complete and correctly documented.
The taskboard's coroutine slicing is a real engineering fix to a measured 330 ms freeze,
and the upvalue-capture comment at L392 shows the author understood the subtle part.

**What concerns me, in order.**

1. **Two assets and four scripts stand between this and a standalone fork**, and three of
   the six fail at *construction or load* time rather than degrading. The
   `ui_haruka_trade_stats.xml` reference in particular is one line in `InitControls`
   guarding nothing and gating the entire inventory. This is the item I would close
   first — it is cheap either way (ship the XML, or delete the ~35 lines of Haruka code).

2. **The workshop seam is the odd one out.** Its header sells shadow-safety; its code has
   no guard. The pattern to copy is 250 lines away in `death_manager.script:260`.

3. **The taskboard's performance fix introduced two concurrency hazards** (F-TB-1 stale
   render, F-TB-2 torn `available_tasks`) that the previous slow-but-atomic
   implementation could not have. Both are fixable in a few lines and both should be,
   because "sliced across frames" is now a pattern this codebase owns and the next use of
   it will copy whatever is here.

4. **The linter cannot see any of this.** R1 and R3 gate on `zone_*`; these eight files
   are ~70% of the Lua and outside all three rules. The architecture doc's own §10.6
   argument — that the linter is what stops silent regression — does not currently hold
   for the majority of the codebase. Extending R1 to check variable assignment and to run
   on adopted files (with an explicit allowlist for intentional module globals like
   `GUI`, `items_by_npc`, `currently_processed_npc_id`) would be a contained change with
   a large coverage payoff.

5. **Four inherited crash-class defects** (F-INV-1, F-DM-1, F-DM-2, F-TRD-1) are exactly
   the nil-deref family §5 names as the thing ZONE exists to eliminate, and three of them
   are one-line fixes. The adopt-and-trim track is the right strategy, but "adopted
   verbatim" has so far meant "adopted with its bugs", and the trim step has not started
   on any of these four files beyond the mode split.

**Headers as a mechanism.** Treated as claims, they held up well — I could locate every
seam from its header, and the descriptions were accurate about *what* was changed. Two
inaccuracies found: the `itms_manager` provenance in `ui_inventory.script:33–35` (it is
base, not GAMMA mod 184), and the callback-exemption sentence in
`ui_workshop.script:11–13` (the file has no callbacks). Both are the copy-paste kind
rather than the misleading kind, but a header that asserts something false about its own
file undermines the convention's value, and the convention is otherwise doing real work
here.
