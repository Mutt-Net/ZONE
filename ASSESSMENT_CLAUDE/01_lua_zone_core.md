# 01 — Lua Review: `zone_*` Core (manifest, events, utils, config, survival, economy)

## Scope, method, and gate status

This is an independent, read-only senior review of 16 files in `B:\Z.O.N.E\gamedata\scripts\`: the four core files (`zone_manifest`, `zone_events`, `zone_utils`, `zone_config`), the six survival files (`zone_survival` + `_needs`, `_medical`, `_radiation`, `_environment`, `_hud`), and the six economy files (`zone_economy` + `_loot`, `_registry`, `_stash`, `_trader`, `_crafting`). `ZONE_architecture.md` §5 and `CLAUDE.md` were read first as the design contract. Nothing under `ASSESSMENT/` was consulted.

Every one of the 16 files was read in full (they are small — 14 to 196 lines each, ~1,050 lines total). Call sites were traced with a whole-directory grep over all 36 scripts in `gamedata\scripts\`, which is the authority behind every "dead code" claim below.

**Cross-checking against real sources.** The task brief anticipated that base-engine senders might be unverifiable. They were not — both reference installs are present and were used, so almost nothing in this report is guesswork:

- Base Anomaly (`C:\S.T.A.L.K.E.R Anomaly\tools\_unpacked\scripts`, 413 files) — used to confirm all 16 engine event senders and their argument signatures.
- GAMMA (`C:\S.T.A.L.K.E.R Gamma\mods\...`) — used to check the survival constants that `zone_survival_needs.script` claims to mirror "value-for-value", and the real `craft.ltx` schema.

Anything still unverified is explicitly marked **[unconfirmed]**.

**Gates.** Both project gates pass on the current tree, so nothing here is a mechanical-lint failure — these are findings the gates are not designed to catch:

```
script_linter: 36 script(s) checked, 0 violations          (exit 0)
script_check:  36 scripts, syntax OK, no new globals       (exit 0)
```

**Headline.** The architecture is genuinely well executed — R1/R2/R3 hold, the dispatcher is deterministic, the `rawget` save/load hazard is correctly handled, and fault isolation at the module boundary is real. The problems are in the domain layer: one config-schema misread that silently drops a crafting requirement and would duplicate items, a documented MCM live-reconfiguration contract that no domain module actually implements, and cross-session state that is reset in one sub-module out of four.

---

## 1. `zone_manifest.script` (81 lines)

| Function | Line | Params | Behavior |
|---|---|---|---|
| `init_module` (local) | 40 | `entry` | Recursively inits deps, then `pcall`s `_G[id].init()`; memoized in `_initialised` |
| `zone_manifest.boot` | 70 | — | Iterates `ZONE_MODULES` in declared order, counts successes, logs `up/total` |
| `on_game_start` | 79 | — | Engine entry point; calls `boot()` |

### Findings

**Good.** The per-module `pcall` at :61 is the right call — one module blowing up during init cannot take down the others, and the failure is a loud log line rather than a nil deref several callbacks later. The `_initialised[id] = false` "visiting" marker at :45 resolves dependency cycles to a clean skip instead of infinite recursion. The `printf` `%d` workaround at :75–76 is a documented real engine quirk.

**M1 — the manifest's fault isolation stops at the module boundary and does not reach sub-files.** This is the most consequential structural gap in the core. `init_module` carefully `pcall`s `mod.init` (:61), but `zone_survival.init` (`zone_survival.script:72–80`) and `zone_economy.init` (`zone_economy.script:63–71`) call `m.init()` **unprotected** inside their sub-module loops. A throw in any sub-file aborts the enclosing `init()` at that point — which means the *remaining* sub-modules are never loaded **and, critically, the `zone_events.subscribe` calls that follow the loop never run at all**. The domain ends up with a partially-populated `_submodules` list and zero event wiring, and the only symptom is one manifest log line.

This matters because the sub-files are exactly where the risky work lives. `zone_economy_registry.init` (`zone_economy_registry.script:31–55`) does unguarded file I/O and ini parsing (`ini_file`, `section_exist`, `line_count`, `r_line`) with no nil check on the handle. It is also first in `SUBMODULE_NAMES` (`zone_economy.script:17`), so if `craft.ltx` is missing or malformed in the standalone fork, the entire economy domain silently loses `actor_trade`, `npc_death`, `item_take`, `save_state`, and `load_state`. Wrapping the sub-module `init` in the same `pcall` the manifest already uses would close this for both domains.

**L1 — `ZONE_MODULES` (:14) is a bare global.** This is sanctioned (§5.2 shows it verbatim, and `script_linter/src/main.rs:100` parses it by name), so it is not a violation. Worth recording that the linter only rejects bare global *functions* (`main.rs:179–186`) and has no rule for bare global *variables*, so R1's "no bare globals" is enforced for functions only. `ZONE_MODULES` is currently the sole global assignment across all 20 `zone_*` files.

**L2 — repeat-boot behavior is unverified.** `_initialised` (:38) is module-level and never cleared, so a second `boot()` in the same Lua VM is a no-op. That is correct *if* the script VM is recreated per game session (new game / load / return to menu), and wrong if it is not — in the latter case `zone_survival_medical.init`'s `reset_limbs()` would not re-run on the second session, widening bug **#3** below to cover limbs too. I did not confirm X-Ray VM lifetime either way. **[unconfirmed]** — worth a five-minute in-game check (log line count from `boot()` across two consecutive loads).

---

## 2. `zone_events.script` (81 lines)

| Function | Line | Params | Behavior |
|---|---|---|---|
| `zone_events.subscribe` | 40 | `event, id, fn, priority` | Appends handler, re-sorts by priority asc with stable tiebreak on `id` |
| `zone_events.unsubscribe` | 50 | `event, id` | Removes all handlers matching `id` (reverse iteration) |
| `zone_events.dispatch` | 58 | `event, ...` | `ipairs` over sorted list, `pcall` each, logs failures via `zone_utils.log_error` |
| `zone_events.init` | 69 | — | Logs bridged-event count |
| `on_game_start` | 74 | — | Registers all 16 `ENGINE_EVENTS` with `RegisterScriptCallback` |

### Engine event verification

All 16 bridges in `ENGINE_EVENTS` (:20–37) were verified against base Anomaly. **Every sender exists and every documented argument signature is correct** — this table was accurate:

| ZONE event | Engine event | Verified sender |
|---|---|---|
| `actor_update` | `actor_on_update` | `bind_stalker_ext.script:104` `(binder, delta)` |
| `item_take` | `actor_on_item_take` | `bind_stalker_ext.script:142` `(item)` |
| `item_drop` | `actor_on_item_drop` | `bind_stalker_ext.script:156` `(item)` |
| `item_use` | `actor_on_item_use` | `bind_stalker_ext.script:179` `(item, sec)` |
| `actor_before_hit` | `actor_on_before_hit` | `_g.script:1219` `(shit, bone_id, flags)` |
| `actor_hit` | `actor_on_hit_callback` | `bind_stalker_ext.script:436` `(obj, amount, local_direction, who, bone_index)` |
| `actor_sleep` | `actor_on_sleep` | `ui_sleep_dialog.script:247` `(hours)` |
| `actor_trade` | `actor_on_trade` | `bind_stalker_ext.script:191` `(item, sell_bye, money)` |
| `weapon_fired` | `actor_on_weapon_fired` | `bind_stalker_ext.script:111` `(obj, wpn, ammo_elapsed, grenade_elapsed, ammo_type, grenade_type)` |
| `weapon_jammed` | `actor_on_weapon_jammed` | `bind_stalker_ext.script:407` `(wpn)` |
| `npc_death` | `npc_on_death_callback` | `xr_motivator.script:396` `(victim, who)` |
| `fill_start_position` | `fill_start_position` | `sim_board.script:300` `()` |
| `save_state` | `save_state` | `alife_storage_manager.script:170` `(m_data)` |
| `load_state` | `load_state` | `alife_storage_manager.script:275` `(m_data)` |
| `key_release` | `on_key_release` | `bind_stalker_ext.script:263` `(key)` |
| `option_change` | `on_option_change` | `ui_options.script:2408` `()` |

### Findings

**Good.** The dispatcher is a faithful implementation of §5.3 — `ipairs` over a pre-sorted list, never `pairs`, with the `id` tiebreak making order fully deterministic. Per-handler `pcall` means one broken subscriber cannot break the chain.

Two structural properties confirmed as safe:

- **Registration/subscription ordering is order-independent.** `zone_events.on_game_start` (:74) registers with the engine while `zone_manifest.on_game_start` (`zone_manifest.script:79`) triggers the `subscribe` calls. Both are `on_game_start` and their relative order is engine-determined, but since `subscribe` only mutates `_handlers` and registration only reads it at dispatch time, either order works.
- **`load_state` is not missed.** Base scripts rely on the same pattern (`actor_status_sleep.script:206` registers `load_state` inside `on_game_start`), confirming `on_game_start` precedes `CALifeStorageManager_load`.

**M2 — `actor_before_hit` is bridged (:25) with zero subscribers.** A whole-directory grep of `zone_events.subscribe("...")` returns 27 subscriptions across 7 files; none is for `actor_before_hit`. The bridge is dead wiring today.

The comment at :25 advertises it as "order-sensitive: can cancel the hit", so it is worth stating precisely how a future subscriber must cancel. Base cancels by mutating the third argument — `_g.script:1218–1220` sets `flags.ret_value = true`, sends the callback, then returns `flags.ret_value`. Because that is a **by-reference table mutation**, it propagates correctly through `dispatch`'s vararg forwarding and `pcall`. A handler that instead `return false`s will be silently ignored: `dispatch` (:58–67) discards every handler return value. Either document this on the bridge line or drop the bridge until something needs it.

**L3 — comment misattributes the `key_release` sender.** `:35` says "sender verified: base `ui_pda_radio_tab.script:717` registers it". That file *registers* the callback; it does not send it. The actual sender is `bind_stalker_ext.script:263`. The bridge itself is correct — only the provenance note is wrong, and it is the kind of note a future reader will trust.

**L4 — `unsubscribe` (:50) has no callers.** See the dead-code rollup.

---

## 3. `zone_utils.script` (49 lines)

| Function | Line | Params | Behavior |
|---|---|---|---|
| `zone_utils.log` | 10 | `fmt, ...` | `printf` with `ZONE: ` prefix |
| `zone_utils.log_error` | 14 | `module_id, fmt, ...` | `printf` with `!ZONE ERROR [id]: ` prefix |
| `zone_utils.shallow_copy` | 20 | `t` | One-level table copy |
| `zone_utils.sorted_keys` | 28 | `t` | Key list, `table.sort`ed — deterministic iteration helper |
| `zone_utils.clamp` | 37 | `v, lo, hi` | Numeric clamp |
| `zone_utils.round` | 43 | `v` | `math.floor(v + 0.5)` |
| `zone_utils.init` | 47 | — | Logs ready |

### Findings

Clean, correct, no dependencies as §5.2 requires. `sorted_keys` is used where it matters (`zone_alife_simulation.script:53`, `zone_inventory.script:51`).

**L5 — `zone_utils.round` (:43) has zero call sites.** Dead.

**L6 — format-string injection is theoretically possible but not currently reachable.** `log` concatenates the caller's `fmt` into the `printf` format (:11). Every call site passes a string literal, and the one place a `%` could enter (`zone_survival_hud.script:39` produces e.g. `leg_l=50%`) passes it as an *argument*, not as format. Safe today; a latent trap if anyone ever writes `zone_utils.log(some_dynamic_string)`.

---

## 4. `zone_config.script` (88 lines)

| Function | Line | Params | Behavior |
|---|---|---|---|
| `override_key` (local) | 27 | `domain, section, key` | Builds `"domain/section/key"` |
| `zone_config.set_override` | 31 | `domain, section, key, value` | Writes a runtime override |
| `zone_config.clear_overrides` | 35 | — | Resets the override table |
| `ini_for` (local) | 39 | `domain` | Lazily opens + caches the domain's `.ltx`; logs on unknown domain |
| `zone_config.get_float` | 56 | `domain, section, key, default` | Override → `.ltx` → `default` |
| `zone_config.get_string` | 66 | same | as above |
| `zone_config.get_bool` | 76 | same | as above |
| `zone_config.init` | 86 | — | Logs ready |

### Findings

**Good.** The four-file `FILES` map (:10–15) is exactly §5.4's authoritative set, the mandatory-`default` discipline means a thin `.ltx` can never crash a module, and the override-ahead-of-file precedence is the right shape for "file is the default, MCM is live".

**H1 — the documented live-reconfiguration contract is not implemented by any domain module.** `:20–24` states plainly: *"A fresh `get_*` sees the new value immediately; modules that cached a value at init re-read on the zone `config_changed` event."* The first half is true. The second half is not honoured by anything in the survival or economy stack. A whole-directory grep for `config_changed` returns five hits: the comment here, a comment in `zone_manifest.script:31`, the dispatch in `zone_mcm.script:74`, and exactly **one** subscriber — `zone_inventory.script:348`.

Every module in scope caches at `init` and never re-reads:

- `zone_survival._active` ← `zone_survival.script:70`
- `zone_economy._active` ← `zone_economy.script:61`
- all 12 `cfg.*` values in `zone_survival_needs.init` (:26–38)
- all 8 in `zone_survival_medical.init` (:56–64)
- all 3 in `zone_survival_radiation.init` (:17–19)
- both in `zone_survival_environment.init` (:15–16)
- `cfg.log_period` in `zone_survival_hud.init` (:13)
- `cfg.money_tick` in `zone_economy_loot.init` (:25)

The user-visible consequence is that the MCM switches are dead controls. `zone_mcm.script:22–30`'s `SPEC` exposes `survival_active`, `economy_active`, `alife_active`, `weapons_active`; `zone_mcm.apply` (:65–75) writes them into `zone_config._overrides` and fires `config_changed` — and nothing re-reads them. Toggling "survival active" in MCM appears to work, persists in the MCM store, and does nothing until the game is restarted. See bug **#2**.

Note that `zone_manifest.script:30–32` deliberately orders `zone_mcm` last "so its boot config seed reaches every `config_changed` subscriber already initialised above". That reasoning is sound and the ordering is right — it just currently serves a single subscriber.

**L7 — `clear_overrides` (:35) has zero call sites**, and there is no corresponding invalidation for `_ini` (:17), which caches `ini_file` handles for the process lifetime with no way to drop them.

---

## 5. `zone_survival.script` (95 lines)

| Function | Line | Params | Behavior |
|---|---|---|---|
| `zone_survival.is_active` | 28 | — | Returns cached `_active` flag |
| `zone_survival.actor_conditions` | 34 | — | `db.actor:cast_Actor():conditions()`, nil-safe on `db.actor` |
| `zone_survival.on_update` | 40 | `binder, delta_ms` | Converts ms→s, fans out `m.update(dt, actor)` |
| `zone_survival.on_save` | 52 | `m_data` | Builds envelope via `rawget(m,"save")`, writes `m_data.zone_survival` |
| `zone_survival.on_load` | 61 | `m_data` | Reads envelope, calls `rawget(m,"load")` per sub-module |
| `zone_survival.init` | 69 | — | Reads `active`, inits 5 sub-modules, subscribes 6 events at priority 50 |

### Findings

**Good — the `rawget` hazard is correctly handled.** This is the specific trap the brief flagged, and `:52–66` gets it exactly right, with a comment recording the live sighting (2026-06-11). Worth being precise about the mechanism, because the fix is subtler than it looks: `save` is *not* a Lua builtin, so `rawget(m,"save")` is defensive-only. `load` **is** (`_G.load`), and every sub-module table falls through to `_G` via `setfenv`'s `__index`. So `zone_survival_hud` — the one sub-module with neither hook (`zone_survival_hud.script` defines only `init` and `update`) — would resolve `m.load` to the builtin and call it with a table argument. Using `rawget` uniformly for both is the right call: symmetric, and immune to anyone later adding a hook name that collides with a builtin.

Envelope nesting is safe: `m_data` is serialized with `marshal.encode` (`alife_storage_manager.script:214`), which handles nested tables.

Two other correct details: `actor_conditions` (:34) gives the actor-access pattern exactly one home, and appending to `_submodules` only *after* a successful `init()` (:75–76) means `update` can safely assume `cfg` is populated.

**M1 (restated)** — the sub-module `init()` loop at :72–80 is unprotected; see §1.

**M3 — the `item_use` fan-out is asymmetrically gated.** `:85–88` calls both `zone_survival_needs.on_item_use` and `zone_survival_medical.on_item_use`. Medical checks `is_active()` on entry (`zone_survival_medical.script:162`) and no-ops in shadow mode; needs does **not** (`zone_survival_needs.script:50`) and mutates `thirst`/`sleep` unconditionally. This is defensible and probably deliberate — needs is a shadow *model* that must track state to be comparable, medical would double-heal — but the two sub-modules use opposite conventions for the same event with nothing saying so. Since `zone_inventory.script:1942/1946` and `ui_inventory.script:1942/1946` now render `zone_survival_needs.thirst` on the live HUD, the needs model is no longer purely observational and the distinction has become load-bearing.

---

## 6. `zone_survival_needs.script` (119 lines)

| Function | Line | Params | Behavior |
|---|---|---|---|
| `zone_survival_needs.init` | 25 | — | Loads 12 `cfg` values from `[survival_needs]` |
| `clamp_need` (local) | 41 | `v` | Clamps to 0..10000 |
| `zone_survival_needs.get_satiety` | 45 | — | Engine satiety readout |
| `zone_survival_needs.on_item_use` | 50 | `item, sec` | Applies `eat_thirstiness`/`eat_sleepiness` scaled by item multipliers; logs |
| `zone_survival_needs.on_sleep` | 69 | `hours` | `sleep -= recover*hours`, `thirst += accrue*hours` |
| `zone_survival_needs.update` | 75 | `dt, actor` | Accrues thirst/sleep per game-second budget; calls `apply` in active mode |
| `zone_survival_needs.apply` | 99 | `actor` | Active-mode power/health drain past the thirst threshold, 100 ms cadence |
| `zone_survival_needs.save` / `.load` | 111 / 115 | `envelope` | Persists `{thirst, sleep}` |

### Constant verification against GAMMA

The header (:4–11) claims GAMMA's "exact mechanics ... so the shadow model can be validated value-for-value". I checked every constant against `C:\S.T.A.L.K.E.R Gamma\mods\G.A.M.M.A. Sleep Balance\gamedata\scripts\actor_status_thirst.script` and `actor_status_sleep.script`:

| ZONE cfg | ZONE default | GAMMA source | Match |
|---|---|---|---|
| `thirst_step` | 30 | `up_drink = 30` (thirst:10) | ✅ |
| `thirst_chk_gsec` | 300 | `drink_chk = 300` (thirst:19) | ✅ |
| `thirst_item_mul` | 1000 | `eat_thirstiness_mul = 1000` (thirst:21) | ✅ |
| `sleep_step` | 30 | `up_sleep = 30` (sleep:14) | ✅ |
| `sleep_chk_gsec` | 300 | `sleep_chk = 300` | ✅ |
| `sleep_item_mul` | 2000 | `eat_sleepiness_mul = 2000` (sleep:31) | ✅ |
| `sleep_recover_per_hour` | 750 | `in_hour = 750`, used at full value (sleep:172) | ✅ |
| `penalty_floor` | 2000 | `start_blur_1 = 2000` (thirst:12) | ✅ |
| `penalty_threshold` | 4000 | `start_blur_2 = 4000` (thirst:13) | ✅ |
| `penalty_pwr_rate` | -0.0001 | `pwr_rate = -0.00010` (thirst:22) | ✅ |
| `penalty_rng_factor` | 0.08 | `rng_factor = 0.08` (thirst:22) | ✅ |
| **`thirst_sleep_per_hour`** | **600** | **`hours*((in_hour or 600)/2)` = 300/hr (thirst:145)** | ❌ **2×** |

The parity work is genuinely good — 11 of 12 exact. The twelfth is a real bug.

### Findings

**H2 — `thirst_sleep_per_hour` is double GAMMA's rate.** `zone_survival_needs.script:29` defaults it to 600 and `on_sleep` (:72) applies `600 * hours`. GAMMA's thirst script halves `in_hour` specifically for the sleep path: `actor_status_thirst.script:145` is `last_drink + hours*((in_hour or 600)/2)`, i.e. **300 per hour**. The author appears to have read `in_hour = 600` from `:11` and missed the `/2` at the use site. An 8-hour sleep costs 4,800 thirst in ZONE versus 2,400 in GAMMA — which crosses `penalty_threshold` (4000) from a rested start, so the shadow model will report deprivation-tier thirst where GAMMA reports mid-range. This directly defeats the file's stated validation purpose. See bug **#4**.

**H3 — time accounting diverges structurally from GAMMA's, not just numerically.** GAMMA advances needs on **game-time deltas**: `curr_time:diffSec(last_drink_chk) >= drink_chk` with `last_drink_chk = curr_time` (`actor_status_thirst.script:173/197`; same shape at base `actor_status_sleep.script:180–184`). ZONE instead accumulates per-frame real time scaled by the time factor — `game_sec = dt * level.get_time_factor()` (`:77`) into `game_sec_accum_thirst/sleep` (:79–89).

These are not equivalent. The accumulator only advances while `actor_on_update` is firing, so ZONE **under-accrues** across every interval where game time moves but frames do not: sleep (partly compensated by `on_sleep`, but only for the recover/thirst deltas — the base `+30/300gsec` accrual over those hours is simply lost), level transitions, loading screens, and any scripted time skip. It is also sensitive to frame pacing and to `get_time_factor` changing mid-accumulation. Since the whole point of shadow mode is a value-for-value comparison against the live scripts, a systematic one-directional drift undermines the exercise. Storing a `game.get_game_time()` checkpoint and using `diffSec` — the same thing GAMMA does — removes the whole class. See bug **#5**.

**M4 — active mode has no sleep-deprivation penalty at all.** `apply` (:99–109) gates solely on `thirst` and only ever drains for thirst. GAMMA's sleep script has its own drain (`actor_status_sleep.script:210–214`: `if last_sleep > start_blur_2 then ... change_power(pwr_rate*((last_sleep-start_blur_2)*rng_factor)/10)`), plus blur effects and forced sleep past `force = 9000`. ZONE models `sleep` (accrual, item effects, sleep recovery, save/load, HUD, inventory display) and then never penalizes it. On the ownership flip, sleep becomes a purely cosmetic number. Note also the correct asymmetry to preserve: GAMMA's *thirst* penalty applies both `change_power` **and** `change_health` (thirst:186–187 — ZONE matches at :106–107 ✅), while the *sleep* penalty has `change_health` commented out (sleep:215).

**L8 — `sleep_recover_per_hour` is fixed where GAMMA's is dynamic.** `actor_status_sleep.script:141` does `in_hour = rest`, i.e. Immersive Sleep varies rest-per-hour by sleep quality (bedroll/comfort). ZONE hardcodes 750. Acceptable as a stated simplification, but it is not currently stated.

**L9 — `get_satiety` (:45) has zero call sites.** `zone_survival_hud.script:33` reads `c:GetSatiety()` directly instead. Dead.

**L10 — `game_sec_accum_thirst`, `game_sec_accum_sleep` (:21–22) and `pwr_chk` (:23) are never reset**, by `init`, `load`, or anything else. Contributes to bug **#3**.

---

## 7. `zone_survival_medical.script` (195 lines)

| Function | Line | Params | Behavior |
|---|---|---|---|
| `reset_limbs` (local) | 49 | — | Restores all 6 limb pools to `LIMB_MAX` |
| `zone_survival_medical.init` | 55 | — | Loads 8 `cfg` values; calls `reset_limbs()` |
| `zone_survival_medical.limb_max` | 68 | `limb` | `LIMB_MAX[limb]` or 100 |
| `zone_survival_medical.get_bleeding` | 72 | — | Engine `BleedingSpeed()` readout |
| `attribute_bone` (local) | 79 | `bone_index` | Bone→limb; 65535 = anomaly/rad (head/torso), 0 = fall (a leg) |
| `zone_survival_medical.on_hit` | 89 | `amount, bone_index` | Subtracts scaled damage from the attributed limb; logs |
| `is_broken` (local) | 108 | `pool, limb` | `hp <= broken_threshold` |
| `apply_arm_sway` (local) | 112 | `actor` | Adds an `earthquake_1.anm` cam effector, `pcall`-guarded |
| `zone_survival_medical.apply` | 124 | `dt, actor` | Regen, leg speed/stamina penalty, arm sway |
| `zone_survival_medical.on_item_use` | 161 | `item, sec` | Active-mode limb restore from `HEAL_BY_ITEM` |
| `zone_survival_medical.update` | 179 | `dt, actor` | Calls `apply` in active mode only |
| `zone_survival_medical.save` / `.load` | 185 / 189 | `envelope` | Persists the limb pool; `load` resets first |

### Findings

**Good.** This is the strongest file in the set. `load` (:190) calls `reset_limbs()` *before* merging saved values, so a save written by an older schema cannot leave limbs nil. `init` (:65) also resets — the only sub-module in the survival stack that does, which is what makes bug **#3** an asymmetry rather than a uniform design choice. `save` uses `shallow_copy` (:186) rather than aliasing the live table into `m_data`. `LIMB_MAX`/`BONE_TO_LIMB`/`HEAL_BY_ITEM` are correctly kept as structured script data rather than forced into `.ltx` (:29–30 documents the reasoning, consistent with §5.4's scope). `on_hit` clamps against the per-limb max, not a shared constant.

**M5 — `apply_arm_sway` adds a camera effector on every `actor_update` tick while an arm is broken.** `apply` (:151) calls it with no cooldown, unlike every other timed effect in the file's neighbourhood (`zone_survival_needs.apply` uses a 100 ms `pwr_chk` gate; `zone_survival_hud` uses an accumulator). `actor_on_update` fires per frame, so this issues `level.add_cam_effector` 60+ times a second for as long as the arm stays broken. Even if the engine de-duplicates on the effector id (9921), this is a per-frame engine call in the hot path, and if it does not de-duplicate it is an effector pile-up. Needs a `time_global()` gate keyed to the effector's duration.

**M6 — the `broken_arm_sway_ok` self-disable is weaker than its comment claims.** `:106` says it "self-disables if the cam anm is absent in the fork", and :118–121 flips it only when the `pcall` catches a Lua error. A missing `.anm` in X-Ray typically fails at the engine level with a log line rather than a Lua exception, so the guard likely never trips. Combined with M5, a missing anm plausibly means a per-frame failing engine call rather than a one-shot disable. **[unconfirmed]** — depends on `add_cam_effector`'s behavior for a missing resource in this fork.

**M7 — the leg penalty compares a squared magnitude against an unsquared cap.** `:142–145`:

```lua
local v = actor:get_movement_speed()
local speed2 = v.x * v.x + v.y * v.y + v.z * v.z
local cap = both and cfg.leg_walk_speed_cap or cfg.leg_run_speed_cap
if speed2 > cap then
```

`speed2` is |v|², compared against `leg_run_speed_cap = 30` / `leg_walk_speed_cap = 10` — config keys whose names read as plain speeds. The effective thresholds are √30 ≈ 5.5 and √10 ≈ 3.2 m/s, which are coincidentally plausible run/walk values, so this may well be intentional. But nothing says so: anyone tuning `leg_run_speed_cap` in `zone_balance.ltx` will reasonably assume m/s and get a quadratic response. Either square the cap at read time or rename the keys `*_speed_cap_sq`.

**L11 — `attribute_bone` rerolls unmapped bones differently from BHS.** `:91` comments this honestly ("BHS rerolls; ZONE just skips"), so it is a known divergence rather than a bug. Recording it because it means ZONE under-counts limb damage relative to the GAMMA baseline it is being validated against — same direction as **H3**, so the two errors compound rather than cancel.

**L12 — instant healing vs GAMMA's timed regen** (`:28–30`) is a documented simplification, noted for completeness.

---

## 8. `zone_survival_radiation.script` (57 lines)

| Function | Line | Params | Behavior |
|---|---|---|---|
| `zone_survival_radiation.init` | 16 | — | Loads `damage_k`, `damage_exp`, `cough_threshold` |
| `zone_survival_radiation.model_damage` | 24 | — | `damage_k * exposure^damage_exp` |
| `zone_survival_radiation.update` | 28 | `dt, actor` | Tracks exposure + session peak; applies in active mode |
| `zone_survival_radiation.apply` | 43 | `actor, dt` | `change_health(-dmg * dt)` |
| `zone_survival_radiation.save` / `.load` | 50 / 54 | `envelope` | Persists `peak` |

### Findings

Small and correct. Argument order is consistent between the call site (:36) and the definition (:43) — worth checking explicitly since it is the one function in the survival stack whose `(actor, dt)` order is reversed relative to the `update(dt, actor)` convention used everywhere else. Consider aligning it; nothing is broken, but the inconsistency is exactly how an argument-swap bug gets introduced later.

**M8 — `cough_threshold` is read at `:19` and never used.** Grep confirms zero reads of `cfg.cough_threshold` anywhere. The comment at :40–42 explains why (cough effects need the effects pipeline, deferred to the ownership flip), so this is a deliberate placeholder — but it means `zone_balance.ltx [survival_radiation] cough_threshold` is a config key that currently does nothing, which is worth flagging to whoever is auditing the `.ltx` files.

**L13 — `peak_exposure` is not reset in `init`** (contrast `zone_survival_medical.init:65`). `load` (:54–57) restores from the envelope, but a new game leaves the previous playthrough's peak in place. Contributes to bug **#3**.

---

## 9. `zone_survival_environment.script` (37 lines)

| Function | Line | Params | Behavior |
|---|---|---|---|
| `zone_survival_environment.init` | 14 | — | Loads `wet_rate`, `dry_rate` |
| `zone_survival_environment.update` | 19 | `dt, actor` | Accumulates/decays wetness from `level.rain_factor()`, clamped 0..1 |
| `zone_survival_environment.save` / `.load` | 30 / 34 | `envelope` | Persists `wetness` |

### Findings

`level.rain_factor()` confirmed against base (`bind_campfire.script:62`); the `and`/`or` guard at :20 is belt-and-braces but harmless. The file is an honest skeleton — §4.2 names temperature, wetness, and wind exposure; only wetness exists, and nothing is applied. That is stated up front at :5–6.

**L14 — no indoor/shelter check.** Wetness accrues from the global rain factor regardless of whether the actor is under cover, so standing inside a building in a storm soaks the player. Fine for a skeleton; will need `level.rain_factor()` gated on a roof/cover test before this drives anything.

**L15 — `wetness` is not reset in `init`.** Same shape as L13; contributes to bug **#3**.

---

## 10. `zone_survival_hud.script` (40 lines)

| Function | Line | Params | Behavior |
|---|---|---|---|
| `zone_survival_hud.init` | 12 | — | Loads `shadow_log_period` |
| `zone_survival_hud.update` | 16 | `dt, actor` | Every `log_period` seconds, logs a one-line survival digest |

### Findings

Correctly scoped as observability rather than a real HUD (real widgets belong to `zone_hud`, §5.2). The `log_period <= 0` early-out (:17) gives a clean disable. The "worst limb by missing fraction" reasoning at :24–25 is right — comparing raw hp across pools with different maxima would always indict the torso.

This is also the sub-module that has neither `save` nor `load`, i.e. the one that would have hit the `_G.load` fall-through were it not for the `rawget` in `zone_survival.on_save/on_load`. Confirms the guard is load-bearing, not theoretical.

**L16 — `pairs` over `zone_survival_medical.limbs` (:26).** Order is nondeterministic, so ties between equally-damaged limbs report inconsistently between runs. Log-only, no gameplay effect, but `zone_utils.sorted_keys` exists precisely for this and is used elsewhere (`zone_inventory.script:51` iterates the same table with it). Worth making consistent — a diagnostic that is meant to be diffed against GAMMA behaviour should be reproducible.

**L17 — `accum` (:10) is never reset outside `update`.** Same class as L10/L13/L15; cosmetic here (worst case is one early or late digest).

---

## 11. `zone_economy.script` (83 lines)

| Function | Line | Params | Behavior |
|---|---|---|---|
| `zone_economy.is_active` | 27 | — | Returns cached `_active` |
| `zone_economy.on_update` | 31 | `binder, delta_ms` | ms→s, fans out to sub-modules |
| `zone_economy.on_save` | 43 | `m_data` | `rawget`-guarded envelope build |
| `zone_economy.on_load` | 52 | `m_data` | `rawget`-guarded envelope restore |
| `zone_economy.init` | 60 | — | Reads `active`, inits 5 sub-modules, subscribes 6 events at priority 60 |

### Findings

Structurally a clean mirror of `zone_survival` — same `rawget` handling, same envelope shape, same fault profile. The priority split (survival 50, economy 60) is deliberate and deterministic.

**M9 — `on_save`/`on_load` are wired but no economy sub-module implements either hook.** `save_state`/`load_state` are subscribed at :74–75, and grep confirms **zero** `save`/`load` definitions across all five economy sub-files. So the envelope is always empty and `m_data.zone_economy = {}` is written to every save. This is currently correct-by-design — `zone_economy_loot.script:76` states "Session counters are diagnostics, not state — deliberately not persisted" — but nothing at the `zone_economy` level records that the plumbing is intentionally inert, and writing an empty key into every save is a small persistent-format commitment made by accident.

**M1 (restated)** — unprotected sub-module `init()` loop at :63–71, with `zone_economy_registry` (the file-I/O one) first in line. See §1.

**L18 — `is_active()` is read at three call sites** (`zone_economy_crafting.script:58/130`, `zone_economy_loot.script:70`) and, per **H1**, can never change after boot.

---

## 12. `zone_economy_registry.script` (70 lines)

| Function | Line | Params | Behavior |
|---|---|---|---|
| `parse_recipe_value` (local) | 16 | `value` | Tokenizes a `craft.ltx` value into `{count, unlock, ingredients[]}` |
| `zone_economy_registry.init` | 31 | — | Walks numbered sections of `craft.ltx`, builds `recipes` |
| `zone_economy_registry.recipes_for` | 57 | `result_section` | Returns the variant list |
| `zone_economy_registry.parts_for` | 62 | `weapon_section` | Splits `con_parts_list` from `ini_sys` |

### Findings

**H4 — field 1 of a `craft.ltx` recipe is the required toolkit tier, not a result count.** This is the most serious defect in the review.

`parse_recipe_value:22` does:

```lua
local recipe = { count = tonumber(fields[1]) or 1, unlock = fields[2], ingredients = {} }
```

The real data (`C:\S.T.A.L.K.E.R Gamma\mods\139- Craft and Repair Overhaul - Grokitach\gamedata\configs\items\settings\craft.ltx`) looks like:

```
[1]
x_lead_box        = 1, recipe_basic_0,   prt_i_scrap,5,prt_i_fasteners,4,ball_hammer,1
x_af_iam          = 2, recipe_advanced_0, lead_box,1,prt_i_resistors,5,...
x_detector_elite  = 3, recipe_expert_0,  detector_advanced,1,prt_i_resistors,20,...
```

The authoritative reader is in this repo — the adopted `ui_workshop.script:1673` — and it names the field unambiguously:

```lua
self.recipes[ind][x].tool = tonumber(t[1]) or 1   -- required toolkit tier
self.recipes[ind][x].rsp  = t[2]                  -- unlock recipe note
```

Field 1 is the **toolkit level** (basic/advanced/expert, ascending within a section). There is no result-count field in the schema at all. Two consequences:

1. **Item duplication.** `zone_economy_crafting.craft:72–74` loops `for _ = 1, (recipe.count or 1) do alife_create_item(...) end`. Crafting a `detector_elite` would spawn **3**. Impact is currently contained only because `craft()` has no callers (see dead-code rollup) — but that is luck, not a guard, and `craft()` is written as a public API.
2. **The toolkit requirement is dropped entirely.** Nothing in the registry retains `tool`, so `can_craft` (`zone_economy_crafting.script:27`) reports a recipe craftable whenever the ingredients are present, ignoring whether the player has the required workbench tier. If this registry ever becomes the loader for `zone_crafting.ltx` as :7 intends, that requirement is gone from ZONE's model.

The fix is small: rename the field to `tool`, and take the result count from where it actually lives (the UI resolves it into `craft_item_r[2]`, see `ui_workshop.script:1994`). See bug **#1**.

**M10 — the parser is materially more permissive than the base reader.** `ui_workshop.script:1667–1669` validates two things ZONE does not: `ini_sys:section_exist(id)` (the result must be a real item section) and `#t == 6 or 8 or 10` (exactly 2, 3, or 4 ingredient pairs). `zone_economy_registry` accepts any key longer than 2 chars that is not `title`, and any field count ≥ 2, silently pairing leftovers in the `while i + 1 <= #fields` loop (:24–27) and dropping a trailing odd field. A malformed line becomes a silently wrong recipe rather than a `printe`. Since this parser is explicitly the consolidation tool for fork assembly (:7–8), it should be *stricter* than the runtime reader, not looser.

