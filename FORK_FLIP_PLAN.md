# Z.O.N.E Fork — Flip Execution Plan (F1–F6)

Status: 2026-06-19. The **build-level breakdown** of the runbook's flip sequence
(`FORK_ASSEMBLY_RUNBOOK.md` §4). The runbook says *what* each step flips and its
acceptance spec; this says *what code/config to write*, grounded in the actual
current state of each `zone_*` module. Companion to the runbook (sequence/spec)
and `FORK_KEEPOMIT.md` (per-domain OMIT lists).

> **Planning sweep authored while DX12 render was just unblocked and F1.1 (craft
> takeover) had landed.** Reflects the modules as they exist in
> `gamedata/scripts` on 2026-06-19.

---

## 0. The pattern every flip shares (read once)

Four facts make the flips smaller than they look:

1. **The modules are already built in shadow.** Each `zone_<domain>` has its
   sub-files, a fan-out `on_update`, a single save/load envelope, and event
   subscriptions — all live today, gated by `is_active()` reading
   `[<domain>] active` in `zone_balance.ltx` (weapons/alife read their own ltx).
   Many `apply()`/drive bodies are **already written** (e.g.
   `zone_survival_needs.apply()` is the full GAMMA deprivation drain). The flip
   exposes them; it rarely writes them from zero.

2. **Events ride base Anomaly, not GAMMA.** `zone_events.script` bridges 15
   *base* engine callbacks (verified senders: `bind_stalker_ext`, `xr_motivator`,
   `ui_sleep_dialog`, `alife_storage_manager`, …). Omitting GAMMA scripts does
   **not** starve ZONE of events — `actor_update`, `item_use`, `npc_death`,
   `actor_trade`, `actor_hit`, `weapon_fired/jammed`, `save/load_state` all keep
   firing. This is *the* enabler.

3. **Adopt-and-trim for legacy UI/exec files.** Where ZONE must *own* a base
   file's behaviour (the craft UI, the loot spawner), we copy the base file into
   `gamedata/scripts`, add an `ADOPTED` provenance header, add it to the linter's
   `ADOPTED` list (callback-exempt), and surgically reroute the one seam through
   the owned module. Precedent: `ui_inventory` (Phase 7), `ui_workshop` (F1.1).

4. **Shadow-safe seams.** When an adopted file deploys to *both* the GAMMA shadow
   profile and the fork profile (ZONE Core ships to both), the rerouted operation
   must be **mechanically identical to base** so `active=false` (GAMMA) is
   unchanged and `active=true` (fork) only adds ZONE accounting. F1.1's
   `execute_resolved()` is the template.

**The per-step loop** (runbook §4, never skip): *omit* GAMMA scripts from the
fork profile → *fill owed gaps* + flip `active` → *validate on a FRESH save*
(never the shadow save) → frametime sanity → **stop and fix before the next
step.** Both gates (`script_linter.exe` + `script_check.ps1`) before every
deploy; keep `B:\Z.O.N.E\gamedata` and the `ZONE Core` MO2 mod in sync.

**Validation oracle:** the shadow logs each module already emits. A flip is
correct when the *active* module reproduces the same numbers it logged while only
observing.

---

## F1 — Economy / item-routing keystone ⚠ highest risk

The keystone: survival's medical-item routing (F2) and the inventory's item
actions ride on F1's item spine. Five builds; **F1.1 done.** Architecture
decision (2026-06-19, Mutt): **full takeover** — `zone_economy` owns
craft/loot/trade/use, base `itms_manager` craft path bypassed.

Current module state: `zone_economy` (fan-out + save/load), `_registry`
(parses `craft.ltx` → recipe table — schema matches base, re-grounds free),
`_crafting` (`craft()` section-API + now `execute_resolved()`), `_loot`
(observes deaths/pickups/money), `_trader` (observes trades), `_stash` (empty).

### F1.1 — Craft takeover ✅ DONE (2026-06-19, commit `beb9dd2`)
Adopted `ui_workshop` → `UIWorkshopCraft:Craft()` delegates its resolved
selection to `zone_economy_crafting.execute_resolved()`. Registry re-grounds to
base `craft.ltx` free. Shadow-safe. Gates green, deployed.
**Pending:** in-game smoke-test (craft on GAMMA = unchanged; fork-active = logs
`economy craft (owned)`). Full validation at F1.5.

