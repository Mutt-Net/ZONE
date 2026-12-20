# Z.O.N.E Codebase Assessment — 02 · Zone Domain Lua (`zone_alife` · `zone_weapons` · `zone_hud` · `zone_inventory` · `zone_mcm`)

Assessment date: 2026-08-04. Scope: the 12 files in `gamedata/scripts` covering the A-Life
domain (6), weapons domain (3), and the owned UI layer (hud / inventory / MCM aggregator).
Method: read every function, trace call sites and event wiring, verify against base Anomaly
APIs and the engine source. Line numbers as of the assessment.

---

## 1. `zone_alife.script` (80 lines) — A-Life parent

Manifest module; owns 5 sub-files; subscribes 5 engine-facing events.

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `is_active` | 26 | — | `_active` |
| `on_update` | 30 | — | fan-out `dt, actor` |
| `on_save` / `on_load` | 41/50 | `m_data` | rawget `save`/`load`, envelope `m_data.zone_alife` |
| `init` | 58 | — | `[alife] active`, sub-module init, subscriptions |

Wiring via `zone_events`: `actor_update`(70), `npc_death`(70), `fill_start_position`(70),
`save_state`/`load_state`(70). Conformant (R2 ✅).

**Findings**
- Sub-modules loaded via `_G[name]` + `type(m.init) == "function"` guard with a loud log on
  miss — good §5.2 hybrid handling.

---

## 2. `zone_alife_simulation.script` (61 lines) — faction census telemetry

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `init` | 16 | — | caches `census_period` (300 s) |
| `on_npc_death` | 20 | `victim, who` | counter |
| `census` | 25 | — | walk `sim_board`, return `{by_faction, squads, npcs}`; guards `board.squads` and `squad:npc_count` |
| `update` | 43 | — | accum-based periodic census; `zone_utils.sorted_keys` stable output |

**Findings**
- **M — `census_period` cached at init, never re-read on `config_changed`.** The MCM
  `census_period` track option writes an override no live consumer reads until next boot.
  Either subscribe `config_changed` or drop the MCM option.

---

## 3. `zone_alife_population.script` (169 lines) — ZCP `smr_pop` port (F3.3)

**The highest-risk module.** Hooks engine `fill_start_position` (broadcast at
`sim_board.script:300` *before* the base guard), runs its own dynamic fill, sets
`board.start_position_filled = true` to suppress base population.

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `init` | 36 | — | reads `[population]` config |
| `update` | 46 | — | documented no-op |
| `exists` | 48 | — | pool-section existence helper |
| `weighted_mutant` | 52 | — | weighted pick |
| `random_valid` | 66 | — | random valid spawn point |
| `random_zombie` | 77 | — | zombie squad pick |
| `random_faction_squad` | 81 | — | faction squad pick |
| `transform` | 89 | — | per-squad variety/zombie/faction randomization, `common`-gated |
| `scaled_count` | 116 | — | apply pop factors to count |
| `do_fill` | 124 | — | the fill body; reads `misc\simulation.ltx` / `simulation_survival_mode.ltx` |
| `on_fill_start_position` | 145 | — | pcall'd `do_fill`; on success sets `start_position_filled` |

**Correctness (verified)**
- `pcall(do_fill)` success → flag true; failure → flag false so base populates. Fallback
  is exactly right.
- All pool sections verified against base `squad_descr_default_{mutants,stalkers}.ltx`.
- `is_squad_monster`, `round_idp`, `IsSurvivalMode` all safe `_g` globals.

**Findings**
- **M — `scaled_count` applies pop factors to *all* squads; base only scales `common`
  squads.** Harmless at 1.0 defaults, but a future tuning change diverges from base for
  scripted/non-common spawn sections.
- **M — `on_fill_start_position:155–158` hardcodes difficulty index 1 (Novice)** in
  `game_difficulties.setup_eco_factors(1)`. The comment says the real on-load setup
  overwrites later, so it works, but it is fragile; if loadout-injector ordering changes it
  becomes wrong-difficulty data.
- **L — `scaled_count:120` `c == 0.5 → math.random(0,1)`** is a retained ZCP quirk; dead at
  integer counts / 1.0 factors today.

---

## 4. `zone_alife_anomaly_fields.script` (121 lines) — F3.5a dynamic anomaly fields