**L19 — the prefix comment is wrong but the code is right.** `:5` describes `xx_<result>` with "a 2-char disambiguation prefix". The actual prefix is `x_` — 2 characters including the underscore, as `craft.ltx`'s own header explains ("always remember to use 2 digits only"). `string.sub(key, 3)` at :41 is therefore correct and matches `ui_workshop.script:1666`. Only the comment's example is misleading.

**L20 — §5.4 deviation: `craft.ltx` is read via a raw `ini_file` call** at :32, bypassing the `zone_config` accessor and reading a file outside the four authoritative ZONE `.ltx` files. The file documents this as intentional and temporary (:6–8: "In ZONE's fork assembly this becomes the loader for `zone_crafting.ltx`"), so it is a known debt rather than a violation — recording it so it is not lost at fork assembly. Note `itms_manager.ini_craft` already holds a handle to the same file (`ui_workshop.script:1656`); ZONE opens a second one.

**L21 — no nil guard on the `ini` handle** (:32–34). `ini:section_exist` on a nil handle throws. Given **M1**, that throw currently disables the whole economy domain. The two findings should be fixed together.

**L22 — `parts_for` (:62) has zero call sites.** Dead.

---

## 13. `zone_economy_crafting.script` (137 lines)

| Function | Line | Params | Behavior |
|---|---|---|---|
| `zone_economy_crafting.init` | 12 | — | Empty stub |
| `zone_economy_crafting.count_in_inventory` | 16 | `sec` | Counts a section across the actor's inventory |
| `zone_economy_crafting.can_craft` | 27 | `result_section` | Returns first craftable variant, or last + shortfall list |
| `zone_economy_crafting.craft` | 47 | `result_section` | Active-mode consume + spawn by section |
| `zone_economy_crafting.execute_resolved` | 91 | `craft_item, craft_item_remain, craft_item_r` | Consumes UI-resolved instances, spawns result, increments statistic |