### F1.2 — Death-loot spawner  (next)
- **Now:** `zone_economy_loot` only *counts* `npc_death`/`item_take` and tracks
  money delta. No spawning.
- **Owed:** own corpse-loot generation — base `death_manager.create_release_item`
  (`death_manager.script:177`, 886-line file) reads `death_ini` community/rank
  drop tables, spawns ammo + cosmetics + community items. Replaces GAMMA's 5-mod
  patch chain (SURVEY_07 §7.7). Plus the **despawner loot-loss** fix
  (`grok_dynamic_despawner` bypasses `death_manager`, §7.6) — shadow loot data
  quantifies it.
- **Approach:** adopt-and-trim `death_manager` into the fork, route
  `create_release_item` through a `zone_economy_loot.spawn_corpse_loot(npc)` that
  the adopted file calls. Mechanically mirror base spawn; `is_active()` gates ZONE
  accounting + the despawner-safe path. Keep the community drop tables as config
  (candidate for `item_registry.ltx`).
- **Validate:** kill an NPC, loot the corpse — drop composition + money matches
  the shadow `economy money`/`npc_death` captures; corpse persists through a
  despawn cycle without dropping its loot.
- **Omit at flip:** `*Dynamic Loot`, NPC Loadouts/Loot Claim, Despawner Balance.

### F1.3 — Item-use routing spine  ✅ RESCOPED (2026-06-19): spine already exists
**Original plan (neuter base `itms_manager`) was a misread and is dropped.**
Investigation findings:
- Base `itms_manager` is **1533 lines** (the runbook's "~50k" was GAMMA's BHS
  extension, not base). Its `actor_on_item_use/take/drop/before_use` bodies do
  **essential base item plumbing** — chocolate→chocolate_p, bolts packs, empty
  syringes, item combination, multi-use discharge, deployable mgun, watch,
  explosive barrels. ZONE does *not* reimplement these; neutering them would
  **break base item behaviour**. The §5 "one registrar" rule governs ZONE's own
  scripts, not base Anomaly's.
- `zone_events` already bridges base `actor_on_item_use` → `item_use`, and
  `zone_survival` already subscribes. `RegisterScriptCallback` is additive, so
  base `itms_manager` and `zone_events` **coexist** — base does item plumbing,
  ZONE gets the event. No double-routing. **The spine has worked since F0.**
- The keystone entanglement (runbook §1) was GAMMA's BHS `itms_manager` extension
  (mod 184) double-processing medical items. On the fork **that's omitted** — so
  the conflict resolves *by omission*. F2 survival's medical routing rides the
  confirmed `item_use` spine when it flips.
- Base `itms_manager` deps are all base (`actor_effects`, `txr_routes`,
  `ui_debug_weather`, `utils_item`) — no GAMMA-only refs; clean on the fork.

**Actual F1.3 deliverable (small):** *settle + verify*, not build.
- **Decision:** fork's `itms_manager` = **pure base** (omit all 3 GAMMA
  overrides: BHS 184, "Starter items not broken", "Ammo Parts on Hover"). The
  starter-items / ammo-hover tweaks are minor QoL — revisit in polish.
- ZONE does **not** adopt `itms_manager` — owning 1533 lines of base item
  plumbing buys structural ownership with ~zero policy benefit (gold-plating).
  "Full takeover" = ZONE owns economy *policy* (craft/loot/trade — done/doing)
  and rides base for item-use plumbing; the medical-routing *policy* is
  zone_survival's (F2), riding the confirmed event spine.
- **F2 is therefore unblocked now** — no F1.3 build gates it.
- **Validate (at F1.5/F2):** use medkit/food/drink — `item_use` reaches ZONE,
  base plumbing (syringes/combination) still works, no double-processing.

