# SURVEY 20: Dynamic Anomalies Overhaul (DAO / drx_da_main)

Mod `234- Dynamic Anomalies Overhaul - Demonized` — DoctorX's Dynamic Anomaly
Generator (2.1, CoC 1.5b r4), revisited by Demonized 2022. ~8,000 script lines +
~30 per-level region configs. Surveyed for the `zone_anomalies` **keep / rewrite /
cut** decision (fork assembly F3, `ZONE_architecture.md` §4.4). Distinct from
ZCP's `bind_anomaly_field` (SURVEY_08 §8.3-E) and from `perk_based_artefacts`
(SURVEY_06) — but see §20.7 for the ZCP overlap.

---

## 20.1 Architecture Overview

```
234- Dynamic Anomalies Overhaul - Demonized/gamedata/
├── scripts/
│   ├── drx_da_main.script                3499  ── the generator (core)
│   │     init_anomaly_table_on_level/_global, generate_random_anomaly_properties,
│   │     enable/disable/remove_anomaly_obj, update_..._after_surge (emission regen)
│   ├── drx_da_main_artefacts.script      1879  ── artefact spawning in new zones
│   │     anomaly_type_to_artefacts map, spawn_artefacts_on_level
│   ├── drx_da_main_artefacts_movement.script 215 ── artefact drift inside zones
│   ├── kd_tree.script                     571  ── spatial index (proximity queries)
│   ├── demonized_time_events.script       259  ── deferred/timed callbacks helper
│   ├── demonized_concurrent_queues.script 101  ── async work queue (spread spawn cost)
│   ├── drx_da_main_mcm.script             206  ── MCM config
│   ├── drx_da_main_artefacts ... mcm/traders  ── MCM + trader artefact injection
│   │
│   │   ── bundled NON-anomaly extras (separable, see §20.5) ──
│   ├── thirst_sleep_changer.script        192  ── survival tweak (overlaps zone_survival)
│   ├── trader_autoinject.script           201  ── monkey-patch trader item injector
│   ├── new_game_loadout_injector_mcm.script 288 ── new-game starting items
│   └── speed.script                        74  ── speed util (also shipped by BHS 184)
└── configs/
    ├── drx/drx_da_config.ltx                   ── offsets, max_tries, anomaly_levels
    └── hazardous_anomalies/regions/<level>.ltx ── ~30 per-level region tables
          [spawn_properties] [radius_properties] [anomaly_types]
```

Lineage: DoctorX Dynamic Anomalies 2.1 → Demonized 2022 ("truly dynamic": removes
and *regenerates* anomalies after each emission rather than just toggling them).

---

## 20.2 Core Files

| File | Path | Lines | Role |
|------|------|------|------|
| `drx_da_main.script` | `234- Dynamic Anomalies Overhaul - Demonized` | 3499 | Generator: per-level anomaly tables, randomized placement on smart terrains, enable/disable/remove cycles, emission-triggered regeneration, actor proximity/on-hit behaviour |
| `drx_da_main_artefacts.script` | (same) | 1879 | Artefact spawning in generated zones, filtered by anomaly type → artefact table |
| `drx_da_main_artefacts_movement.script` | (same) | 215 | Artefact drift within zones |
| `kd_tree.script` | (same) | 571 | k-d tree spatial index for anomaly/artefact proximity |
| `demonized_time_events.script` | (same) | 259 | Timed-effect scheduler (`remove_timed_effect` etc.) |
| `demonized_concurrent_queues.script` | (same) | 101 | Async queue to spread generation cost across frames |
| `drx_da_config.ltx` | (same, configs) | — | `[location_offset]` (max_offset_x/z 35 m, max_tries 64), `[anomaly_levels]` |
| `hazardous_anomalies/regions/*.ltx` | (same, configs) | ~30 files | Per-level: `[spawn_properties]` (spawn_percent, anomaly_max_number), `[radius_properties]`, `[anomaly_types]` list |

---

## 20.3 The Generator (drx_da_main)