### Findings

**`execute_resolved` (:91–137) is the live path and is well built.** It runs in both shadow and active mode with only accounting gated (:130) — correct, since the consume+spawn is mechanically identical to base and crafting must not break on the shadow profile. The ammo special-case (:120–125) correctly mirrors base by passing `{ammo = count}` rather than spawning N boxes. All engine APIs verified present: `IsItem` (`_g.script:3175`), `utils_item.discharge` (`utils_item.script:712`), `alife_release_id`, `game_statistics.increment_statistic`.

**H4 (consequence)** — `craft:72–74` spawns `recipe.count` copies of a value that is actually the toolkit tier. See §12.

**M11 — `craft`, `can_craft`, and `count_in_inventory` form a dead subgraph.** Grep across all 36 scripts finds no external caller for `craft` (:47); its only callee `can_craft` (:27) is called from nowhere else; `count_in_inventory` (:16) is called only by `can_craft`; and `zone_economy_registry.recipes_for` (`:57`) is reached only through that chain. `execute_resolved` — the path `ui_workshop.script:2056` actually uses — does not touch the registry at all.

So the registry parser, the recipe table, and the entire section-driven crafting API are, today, an elaborate no-op that runs at every boot. That is defensible as staging for fork assembly (`zone_economy_registry.script:7`), but it means **H4 and M10 are currently unexercised — the parser has never been validated against real behaviour**, and it is scheduled to become authoritative. This is the single best argument for fixing **#1** now rather than at flip time.

