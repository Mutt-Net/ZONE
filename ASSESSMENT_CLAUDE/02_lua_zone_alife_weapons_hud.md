# ZONE Code Assessment 02 — A-Life, Weapons, HUD/Inventory/MCM Lua

**Reviewer:** independent pass (no prior assessment material consulted)
**Date:** 2026-08-04
**Repo:** `B:\Z.O.N.E`

---

## 1. Scope & Method

### 1.1 Files in scope (12)

| File | Lines |
|---|---|
| `gamedata\scripts\zone_alife.script` | 69 |
| `gamedata\scripts\zone_alife_anomaly_fields.script` | 107 |
| `gamedata\scripts\zone_alife_combat.script` | 32 |
| `gamedata\scripts\zone_alife_population.script` | 152 |
| `gamedata\scripts\zone_alife_relations.script` | 37 |
| `gamedata\scripts\zone_alife_simulation.script` | 52 |
| `gamedata\scripts\zone_weapons.script` | 49 |
| `gamedata\scripts\zone_weapons_degradation.script` | 47 |
| `gamedata\scripts\zone_weapons_registry.script` | 36 |
| `gamedata\scripts\zone_hud.script` | 145 |
| `gamedata\scripts\zone_inventory.script` | 315 |
| `gamedata\scripts\zone_mcm.script` | 78 |

### 1.2 Method