**Per-level anomaly tables.** `init_anomaly_table_on_level(level_name)` /
`init_anomaly_table_global()` read the level's `hazardous_anomalies/regions/<level>.ltx`:
- `[spawn_properties]` — `spawn_percent` (e.g. 0.35), `anomaly_max_number` (e.g. 20).
- `[radius_properties]` — `min_radius` / `max_radius` (2–3 m).
- `[anomaly_types]` — the allowed `zone_mine_*` sections (flash, vortex, net,
  springboard, acid, electra, zharka, …).

**Placement.** Anomalies are scattered around smart-terrain centres with a random
offset (`[location_offset]` max_offset_x/z = 35 m, `max_tries` = 64 attempts).
`generate_random_anomaly_properties()` (line 1012) randomizes each anomaly's
period / duration / cooldown so every instance cycles independently.

**Dynamic regeneration (the headline feature).**
`update_dynamic_anomalies_on_level_after_surge(level_name)` (line 3284) keys off
`surge_manager.get_surge_manager()` and `last_surge_time`: after an emission /
psi-storm, anomalies on the level are *removed and regenerated* (not just
re-toggled), so the field genuinely reshuffles each surge.
`enable/disable/remove_anomaly_obj(id, level_name)` and the `_on_level` variants
do the per-object work; `remove_all_restrictions(level_name)` clears space
restrictors.

**Actor behaviour.** `actor_on_before_hit` (3042) applies on-hit anomaly
behaviour; `actor_on_interaction` (2859) handles the emission-end shuffle;
`actor_on_update` (2850) drives proximity logic via the `kd_tree` index.

---

## 20.4 Artefact Spawning (drx_da_main_artefacts)

`allowed_artefacts` is built by scanning `ini_sys` for sections with
`kind = i_arty` or `i_arty_junk` (so it auto-supports artefact mods). The
`anomaly_type_to_artefacts` table (line 1877) maps each anomaly type to the
artefacts it may yield. Flow (per the file header): get current level → get
artefacts for level → iterate generated anomaly zones → if the zone's type has an
`anomaly_type_to_artefacts` entry, filter → pick random allowed artefact →
`spawn_artefact_on_smart(level_file, smart_name, picked, level_name)`. This is
DAO's distinctive economy contribution: **type-appropriate artefacts seeded into
the freshly generated zones**, refreshed each surge.

---

## 20.5 Bundled Non-Anomaly Extras (separable)

DAO's mod folder bundles utilities unrelated to the anomaly core — Demonized ships
several mods together. These are **not** part of `zone_anomalies` and are CUT or
owned elsewhere:

| Script | Lines | Disposition |
|--------|-------|-------------|
| `thirst_sleep_changer.script` | 192 | Survival tweak → overlaps `zone_survival` (owns needs). **Cut.** |
| `trader_autoinject.script` | 201 | Monkey-patch wrapper injecting items into all traders. **Cut** (anti-pattern; trader stock is ZONE-owned, SURVEY_07/F1.4). |
| `new_game_loadout_injector_mcm.script` | 288 | New-game starting items. **Cut** (loadout is a ZONE content choice). |
| `drx_da_main_traders.script` | 78 | Injects artefact-related recipes/stock to traders. Revisit if artefact crafting wanted. |
| `speed.script` | 74 | Generic speed util, also shipped by BHS (184). Substrate, not DAO-specific. |

---

## 20.6 §5 Namespace / Callback Compliance — FAILS

Audited against `ZONE_architecture.md` §5 (the `script_linter` rules):

- **Bare globals:** `drx_da_main.script` defines **62 bare global functions**
  (`function spawn_…`, `function actor_on_update`, …), **0** namespaced to a
  `drx_da_*` table. Violates "every script is one `zone_*` namespace, no bare
  globals."
- **Direct callback registration:** ~20 `RegisterScriptCallback` calls across the
  DAO files (`actor_on_update` ×4, `save_state`/`load_state` ×3, `actor_on_first_update`
  ×3, `actor_on_before_hit`, `monster_on_before_hit`, `actor_on_interaction`,
  `npc_on_item_take`, `on_before_level_changing`, `on_game_load`, `on_option_change`).
  Violates "only `zone_events` registers."