**M12 — the delegation from `ui_workshop` is unguarded, unlike the parallel one in `death_manager`.** Compare:

```lua
-- death_manager.script:259-264  (guarded, with fallback)
function create_release_item(npc)
    if zone_economy_loot and zone_economy_loot.spawn_corpse_loot then
        return zone_economy_loot.spawn_corpse_loot(npc, zone_do_spawn)
    end
    return zone_do_spawn(npc)
end

-- ui_workshop.script:2056  (unguarded)
zone_economy_crafting.execute_resolved(self.craft_item, self.craft_item_remain, self.craft_item_r)
```

`death_manager`'s comment explicitly justifies its fallback ("so a load-order hiccup never breaks corpses"); `ui_workshop` gets no such treatment, so the same hiccup breaks crafting outright. In practice the namespace table exists at file-load time regardless of whether `init` succeeded, so this is lower-risk than it looks — but the inconsistency between two sibling F1 takeover points is the kind of thing that should be uniform by policy.

**L23 — asymmetric argument guarding in `execute_resolved`.** `craft_item_r` is nil-checked (:92–95); `craft_item` and `craft_item_remain` are then indexed unguarded (:98–106). Base always initializes both (`ui_workshop.script:1499/1822`), so this is currently safe, but the guard should cover all three or none.

