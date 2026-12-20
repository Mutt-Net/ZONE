# Z.O.N.E Codebase Assessment — 01 · Zone Core Lua (`zone_manifest` / `zone_events` / `zone_utils` / `zone_config` / `zone_survival` / `zone_economy`)

Assessment date: 2026-08-04. Scope: the 16 files in `gamedata/scripts` that form the
boot triad, the tuning layer, and the survival + economy domains. Method: read every
function, trace call sites and event wiring, verify against base Anomaly senders and
the engine's per-file namespace model (`script_storage.cpp` `file_header_old`,
`setfenv(1, this)` + `__index = _G`). Line numbers quoted are as of the assessment.

Gates: `script_linter.exe` 36 scripts / 0 violations; `script_check.ps1` 36 scripts /
0 new globals; `profile_check.py` 0 error-level findings. All three clean at review time.

---

## 0. Engine context that makes the architecture work (verified)

- Every `.script` loads into a **per-file namespace table**, not `_G`. `function on_game_start()`
  in a file binds to `_G["<filename>"].on_game_start`, so the "double on_game_start"
  (`zone_events.script:74` + `zone_manifest.script:79`) is **not** a collision — base
  `axr_main.script:285–322` enumerates every script and calls each file's `on_game_start`.
- `RegisterScriptCallback` is Lua-side (base `axr_main.script`, `intercepts` table), not a C++
  export. It keys registered callbacks by function identity.
- Base event senders verified: `actor_on_update(binder, delta)`,
  `actor_on_item_use(item, sec)`, `actor_on_trade(item, sell_bye, money)`,
  `save_state/load_state(m_data)` (from `alife_storage_manager`), `npc_on_death_callback`.
  Note: the architecture doc's `npc_on_before_death` does not exist — the real name is
  `npc_on_death_callback` (already corrected in the code).

---

## 1. `zone_manifest.script` (81 lines) — boot orchestrator

Manifest module. `ZONE_MODULES` dependency graph (lines 14–36); DFS boot with
cycle-marker; pcall around every `mod.init()`.

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `init_module` (local) | 40 | `entry` | DFS over deps with `_initialised[id] = false` visit marker; pcall'd `mod.init()`; returns bool |
| `zone_manifest.boot` | 70 | — | iterates `ZONE_MODULES`, counts up/total, logs with `tostring` (Anomaly `printf` has no `%d`) |
| `on_game_start` | 79 | — | calls `zone_manifest.boot()` |

**Findings**
- Commented-out future modules (`zone_anomalies`, `zone_skills`, co-op) at lines 34–35 are
  intentional roadmap, not dead code.
- **`_initialised` caches `true` for the whole process.** If `on_game_start` re-dispatches
  (menu → new game), `boot()` returns immediately and **no module re-initialises**: MCM
  config changes and `active` flags go stale between playthroughs. Inconsistent with
  `zone_events`, which *re-registers* on every dispatch (see below) — the least-safe
  combination of the two behaviours.
- Header claims "loaded first §5.2" — not guaranteed by the engine (scripts load lazily),
  but functionally irrelevant since boot runs at `on_game_start`.

---

## 2. `zone_events.script` (81 lines) — the single engine registrar

Manifest module. `_handlers` table + `ENGINE_EVENTS` bridge table (lines 20–37).

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `zone_events.subscribe` | 40 | `event, id, fn, priority=100` | append + deterministic re-sort by (priority, id) |
| `zone_events.unsubscribe` | 50 | `event, id` | reverse scan remove |
| `zone_events.dispatch` | 58 | `event, ...` | pcall each handler in priority order; errors → `zone_utils.log_error` |
| `zone_events.init` | 69 | — | logs bridged-event count |
| `on_game_start` | 74 | — | the **only** `RegisterScriptCallback` site in ZONE (line 77); bridges 16 engine events |