### F1.4 — Trader config + stash population  ✅ DONE (2026-06-19)
Both turned out config-centric (like F1.3): base substrate runs clean on the
fork; the work is balance/design, decided with Mutt.
- **Stash → base behaviour, KEEP** (Mutt: "procedural + keep unique stashes").
  Base `treasure_manager` (778 lines) is fully config-driven by
  `treasure_manager.ltx` and already does procedural tier/kind/weight population;
  GAMMA's stash mods are omitted. ZONE ships **no** stash override;
  `zone_economy_stash` owns the policy slot + observes. Content/rarity tuning is a
  later pass if wanted.
- **Trader → stripped to consumables/ammo/parts** (Mutt's call). Realised as
  ZONE-authoritative trade config: `configs\items\trade\*.ltx` (33 files) repoint
  every trader's `buy_supplies` to `[zone_trader_supplies]`
  (`presets\zone_trade_stock.ltx` — consumables/meds/ammo/parts). The buy side
  (`trade_*_buy`) is **untouched**, so looted gear still sells → loot→money holds.
  Pricing = base coefficients (GAMMA-adjacent); per-item tuning toward the shadow
  captures deferred. `zone_economy_trader` keeps observing `actor_trade` — its
  money-delta log is the F1.5 trade oracle.
- **Validate (at F1.5, in-game):** traders stock only consumables/ammo/parts,
  you can still sell looted gear, stashes roll procedurally. Orphaned base
  `[supplies_N]` sections are harmless dead config (trim later).
- **GAMMA-profile note:** the ZONE trade configs shadow GAMMA's on the shared
  ZONE Core, so the GAMMA profile also shows stripped traders (same accepted
  divergence as loot; fork is the target).
- **Omit at flip:** Economy* pricing mods, Stash Overhaul stack, Rare Stashes
  Balance, Lottery, Streamlined/Upgrades pricing.

### F1.5 — Flip `[economy] active = true` + validate (capstone)
Set the flag; omit the full economy OMIT set (`FORK_KEEPOMIT.md`). On a **fresh
save**: craft / loot a corpse / trade / use an item — every money-delta and item
flow matches the shadow captures. Log `mode=ACTIVE`. Update `RESULTS.md`.

---

## F2 — Survival  (depends on F1's item routing)

Current state: **the most-built domain.** `zone_survival` fan-out + envelope;
`_needs` (full GAMMA thirst/sleep model **+ `apply()` deprivation drain already
written**), `_medical` (6-limb BHS attribution from `actor_on_hit`, save/load —
`update()` regen/penalty is the stub), `_radiation`, `_environment`, `_hud`
(shadow digest).

- **Owed (runbook §6):**
  - **Medical-item routing** — now available from F1.3; wire medkits/bandages to
    limb-pool restore (the `_medical.update` regen/penalty body).
  - **Thirst/sleep restore hooks** — `on_item_use`/`on_sleep` already mutate the
    model; active mode just needs the engine-apply (already in `_needs.apply()`).
  - **Hit → limb-model routing** — attribution exists; active mode applies limb
    penalties (movement/aim/bleed) to the actor.
  - **Penalty/effects pipeline + HUD widgets** — `_hud` is a shadow digest; build
    the real status output (per Phase 7: **no bars** — status on the inventory
    screen, ambient audio signals; detector-style world-space readout is the
    sanctioned path). Fold into the inventory status panel (ties to F5).
  - **`apply()` drain bodies** — needs is done; medical/radiation/environment
    `apply()` bodies are the remaining writes.
- **Approach:** flip `[survival] active=true`; the gated `apply()` calls light up.
  Fill the medical/radiation/environment apply bodies mirroring their shadow
  models. The hard part is the medical penalty pipeline (limb → actor effects).
- **Validate:** drain a need past threshold → the measured drain fires; take limb
  damage → penalty + heal with a medkit; radiation curve matches
  `damage_k * rad^damage_exp`.
- **Omit at flip:** `zzz_player_injuries` (5,986 lines), Body Health System
  (GBOOBS 184), Radiation Effects/Dynamic Areas, Psy rework/Fields, Sleep Balance,
  Immersive Sleep, Campfire regens.

---

## F3 — A-Life

Current state: **thinnest domain — mostly observational.** `zone_alife` fan-out;
`_simulation` (periodic `sim_board` **census only** — squad/NPC counts by
faction + session kills), `_combat` (~31 lines), `_relations` (~34 lines, the
dumped matrix), `_anomaly_fields` (~21 lines, stub).

- **Owed (runbook §6):**
  - **Population-control rewrite (ZCP consolidation)** — the census produced the
    empirical base; now write the actual density control (the real
    `simulation.script`).
  - **`spawn_config.ltx` from the census data** — replace hardcoded spawn tables
    with config tuned to the logged numbers (SURVEY_08).
  - **`combat_ai` sub-schemes** — threat response / squad / retreat logic.
  - **Pulse / anomaly-field placement port** — ZCP `bind_anomaly_field` dynamic
    field placement + the weather-triggered Pulse → `_anomaly_fields`.
- **Note:** `zone_anomalies` (Demonized DAO, mod 234) is a **separate** module
  (new anomaly types/artefacts), not part of `zone_alife`. Re-verify DAO against
  §5 namespace/callback rules before keeping (it's ~122 KB). Warfare = cut.
- **Approach:** this is the **most net-new code** of the flips — the shadow here
  was a measurement harness, not a parallel implementation. Build incrementally:
  spawn_config first (data), then population control, then combat sub-schemes,
  then field placement. Consider sub-steps F3.1–F3.4 when reached.

**Decisions (Mutt 2026-06-19):** (1) **Port ZCP dynamic A-Life** — the full
net-new build, A-Life as ZONE's differentiator. (2) **Survey DAO first**, then
decide `zone_anomalies` keep/cut.

**Reality discovered:** the 4 alife sub-modules are **observation-only** (census/
count/dump/detect) — no `apply()` bodies, so flipping `[alife] active` does
nothing today; F3 is genuinely net-new. **ZCP is ~12k lines overriding core
engine A-Life** (smart_terrain 60KB, sim_squad 49KB, sim_board, smr_* family).
`SURVEY_08_ZCP.md` already maps it — the authoritative port guide. Port scope
(per §8.7), all into `zone_alife` except where noted:
- **F3.1 relations** ✅ DONE — base behaviour, KEEP. Base
  `game_relations.ltx [communities_relations]` IS the single authoritative table
  on the fork (Fluid Relations 223 / Killing Friends / game_relations overrides
  all omitted — spreading gone by omission). Relations unchanged from base, so no
  ZONE override shipped; `zone_alife_relations` owns the slot + dumps the matrix
  for verification. Same pattern as F1.3/F1.4.
- **F3.2 spawn templates** → `zone_alife.ltx`: ZCP per-level weighted mutant
  tables (the hardcoded `mutant_spawn_per_level` → config) + spawn groups.
- **F3.3 population control** (smr_pop) → hook `simulation_board:fill_start_position`
  (§8.5 flow) → `zone_alife` population/faction/squad logic + respawn control.
  Hook the callback, don't fork `smart_terrain` wholesale.
- **F3.4 combat sub-schemes** (SURVEY_17 6-scheme + zone_events dispatch).
- **F3.5 anomaly fields + Pulse** (bind_anomaly_field) → `zone_alife_anomaly_fields`:
  spawn fields from config, shuffle on emissions, The Pulse. **Plus harvest from
  DAO** (decision below): type→artefact seeding + the per-level
  `hazardous_anomalies/regions/*.ltx` data + the emission-driven full-regeneration
  approach — all re-implemented §5-clean, surge hook via `zone_events`.
- **CUT:** civil war (smr_civil_war — not in ZONE design, §3.2).
- **Routed elsewhere:** smr_loot → `zone_economy` (≈F1.2), game_setup world items
  → `zone_economy`, bind_awr workshop → crafting.
- **DAO (mod 234) — DECIDED (Mutt 2026-06-19): harvest-into-F3.5, do NOT keep as a
  module.** Surveyed in `SURVEY_20`: DAO fails §5 (62 bare globals, ~20 direct
  callbacks, monkey-patch) and overlaps the ZCP field port. Harvest its two
  ZCP-absent ideas (type→artefact seeding, per-level region tables + regen
  approach) into F3.5; cut the rest (incl. bundled thirst/sleep, trader/loadout
  inject). `zone_anomalies` stays **reserved but empty**.
- **Validate:** census numbers hold post-flip, spawns populate to the configured
  density, faction relations from the dumped matrix, fields place + Pulse fires.
- **Omit at flip:** AI Rework, NPC Spawns, Mutants Overhaul, NPC Loadouts, Guards
  Spawner, Sin/Mutants Allies, ZCP, Warfare (already off), Killing Friends
  Goodwill, No-trade-with-random-stalkers.

---

## F4 — Weapons  (lowest risk)

Current state: `zone_weapons` fan-out; `_registry` (snapshots live ballistics
rows of touched weapons), `_degradation` (measures wear-per-shot + jam
conditions). Subscriptions ride base `weapon_fired`/`weapon_jammed`/`item_take`.

- **Owed (runbook §6):**
  - **`zone_weapons.ltx` authoritative** — the registry/degradation captures
    author the unified `ballistics.ltx` + `degradation.ltx`; flip makes them
    override-authoritative (the 138→1 upgrade-config collapse, SURVEY_14).
  - **Route weapon callbacks through `zone_events`** — already done structurally
    (subscriptions exist); the flip makes the configs drive.
- **Approach:** lowest risk — primarily a **config consolidation**, not new
  systems. Author the unified ltx from the shadow registry; flip
  `[weapons] active=true`; the configs become authoritative.
- **Validate:** ballistics/degradation match the shadow registry value-for-value;
  jams land on the measured curve.
- **Omit at flip:** GBOOBS Ballistics Overhaul (181–183), Enhanced Recoil, Guns
  Have No Condition, Guns easier cleaning, Detailed Weapon Stats, the 138 upgrade
  configs. **NB:** weapon *models/anims/sounds* are KEEP assets (F6) — only the
  ballistics/upgrade *config* is owned here. Weapon-model web is all-or-nothing
  (the `wpn_mk47_tcwp_snd_shoot` DLTX finding) — enable the full GAMMA weapon set
  minus the 10 culled bases as one coherent block, not a subset.

---

## F5 — UI ownership

Current state: `ui_inventory` **already adopted/owned** (Phase 7, the 4-mod stack
winner) and decoupled from omitted domain mods (the `grok_actor_damage_balancer`
/ `itms_manager` guards). `ui_workshop` adopted (F1.1). PDA taskboard tab adopted.

- **Owed (runbook §6):**
  - **`zone_inventory` *replaces* `ui_inventory`** — this is the flip from
    parallel-dev-window to *the* menu (it's already the adopted file; this is
    making it canonical, no longer running beside GAMMA's).
  - **Status-panel fold-in** — GAMMA UI already reads `actor_status_*`; rewire
    those reads to `zone_survival` (not new UI). Ties to F2's HUD widgets.
  - **PDA tab registry** (`zone_ui.register_tab`, SURVEY_18) replaces the
    hardcoded tab dispatch.
  - **Map marker-mod cull** + **main-menu visual identity** (§4.6 — asset/layout,
    deferred-polish territory; the new ZONE identity).
- **Approach:** mostly *promotion + rewire* of already-owned files, plus the
  map cull and main-menu identity (the latter overlaps deferred polish). The
  status-panel fold-in is the real integration with F2.
- **Validate:** inventory / loot / trade / repair, PDA tabs, map, menu all on
  owned definitions; status panel reads `zone_survival`.
- **Omit at flip:** Minimalist HUD, Better Stats Bar, status-bar mods, map marker
  mods. (UI *layout* XML / icons / fonts / MCM stay KEEP substrate.)

---

## F6 — Asset integration

Current state: **assets already built** (Phase 8) — `ZONE Textures` (8,220 BC7,
deployed), `ZONE Weapon Sounds` (5,160 normalised .ogg), weapon-model 10-cull
recorded. DX12 native-DDS loader proven (the SSAO fix today unblocked render).

- **Owed (runbook §6):** deploy the curated textures/models/sounds into the
  **standalone** profile (today they're in the GAMMA MO2 install). Bring in the
  KEEP-tier weapon model/anim set as the coherent block (F4 NB).
- **Approach:** largely a **packaging/profile** task — point the fork profile at
  the built ZONE asset mods + the KEEP weapon block. Overlaps Phase 9 (installer)
  as the packaging vehicle.
- **Validate:** world renders crisp through the native loader (✓ mechanism),
  weapons on the curated set, sounds level-consistent. Re-run the frametime
  protocol vs. the Phase-1 Rostok anchor — the fork should **beat** it.

---

## Cross-cutting

### Active-flag flips (the capstones)
`[survival] active`, `[economy] active` in `zone_balance.ltx`; `[weapons] active`
in `zone_weapons.ltx`; `[alife] active` in `zone_alife.ltx`. All `false` today
(MCM-exposed). Each flips at its step's capstone, **one at a time, fresh save
each**, so a regression is isolated to the last flip.

### The omit profile evolves per step
The fork profile (`zone_profile_f0_modlist.txt` → the F0-correct version) grows a
new OMIT batch each flip. Every omission is `/cull`-recorded and reversible.
`FORK_KEEPOMIT.md` holds the per-domain OMIT lists; this plan sequences when each
batch drops.

### Risk / dependency order (why this sequence)
```
F1 economy ─┬─> F2 survival (medical-item routing rides F1.3 spine)
            └─> F5 status panel (reads F2 survival)
F3 alife    (independent; most net-new code)
F4 weapons  (independent; lowest risk — config consolidation)
F6 assets   (independent; packaging — can land last or alongside)
```
F1 must be first (keystone). F2 strictly after F1.3. F3/F4/F6 are independent of
each other and of F2 — F4 is the safest "warm-up win" if a lower-risk step is
wanted between hard ones. F5 depends on F2 for the status panel.

### Open decisions to surface to Mutt (when reached)
- **F3 sub-stepping** — A-Life is the most net-new; likely wants its own F3.1–F3.4
  breakdown and possibly its own session.
- **`zone_anomalies` (DAO) keep/rewrite** — re-verify the 122 KB `drx_da_main`
  against §5 before committing (architecture caveat).
- **Main-menu identity (F5)** — overlaps deferred polish; decide whether it rides
  F5 or the later polish pass.
- **Weapon coherent-set timing (F4/F6)** — the full-GAMMA-minus-10 block is
  all-or-nothing; decide F4 (config) vs F6 (assets) landing order.
- **F6 vs Phase 9** — asset integration may fold into the installer packaging
  rather than a standalone step.

---

## Status board

| Step | State | Gate to next |
|---|---|---|
| F0 foundation | ✅ 10/10 modules boot standalone | — |
| F1.1 craft | ✅ built, deployed | smoke-test |
| F1.2 loot spawner | ✅ built, deployed | smoke-test |
| F1.3 use spine | ✅ rescoped — spine already exists (no build); itms_manager = pure base | F2 unblocked |
| F1.4 trader/stash | ✅ trader stripped (ZONE trade config); stash = base/keep | in-game check at F1.5 |
| F1.5 flip+validate | ✅ economy active=true (fork omits GAMMA economy stack) | in-game check |
| F2 survival | ✅ F2.1 penalties + F2.2 heal routing + F2.3 active=true | in-game check |
| F3 alife | ✅ active=true — F3.1 relations/F3.4 combat = base; F3.2/3.3 population engine; F3.5a anomaly fields (F3.5b Pulse + F3.5c artefacts = follow-ons) | **in-game validate (highest-risk: spawn replacement)** |
| F4 weapons | ✅ active=true — base ballistics/degradation/upgrades authoritative (GAMMA pile omitted); observe-only marker. Models = coherent-set (F4/F6) | — |
| F5 UI | ✅ done — adopted ui_inventory owned + status wired (limb/thirst/sleep); blank HUD + limb indicator; PDA tabs owned (strip+taskboard); minimap/map-markers culled; main-menu ZONE text identity. Deferred to polish: graphical body-diagram, full zone_inventory minimal-layout replacement, main-menu visual art | after F2 ✓ |
| F6 assets | ⏳ next (built, needs profile) | independent / Phase 9 |