**L24 — `count_in_inventory` has no `db.actor` guard** (:18), unlike every other actor access in the ZONE tree (`zone_survival.actor_conditions:35`, `zone_survival.on_update:41`, `zone_economy.on_update:32`).

**L25 — `init` (:12) is an empty stub.**

---

## 14. `zone_economy_loot.script` (76 lines)

| Function | Line | Params | Behavior |
|---|---|---|---|
| `zone_economy_loot.init` | 24 | — | Loads `money_tick_seconds` |
| `zone_economy_loot.on_npc_death` | 28 | `victim, who` | Increments death counter |
| `zone_economy_loot.on_item_take` | 32 | `item` | Increments pickup counter |
| `zone_economy_loot.update` | 36 | `dt, actor` | Polls `actor:money()` on a tick, logs deltas |
| `zone_economy_loot.spawn_corpse_loot` | 66 | `npc, do_spawn` | Invokes base spawn body, counts, logs in active mode |

### Findings

The `spawn_corpse_loot` design is good: `do_spawn` is passed in as a closure over `death_manager`'s local drop settings (`death_manager.script:198` keeps `zone_do_spawn` local, so no bare global is introduced), the base spawn is invoked unchanged, and only accounting is ZONE-owned. The nil guard at :67 is appropriate for a boundary function.