Spawns anomalies near smart terrains; regenerates (clear + respawn) on every emission end.

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `init` | 34 | — | reads `[anomaly_fields]` (spawn_chance_per_smart=25, max_total=120, radius=3, max_offset=30) |
| `exists` | 41 | — | guard |
| `spawn_one` | 45 | — | `alife_create` + `utils_stpk` anom-zone data + shape mutation |
| `clear_fields` | 65 | — | release spawned objects |
| `generate_fields` | 74 | — | per-smart spawn |
| `update` | 90 | — | surge-end detection via `surge_manager` |
| `save` / `load` | 109/116 | — | persist `spawned` ids |

**Findings**
- **M — save/load window:** `clear_fields` releases objects *before* regeneration; a save
  between clear and respawn persists an empty set → after load, no anomalies until the next
  emission end. Transient, not corrupting.
- **M — fork coupling:** `surge_manager` is a GAMMA mod (`11- Preblowout Murder`), not
  ZONE-owned; on the standalone fork the regeneration path is inert unless that mod ships.
  Add to fork-assembly checklist or provide a ZONE surrogate.
- **L — `spawn_one:48–52`** uses `smart:position()` + random offset with no geometry check —
  anomalies can spawn inside buildings (same as DAO/ZCP). Bounded by `max_total=120`.

---

## 5. `zone_alife_combat.script` (37 lines) — observation stub

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `init` | 22 | — | **empty stub** |
| `update` | 26 | — | track `db.OnlineStalkers` count + peak every 5 s |

**Findings**
- `online_stalkers`/`peak_online` are write-only (pure telemetry, nothing reads them).
  Documented as such; flag for the "clean up telemetry before fork assembly" list.

---

## 6. `zone_alife_relations.script` (41 lines) — relations seed

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `init` | 16 | — | dump `relation_registry.community_relation(a,b)` for 13 communities |
| (module state) | 23 | — | `zone_alife_relations.matrix` |

**Findings**
- `matrix` is **write-only** (nothing reads it). F3.1 decision was "relations = base, KEEP";
  this module is purely a verification dump. Fine as telemetry; drop at assembly if unneeded.

---

## 7. `zone_weapons.script` (58 lines) — weapons parent (F4)

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `is_active` | 29 | — | `[weapons] active` |
| `init` | 33 | — | subscribes `weapon_fired`(80), `weapon_jammed`, `item_take` |
| `on_fired` | 55 | — | forwards to registry/degradation |

Wiring senders verified: `actor_on_weapon_fired` (bind_stalker_ext:1891),
`actor_on_weapon_jammed` (bind_stalker_ext:406).

