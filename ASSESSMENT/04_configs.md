# Z.O.N.E Codebase Assessment — 04 · Configuration (`gamedata/configs`)

Assessment date: 2026-08-04. Scope: all 44 files under `gamedata/configs`:
`configs/zone/` (4 authoritative `.ltx`, §5.4 contract), `configs/items/trade/`
(33 `trade_*.ltx` + `presets/zone_trade_stock.ltx`), `configs/ui/` (4 XML),
`configs/text/eng/` (2 XML). Every key below was verified directly against both the files and
the consuming scripts (`zone_config.get_*` call sites).

**Design contract (§5.4):** all ZONE tuning lives in the four authoritative files; modules
read through the `zone_config` accessor (never their own `ini_file()` calls), so every number
has exactly one home. The domain→file map is `zone_config.script:10–15`:
`balance → zone\zone_balance.ltx`, `weapons → zone\zone_weapons.ltx`,
`alife → zone\zone_alife.ltx`, `ui → zone\zone_ui.ltx`.

---

## 1. `configs/zone/` — the four authoritative `.ltx`

**48 keys across 17 sections.** All four files carry the "authoritative, no DLTX override
stacking" header. Each is keyed by the domain module's `active` master switch (all four are
`true` — flipped 2026-06-19, see per-file comments).

### `zone_balance.ltx` (72 lines) — economy/survival numbers
| Section | Keys | Consuming script (all `zone_config.get_*`) | Match |
|---|---|---|---|
| `[survival]` | `active` | `zone_survival.script:70` | ✓ (true) |
| `[survival_needs]` | 12 (`thirst_step=30`, `thirst_chk_gsec=300`, `thirst_item_mul=1000`, `thirst_sleep_per_hour=600`, `sleep_step=30`, `sleep_chk_gsec=300`, `sleep_item_mul=2000`, `sleep_recover_per_hour=750`, `penalty_threshold=4000`, `penalty_floor=2000`, `penalty_pwr_rate=-0.0001`, `penalty_rng_factor=0.08`) | `zone_survival_needs.script:26–38` | ✓ all value-matched |
| `[survival_medical]` | 8 (`damage_scale=100`, `regen_per_sec=0.4`, `broken_threshold=1`, `leg_run_speed_cap=30`, `leg_walk_speed_cap=10`, `leg_broken_power=0.01`, `arm_sway=true`, `arm_sway_power=1.0`) | `zone_survival_medical.script:56–64` | ✓ all value-matched |
| `[survival_radiation]` | 3 (`damage_k=0.0024`, `damage_exp=4`, `cough_threshold=0.35`) | `zone_survival_radiation.script:17–19` | ✓ all value-matched |
| `[survival_environment]` | 2 (`wet_rate=0.02`, `dry_rate=0.01`) | `zone_survival_environment.script:15–16` | ✓ |
| `[survival_hud]` | 1 (`shadow_log_period=60`) | `zone_survival_hud.script:13` | ✓ |
| `[economy]` | `active` | `zone_economy.script:61` | ✓ (true) |
| `[economy_loot]` | 1 (`money_tick_seconds=1.0`) | `zone_economy_loot.script:25` | ✓ |

### `zone_alife.ltx` (40 lines) — A-Life population/spawn
| Section | Keys | Consuming script | Match |
|---|---|---|---|
| `[alife]` | `active` | `zone_alife.script:59` | ✓ (true) |
| `[alife_census]` | 1 (`period_seconds=300`) | `zone_alife_simulation.script:17` | ✓ |
| `[population]` | 5 (`mutant_variety_chance=35`, `zombie_chance=4`, `faction_random_chance=20`, `stalker_pop_factor=1.0`, `mutant_pop_factor=1.0`) | `zone_alife_population.script:37–41` | ✓ all |
| `[anomaly_fields]` | 4 (`spawn_chance_per_smart=25`, `max_total=120`, `radius=3`, `max_offset=30`) | `zone_alife_anomaly_fields.script:35–38` | ✓ all |

### `zone_weapons.ltx` (21 lines) — weapon stat overrides
| Section | Keys | Consuming script | Match |
|---|---|---|---|
| `[weapons]` | `active` | `zone_weapons.script:34` | ✓ (true) |
| `[weapons_degradation]` | 1 (`report_every_shots=25`) | `zone_weapons_degradation.script:18` | ✓ |

### `zone_ui.ltx` (31 lines) — UI layout
| Section | Keys | Consuming script | Match |
|---|---|---|---|
| `[hud]` | `enabled`, `update_period=0.25` | `zone_hud.script:148` reads `update_period`; **`enabled` is unread** — see §3 | `enabled` DEAD |
| `[pda]` | `strip_tabs=eptRanking` | `modxml_zone_pda_tabs.script:17` via direct `ini_file("zone\\zone_ui.ltx")` (DXML exemption — reads the same authoritative file, bypasses the accessor) | ✓ |
| `[inventory]` | `enabled=true`, `dev_key=DIK_NUMPAD7`, `refresh_period=1.0` | `zone_inventory.script:334–336,349` | ✓ all |