**M13 — `last_money` is never reset, producing a bogus delta after any save transition.** `last_money` (:21) is a file-local, `nil`-seeded on first tick (:42–45), and reset by nothing — not `init`, not a `load_state` hook (this module has none). Load a save, return to the menu, load a *different* save with a different balance, and the first `update` tick computes `delta = new_money - previous_session_money` and books the entire difference as session gain or spend. Since `zone_economy_loot.script:5–8` positions this data as the instrument for characterising the economy before takeover, a large phantom transaction at every session boundary is a direct threat to the measurement. Same root cause as bug **#3**; `accum` (:22) has the same shape.

**L26 — `on_npc_death`/`on_item_take` ignore their arguments** (:28, :32), counting only. Fine for a counter, but it means loot *content* is not being characterised — and content is what §7.6's despawner loot-loss question actually needs. The file's own framing at :6–8 ("the first thing this data will quantify") overstates what the current counters can show.

---

## 15. `zone_economy_stash.script` (16 lines)

| Function | Line | Params | Behavior |
|---|---|---|---|
| `zone_economy_stash.init` | 15 | — | Empty |

### Findings

A deliberate empty policy-slot placeholder, with a clear provenance header (:3–11) recording the F1.4 decision to keep base `treasure_manager`. It exists to satisfy the `SUBMODULE_NAMES` contract and to hold the architectural slot.

