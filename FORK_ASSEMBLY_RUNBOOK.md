# Z.O.N.E Fork-Assembly Runbook

Status: 2026-06-14. The plan for the project's biggest single step — the
transition from **shadow-mode-inside-GAMMA** to a **standalone Z.O.N.E build**.
Not a numbered §11 phase; it sits between Phase 8 (assets) and Phase 9
(installer), and Phase 9 is most likely its packaging *vehicle*.

Compiled from the per-phase "owed at fork assembly" notes logged across the
project (`measurements/RESULTS.md`).

---

## 0. What fork assembly *is*

Everything built so far runs in **shadow/parallel** mode: ZONE scripts observe
and model the live game alongside GAMMA, gated `active=false`; the owned
inventory runs *beside* `ui_inventory`, not instead of it. Nothing GAMMA does
has been removed — ZONE has been *validated against* it.

**Fork assembly flips that:** a standalone `gamedata` where the owned modules
are the real implementation, GAMMA's replaced scripts are **omitted** (not
disabled in place — ZONE is a fork, §10.2), the four domain `active` flags are
true, and the build boots and plays **without GAMMA underneath**.

The shadow logs that proved each module matches GAMMA's behaviour **are the
acceptance spec** for its flip — the work was always building toward this.

---

## 1. The keystone: `itms_manager`

One fact orders the whole sequence. `itms_manager` (the ~50k-line item router in
mod 184, shipped alongside `zzz_player_injuries`) is what **survival** (medical
items), **economy** (craft/loot/trade), and item flow generally entangle with. A
clean in-GAMMA `active` flip was always impossible because of it (§3.2, §4.2).

So **economy is the keystone flip** — ZONE's item routing (`zone_economy` taking
over craft/loot/trade/use) must land first, because survival's active mode
(medical-item routing) and the inventory's item actions depend on it. Get the
item-routing spine right and the rest follows; get it wrong and nothing works.

---

## 2. Preconditions (do not start until all true)

- **Phase 8 closed** — curated textures (grinding), models (10-cull done),
  sounds (normalised) all assembled into deployable ZONE asset mods.
- **Engine fork stable** — DX12 native-DDS loader proven (✓), cfg_save async
  (✓), present-path hardening (✓); no open HIGH engine items.
- **Every domain module shadow-validated** — survival/economy/alife/weapons all
  have green shadow logs (✓, per their phase closures).
- **A throwaway test save on a fresh start** — flips are validated on a *new*
  game, never the live shadow save (cutting GAMMA scripts mid-save = crash trap).
- **Branch/snapshot the GAMMA profile** before any cut — `/cull`-recorded, so
  every omission is reversible.

---

## 3. Assembly model