- Read `ZONE_architecture.md` (design contract, §5 rules) and `CLAUDE.md` in full first.
- Read all 12 in-scope files line by line, plus the context files needed for conformance and API checks: `zone_manifest.script`, `zone_events.script`, `zone_config.script`, `zone_utils.script`, `zone_survival.script`.
- Read the backing data files the modules depend on: `gamedata\configs\zone\zone_alife.ltx`, `zone_ui.ltx`, `zone_weapons.ltx`; `gamedata\configs\ui\zone_hud.xml`; `gamedata\configs\text\eng\zone_mcm_strings.xml`.
- Grepped `gamedata\scripts` for every public symbol defined by the in-scope files to establish real call sites and identify dead code.
- **Verified every external global against base Anomaly** at `C:\S.T.A.L.K.E.R Anomaly\tools\_unpacked\scripts\` rather than assuming, and against GAMMA's mod tree where base did not provide it.
- **Compared `zone_alife_population.script` line-by-line against the base routine it replaces** (`sim_board.script:285-360`) — this is the module with the largest blast radius and the comparison is the only way to find behavioural divergence.
- Read `tools\script_linter\src\main.rs` to establish what R1/R2 are mechanically enforced as, and what the `ADOPTED` exemption list currently contains.

Per the brief, `on_game_start` appearing in many files is **not** treated as a defect — each `.script` loads into its own `setfenv` namespace with `__index = _G`.

### 1.3 Global-dependency verification result

Every non-ZONE global referenced by the 12 files was located in base Anomaly, **with one exception**:

| Global | Location | Verdict |
|---|---|---|
| `is_squad_monster`, `round_idp`, `IsSurvivalMode`, `CInventory__eat`, `Register_UI`/`Unregister_UI`, `SYS_GetParam`, `alife_create`/`alife_object`/`alife_release`, `IsWeapon`/`IsArtefact`/`IsItem` | base `_g.script` | base — safe |
| `sim_board`, `surge_manager` (`.started` confirmed at `surge_manager.script:141/214`), `utils_stpk.get_anom_zone_data`, `game_difficulties.setup_eco_factors`/`get_eco_factor`, `relation_registry` | base scripts | base — safe |
| `utils_ui.UICellContainer` (`utils_ui.script:1263`), `utils_ui.UIInfoItem` (`:2546`) | base `utils_ui.script` | base — safe |
| **`ui_mcm`** | **not in base**; GAMMA mod `109- MCM Mod Configuration Menu - RavenAscendant` | **addon-only — see F-11** |

`ui_mcm` is the only GAMMA-mod-only dependency in scope, and it is correctly guarded (`zone_mcm.script:66`). This is a clean result; the modules are not quietly leaning on GAMMA.

---

## 2. Per-file review

### 2.1 `zone_alife.script` — A-Life module root

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `zone_alife.is_active` | 26 | — | Returns the cached `_active` flag |
| `zone_alife.on_update` | 30 | `binder, delta_ms` | Fans `update(dt, actor)` out to all sub-modules |
| `zone_alife.on_save` | 41 | `m_data` | Collects sub-module `save` into one envelope; `rawget` guarded |
| `zone_alife.on_load` | 50 | `m_data` | Distributes the envelope back to sub-modules |
| `zone_alife.init` | 58 | — | Reads `active`, loads 5 sub-modules, subscribes 5 events |

**Findings**

- **Clean design.** The `rawget` on `save`/`load` (lines 42, 53) is a genuine defensive win — without it `m.load` falls through `__index = _G` to the Lua `load` builtin. The comment records the incident that motivated it. Same pattern as `zone_survival.script:52-67`; consistent.
- **`_active` is cached at init and never re-read** (line 59). See **F-01** — this is the root of the MCM ordering defect.
- Sub-module loading is fail-soft: a missing sub-module logs and is skipped (line 67), leaving `_submodules` shorter. But the event subscriptions at lines 72-73 call `zone_alife_simulation.*` and `zone_alife_population.*` **by direct global name**, not through `_submodules`. If either sub-module failed to load, those two closures throw on every dispatch. `zone_events.dispatch` pcalls each handler (`zone_events.script:62`), so this degrades to log spam rather than a crash — acceptable, but the asymmetry between the defensive fan-out and the non-defensive direct calls is worth noting. (**L**)
- `zone_alife.on_update` takes `(binder, delta_ms)` matching the `actor_on_update` signature; correct.

### 2.2 `zone_alife_population.script` — dynamic new-game population

The highest-risk module in scope: it replaces base new-game spawning, and `zone_alife.ltx` has `active = true`, so **it is live**.

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `zone_alife_population.init` | 36 | — | Reads 5 tuning values into `cfg` |
| `zone_alife_population.update` | 46 | `dt, actor` | Deliberate no-op (event-driven module) |
| `exists` *(local)* | 48 | `sec` | `ini_sys:section_exist` guard |
| `weighted_mutant` *(local)* | 52 | — | Weighted pick from `MUTANT_POOL`, existence-filtered |
| `random_valid` *(local)* | 66 | `list` | Rotating scan from a random start; first existing entry |
| `random_zombie` *(local)* | 77 | — | `random_valid(ZOMBIE_POOL)` |
| `random_faction_squad` *(local)* | 81 | — | Composes `<faction>_sim_squad_<tier>` |
| `transform` *(local)* | 89 | `squad_section` | Per-squad substitution; returns original if not `common` |
| `scaled_count` *(local)* | 116 | `squad_section, count` | Scales count by the mutant/stalker factor |
| `do_fill` *(local)* | 124 | `board` | Walks `simulation.ltx`, creates transformed squads |
| `zone_alife_population.on_fill_start_position` | 145 | — | Event entry point; primes eco factors, pcalls `do_fill` |

**The hook mechanism is correct — verified against base.** `sim_board.script:300` does `SendScriptCallback("fill_start_position")` and only *then* checks `if self.start_position_filled == true then return end` (`:302-304`). Setting the flag from the callback genuinely suppresses the base loop with no fork. The claim in the header comment holds up.

**The `pcall`/fallback safety claim does not hold up.** (**F-02, High**) The comment at lines 164-166 states the failure path means "base will populate — never leave the zone unpopulated." But `do_fill` (line 124) creates squads *incrementally* inside the iteration. If it throws partway — a malformed `simulation.ltx` line, a `create_squad` failure on one smart — the squads already created **stay created**, `start_position_filled` remains `false`, and base then runs its own complete loop over every section. The result is not "base populates" but **double population of every smart processed before the error**. The intended invariant needs either a pre-validated pass (build the full spawn list first, execute only if the whole list resolves) or a rollback of the created squads.

**Divergence from base: the population factor is applied to non-common squads.** (**F-03, High-latent**) Base gates the factor on `common` (`sim_board.script:328` — `if common then ... count = count*factor ... end`), so unique/story squads always spawn at their configured count. `scaled_count` (line 116) applies the factor unconditionally. With the shipped defaults (`stalker_pop_factor = 1.0`, `mutant_pop_factor = 1.0`) `round_idp(count * 1.0)` is a no-op, so this is currently latent — but the two values are player-facing tuning knobs. Set either to `0.5` and story squads start randomly not spawning; set `2.0` and they duplicate. The fix is to move the scaling inside the `common` branch as base does.

**The player's in-game A-Life density setting is silently discarded.** (**F-04, Medium**) Base reads `ui_options.get("alife/general/alife_stalker_pop")` and `.../alife_mutant_pop` (`sim_board.script:314-315`) — the sliders in the game's own options menu. ZONE substitutes its `zone_alife.ltx` factors and never consults `ui_options`. A player who sets A-Life density in the options menu will see no effect on new-game population. Whether this is intended ("ZONE owns the number") is a design call, but it is undocumented in both the script header and `zone_alife.ltx`, and it silently breaks a stock UI control.

**The eco-factor priming (lines 155-158) is a good catch and correctly implemented.** It is narrowly scoped (`get_eco_factor("scope_chance") == nil` as the probe), pcall-wrapped, and the comment explains why it is safe to run early. `setup_eco_factors` confirmed at `game_difficulties.script:42`.

**Other**

- `transform` reads `ini_sys:r_bool_ex(squad_section, "common")` before the `exists()` check that `do_fill` applies — but `do_fill` (line 133) does check `exists(squad_section)` before calling, so ordering is safe.
- `random_valid` (line 66) errors on an empty list (`math.random(1, 0)`). Both call sites pass non-empty literals, so not reachable today. (**L**)
- `do_fill` silently skips sections with no matching smart (line 129); base logs them (`sim_board.script:354`). Losing that diagnostic makes a mismatched `simulation.ltx` invisible. (**L**)
- The safety rationale for `MUTANT_POOL` (lines 20-23 — no chimera/burer/controller/pseudogiant) is well reasoned and the pool matches it.
- `MUTANT_POOL`, `ZOMBIE_POOL`, `STALKER_FACTIONS`, `STALKER_TIERS` (lines 24-34) are domain tuning tables hardcoded in Lua. See **F-08** (§5.4 conformance).

### 2.3 `zone_alife_anomaly_fields.script` — dynamic anomaly fields

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `zone_alife_anomaly_fields.init` | 34 | — | Reads 4 tuning values |
| `exists` *(local)* | 41 | `sec` | Section guard |
| `spawn_one` *(local)* | 45 | `smart` | Spawns one random anomaly offset from a smart; sets shape data |
| `clear_fields` *(local)* | 65 | — | Releases every tracked spawn, clears the set |
| `generate_fields` *(local)* | 74 | — | Clear + re-spawn across smarts, capped |
| `zone_alife_anomaly_fields.update` | 90 | `dt, actor` | One-shot seed; regenerate on emission end |
| `zone_alife_anomaly_fields.save` | 109 | `envelope` | Persists spawned ids + `seeded` |
| `zone_alife_anomaly_fields.load` | 116 | `envelope` | Restores them |

**Findings**

- **The one-shot seed can be permanently lost.** (**F-05, Medium**) Line 95 sets `seeded = true` *before* the generation attempt at line 96. `generate_fields` early-returns without spawning anything if `sim_board.get_sim_board()` or `board.smarts` is not yet available (line 77) — and the first `actor_update` tick fires very early in level load. If that race lands the wrong way, the session runs with zero dynamic anomaly fields and no log line to say so (the success log at line 87 simply never appears). `seeded` should be set only on a confirmed successful generation.
- **Stale-id release across save/load.** (**F-06, Medium**) `spawned` is a set of raw alife server ids, persisted in the save (line 113) and restored verbatim (line 119). Alife ids are recycled. On the next emission, `clear_fields` (line 66) does `alife_release(alife_object(id))` on each — if an id has since been reassigned to an unrelated entity (an NPC, a quest item), that entity is deleted. The release needs an identity check, e.g. confirm `se:section_name()` is in `ANOMALY_TYPES` before releasing.
- The `max_total` cap (line 81) counts *attempts*, not successful spawns — `spawn_one` can return early at line 47 or 54 without incrementing anything visible, yet `count` still increments at line 84. Cap semantics are approximate. (**L**)
- `surge_manager` and `.started` verified against base (`surge_manager.script:141/214`); the surging-edge detection at lines 101-106 is correct and cheap.
- Emission-end regeneration destroys and re-creates the whole field each surge. With `max_total = 120` this is a burst of up to 240 alife operations in one frame. Not obviously wrong, but it is an unmeasured frametime spike on a project whose thesis is frametime. Worth measuring. (**L**)
- Two documented TODOs remain (lines 13-16: The Pulse, DAO type→artefact seeding). Tracked, not stray.

### 2.4 `zone_alife_simulation.script` — population census

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `zone_alife_simulation.init` | 16 | — | Reads `census_period` |
| `zone_alife_simulation.on_npc_death` | 20 | `victim, who` | Increments `session_kills` |
| `zone_alife_simulation.census` | 25 | — | Walks `board.squads`, aggregates per faction |
| `zone_alife_simulation.update` | 43 | `dt, actor` | Periodic census log |

**Findings**

- Clean and honest to its stated purpose (shadow observation). Correctly uses `zone_utils.sorted_keys` (line 53) rather than bare `pairs` for the log ordering — consistent with the §5.3 determinism rule even where it is only cosmetic.
- `on_npc_death` ignores both parameters (line 20). Counting *all* deaths (including NPC-on-NPC) is defensible for a census, but the name `session_kills` reads as actor kills. Rename or filter on `who`. (**L**)
- `session_kills` is not persisted in the save envelope — this module defines no `save`/`load`, so the counter resets on reload while the census keeps running. Intentional ("session") but worth confirming against the intent of the data. (**L**)
- `cfg.census_period` is cached at init (line 17) and never re-read; the MCM `census_period` track cannot reach it. See **F-01**.

### 2.5 `zone_alife_combat.script` — combat pressure observation

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `zone_alife_combat.init` | 22 | — | Empty stub |
| `zone_alife_combat.update` | 25 | `dt, actor` | Every 5 s, counts `db.OnlineStalkers` into two fields |

**Findings**

- **The module is entirely unobservable.** (**F-07, Low**) `online_stalkers` and `peak_online` (lines 17-18) are written every 5 s and **read by nothing** — a grep across `gamedata\scripts` returns only the definitions and the self-assignments. Unlike `zone_alife_simulation` and `zone_alife_relations`, which log their data, this module produces no output at all. It measures "the per-frame cost driver §10.4 measured" (line 13) and then discards the measurement. Either log it alongside the census, expose it, or delete the module.
- The 5-second period is hardcoded (line 27) while every other periodic module in scope reads its period from `zone_config`. Inconsistent. (**L**)
- `init()` is an empty stub (lines 22-23) present only to satisfy `zone_alife.init`'s `type(m.init) == "function"` contract. Acceptable, but it and the empty `zone_weapons_registry.init` (line 23) suggest the sub-module contract should treat a missing `init` as legal.
- The decision record in the header (base combat kept, GAMMA combat mods omitted) is well argued and cites its sources.

### 2.6 `zone_alife_relations.script` — relations matrix dump

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `zone_alife_relations.init` | 25 | — | Dumps the live `relation_registry` matrix once, caches it in `.matrix` |

**Findings**

- Genuinely a slot-holder, and says so (lines 3-14). The reasoning — base `game_relations.ltx` becomes the single authoritative table *by omission* of the GAMMA relations mods — is sound and consistent with the same argument made in `zone_alife_combat` and `zone_weapons`.
- `zone_alife_relations.matrix` (line 23) has no reader. Dead as data; live as a diagnostic. (**L**)
- 13 × 13 = 169 `community_relation` calls plus 13 log lines at every boot. Trivial cost, but it is permanent startup log noise for a value that never changes. Consider gating it behind a debug flag. (**L**)
- The `COMMUNITIES` list (lines 18-21) is hardcoded; if it drifts from the engine's actual community set, the dump silently under-reports. (**L**)
- On `relation_registry` being unavailable, `init` logs and returns (lines 26-29) — but the module still counts as loaded in `zone_alife._submodules`. Harmless here (it has no `update`).

### 2.7 `zone_weapons.script` — weapons module root

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `zone_weapons.is_active` | 29 | — | Returns cached `_active` |
| `zone_weapons.init` | 33 | — | Reads `active`, loads 2 sub-modules, subscribes 3 events |
| `zone_weapons.on_fired` | 55 | `wpn` | Forwards to registry + degradation |

**Findings**

- Structurally a mirror of `zone_alife.script` but **without** `on_save`/`on_load` — correct, since both sub-modules hold only session-scoped observation data.
- Same caching issue: `_active` read once at line 34, never re-read. See **F-01**. Note that here it is genuinely inert (the header at lines 16-17 states the sub-modules are observe-only and the flag is "an ownership marker, not behaviour"), so the MCM `weapons_active` toggle is a no-op *by design* — but MCM presents it as a functional switch.
- `zone_weapons.is_active()` (line 29) is **never called** by anything. Dead accessor. (**L**) Contrast `zone_alife.is_active()`, which gates two real code paths.
- Event subscriptions (lines 46-48) call sub-modules by direct global name rather than through `_submodules`; same asymmetry noted in §2.1.

### 2.8 `zone_weapons_registry.script` — ballistics capture

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `is_weapon` *(local)* | 19 | `sec` | True if the section has `bullet_speed` |
| `zone_weapons_registry.init` | 23 | — | Empty stub |
| `zone_weapons_registry.observe` | 26 | `item` | Logs the ballistics row once per section |

**Findings**

- **The negative cache does not work.** (**F-09, Low but a real bug**) Line 31 stores `seen[sec] = false` to remember "not a weapon", but the guard at line 29 is `if not sec or zone_weapons_registry.seen[sec] then return end` — and `false` is falsy in Lua, so the guard never fires for cached negatives. Every pickup of every non-weapon item re-runs `is_weapon`, i.e. a system-ini read, forever. The comment on line 31 ("cache the negative too") documents an intent the code does not implement. Fix: test `~= nil`.
- `zone_weapons_registry.count` (line 12) is incremented and never read. (**L**)
- `is_weapon` classifies by presence of `bullet_speed`, which will also match ammo sections and some grenades. For a capture tool that over-captures rather than under-captures, this is the right side to err on — worth a comment.
- Uses `r_string_ex` for all fields including numeric ones (line 37) so the log shows the raw config text. Correct choice for an authoring tool.

### 2.9 `zone_weapons_degradation.script` — wear/jam measurement

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `zone_weapons_degradation.init` | 17 | — | Reads `report_every_shots` |
| `stat_for` *(local)* | 21 | `sec` | Lazily creates the per-section stat record |
| `zone_weapons_degradation.on_fired` | 30 | `wpn` | Counts shots, tracks condition, periodic report |
| `zone_weapons_degradation.on_jam` | 48 | `wpn` | Counts and logs a jam with its condition |

**Findings**

- **Repair corrupts the wear measurement.** (**F-10, Low**) `cond_first` is captured once (line 36) and never reset. Repairing the weapon raises `condition()` above `cond_first`, so `wear = (cond_first - cond_last)/shots` (line 40) goes negative and the accumulated average is meaningless from then on. For a tool whose entire purpose is producing the empirical wear number, this silently poisons the output over any realistic play session. Detect `cond > cond_last` and restart the measurement window.
- **Unguarded modulo.** (line 39) `s.shots % cfg.report_every` — `report_every_shots` comes from config with a default of 25, but a `0` in `zone_weapons.ltx` yields a division-by-zero error inside a per-shot handler. Cheap to guard.
- `s.shots > 0` on line 39 is redundant — `s.shots` was just incremented at line 35 and can never be 0. (**L**)
- Both handlers correctly `if not wpn then return end`.

### 2.10 `zone_hud.script` — condition indicator

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `UIZoneHud:__init` | 32 | — | Parses `zone_hud.xml`, binds the status text window |
| `ensure_window` *(local)* | 39 | — | Lazily creates + registers the HUD window; pcall-guarded |
| `condition_report` *(local)* | 60 | — | Builds the condition lines + worst urgency |
| `severity_rgb` *(local)* | 117 | `worst` | Red under 0.34, amber otherwise |
| `zone_hud.on_update` | 122 | `binder, delta_ms` | Throttled tick: report, fade, colour |
| `zone_hud.init` | 147 | — | Reads 12 tuning values, subscribes `actor_update` |

**Findings**

- **The MCM `hud_enabled` option reaches nothing, and its description is wrong.** (**F-12, Medium**) `zone_ui.ltx` defines `[hud] enabled = true`; `zone_mcm.script:27` exposes it; `zone_mcm_strings.xml:20-21` describes it as *"Developer overlay; off by default. Live toggle."* But `zone_hud.init` (lines 148-159) never reads an `enabled` key, and the module header explicitly states "No enable gate (inherently unobtrusive)" (line 11). So the option is dead, and every claim in its description — off by default, live toggle, "status line" rather than the condition indicator — is false. This is the kind of drift that makes a config surface untrustworthy. Either wire the gate or remove the option and the `.ltx` key.
- `ensure_window` is well built: pcall-wrapped, nils both handles on failure, logs once per failed attempt. But it **retries on every tick** after a failure (line 40 only short-circuits on success), so a persistent failure produces one log line per throttle period forever. Add a give-up flag. (**L**)
- **No teardown.** `hud:AddDialogToRender(wnd)` (line 47) is never paired with `RemoveDialogToRender`, and `zone_hud` never unsubscribes. Whether this leaks across level transitions depends on whether Anomaly rebuilds the Lua VM per level; **unconfirmed** — I did not verify the engine's script-reinit behaviour, and the file-local `wnd` would be nil'd by a VM rebuild, leaving the old window owned solely by the HUD. Flagged as **F-13** because the asymmetry is real regardless of which way the engine behaves; it needs a live level-change test.
- **First-tick fade is skipped.** (line 126) `last_tg` starts at 0, so the first `dt` is `time_global()/1000` — tens of seconds at minimum. `alpha` therefore jumps straight to the target instead of fading in. Cosmetic; initialise `last_tg` on first use. (**L**)
- **Unguarded division.** (line 76) `hp / med.limb_max(limb)` — every other cross-module read in this function is nil-guarded (lines 69, 83, 91, 98, 105), but `limb_max` returning 0 gives `inf`, which then fails `frac < 0.995` and silently drops that limb from the report. Fails quiet rather than loud. (**L**)
- **The window may be too short for the content.** `zone_hud.xml:8` sets `height="140"` with `letterica16`. `condition_report` can emit up to 10 lines (6 limbs + bleeding + radiation + hunger + thirst/sleep) ≈ 160 px. The worst-case case — exactly when the player most needs to read it — clips. (**L**)
- Comment/config disagreement: the script header says "TOP-LEFT" (line 6), `zone_hud.xml:3` says "TOP-LEFT", but `zone_ui.ltx` `[hud]` says "bottom-left". The XML coordinates (`x=22 y=22`) settle it as top-left; the `.ltx` comment is stale. (**L**)
- The severity model (a single `worst` driving one colour for all lines) is a reasonable simplification and is documented as such.

### 2.11 `zone_inventory.script` — owned inventory window

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `fmt` *(local)* | 37 | `...` | `string.format` alias |
| `status_text` *(local)* | 41 | — | Builds the survival status block |
| `equipped_items` *(local)* | 65 | — | Items in slots 1-13 |
| `belt_items` *(local)* | 74 | — | Items on the belt |
| `belt_rooms` *(local)* | 85 | — | Artefact capacity from the worn outfit |
| `bag_items` *(local)* | 92 | — | Inventory minus slots and belt |
| `UIZoneInventory:__init` | 114 | — | Builds the window, 3 cell containers, info box |
| `container_by_id` *(local)* | 151 | `self, cc_id` | Maps a container id to its object |
| `cell_object` *(local)* | 157 | `container, idx` | Resolves a cell index to a game object |
| `is_consumable` *(local)* | 164 | `sec` | True if the section has any eat/booster field |
| `UIZoneInventory:On_CC_Mouse1_DB` | 176 | `cc_id, idx` | Double-click: eat consumable / unload weapon |
| `UIZoneInventory:On_CC_Mouse2` | 194 | `cc_id, idx` | Right-click: drop |
| `cursor_over` *(local)* | 202 | `cc` | Cursor-over test for a container |
| `UIZoneInventory:On_CC_DragDrop` | 212 | `cc_id, idx_from` | Equip / belt-mount / unequip router |
| `UIZoneInventory:Refresh` | 249 | — | Rebuilds status + all three cell grids |
| `UIZoneInventory:MarkDirty` | 261 | — | Defers a rebuild to the next `Update` |
| `UIZoneInventory:Update` | 265 | — | Collapses dirty rebuilds; drives cells; periodic status |
| `UIZoneInventory:OnKeyboard` | 284 | `dik, keyboard_action` | Forwards to cells; ESC/dev-key close |
| `zone_inventory.is_open` | 302 | — | GUI exists and shown |
| `zone_inventory.open` | 306 | — | Creates/reuses GUI, shows, registers |
| `zone_inventory.close` | 317 | — | Hides, unregisters |
| `zone_inventory.on_key_release` | 323 | `dik` | Dev-key toggle |
| `zone_inventory.init` | 333 | — | Reads config, subscribes 4 events |

This is the most substantial and, on the whole, the best-engineered file in scope.

**Strengths worth preserving**

- The dirty-flag pattern (lines 258-270) is correctly motivated: one equip raises several inventory events, and `Reinit` is the expensive call. The comment explains *why*, which is the useful kind.
- The `cc_id`-string branching in `On_CC_DragDrop` with the explicit note that comparing two luabind class instances is a fatal (lines 209-211) is exactly the sort of hard-won constraint that belongs in a comment.
- Routing every mutation through the same engine paths the base UI uses (`eat`/`drop_item`/`move_to_slot`/`move_to_ruck`), including the `CInventory__eat` veto (line 181), is the right call for keeping two parallel UIs consistent.
- The `UICellContainer` construction (lines 143-145) is correct: passing `path = nil` and `manual = nil` makes the container pull its generic sub-element template from the shared `XMLP` profile while binding `prof` through `owner.xml` — verified against `utils_ui.script:1265-1354`.

**Findings**

- **The dev key likely cannot close the window.** (**F-14, Medium — needs live confirmation**) `OnKeyboard` closes on `WINDOW_KEY_PRESSED` (lines 292-296), i.e. key *down*. The subsequent key *up* fires the engine `on_key_release` callback, which reaches `zone_inventory.on_key_release` (line 323); by then `is_open()` is false, so it calls `open()` again. Pressing the dev key while open would close and immediately reopen. ESC is unaffected (line 325 filters on `dik ~= cfg.dev_key`). Marked unconfirmed because I did not verify whether a shown `CUIScriptWnd` suppresses the engine-level release callback — but the logic as written has no guard against it. A one-frame debounce or handling the toggle solely in `on_key_release` resolves it.
- **`status_text` is unguarded where `zone_hud` is guarded.** (**F-15, Low**) Lines 45-53 dereference `zone_survival_needs.thirst`, `zone_survival_radiation.exposure`, `zone_survival_environment.wetness` and `zone_survival_medical.limbs` directly. `zone_hud.condition_report` guards every one of these (lines 69, 91, 105). `zone_survival.init` tolerates a sub-module failing to load (`zone_survival.script:77-79`), so the failure is reachable — and it lands inside `UIZoneInventory:Update`, i.e. the per-frame UI loop, not a pcall'd event handler.
- **`cell_object` duplicates a base method.** (lines 157-160) It is a verbatim copy of `UICellContainer:GetObj` (`utils_ui.script:1481-1484`), and line 214 uses `GetObj` for the same job. Two spellings of one operation in one file; drop the local. (**L**)
- **`Register_UI` is called without the instance.** (line 313) `_g.script:139` is `Register_UI(name, path, instance)`; ZONE passes only name and path, so `_GUIs["UIZoneInventory"].instance` is nil — and the `path` it advertises (`"zone_inventory"`) has no `GUI` field either, since `GUI` is a file-local (line 19). Anything resolving the window through the registry gets nothing. (**L**)
- **Registration ordering.** `open()` calls `ShowDialog(true)` *then* `Register_UI` (lines 312-313); `close()` calls `HideDialog()` then `Unregister_UI` (lines 319-320). `Register_UI` clears `KEYS_UNLOCK`, so there is a window of one call where the dialog is shown but global keybinds are still live. Minor, but registering first is free. (**L**)
- **No teardown / no `GUI = nil`.** `close()` leaves `GUI` populated (deliberate, for reuse) and there is no level-change or actor-destroyed handling. Same **F-13** concern as `zone_hud`: unconfirmed whether Anomaly's per-level script reinit makes this benign.
- `SLOT_NAMES` (lines 21-35) — 13 hardcoded slot names used at exactly one site, a log line (line 227). Fine, but it is the sort of table that belongs in `zone_ui.ltx` if slots ever become configurable. (**L**)
- Magic numbers: background ARGB (line 121), `UIInfoItem(self, 500)` delay (line 146), window rect `1024x768` (line 115). (**L**)
- `belt_rooms()` returns 0 when no outfit is worn, so the belt-capacity check at line 232 correctly refuses all mounts. Good.

### 2.12 `zone_mcm.script` — MCM aggregator

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `ltx_default` *(local)* | 32 | `e` | Reads the current `.ltx` value as the MCM default |
| `zone_mcm.on_mcm_load` | 44 | — | Returns the option tree (MCM discovery entry point) |
| `zone_mcm.apply` | 65 | — | Pulls all values from MCM into overrides; dispatches `config_changed` |
| `zone_mcm.init` | 77 | — | Subscribes `option_change`, seeds once at boot |

**Findings**

- **The boot seed happens after its consumers have already read their config — so five of seven options never take effect at all.** (**F-01, High**) This is the most consequential defect in scope, and it is precisely the opposite of what the design comments claim.

  `zone_manifest.script:30-32` places `zone_mcm` last "so its boot config seed reaches every `config_changed` subscriber already initialised above." But the domain modules do not subscribe to `config_changed` — a grep across `gamedata\scripts` finds exactly one subscriber, `zone_inventory.script:348`. Instead they **cache their values at init**: `zone_alife.script:59`, `zone_weapons.script:34`, `zone_survival.script:70`, `zone_alife_simulation.script:17`, and all twelve `zone_hud` values (lines 148-159). All of those inits run *before* `zone_mcm.apply()` writes the overrides.

  `zone_mcm_strings.xml` tells the player these options "Take effect on next load" (lines 9, 12, 15, 18, 27). They do not — on the next load the same ordering repeats, and the module reads the `.ltx` before the override exists. `zone_config._overrides` is in-memory only and is never written back to the `.ltx`, so there is no path by which an MCM change to `survival_active`, `economy_active`, `alife_active`, `weapons_active` or `census_period` ever reaches its consumer. Five of the seven exposed options are permanently inert; `hud_enabled` is inert for a different reason (**F-12**); only `inv_enabled` works, and only because `zone_inventory` subscribes to `config_changed`.

  Two viable fixes: (a) seed the overrides *before* the domain modules init — i.e. split `zone_mcm` into an early seed step and a late subscribe step, or have `zone_manifest.boot()` seed overrides before the module loop; or (b) make every module that caches config re-read on `config_changed`, as `zone_inventory` already does. (b) is the more robust of the two and matches what `zone_config.script:20-24` already documents as the intended contract.

- **`zone_mcm.init` forces MCM's full option gather during `on_game_start`.** (**F-16, Low, partly unconfirmed**) `apply()` (line 69) calls `ui_mcm.get`, which lazily calls `init_opt_base()` when no options have been gathered yet (`ui_mcm.script:710-712`), which runs `gather_options()` over every `*mcm.script` in the install — including a re-entrant call back into `zone_mcm.on_mcm_load`. It appears to work (the `gathering` assert at `ui_mcm.script:708` is checked before the lazy init, and all scripts are loaded before `on_game_start` runs), but ZONE is forcing an addon's global initialisation from its own boot path as a side effect. If it ever does assert, `zone_manifest`'s pcall (`zone_manifest.script:61`) catches it, `zone_mcm` is reported as failed — yet the `option_change` subscription at line 79 has *already* been registered, so the module would be half-live while logged as dead. Worth a defensive pcall around the seed specifically.
- **`ui_mcm` is a GAMMA addon, not base Anomaly** (verified: no `ui_mcm.script` under `C:\S.T.A.L.K.E.R Anomaly\tools\_unpacked\scripts`; present at `mods\109- MCM Mod Configuration Menu - RavenAscendant`). (**F-11**) The guard at line 66 means a standalone build degrades cleanly to "`.ltx` defaults, no overrides" — which, given **F-01**, is the behaviour it already has. `on_mcm_load` is only ever called by MCM's discovery, so it cannot fire without MCM. **This dependency is correctly handled**; noting it only because `ZONE_architecture.md §4.1` lists MCM as "keep", which makes it a hard fork dependency to plan for rather than a bug.
- The declarative `SPEC` table (lines 22-30) driving both the tree and the change handler is a good pattern — one place to add an option. Note it uses positional indices (`e[6]`..`e[9]`) which are read back in two places (lines 36, 56-57); a keyed table would be more legible at negligible cost. (**L**)
- The naming trick that keeps R1 intact (file named `*_mcm.script` so MCM's `*mcm.script` glob finds `_G["zone_mcm"].on_mcm_load`) is neat and correctly documented (lines 6-9). Verified against `ui_mcm.script:353-364`.

---

## 3. Cross-cutting

### 3.1 Severity-ranked findings

| # | Sev | File:Line | Finding |
|---|---|---|---|
| F-01 | **H** | `zone_mcm.script:77-83`, `zone_manifest.script:30-32`, `zone_alife.script:59`, `zone_weapons.script:34`, `zone_survival.script:70`, `zone_alife_simulation.script:17`, `zone_hud.script:148-159` | The MCM boot seed runs *after* every consumer has cached its config. 5 of 7 exposed options never take effect — not at runtime and not "on next load" as the option descriptions claim. Only `inv_enabled` works, because `zone_inventory` is the sole `config_changed` subscriber. |
| F-02 | **H** | `zone_alife_population.script:124-168` | `do_fill` creates squads incrementally; on a mid-pass error the created squads persist *and* base runs its full loop → **double population**, not the documented "base populates" fallback. Live today (`zone_alife.ltx` `active = true`), on the new-game path. |
| F-03 | **H** (latent) | `zone_alife_population.script:116-122` vs base `sim_board.script:326-348` | The population factor is applied to **all** squads; base applies it only to `common` squads. Unique/story squads become scalable. No-op at the shipped `1.0` defaults, breaks at any other value. |
| F-04 | **M** | `zone_alife_population.script:117-118` vs base `sim_board.script:314-315` | The player's in-game A-Life density options (`alife/general/alife_stalker_pop`, `alife_mutant_pop`) are silently ignored and replaced by `zone_alife.ltx` factors. Undocumented; a stock UI control stops working. |
| F-05 | **M** | `zone_alife_anomaly_fields.script:94-98` | `seeded = true` is set *before* generation; `generate_fields` early-returns if the sim board isn't ready yet (line 77). A single early tick permanently disables anomaly fields for the session, silently. |
| F-06 | **M** | `zone_alife_anomaly_fields.script:65-71, 109-121` | Raw alife ids are persisted and later passed to `alife_release`. Ids are recycled — a stale id can delete an unrelated entity after a save/load cycle. Needs a section-identity check before release. |
| F-12 | **M** | `zone_hud.script:11, 147-159`; `zone_ui.ltx [hud] enabled`; `zone_mcm.script:27`; `zone_mcm_strings.xml:20-21` | `hud_enabled` is exposed in MCM and defined in `.ltx` but read by nothing. Its user-facing description ("Developer overlay; off by default. Live toggle.") is wrong on all three counts. |
| F-13 | **M** *(unconfirmed)* | `zone_hud.script:39-56`; `zone_inventory.script:306-321` | Neither UI module has teardown: `AddDialogToRender` is never paired with `RemoveDialogToRender`, no unsubscribe, no level-change handling, `GUI` never released. Impact depends on Anomaly's per-level script reinit, which I did not verify — needs a live level-transition test. |
| F-14 | **M** *(unconfirmed)* | `zone_inventory.script:284-300, 323-331` | Dev-key close/reopen race: `OnKeyboard` closes on key-down, then the engine `on_key_release` toggles it back open. ESC is unaffected. Needs live confirmation of whether a shown `CUIScriptWnd` suppresses the release callback. |
| F-08 | **M** | `zone_alife_population.script:24-34`; `zone_alife_anomaly_fields.script:24-28`; `zone_alife_relations.script:18-21` | Domain tuning tables (mutant/zombie/faction pools, anomaly section pool, community list) are hardcoded in Lua rather than living in `zone_alife.ltx`. Direct §5.4 deviation — these are exactly "A-Life population/spawn parameters". |
| F-17 | **M** | `zone_manifest.script:27` | `zone_hud` declares deps `{ zone_survival }` only, but `zone_hud.init` calls `zone_config.get_float` 12× and `zone_events.subscribe`. Transitively satisfied, so it works — but the declared graph is wrong, which defeats the point of an explicit manifest. `zone_inventory:28` declares its deps correctly; follow that. |
| F-07 | **L** | `zone_alife_combat.script:17-18, 25-37` | `online_stalkers` / `peak_online` are written every 5 s and read by nothing; the module logs nothing. The measurement it exists to take is unobservable. Log it or delete the module. |
| F-09 | **L** | `zone_weapons_registry.script:29, 31` | The negative cache is stored as `false` but tested for truthiness, so it never short-circuits. Every non-weapon pickup re-runs the ini probe forever. Test `~= nil`. |
| F-10 | **L** | `zone_weapons_degradation.script:36, 40` | `cond_first` is never reset on repair, so measured wear/shot goes negative and the tool's output is corrupted over any real session. Also `% cfg.report_every` (line 39) is unguarded against a configured 0. |
| F-15 | **L** | `zone_inventory.script:44-55` | `status_text` dereferences four survival sub-modules with no nil guard, unlike `zone_hud`'s equivalent. The failure lands in the per-frame UI `Update`, outside any pcall. |
| F-18 | **L** | `zone_hud.script:21, 76, 118-119, 126`; `zone_hud.xml:8` | Magic numbers (`FADE_PER_SEC`, `0.995`, `0.34`, severity RGBs); unguarded `hp / limb_max`; first-tick fade skipped (`last_tg = 0`); 140 px window will clip a 10-line worst-case report. |
| F-19 | **L** | `zone_inventory.script:157-160, 313, 312-313` | `cell_object` duplicates base `UICellContainer:GetObj`; `Register_UI` omits the `instance` argument so the registry entry is unusable; registration happens after `ShowDialog`. |
| F-20 | **L** | `zone_alife.script:72-73`; `zone_weapons.script:46-48` | Sub-modules are loaded defensively into `_submodules` but then invoked by direct global name in the event closures. Degrades to pcall'd log spam rather than the intended skip. |
| F-21 | **L** | `zone_alife_combat.script:27`; `zone_alife_relations.script:23`; `zone_weapons.script:29`; `zone_weapons_registry.script:12`; `zone_alife_simulation.script:20` | Assorted dead/inconsistent surface: hardcoded 5 s period where every peer reads config; `.matrix` with no reader; `zone_weapons.is_active()` never called; `.count` never read; `on_npc_death` counts all deaths under the name `session_kills`. |
| F-16 | **L** *(partly unconfirmed)* | `zone_mcm.script:79-82` | The boot seed forces MCM's global option gather from ZONE's `on_game_start`, re-entering `zone_mcm.on_mcm_load`. Appears safe, but if it ever asserts, `option_change` is already subscribed (line 79) while the module is logged as init-failed — half-live. |
| F-11 | *info* | `zone_mcm.script:66, 69` | `ui_mcm` is GAMMA mod 109, not base Anomaly. **Correctly guarded**; standalone degrades to `.ltx` defaults. Recorded as a planned fork dependency (`ZONE_architecture.md §4.1` keeps MCM), not a defect. |

### 3.2 Architecture conformance

| Rule | Verdict | Notes |
|---|---|---|
| **R1** — one `zone_*` namespace per file, no bare globals | **Pass, with one structural note** | No bare global functions in any of the 12 files. The two luabind UI classes (`class "UIZoneHud"`, `zone_hud.script:30`; `class "UIZoneInventory"`, `zone_inventory.script:112`) create non-`zone_*` global tables and define methods on them (`function UIZoneInventory:Refresh`). This is unavoidable for engine UI classes and the linter's R1 check targets `function name(` / `function foo.bar(` forms (`main.rs:175-191`), so it does not trip — but it is an undocumented deviation that should be written into §5.1 rather than left implicit. |
| **R2** — only `zone_events.script` calls `RegisterScriptCallback` | **Pass** | Zero occurrences across the 12 files. All engine coupling flows through `zone_events.subscribe`. The `on_mcm_load` discovery hook (`zone_mcm.script:44`) is an MCM-side pull, not a registration — R2 is not implicated. |
| **R3** — modules registered in `zone_manifest` with explicit deps; sub-files loaded by the module | **Pass, one wrong edge** | All five public modules in scope (`zone_alife`, `zone_weapons`, `zone_hud`, `zone_inventory`, `zone_mcm`) are registered; all seven sub-files are correctly *not* registered and are loaded by their parent. The one defect is `zone_hud`'s under-declared dep set (**F-17**). Additionally, the *ordering* the manifest encodes for `zone_mcm` is actively wrong for its purpose (**F-01**) — the graph is well-formed but expresses the opposite of the required constraint. |
| **§5.4** — tuning in the 4 `configs/zone/*.ltx`, read only via `zone_config` | **Partial** | All *scalar* tuning is read through `zone_config` — no module calls `ini_file()` for its own tuning. Direct `ini_sys` / `ini_file` use (`zone_alife_population.script:125`, `zone_alife_anomaly_fields.script:42`, `zone_weapons_registry.script:20`) reads *base game* config, not ZONE tuning, and is compliant. The real deviation is **F-08**: five domain tuning *tables* live in Lua instead of `zone_alife.ltx`. |
| **§5.3** — deterministic ordering, never bare `pairs()` in order-sensitive paths | **Pass** | `zone_alife_simulation.script:53` correctly uses `zone_utils.sorted_keys`; `zone_inventory.script:51` likewise. The bare `pairs()` uses (`zone_alife_anomaly_fields.script:66, 79`; `zone_alife_combat.script:31`; `zone_alife_simulation.script:30`) are all in genuinely order-insensitive aggregation, which the rule permits. |

### 3.3 Overall assessment

The code quality here is well above the GAMMA baseline this project is reacting against, and in several places it is genuinely good: the `rawget` save/load guard, the dirty-flag UI rebuild, the luabind-instance-comparison note, the disciplined use of `zone_config` for every scalar, and the habit of recording *why* a decision was made with a dated attribution. The "keep base, achieve the collapse by omission" argument that recurs across `zone_alife_relations`, `zone_alife_combat` and `zone_weapons` is intellectually honest and correctly recognises that deleting the competing addons *is* the consolidation.

The weakness is a consistent one: **comments and config descriptions assert behaviour the code does not implement.** F-01 (the MCM seed order), F-02 (the population fallback), F-09 (the negative cache), F-12 (the HUD enable gate) are all cases where a comment states an invariant confidently and the code does something else. On a project whose entire thesis is that structure and accountability beat accumulation, documentation drift of this kind is the specific failure mode to guard against — it is how a clean architecture rots back toward the thing it replaced. This argues for extending `script_linter` beyond R1/R2 (see recommendation 5).

The second theme is **shadow/active asymmetry**. Several modules were written to be inert observers and have since had `active = true` flipped (`zone_alife.ltx`, `zone_weapons.ltx`) without the defensive posture being re-examined for the active path. F-02 and F-05 are both cases where "defensive throughout" was true of the observation code and is not true of the code that now mutates world state.

### 3.4 Top follow-up recommendations

1. **Fix the MCM seed ordering (F-01) — highest value, smallest change.** Make every module that caches a config value subscribe to `config_changed` and re-read, following the `zone_inventory.script:348-351` pattern. That fixes all five inert options at once, makes them genuinely live rather than restart-gated, and lets the option descriptions in `zone_mcm_strings.xml` be corrected to the truth. Then either wire `hud_enabled` (F-12) or delete it from `SPEC`, the `.ltx` and the strings file.

2. **Make the population fill atomic (F-02) before any further new-game testing.** Resolve the full spawn list — every `(smart, section, count)` triple, existence-checked — and only then execute the `create_squad` loop; or track created squad ids and release them on failure. Until then, the documented fallback is a double-spawn, and this is the module the architecture doc itself flags as the highest-risk flip.

3. **Reconcile `scaled_count` with base (F-03, F-04).** Move the factor inside the `common` branch to match `sim_board.script:328`, and decide explicitly whether ZONE's factors replace or multiply the player's `ui_options` A-Life density — then document that decision in `zone_alife.ltx` where the player will see it.

4. **Harden the anomaly-field lifecycle (F-05, F-06).** Set `seeded` only after a confirmed successful generation, and validate section identity before `alife_release` on any id restored from a save. Both are a few lines and both prevent silent, hard-to-attribute world corruption.

5. **Extend `script_linter` with two mechanical checks that would have caught four of these findings.** (a) *Config-surface coherence:* every key in `configs/zone/*.ltx` and every `SPEC` entry in `zone_mcm.script` must have at least one `zone_config.get_*` reader — catches F-12 directly. (b) *Dependency completeness:* the modules a file references must be a subset of its declared `zone_manifest` deps — catches F-17. `ZONE_architecture.md §10.6` already argues the linter is what keeps the architecture from rotting; these are the next two rules it should carry.

6. **Resolve the two unconfirmed items with a single live session:** one level transition with the HUD active and the inventory previously opened (F-13), and one dev-key press while the inventory is open (F-14). Both are five-minute tests and both are currently blocking a confident verdict.

7. **Decide `zone_alife_combat`'s fate (F-07).** Either fold its counters into the census log line in `zone_alife_simulation.update` — where they would actually inform the frametime work §10.4 describes — or delete the module and its manifest sub-entry. A module that measures and discards is worse than no module, because it reads as coverage.

---

*All line references verified against the files as read on 2026-08-04. Items marked unconfirmed require live in-game verification and are flagged as such rather than asserted.*