**L27 — an empty module that is nonetheless registered, inited, and iterated on every `actor_update` fan-out.** `zone_economy.on_update:35–37` checks `if m.update then` per sub-module per frame, so the cost is trivial. Worth noting only because the file has no behaviour to review: if the decision is durable, the module could be dropped from `SUBMODULE_NAMES` and the rationale kept as a comment there.

---

## 16. `zone_economy_trader.script` (26 lines)

| Function | Line | Params | Behavior |
|---|---|---|---|
| `zone_economy_trader.init` | 17 | — | Empty stub |
| `zone_economy_trader.on_trade` | 20 | `item, sell_bye, money` | Increments sold/bought, logs the trade |

### Findings

Signature matches the verified sender (`bind_stalker_ext.script:191`). The `item and item:section() or "?"` guard at :21 is correct.

**L28 — `session` (:15) is never reset**, same class as M13.

**L29 — the header describes work that lives outside these scripts.** :4–9 states the trader strip is realised through `configs\items\trade\*.ltx` repointing `buy_supplies` to `[zone_trader_supplies]` in `presets\zone_trade_stock.ltx`. That is config territory and I did not verify it — flagging for whoever audits configs, since **`zone_trader_supplies` and `zone_trade_stock.ltx` are not among the four authoritative §5.4 files**, which is a fifth and sixth ZONE-owned tuning surface. **[unconfirmed]** — needs cross-checking against the config assessment.

**L30 — `init` (:17) is an empty stub.**

---

## Cross-cutting

### Architecture conformance (§5)

| Rule | Status | Evidence |
|---|---|---|
| **R1** — one `zone_*` namespace per file, no bare globals | ✅ Pass | All 16 declare `zone_x = zone_x or {}` matching filename. Only bare global in the whole tree is `ZONE_MODULES` (`zone_manifest.script:14`), which §5.2 mandates. Only bare global functions are the two `on_game_start` engine entry points (`zone_manifest.script:79`, `zone_events.script:74`), both whitelisted. |
| **R2** — only `zone_events` calls `RegisterScriptCallback` | ✅ Pass | Exactly one call site tree-wide: `zone_events.script:77`. All 27 subscriptions across 7 files go through `zone_events.subscribe` with explicit priorities. |
| **R3** — modules registered in the manifest; sub-files are not | ✅ Pass | 10 module ids registered; the 10 sub-files (`zone_survival_*` ×5, `zone_economy_*` ×5) are correctly absent and loaded by their owning module. |
| **§5.4** — tuning in the 4 authoritative `.ltx`, read via `zone_config` | ⚠️ Partial | `zone_economy_registry.script:32` reads `items\settings\craft.ltx` via raw `ini_file` (documented, temporary — L20). `zone_economy_trader.script:4–9` describes two further ZONE-owned config files outside the four (L29). Reads of `ini_sys` for *item definitions* (`zone_survival_needs.script:53–54`, `zone_economy_registry.script:63`) are legitimate and not tuning. |

R1–R3 conformance is real, not just linter-satisfying. The §5.4 drift is the one to watch, and both instances are already flagged in-file as fork-assembly work.

### Config keys expected (for the `.ltx` audit)

Not verified against the files themselves — listed so the config reviewer can confirm each exists, since a missing key silently falls through to the hardcoded default:

- `zone_balance.ltx`: `[survival] active`; `[economy] active`; `[survival_needs]` ×12; `[survival_medical]` ×8; `[survival_radiation]` ×3; `[survival_environment]` ×2; `[survival_hud] shadow_log_period`; `[economy_loot] money_tick_seconds`
- Referenced by `zone_mcm` `SPEC` but owned elsewhere: `zone_alife.ltx [alife] active`, `[alife_census] period_seconds`; `zone_weapons.ltx [weapons] active`; `zone_ui.ltx [hud] enabled`, `[inventory] enabled`

One key is read and then never used: `[survival_radiation] cough_threshold` (M8).

### Dead code rollup

Confirmed by whole-directory grep. Zero external call sites:

| Symbol | Line | Note |
|---|---|---|
| `zone_utils.round` | `zone_utils.script:43` | Never called |
| `zone_events.unsubscribe` | `zone_events.script:50` | Never called |
| `zone_config.clear_overrides` | `zone_config.script:35` | Never called; no `_ini` equivalent exists |
| `zone_survival_needs.get_satiety` | `zone_survival_needs.script:45` | HUD reads `c:GetSatiety()` directly |
| `zone_economy_registry.parts_for` | `zone_economy_registry.script:62` | Never called |
| `zone_economy_crafting.craft` | `zone_economy_crafting.script:47` | Superseded by `execute_resolved` |
| `zone_economy_crafting.can_craft` | `:27` | Reached only via `craft` |
| `zone_economy_crafting.count_in_inventory` | `:16` | Reached only via `can_craft` |
| `zone_economy_registry.recipes_for` | `zone_economy_registry.script:57` | Reached only via `can_craft` |
| `actor_before_hit` bridge | `zone_events.script:25` | Registered engine callback, zero subscribers |

Empty stubs: `zone_economy_crafting.init:12`, `zone_economy_trader.init:17`, `zone_economy_stash.init:15`.

Inert-by-design plumbing: `zone_economy.on_save`/`on_load` (no economy sub-module implements either hook — M9).

The registry→`can_craft`→`craft` subgraph is the notable one: it is not merely unused, it is the *validation-free* home of bug **#1**, and it is scheduled to become the authoritative crafting path.

### Bugs worth senior review, by severity

**1. `craft.ltx` field 1 is the toolkit tier, not a result count.** `zone_economy_registry.script:22` binds `fields[1]` to `count`. The authoritative reader in this same repo, `ui_workshop.script:1673`, binds it to `tool`. Two effects: `zone_economy_crafting.craft:72–74` would spawn up to 4 copies of tier-3/4 results, and the toolkit requirement is dropped from ZONE's model entirely, so `can_craft` reports craftable regardless of workbench tier. Contained today only because the whole chain is dead code — and it is explicitly slated to become the `zone_crafting.ltx` loader at fork assembly. *Fix before flip, not at flip.*