The standalone ZONE `gamedata` = **base Anomaly** (the unmodified substrate ZONE
forks) **+ owned ZONE scripts/configs** (the `zone_*` modules, the adopted
`ui_inventory` + mode sub-files, `zone_mcm`, the MCM core) **+ curated kept
assets** (Phase 8 textures/models/sounds, the KEEP-tier weapon mods' content)
**+ the engine fork**. GAMMA's *replaced* scripts are simply absent.

What stays from GAMMA (engine-stable / kept): `utils_ui` cell classes (§18.9),
the MCM core (RavenAscendant), the adopted `ui_inventory` stack, the KEEP-tier
weapon model/anim/sound set, the curated textures. What goes: the domain script
piles ZONE replaced (survival/economy/alife/weapons systems), the UI override
war, the 209 culled mods.

---

## 4. The ordered flip sequence

Each step: **omit** GAMMA scripts → **flip** `active` / route owned → **validate**
against the shadow spec on a fresh save. Stop and fix before the next step.

### Step F0 — Foundation boot
Assemble the standalone skeleton (base + owned + engine, modules still
`active=false`). **Validate:** boots, `N/N modules initialised`, shadow logs
identical to in-GAMMA. Proves the standalone wiring before any behavioural flip.

### Step F1 — Economy / item-routing keystone  ⚠ highest risk
Flip `zone_economy active=true`; omit GAMMA's economy/itms_manager-coupled
scripts. **Owed:** death-loot spawner (`zone_economy.death_loot` replacing the
5-mod patch chain), despawner loot-loss integration, stash population, trader
config, the craft flow taking over from itms_manager. **Validate:** craft, loot
a corpse, trade, use an item — money-delta logs match the shadow captures.

### Step F2 — Survival  (depends on F1's item routing)
Flip `zone_survival active=true`; omit `zzz_player_injuries` + GAMMA survival.
**Owed:** medical-item routing (now available from F1), thirst/sleep restore
hooks, hit→limb-model routing, the penalty/effects pipeline + HUD widgets, the
`apply()` drain bodies. **Validate:** the GAMMA-exact needs/medical/radiation
model now *drives* (not just observes) — drain past threshold, limb damage, med
use all behave as the shadow model predicted.

### Step F3 — A-Life
Flip `zone_alife active=true`. **Owed:** population-control rewrite (ZCP
consolidation), `spawn_config` from the census data, combat_ai sub-schemes,
Pulse/anomaly-field placement port. **Validate:** census numbers hold, spawns
populate, faction relations from the dumped matrix.

### Step F4 — Weapons  (lowest risk)
Flip `zone_weapons active=true`; `zone_weapons.ltx` overrides authoritative.
**Owed:** route weapon callbacks through `zone_events` (SURVEY_14 §14.15),
upgrade-config collapse (138 → one). **Validate:** ballistics/degradation match
the shadow registry; jams on the measured curve.

### Step F5 — UI ownership
`zone_inventory` *replaces* `ui_inventory` (it's already adopted/owned — this is
the flip from parallel-dev-window to the real menu); fold the status panel in
(GAMMA UI already reads `actor_status_*` → a rewire to `zone_survival`, not new
UI); the PDA tab registry (`zone_ui.register_tab`, SURVEY_18) replaces the
hardcoded dispatch; the map marker-mod **cull**; the main-menu visual identity
(§4.6, asset/layout). **Validate:** inventory/loot/trade/repair, PDA tabs, map,
menu all on owned definitions.

### Step F6 — Asset integration
Deploy the Phase 8 curated textures/models/sounds into the standalone (the
packaging tool builds the `ZONE Textures` mod; the KEEP weapon set; normalised
sounds). **Validate:** world renders crisp through the native loader, weapons on
the curated set, sounds level-consistent.

---

## 5. Validation strategy

- **The shadow logs are the oracle.** Each module spent its phase proving its
  model matches GAMMA's live behaviour; the flip is correct when the *active*
  module reproduces those same numbers now that it's driving.
- **Fresh save per flip** — never the shadow save.
- **Incremental** — one system flipped and played before the next; a regression
  is isolated to the last flip, not buried under five.
- **The frametime protocol** (`TEST_SCENARIO.md`) re-run at the end against the
  Phase-1 Rostok anchor band — the fork should *beat* it (fewer scripts, owned
  pipeline).

---

## 6. Full owed-items inventory (by origin phase)

| Phase | Owed at assembly |
|---|---|
| 3 survival | medical-item routing, thirst/sleep restore hooks, hit→limb routing, penalty/effects pipeline, HUD widgets, `apply()` drain bodies |
| 4 economy | death-loot spawner (5-mod chain), despawner loot-loss, stash population, trader config, craft-flow takeover from itms_manager |
| 5 alife | population-control rewrite (ZCP), `spawn_config` from census, combat_ai sub-schemes, Pulse/field placement |
| 6 weapons | weapon callbacks → `zone_events`, upgrade-config collapse (138→1) |
| 7 UI | `zone_inventory`→`ui_inventory`, four `active` flags, status-panel fold-in, map marker cull, PDA tab registry, adopt-and-trim culled-mod shims, main-menu identity |
| 8 assets | deploy curated textures/models/sounds into standalone |
| cross | the four domain `active` flags flip true (gated, MCM-exposed today) |

---

## 7. Relationship to Phase 9 (installer)

Phase 9's Rust installer/toolchain is the natural **packaging vehicle** for the
assembled fork: it takes the standalone `gamedata` + engine fork + curated assets
and produces the distributable ZONE build. Fork assembly is the *content*; Phase
9 is the *delivery*. They're sequential — assemble and validate the fork first,
then wrap it.

---

## 8. Out of scope for the fork (later)

- **Vulkan backend** — parallel/paused, off critical path.
- **Co-op (Phases 10–11)** — gated on 1–9 *stable*; the clean owned-module API
  surface this runbook produces is exactly what makes co-op tractable.