Bridged events: `actor_on_update`, `actor_on_item_take`, `actor_on_item_drop`,
`actor_on_item_use`, `actor_on_before_hit`, `actor_on_hit_callback`, `actor_on_sleep`,
`actor_on_trade`, `actor_on_weapon_fired`, `actor_on_weapon_jammed`,
`npc_on_death_callback`, `fill_start_position`, `save_state`, `load_state`,
`on_key_release`, `on_option_change`; plus ZONE-internal `config_changed` (dispatched
by `zone_mcm`).

**Findings**
- **`actor_before_hit` cannot cancel hits.** The comment (lines 25, 77–79) promises
  order-sensitive hit veto, but `dispatch` discards handler return values — a subscriber
  returning `false` cannot veto through this plumbing. If veto capability is needed at
  ownership flip, `dispatch` must aggregate the result and the bridge closure must return it.
- **Double-registration on repeated game start.** Each `on_game_start` creates a *fresh*
  bridge closure; `RegisterScriptCallback` keys by function identity, so a second dispatch
  appends a second dispatcher → every event fires twice. No idempotency guard. Combined
  with the manifest's one-shot init cache (§1), events re-register while modules skip
  re-init.
- `unsubscribe` during a `dispatch` (via `ipairs`) can skip a handler — no current handler
  does this; low risk.
- Conformance: R2 honoured — no other `zone_*` file calls `RegisterScriptCallback`.

---

## 3. `zone_utils.script` (49 lines) — dependency-free utilities

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `zone_utils.log` | 10 | `fmt, ...` | `printf("ZONE: "..fmt, ...)` |
| `zone_utils.log_error` | 14 | `module_id, fmt, ...` | prefixed error print |
| `zone_utils.shallow_copy` | 20 | `t` | pairs copy |
| `zone_utils.sorted_keys` | 28 | `t` | deterministic sorted key array |
| `zone_utils.clamp` | 37 | `v, lo, hi` | clamp |
| `zone_utils.round` | 43 | `v` | `math.floor(v+0.5)` |
| `zone_utils.init` | 47 | — | logs ready |

**Findings**
- **`zone_utils.round` has zero call sites** — dead code.
- Clean otherwise; the defensive `tostring`-based logging matches the documented
  `printf %d` limitation.

---

## 4. `zone_config.script` (88 lines) — authoritative tuning accessor

Maps the four domains (`balance`, `weapons`, `alife`, `ui`) to the four authoritative
`.ltx` files (§5.4). `_ini` cache + `_overrides` runtime layer (MCM).

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `override_key` (local) | 27 | `domain, section, key` | composite key |
| `zone_config.set_override` | 31 | `domain, section, key, value` | store runtime override |
| `zone_config.clear_overrides` | 35 | — | wipe `_overrides` |
| `ini_for` (local) | 39 | `domain` | cached `ini_file(path)` |
| `zone_config.get_float` / `get_string` / `get_bool` | 56/66/76 | `domain, section, key, default` | override → ini → default |
| `zone_config.init` | 86 | — | logs ready |