**2. The MCM live-reconfiguration contract is unimplemented for every domain.** `zone_config.script:20–24` promises modules re-read on `config_changed`. `zone_mcm.script:74` dispatches it; `zone_inventory.script:348` is the only subscriber tree-wide. `zone_survival._active` (`zone_survival.script:70`), `zone_economy._active` (`zone_economy.script:61`) and all ~28 sub-module `cfg` values are read once at init. Every `*_active` switch in `zone_mcm.script`'s `SPEC` is therefore a dead control that appears to work and persists across sessions. *Either subscribe the domains or make `is_active()` read through `zone_config` on demand.*

**3. Cross-session state bleed: 3 of 4 stateful survival sub-modules never reset.** `zone_survival_medical.init:65` calls `reset_limbs()`. `zone_survival_needs`, `_radiation`, and `_environment` have no equivalent, so `thirst`/`sleep`/`peak_exposure`/`wetness` — plus `game_sec_accum_*`, `pwr_chk`, `zone_economy_loot.last_money`, and the `session` counter tables — carry over from a previous playthrough into a **new game**, which never fires `load_state` (`alife_storage_manager.script:253–256` returns early when no `.scoc` exists). The asymmetry with medical suggests oversight rather than intent. Scope depends on VM lifetime across sessions (L2, **[unconfirmed]**), but the new-game case holds regardless.

**4. Thirst-on-sleep accrues at double GAMMA's rate.** `zone_survival_needs.script:29` defaults `thirst_sleep_per_hour = 600`; GAMMA applies `hours*((in_hour or 600)/2)` = 300/hr (`actor_status_thirst.script:145`). An 8-hour sleep costs 4,800 vs 2,400, crossing `penalty_threshold` (4000) from rested. The other 11 constants in the file match GAMMA exactly, so this is an isolated misread of `in_hour` at its declaration rather than its use site.

**5. Needs advance on frame-accumulated time, not game time.** `zone_survival_needs.script:77` uses `dt * level.get_time_factor()` accumulated per frame; GAMMA uses `game.get_game_time():diffSec(last_chk)` (`actor_status_thirst.script:173/197`). ZONE systematically under-accrues across sleep, level transitions, loading, and scripted time skips, and is frame-pacing sensitive. Compounds with **#4** (opposite sign) and L11 (same sign), making the shadow-vs-live comparison hard to interpret. *A game-time checkpoint removes the whole class.*

**6. Sub-module `init()` is unprotected, defeating the manifest's fault isolation.** `zone_survival.script:74` and `zone_economy.script:66` call `m.init()` bare. A throw aborts the enclosing `init()` before its `zone_events.subscribe` block, silently leaving the domain with **zero event wiring**. `zone_economy_registry.init` — unguarded file I/O, no nil check on the ini handle (L21) — runs first in the economy list. *Wrap in the same `pcall` the manifest already uses.*

**7. Broken-arm camera effector is issued every frame.** `zone_survival_medical.script:151` calls `apply_arm_sway` from `apply` with no cooldown, unlike the 100 ms gate used for the analogous drain in `zone_survival_needs.apply:102–103`. Active-mode only. The `broken_arm_sway_ok` self-disable likely never trips, since a missing `.anm` typically fails engine-side rather than raising a Lua error (M6, **[unconfirmed]**).

**8. `ui_workshop`'s delegation lacks the fallback its sibling has.** `ui_workshop.script:2056` calls `zone_economy_crafting.execute_resolved` unguarded, while `death_manager.script:260–263` guards the equivalent F1 takeover and falls back to the base spawn. Low practical risk (the namespace table exists at file-load regardless of `init` success), but the two takeover points should follow one policy.

**9. Sleep is modelled everywhere and penalized nowhere.** `zone_survival_needs.apply:99–109` gates only on thirst. GAMMA drains power past `start_blur_2` on the sleep side too (`actor_status_sleep.script:210–214`), plus blur and forced sleep past 9000. At ownership flip, sleep becomes a cosmetic number on the HUD and in the inventory panel.

**10. Leg speed caps are compared against squared magnitude.** `zone_survival_medical.script:142–145` tests `speed2 > cap` where `cap` is `leg_run_speed_cap` (30) / `leg_walk_speed_cap` (10). Effective thresholds are √30 ≈ 5.5 and √10 ≈ 3.2 m/s. Possibly intentional, but the config key names promise plain speed and will mislead anyone tuning `zone_balance.ltx`.

**11. `last_money` produces a phantom transaction at every session boundary.** `zone_economy_loot.script:21` is `nil`-seeded once and never reset, so the first tick after loading a different save books the whole balance difference as gain or spend — directly into the dataset the module exists to produce. Subset of **#3**, called out separately because it corrupts a measurement rather than gameplay.

**12. The registry parser is looser than the runtime reader it replaces.** `zone_economy_registry.script:38–48` skips both validations `ui_workshop.script:1667–1669` performs (result section must exist; field count must be exactly 6/8/10). A malformed recipe becomes silently wrong data instead of a `printe`. A consolidation tool should be stricter than the runtime, not looser.

**13. `actor_before_hit` is a live engine registration with no subscriber**, advertised at `zone_events.script:25` as cancel-capable. Cancellation works only via `flags.ret_value = false` (by-reference mutation, `_g.script:1218–1220`); a handler that `return false`s is silently ignored because `dispatch:58–67` discards return values. Document on the bridge line or remove until needed.

**14. Documentation defects that will mislead a future reader.** `zone_events.script:35` cites `ui_pda_radio_tab.script:717` as the `on_key_release` *sender* when it is a registrant (real sender: `bind_stalker_ext.script:263`). `zone_economy_registry.script:5` describes an `xx_` 3-character prefix when the real one is `x_` and the code correctly strips 2. Both are in "verified against base" comments, which is where wrong notes do the most damage.

**15. Housekeeping.** `[survival_radiation] cough_threshold` read and unused (M8); `zone_config._ini` cached for process lifetime with no invalidation and a dead `clear_overrides` (L7); `zone_economy` writes an empty `zone_economy` key into every save (M9); `zone_survival_hud.script:26` uses bare `pairs` on a table that `zone_inventory.script:51` iterates with `sorted_keys`, making a diagnostic meant for diffing non-reproducible (L16); `zone_survival_radiation.apply` takes `(actor, dt)` against the `(dt, actor)` convention used by every other sub-module (§8).

### Closing assessment

The core four files are good work and the contract they implement is real: R1–R3 hold mechanically and in spirit, the dispatcher is genuinely deterministic, module-level fault isolation is correct, and the `_G.load` fall-through — the single nastiest trap in this engine's namespace model — was found in the field and fixed correctly in both domains.

The defects cluster in one place: **the boundary between ZONE's model and the external data it reads.** Bug #1 misreads a config schema, #4 misreads a constant's use site, #5 substitutes a different clock, #2 breaks the read path from MCM, #3 fails to clear state between sessions, and #6 removes the safety net around the one sub-module that does file I/O. Every one of these is invisible in shadow mode, and every one becomes a live gameplay defect at the ownership flip. Since shadow mode's entire justification is validating the model against GAMMA before the flip, #4 and #5 deserve priority beyond their raw severity — they are errors *in the measuring instrument*, and they push in opposite directions, so the current shadow logs cannot be trusted to reveal the others.