**Findings**
- **`is_active()` is never called** — dead. F4 is observe-only by design ("weapons = base
  authoritative"), so the flag's absence is consistent, but the dead function should be
  removed or wired.

---

## 8. `zone_weapons_registry.script` (43 lines) — ballistics capture

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `is_weapon` | 19 | — | `r_float_ex(bullet_speed) ~= nil` heuristic |
| `init` | 23 | — | **empty stub** |
| `observe` | 26 | — | dedupe via `seen`, negative caching, 8-field row logged once per section |

Correct; matches SURVEY_14 intent. No issues.

---

## 9. `zone_weapons_degradation.script` (55 lines) — wear measurement

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `init` | 17 | — | reads `report_every_shots` (25) |
| `stat_for` | 21 | — | per-section stat table |
| `on_fired` | 30 | — | first/last condition, log every `report_every` shots with measured wear/shot |
| `on_jam` | 48 | — | jam condition log |

**Findings**
- **L — `s.shots % cfg.report_every` with `report_every` as a float:** LuaJIT `%` on floats
  yields NaN for 0 (report silently never fires). Default 25 is fine; not a live bug.

---

## 10. `zone_hud.script` (162 lines) — owned condition indicator

Phase 7 owned HUD; top-left condition readout, auto-fading, no enable gate. Priority 200 on
`actor_update` (runs after survival's 50).

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `UIZoneHud.__init` | 32 | — | parses `zone_hud.xml` (verified) |
| `ensure_window` | 39 | — | lazy `AddDialogToRender`, pcall-wrapped |
| `condition_report` | 60 | — | gathers limbs/bleed/rad/hunger/thirst/sleep; severity via urgency |
| `severity_rgb` | 117 | — | colour by severity (red < 0.34 / amber) |
| `on_update` | 122 | — | `time_global`-based throttle, fade in/out (510/s) |
| `init` | 147 | — | reads `update_period` + 12 thresholds |

**Findings**
- **H — window lifecycle across level transitions.** `AddDialogToRender` is called once; no
  level-change handler, no `RemoveDialogToRender`/re-create. If the engine re-inits the
  script HUD on level load, `wnd` may reference a stale dialog → indicator silently dies.
  Static analysis cannot prove this — **needs a runtime level-change test.**
- **M — MCM `hud_enabled` option is inert.** `init` reads `update_period` + 12 thresholds
  but never reads `enabled`. The MCM toggle writes an override nothing consumes. Wire it or
  drop the option.
- **M — manifest deps under-declared** (`{ "zone_survival" }` only, but `init` calls
  `zone_config`/`zone_events` directly — works only transitively). R3 wants explicit deps.
- **L — presentation magic numbers not configurable:** urgency literals
  (`0.1/0.15/0.45/0.2/0.55/0.6/0.65`), `FADE_PER_SEC=510`, `severity_rgb` 0.34 split. Move
  to `zone_ui.ltx` for §5.4 consistency.

---

## 11. `zone_inventory.script` (354 lines) — owned inventory window

Phase 7 priority UI; dev-key window with status panel + equipment + bag + belt via
`UICellContainer`. `Register_UI` id `zone_inventory` matches `zone_inventory.xml`.

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `fmt` | 37 | — | printf wrapper |
| `status_text` | 41 | — | survival needs/limbs/weight/money readout |
| `equipped_items` | 65 | — | worn items by slot |
| `belt_items` | 74 | — | belt artefacts |
| `belt_rooms` | 85 | — | outfit artefact capacity (slot 7) |
| `bag_items` | 92 | — | inventory minus worn/belt |
| `UIZoneInventory.__init` | 114 | — | parses xml, builds containers |
| `container_by_id` | 151 | — | cc-id → container |
| `cell_object` | 157 | — | `ci.ID` → `level.object_by_id` |
| `is_consumable` | 164 | — | `eat_*`/`booster` gate |
| `On_CC_Mouse1_DB` | 176 | — | double-click use |
| `On_CC_Mouse2` | 194 | — | right-click drop |
| `cursor_over` | 202 | — | cursor test |
| `On_CC_DragDrop` | 212 | — | drag router (avoids container `==`) |
| `Refresh` | 249 | — | rebuild cells |
| `MarkDirty` / `Update` | 261/265 | — | debounced one-rebuild-per-frame |
| `OnKeyboard` | 284 | — | key routing |
| `is_open` / `open` / `close` | 302/306/317 | — | lifecycle |
| `on_key_release` | 323 | — | dev-key toggle (DIK_NUMPAD7) |
| `init` | 333 | — | `[inventory]` config, MCM re-read |

**Correctness (verified against base APIs)**
- `UICellContainer` ctor matches `utils_ui.script:1265`; `IsCursorOverWindow` exists.
- `IsWeapon`, `force_unload_magazine`, `CInventory__eat` gate, `SYS_GetParam(2, sec, "slot")`
  + `slot+1` shift, `move_to_slot/move_to_ruck/move_to_belt`, `Register_UI`/`Unregister_UI`
  pairing — all match base.
- Drag router correctly avoids comparing Anomaly class instances (the no-`==` luabind fatal).
- Belt capacity via `cast_CustomOutfit():get_artefact_count()` matches base `Cond_Equip`.

**Findings**
- **M — `status_text:42–55` accesses `zone_survival_needs.thirst` etc. *before* the
  `db.actor` guard at :57.** Safe in practice (only callable while window open), but a
  menu/death edge could nil-index. Cheap fix: guard first.
- **L — `GUI` persists for the session; never destroyed on level change** (same class of
  risk as zone_hud).
- **L — `SLOT_NAMES` 1..13 and hardcoded slot 7 (outfit)** — matches base; just magic.
- **L — `On_CC_Mouse2` drop has no `CanDropItem` guard** (base has one); acceptable at dev stage.

---

## 12. `zone_mcm.script` (84 lines) — MCM aggregator

Single "zone" MCM tree replacing GAMMA's 259 scattered `*_mcm.script` registrants.
Discovery via `ui_mcm.script:361/370` over `_G[name].on_mcm_load` — verified match.

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `ltx_default` | 32 | — | reads the `.ltx` via `zone_config` (avoids `ui_mcm.get` during gathering) |
| `on_mcm_load` | 44 | — | 7-option tree: 4 active toggles, hud_enabled, inv_enabled, census_period track 30..900/30 |
| `apply` | 65 | — | pull `ui_mcm.get("zone/...")` → `zone_config.set_override` → dispatch `config_changed` |
| `init` | 77 | — | subscribes `option_change` prio 10, boot-seeds |

**Findings**
- **H — boot-time seeding is a no-op in practice.** `ui_mcm` is nil at game start (MCM
  builds its menu and loads persisted values later), so `apply()` early-returns and the
  "seed overrides once at boot" intent fails. Persisted MCM values reach overrides only when
  the player opens MCM. Impact low (ltx defaults authoritative), but the comment's contract
  is unmet.
- **M — `apply()` dispatches `config_changed` on *every* `option_change` event** (including
  non-ZONE MCM/ui_options changes) — cheap handlers today, but a broadcast on unrelated edits.
- **M — inert `hud_enabled` row** (see zone_hud).
- **M — fork coupling:** requires the MCM mod (`109- MCM`) to exist; `if not ui_mcm then
  return end` keeps it graceful, but MCM must be in the fork-assembly dependency list.

---

## Cross-cutting

| # | Sev | Finding | Evidence |
|---|-----|---------|----------|
| 1 | RESOLVED | Double `on_game_start` is per-file namespaced; both run via `axr_main` discovery | axr_main:285–322, script_storage.cpp |
| 2 | H | zone_hud stale window across level changes (needs runtime test) | zone_hud.script:39–56 |
| 3 | H | zone_mcm boot seed inert (`ui_mcm` nil at game start) | zone_mcm.script:65–82 |
| 4 | M | `hud_enabled` MCM option inert | zone_mcm:27 vs zone_hud:147–159 |
| 5 | M | `census_period` cached at init, never re-read | zone_alife_simulation:17 vs zone_mcm:29 |
| 6 | M | `setup_eco_factors(1)` hardcodes difficulty 1 | zone_alife_population:155–158 |
| 7 | M | `scaled_count` applies factors to non-common squads | zone_alife_population:116–122 |
| 8 | M | Fork coupling: `surge_manager`, `ui_mcm` are GAMMA mods, not ZONE-owned | anomaly_fields:101, zone_mcm:66 |
| 9 | M | zone_hud manifest deps under-declared | zone_manifest:27 vs zone_hud:148/160 |
| 10 | M | anomaly_fields save/load clear→regen window | anomaly_fields:65–76 vs 109–120 |
| 11 | L | Empty stubs: `zone_alife_combat.init`, `zone_weapons_registry.init` | combat:22, registry:23 |
| 12 | L | Write-only telemetry: `relations.matrix`, `combat.online_stalkers/peak`, `weapons.is_active` | relations:23, combat:17–18, weapons:29 |
| 13 | L | Magic presentation numbers in zone_hud | zone_hud:21, 74–109, 117–120 |

### Conformance
- R1: 12/12 files open with `zone_x = zone_x or {}`; only bare functions are `on_game_start`
  (whitelisted) and the library-class constructors `UIZoneHud`/`UIZoneInventory` (per-file
  tables). ✅
- R2: only `zone_events.script:77` registers among these 12; adopted legacy files exempt. ✅
- R3: all 12 ids in `ZONE_MODULES`; sub-files excluded; zone_hud deps under-declared (M9). ⚠️

### Highest-value follow-ups
1. Runtime test: level transition while the condition indicator is visible (zone_hud #2).
2. Wire `config_changed` re-read in zone_alife_simulation, or drop the `census_period` MCM
   option (#5).
3. Decide `hud_enabled`: gate `zone_hud.on_update` on it or delete the option (#4).
4. Add `surge_manager` + MCM to the fork-assembly dependency list (#8).
5. Move zone_hud presentation constants into `zone_ui.ltx` (#13).