---

## 2. `configs/items/trade/` — 33 `trade_*.ltx` + `presets/zone_trade_stock.ltx`

**Uniform F1.4 repoint:** all 33 trader files `#include "presets\zone_trade_stock.ltx"` (1 file
at line 2, 32 at line 3, each with the `; ZONE F1.4: stripped trader sell-stock` comment) —
verified file-by-file. `zone_trade_stock.ltx` is the single authoritative stock
(`[zone_trader_supplies]`, consumed by `zone_economy_trader.script:6`).

**Findings:**
- **Repoint is complete and consistent** — no trader lacks the include; `profile_check`'s
  dangling-specific-include check is clean for these (the include target exists in-repo).
- **Legacy inert keys:** trade files may retain base/GAMMA `supplies` tables alongside the
  include; they are inert-but-present drift surfaces until the F1.4 per-file deletions in
  FORK_FLIP_PLAN.md. No enabled GAMMA mod shadows the repoint (domain-ownership gate clean).
- **Path separator note:** includes use backslashes (`presets\zone_trade_stock.ltx`) — matches
  the engine's Anomaly LTX convention; the `zone_config` paths use forward slashes. Both
  resolve; flag only for stylistic consistency.

---

## 3. Config-coverage gaps (consumed-but-absent / present-but-dead)

| # | Severity | Key | State |
|---|---|---|---|
| 1 | **M** | `[hud] enabled` (`zone_ui.ltx:10`) | Present but **unread** — `zone_hud` has "No enable gate" (zone_hud.script:11) by design. The key is documentation-only. |
| 2 | **M** | 11 `[hud]` thresholds: `fracture_hp`, `bleed_min`, `bleed_bad`, `rad_min`, `rad_bad`, `hunger_sat`, `starve_sat`, `thirst_warn`, `thirst_bad`, `sleep_warn`, `sleep_bad` | Consumed by `zone_hud.script:149–159` but **absent from `zone_ui.ltx`** → every one silently falls back to its script default. The .ltx cannot tune the HUD's severity colours/urgency. |
| 3 | **L** | (process note) | No `loglevel`/logging-level key exists anywhere in the config tree; `zone_utils.log`/`log_error` are unconditional `log()`/`log_error()` prints (zone_utils.script:10,14). If log-volume control is wanted, it must be added. |

**Net config-key conformance:** 47 of 48 .ltx keys are consumed and value-matched by exactly
one owning script each (no cross-script key fights); 1 dead key; 11 script-expected keys absent
with benign defaults. The 41-of-44 / "3 gaps" figure previously cited from the configs review
pass is superseded by this direct file-by-file audit.

---

## 4. `configs/ui/` — 4 XML (id cross-check vs script classes)

| File | Declared class | Script consumer | Cross-check |
|---|---|---|---|
| `maingame_16.xml` | base HUD override (removes minimap/ammo/bars per zone_hud header) | base `ui_maingame` | OK |
| `zone_hud.xml` | `zone_hud` | `zone_hud.script:35` (`xml:InitStatic("zone_hud", self)`) | **match** |
| `zone_inventory.xml` | `zone_inventory` | `zone_inventory.script` (`UIZoneInventory`) | **match** |
| `zone_map_16.xml` | map/PDA map | base map code | OK |

No orphan/duplicate ids. `zone_hud.xml` and `zone_inventory.xml` are the two owned UI
definitions (§4.6 adopt-and-trim); both bind correctly.

---

## 5. `configs/text/eng/` — 2 XML

| File | Content | Consumer | Cross-check |
|---|---|---|---|
| `zone_mcm_strings.xml` | MCM menu strings (`mcm_zone_*`) | `zone_mcm.script` section names | match |
| `zzz_zone_branding.xml` | "Z.O.N.E" main-menu branding strings | main-menu branding | OK (`zzz_` final load order) |

No collisions with base `st_` namespace.

---

## 6. Findings ledger

- **M1** — `[hud]` thresholds absent from `zone_ui.ltx` (11 keys, defaults active): the one
  real config gap; tune-or-remove, pick one.
- **M2** — `[hud] enabled` dead key (design note: zone_hud is intentionally ungated; either
  delete the key or wire it).
- **L1** — legacy inert `supplies` tables until F1.4 deletions.
- **L2** — no config-schema gate in the toolchain: a typo'd key is silently defaulted (the
  linter checks Lua only; profile_check doesn't read `zone/*.ltx`).

**Overall:** the config layer is small, coherent, and single-source-of-truth where it matters.
The only real defect is the `[hud]` threshold gap (cosmetic severity tuning is not available
from the authoritative file). No config-shipping hazards: no DLTX stacking in-repo, all
includes resolve, ownership gate clean.