- **Monkey-patching:** `trader_autoinject` is explicitly a monkey-patch wrapper.

DoctorX-lineage old-style code. It **cannot be "kept as-is" under §5** — it would
need either an `ADOPTED`-list legacy exemption (like `ui_workshop`/`death_manager`)
or a real rewrite to route its ~20 registrations through `zone_events` and
namespace its 62 globals.

---

## 20.7 Overlap with ZCP `bind_anomaly_field` (the crux)

ZONE's F3.5 already ports ZCP's `bind_anomaly_field` (SURVEY_08 §8.3-E) as
`zone_alife_anomaly_fields`. **DAO and ZCP fields substantially overlap:**

| | ZCP `bind_anomaly_field` | DAO `drx_da_main` |
|---|---|---|
| Placement | Spawns fields from config positions | Generates randomized placement on smart terrains |
| Emission response | Shuffles fields on/off after emission | **Removes + regenerates** after surge (more dynamic) |
| Signature event | **The Pulse** (electro-psy sky strike) | — |
| Artefacts | — | **Type → artefact** seeding per zone |
| Config | `plugins\dynamic_anomalies.ltx` | `hazardous_anomalies/regions/<level>.ltx` (~30) |
| §5 | also non-compliant (Tronex-style) | non-compliant (62 globals, 20 callbacks) |

Both are "dynamic anomalies that reshuffle on emissions." Keeping **both** ships
two competing placement/regeneration systems. Their *complementary* parts are
DAO's **type→artefact seeding** + **richer per-level region tables** and ZCP's
**The Pulse**. The §4.4 "keep both, do not conflate" note predates this survey
(it's flagged there as a caveat); functionally they are not cleanly separable.

---

## 20.8 ZONE Implications

Maps to `ZONE_architecture.md` §4.4 (A-Life, `zone_anomalies`).

**Recommendation: do NOT keep DAO as a standalone `zone_anomalies` module. Fold
its two distinctive ideas into the F3.5 ZCP `anomaly_fields` port; cut the rest.**

Rationale:
1. **§5 non-compliance** (§20.6) — 8k lines of bare-global + direct-callback +
   monkey-patch code. Adopting it as legacy carries the anti-pattern into the
   fork's A-Life core; rewriting 8k lines is disproportionate.
2. **Overlap with the ZCP field port** (§20.7) — ZONE is already building one
   dynamic-anomaly system (ZCP fields + Pulse). DAO would be a second, redundant
   placement/regeneration engine.
3. **Bundled extras conflict** with ZONE modules (§20.5) — thirst/sleep, trader
   inject, loadout inject are all cut regardless.

**What to harvest into `zone_alife_anomaly_fields` (F3.5), not keep wholesale:**
- **Type → artefact seeding** (`anomaly_type_to_artefacts`, the `i_arty`/`i_arty_junk`
  auto-scan) — the genuinely valuable, ZCP-absent feature. Re-implement clean
  (~one table + a spawn pass), §5-compliant.
- **Per-level region tables** (`hazardous_anomalies/regions/*.ltx`) — richer than
  ZCP's flat list; usable as the data for ZONE's field config (`zone_alife.ltx`).
- **Emission-driven full regeneration** model (vs ZCP's on/off shuffle) — the
  better behaviour; adopt the *approach*, surge hook via `zone_events`
  (`surge`/emission) not DAO's direct registrations.

**Cut:** DAO as a module, civil-war-style standalone status, all bundled extras,
the `kd_tree`/queue helpers (use only if the clean port needs proximity).

**Open follow-up:** if Mutt wants a *separate* richer anomaly-types module later
(beyond ZCP fields), that's a deliberate post-fork addition authored to §5 — not
an adoption of `drx_da_main`. `zone_anomalies` as a named module stays **reserved
but empty** for now.