**Findings**
- **`clear_overrides` never called** — dead code (MCM resets don't clear).
- Overrides are untyped; a string override read via `get_float` flows through unvalidated.
  Callers are only `zone_mcm`, so impact is low.
- All 44 keys the 16 files read exist in the ltx tree (verified — see ASSESSMENT/04).

---

## 5. `zone_survival.script` (95 lines) — survival facade

Manifest module; loads 5 sub-files; one `actor_update` fan-out; one save/load envelope.

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `zone_survival.is_active` | 28 | — | `_active` |
| `zone_survival.actor_conditions` | 34 | — | `db.actor` guard → `cast_Actor():conditions()` or nil |
| `zone_survival.on_update` | 40 | `binder, delta_ms` | fan-out `dt, actor` to each submodule's `update` |
| `zone_survival.on_save` | 52 | `m_data` | rawget `save` → envelope → `m_data.zone_survival` |
| `zone_survival.on_load` | 61 | `m_data` | rawget `load` |
| `zone_survival.init` | 69 | — | reads `[survival] active`, inits submodules, subscribes 6 events |

Wiring via `zone_events`: `actor_update`, `save_state`, `load_state`, `item_use`,
`actor_sleep`, `actor_hit`.

**Findings**
- `on_update` checks `m.update` *without* rawget while save/load use it — harmless today
  (`_G.update` is nil), but inconsistent. The rawget use is **genuinely necessary**: the
  namespace tables carry `__index = _G`, so a bare `m.load` would resolve to Lua's builtin
  `load` and abort the loop (the documented `snd_open`-class bug).
- Item-use/sleep lambdas hard-name `zone_survival_needs`/`_medical` (lines 86–89) instead of
  going through `_submodules` — a second source of truth for the fan-out list.
- `is_active()` not consulted in `on_update` — sub-modules self-gate (shadow observation by design).

---

## 6. `zone_survival_environment.script` (37 lines) — temperature/wetness skeleton

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `init` | 14 | — | reads `wet_rate` (0.02), `dry_rate` (0.01) |
| `update` | 19 | `dt, actor` | rain-driven wetness, clamp 0..1 |
| `save` | 30 | `envelope` | persists wetness |
| `load` | 34 | `envelope` | restores wetness |

**Findings**
- Skeleton by design — temperature/exposure not implemented; only rain wetness.
- `(level.rain_factor and level.rain_factor()) or 0` — safe guard; nil on some levels drifts dry.
- `load` restores wetness un-clamped from save (`t.wetness or 0`); a hand-edited save could
  set it outside 0..1. Trivial.

---

## 7. `zone_survival_hud.script` (40 lines) — shadow digest logger

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `init` | 12 | — | reads `shadow_log_period` (60) |
| `update` | 16 | `dt, actor` | every period logs satiety/rad/bleed/thirst/sleep/wetness + worst limb |

**Findings**
- `pairs()` iteration in `worst_limb` is nondeterministic but only affects log-line order.
- **Logs every 60 s in active mode too** — permanent console spam once ZONE owns survival.
  The `shadow_log_period` key should drop to 0 at ownership flip.
- `accum` never reset on level change/load — first digest after a long load delayed. Cosmetic.

---

## 8. `zone_survival_medical.script` (195 lines) — limb pools / bleeding

BHS-style 6-limb model. `BONE_TO_LIMB` (15–22), `LIMB_MAX` (24), `HEAL_BY_ITEM` (31–45).

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `reset_limbs` (local) | 49 | — | refill 6 limb pools to max |
| `zone_survival_medical.init` | 55 | — | reads 9 keys from `[survival_medical]`; reset |
| `zone_survival_medical.limb_max` | 68 | `limb` | `LIMB_MAX[limb] or 100` |
| `zone_survival_medical.get_bleeding` | 72 | — | `conditions():BleedingSpeed()` |
| `attribute_bone` (local) | 79 | `bone_index` | 65535→random head/torso; 0→random leg; else table lookup |
| `zone_survival_medical.on_hit` | 89 | `amount, bone_index` | attribute limb, scale, clamp, log |
| `is_broken` (local) | 108 | `pool, limb` | `hp <= broken_threshold` |
| `apply_arm_sway` (local) | 112 | `actor` | cam-effector on broken arm; self-disables on failure |
| `zone_survival_medical.apply` | 124 | `dt, actor` | passive regen; leg speed-cap stamina drain; arm sway |
| `zone_survival_medical.on_item_use` | 161 | `item, sec` | active-only limb restore via `HEAL_BY_ITEM` |
| `zone_survival_medical.update` | 179 | `dt, actor` | `apply` only in active mode |
| `zone_survival_medical.save` | 185 | `envelope` | shallow-copy limbs |
| `zone_survival_medical.load` | 189 | `envelope` | reset then overlay |

**Findings**
- **Suspected bug (lines 141–147): leg-penalty unit mismatch.** `speed2 = v.x²+v.y²+v.z²`
  (squared magnitude) is compared directly against ltx caps `leg_run_speed_cap = 30` and
  `leg_walk_speed_cap = 10`. At normal Anomaly walk speeds (~1.5–2 m/s → speed² ≈ 2–4),
  the both-legs "can't walk" cap of 10 (~3.16 m/s) is **never exceeded** — the `both → 0.0`
  branch is effectively dead at ordinary speed. Either the caps are authored for linear
  speed (wrong square) or tuned for an unusual scale. Verify at ownership flip.
- `HEAL_BY_ITEM` keys `medkit_scientic`/`stimpack_scientic` (35/38) match Anomaly's actual
  misspelled section names — correct, but worth a comment that it is not a typo.
- `apply_arm_sway` pcall guard is good; `broken_arm_sway_ok` latches false forever on any
  failure (intentional per comment).
- `damage_scale = 100` with engine hit amounts ~0..1 → an arm is one-shot broken by a
  full-power torso hit; matches GAMMA-style pools, but verify hit amounts arrive 0..1 for
  all damage types.

---

## 9. `zone_survival_needs.script` (119 lines) — hunger/thirst/sleep (0..10000)

GAMMA-exact scale. State: `thirst`/`sleep` (18–19), per-game-second accumulators (21–22).

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `zone_survival_needs.init` | 25 | — | reads 12 keys from `[survival_needs]` |
| `clamp_need` (local) | 41 | `v` | clamp 0..10000 |
| `zone_survival_needs.get_satiety` | 45 | — | `conditions():GetSatiety()` |
| `zone_survival_needs.on_item_use` | 50 | `item, sec` | `eat_thirstiness`/`eat_sleepiness` scaling |
| `zone_survival_needs.on_sleep` | 69 | `hours` | sleep −= recover·h; thirst += sleep·h |
| `zone_survival_needs.update` | 75 | `dt, actor` | game-time accrual with remainder accumulator |
| `zone_survival_needs.apply` | 99 | `actor` | deprivation drain (100 ms cadence) |
| `zone_survival_needs.save` | 111 | `envelope` | persists thirst/sleep |
| `zone_survival_needs.load` | 115 | `envelope` | restores |

**Findings**
- **`get_satiety` has zero call sites** — dead code (UI reads `conditions():GetSatiety()` directly).
- **`apply` gates health drain behind `actor.power > 0`** (104–108): once power hits 0,
  health drain stops entirely. GAMMA's `actor_status_thirst` drains both regardless —
  divergence likely to underkill a starving/thirsting actor at zero power. (Matches the
  config review's Gap 3.)
- `pwr_chk` not persisted/reset on load — a stale future timestamp could suppress the first
  drain after load. Cosmetic.

---

## 10. `zone_survival_radiation.script` (57 lines) — rad exposure curve

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `init` | 16 | — | reads `damage_k` (0.0024), `damage_exp` (4), `cough_threshold` (0.35) |
| `model_damage` | 24 | — | `k·exposure^exp` per second |
| `update` | 28 | `dt, actor` | copies `actor.radiation`; tracks peak; applies in active |
| `apply` | 43 | `actor, dt` | `actor:change_health(-dmg*dt)` |
| `save` | 50 | `envelope` | persists `peak_exposure` |
| `load` | 54 | `envelope` | restores |

**Findings**
- **`cfg.cough_threshold` read at init but never used** — dead config key (cough deferred).
- `peak_exposure` is persisted but nothing meaningful reads it back — diagnostics weight in save.

---

## 11. `zone_economy.script` (83 lines) — economy facade

Mirror of the survival facade; 5 sub-files; `[economy] active`.

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `zone_economy.is_active` | 27 | — | `_active` |
| `zone_economy.on_update` | 31 | `binder, delta_ms` | fan-out |
| `zone_economy.on_save` | 43 | `m_data` | rawget save → envelope |
| `zone_economy.on_load` | 52 | `m_data` | rawget load |
| `zone_economy.init` | 60 | — | reads `[economy] active`, inits submodules, subscribes 6 events |

Wiring via `zone_events`: `actor_update`, `save_state`, `load_state`, `actor_trade`,
`npc_death`, `item_take`.

**Findings**
- None of the five economy sub-modules define `save`/`load` → every save writes an **empty
  `m_data.zone_economy = {}`**. Deliberate (session counters are diagnostics), but redundant
  serialization.
- Same stale-state / re-registration interaction as survival if `on_game_start` re-dispatches.

---

## 12. `zone_economy_crafting.script` (137 lines) — crafting core (F1 takeover)

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `zone_economy_crafting.init` | 12 | — | empty |
| `zone_economy_crafting.count_in_inventory` | 16 | `sec` | count via `iterate_inventory` |
| `zone_economy_crafting.can_craft` | 27 | `result_section` | first craftable recipe or `last_recipe, missing` |
| `zone_economy_crafting.craft` | 47 | `result_section` | active-only consume + spawn |
| `zone_economy_crafting.execute_resolved` | 91 | `craft_item, craft_item_remain, craft_item_r` | **F1 seam**: exact-instance consume (release+discharge), spawn, `game_statistics` |

**Findings**
- **`craft()`/`can_craft()`/`count_in_inventory()` have no external callers** — the
  section-driven API is currently unreachable; `execute_resolved` is the only live path.
- **Line 65–70: `alife_release(item)` inside the `iterate_inventory` callback** — mutating
  inventory mid-iteration is a classic Anomaly hazard; collect ids first, then release.
- **Line 91–95: `execute_resolved` dereferences `#craft_item`/`craft_item[i]` with no nil
  guard** — safe today (ui_workshop always passes), but it is a public seam; a defensive
  `craft_item = craft_item or {}` costs nothing.
- `execute_resolved` is deliberately shadow-safe (mechanically base-identical) — the correct
  pattern given `[economy] active = true`.

---

## 13. `zone_economy_loot.script` (76 lines) — loot/money flow + corpse-loot seam

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `init` | 24 | — | reads `money_tick_seconds` (1.0) |
| `on_npc_death` | 28 | `victim, who` | counter |
| `on_item_take` | 32 | `item` | counter |
| `update` | 36 | `dt, actor` | money-delta diff on tick |
| `spawn_corpse_loot` | 66 | `npc, do_spawn` | **F1.2 seam**: delegates to death_manager's `zone_do_spawn`, counts, active-gated log |

**Findings**
- First-tick priming is correct; sign handling for `money_spent` correct.
- Not persisted (stated at line 76) — session diagnostics.
- Counts `corpses_looted` even on the fallback path — acceptable.

---

## 14. `zone_economy_registry.script` (70 lines) — recipe registry

Parses GAMMA's authoritative `items\settings\craft.ltx` into one queryable table — the
*only* ZONE file reaching outside `configs/zone/` (by design; consolidation tool).

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `parse_recipe_value` (local) | 16 | `value` | tokenise `count,unlock,ing,qty,...` |
| `zone_economy_registry.init` | 31 | — | walk numbered tiers 1..N; strip 2-char prefix |
| `zone_economy_registry.recipes_for` | 57 | `result_section` | lookup |
| `zone_economy_registry.parts_for` | 62 | `weapon_section` | `con_parts_list` from `ini_sys` |

**Findings**
- **`parts_for` has zero call sites** — dead code.
- **Line 34: `while ini:section_exist(tostring(tier))`** stops at the *first gap* in tier
  numbering — a single missing tier silently truncates the whole registry.
- `unlock` field parsed (22) but never consumed — dead field.
- Key filter `#key > 2` + `string.sub(key, 3)` assumes exactly 2-char prefix; a schema
  change silently drops recipes.
- `ini:r_line` convention `(ok, key, value)` verified correct.

---

## 15. `zone_economy_stash.script` (16 lines) — stash policy slot (no-op)

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `zone_economy_stash.init` | 15 | — | empty |

**Findings**
- Deliberate no-op placeholder (F1.4: base `treasure_manager` stays owner). Still listed in
  `SUBMODULE_NAMES`, so the parent logs it as "loaded". Fine, but the manifest count treats
  a stub as a live module.

---

## 16. `zone_economy_trader.script` (26 lines) — trade observation

| Function | Line | Params | Behaviour |
|---|---|---|---|
| `zone_economy_trader.init` | 17 | — | empty |
| `zone_economy_trader.on_trade` | 20 | `item, sell_bye, money` | counters + section log |

**Findings**
- `money` param logged but not used for accounting — the money oracle lives in
  `zone_economy_loot.update`. **Duplicated money tracking** (loot tick-diff vs trader event
  log); they can disagree (trade money changes counted in both). Intentional per comments,
  but reconcile at F1.5.

---

## Cross-cutting

### Conflicts
| Concern | Verdict |
|---|---|
| Save/load envelope collisions | None — unique top keys `zone_survival`/`zone_economy`/`zone_alife`/`death_manager.items_by_npc`; sub-envelopes unique |
| Event ordering | Deterministic: `actor_update` 50(survival)→60(economy)→70(alife)→200(hud); `save/load` 50/60/70 disjoint keys; multi-subscribers (`item_take`, `npc_death`) are read-only observers |
| Shared-global mutation among zone modules | None |
| **Repeated `on_game_start`** | Real hazard: `zone_events` re-registers (fresh closures → duplicate dispatch) while `zone_manifest` skips re-init (stale state). Both behaviours need one decision each. |

### Architecture conformance (against §5)
- **R1 namespace**: all 16 files `zone_x = zone_x or {}`; no bare globals. Engine namespace
  header makes even `on_game_start` a file-local method. ✅
- **R2 single registrar**: only `zone_events.script:77` registers among `zone_*`. DXML
  exemption used only by `modxml_zone_pda_tabs:48`. ✅ (Adopted legacy files exempt by ADOPTED list.)
- **R3 manifest**: all module ids present; sub-files excluded correctly. ✅
- **active gating**: `is_active()` on all four domain modules, all `true` in ltx today;
  gating = "apply/penalty/mutation" vs "always observe". ✅
- **rawget save/load**: correct and necessary (`__index = _G` fallthrough). ✅

### Dead code / stubs / duplication (consolidated)
| Item | Location | Status |
|---|---|---|
| `zone_utils.round` | `zone_utils.script:43` | no callers |
| `zone_survival_needs.get_satiety` | `:45` | no callers |
| `zone_economy_registry.parts_for` | `:62` | no callers |
| recipe `unlock` field | `zone_economy_registry.script:22` | parsed, never consumed |
| `cough_threshold` | `zone_survival_radiation.script:19` | read, never used |
| `craft/can_craft/count_in_inventory` | `zone_economy_crafting.script:16/27/47` | internal-only chain, no external callers |
| `zone_config.clear_overrides` | `zone_config.script:35` | no callers |
| `zone_economy_stash.init` / `_trader.init` / `_crafting.init` | various | empty stubs (two intentional) |
| Duplicated money tracking | loot tick-diff vs trader event | two oracles, may disagree |

### Bugs worth senior review
1. `zone_survival_medical.script:144–146` — squared-speed vs linear caps; both-legs walk
   penalty (cap 10) likely dead at ordinary walk speed.
2. `zone_events.script:25,77–79` — `actor_before_hit` bridge cannot propagate a veto.
3. `zone_events.script:74–81` + `zone_manifest.script:42–44` — re-registration vs one-shot
   init inconsistency across repeated game starts.
4. `zone_survival_needs.script:104–108` — health drain gated behind `power > 0`; deviates
   from GAMMA (health should keep draining at zero power).
5. `zone_economy_crafting.script:65–70` — `alife_release` inside `iterate_inventory`
   callback; `:91` un-guarded `#craft_item` on a public seam.
6. `zone_economy_registry.script:34` — registry build stops at first tier gap.

**Overall health:** the 16 files are notably defensive (pcall'd dispatch, rawget save/load,
guarded actor/level access, pcall'd cam effector). No nil-deref hot paths, no pcall-missing
crashes found. The tech debt is concentrated in intentional shadow/observation scaffolding
and a handful of plausible-but-untested behavioural bugs that surface only when `active`
flips true — exactly what the fork-assembly validation (fresh-save per flip) is designed to catch.
