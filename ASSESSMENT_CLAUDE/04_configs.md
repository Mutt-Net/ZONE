# Z.O.N.E — Configuration Layer Assessment

**Scope:** all 44 files under `B:\Z.O.N.E\gamedata\configs\`
**Reviewer:** independent pass (no prior assessment material consulted)
**Method:** full read of every config file, then mechanical cross-reference against `B:\Z.O.N.E\gamedata\scripts\*.script` in both directions (defined→consumed and expected→defined)

---

## 1. The design contract

`ZONE_architecture.md` §5.4 ("Config as Data, Not Addons") states the contract:

> GAMMA uses ~40 addons purely to change `.ltx` values. Replace with a single tuning layer:
> `gamedata/configs/zone/` → `zone_balance.ltx`, `zone_weapons.ltx`, `zone_alife.ltx`, `zone_ui.ltx`

`zone_config.script` implements it. The real accessor API, verified against source (not paraphrase):

| Symbol | Signature | Location |
|---|---|---|
| `FILES` domain map | `balance→zone\zone_balance.ltx`, `weapons→zone\zone_weapons.ltx`, `alife→zone\zone_alife.ltx`, `ui→zone\zone_ui.ltx` | `zone_config.script:10-15` |
| `zone_config.get_float` | `(domain, section, key, default)` | `:56` |
| `zone_config.get_string` | `(domain, section, key, default)` | `:66` |
| `zone_config.get_bool` | `(domain, section, key, default)` | `:76` |
| `zone_config.set_override` | `(domain, section, key, value)` | `:31` |
| `zone_config.clear_overrides` | `()` | `:35` |
| `zone_config.init` | `()` | `:86` |

Two properties of the implementation matter for everything below:

1. **Every getter takes a mandatory `default`.** `zone_config.script:52-54` states the intent explicitly: *"A missing key returns `default` — callers must always pass one, so a thin config file can never crash a module."* This is a sound crash-safety decision, and it is also the mechanism by which a missing `.ltx` key becomes **silently invisible**. There is no logging on the miss path, so a key that never made it into the file is indistinguishable at runtime from a key set to exactly its default.
2. **Runtime overrides shadow the file** (`:57`, `:67`, `:77`). `zone_mcm.script` writes overrides; the `.ltx` is the seed default. So "the single authoritative home" is precisely true for cold-start values and *not* true for the live value once MCM has applied.

The file header of `zone_config.script:4-6` further asserts: *"modules read values through this accessor, never via their own `ini_file()` calls."* That claim is tested in §3.

---

## 2. Authoritative `zone\` files — inventory

Four files, 13 sections, 41 keys. Section-aware duplicate scan across all four files: **zero duplicate keys within any section** (`enabled` appears in both `zone_ui.ltx [hud]` and `[inventory]`; `active` in both `zone_balance.ltx [survival]` and `[economy]` — distinct sections, not a fight). No key is defined in two files.

### 2.1 `zone_balance.ltx` (domain `balance`) — 8 sections, 27 keys

| Section | Key | Line | Value | Consumer |
|---|---|---|---|---|
| `[survival]` | `active` | 13 | `true` | `zone_survival.script:70` |
| `[survival_needs]` | `thirst_step` | 19 | 30 | `zone_survival_needs.script:26` |
| | `thirst_chk_gsec` | 20 | 300 | `:27` |
| | `thirst_item_mul` | 21 | 1000 | `:28` |
| | `thirst_sleep_per_hour` | 22 | 600 | `:29` |
| | `sleep_step` | 23 | 30 | `:30` |
| | `sleep_chk_gsec` | 24 | 300 | `:31` |
| | `sleep_item_mul` | 25 | 2000 | `:32` |
| | `sleep_recover_per_hour` | 26 | 750 | `:33` |
| | `penalty_threshold` | 28 | 4000 | `:35` |
| | `penalty_floor` | 29 | 2000 | `:36` |
| | `penalty_pwr_rate` | 30 | -0.0001 | `:37` |
| | `penalty_rng_factor` | 31 | 0.08 | `:38` |
| `[survival_medical]` | `damage_scale` | 35 | 100 | `zone_survival_medical.script:56` |
| | `regen_per_sec` | 40 | 0.4 | `:58` |
| | `broken_threshold` | 41 | 1 | `:59` |
| | `leg_run_speed_cap` | 42 | 30 | `:60` |
| | `leg_walk_speed_cap` | 43 | 10 | `:61` |
| | `leg_broken_power` | 44 | 0.01 | `:62` |
| | `arm_sway` | 45 | true | `:63` |
| | `arm_sway_power` | 46 | 1.0 | `:64` |
| `[survival_radiation]` | `damage_k` | 50 | 0.0024 | `zone_survival_radiation.script:17` |
| | `damage_exp` | 51 | 4 | `:18` |
| | `cough_threshold` | 52 | 0.35 | `:19` |
| `[survival_environment]` | `wet_rate` | 55 | 0.02 | `zone_survival_environment.script:15` |
| | `dry_rate` | 56 | 0.01 | `:16` |
| `[survival_hud]` | `shadow_log_period` | 60 | 60 | `zone_survival_hud.script:13` |
| `[economy]` | `active` | 69 | `true` | `zone_economy.script:61` |
| `[economy_loot]` | `money_tick_seconds` | 72 | 1.0 | `zone_economy_loot.script:25` |

**100% consumed. Zero dead keys, zero gaps.** This file is exemplary — every number has exactly one home and exactly one reader, and every `.ltx` default matches the Lua-side fallback literal.

### 2.2 `zone_alife.ltx` (domain `alife`) — 4 sections, 11 keys

| Section | Key | Line | Value | Consumer |
|---|---|---|---|---|
| `[alife]` | `active` | 13 | `true` | `zone_alife.script:59` |
| `[alife_census]` | `period_seconds` | 17 | 300 | `zone_alife_simulation.script:17` |
| `[population]` | `mutant_variety_chance` | 27 | 35 | `zone_alife_population.script:37` |
| | `zombie_chance` | 28 | 4 | `:38` |
| | `faction_random_chance` | 29 | 20 | `:39` |
| | `stalker_pop_factor` | 30 | 1.0 | `:40` |
| | `mutant_pop_factor` | 31 | 1.0 | `:41` |
| `[anomaly_fields]` | `spawn_chance_per_smart` | 37 | 25 | `zone_alife_anomaly_fields.script:35` |
| | `max_total` | 38 | 120 | `:36` |
| | `radius` | 39 | 3 | `:37` |
| | `max_offset` | 40 | 30 | `:38` |

**100% consumed. Zero dead keys, zero gaps.**

Note the section-name asymmetry: `zone_alife.script` reads domain `alife`, section `alife`; `zone_alife_simulation.script` reads section `alife_census` — but the header comment of `[alife_census]` is the census, while `zone_alife_combat.script:11` documents intent to move combat tuning into this file and currently contributes **no keys**. That is a documented future landing zone, not a defect.

### 2.3 `zone_weapons.ltx` (domain `weapons`) — 2 sections, 2 keys

| Section | Key | Line | Value | Consumer |
|---|---|---|---|---|
| `[weapons]` | `active` | 17 | `true` | `zone_weapons.script:34` |
| `[weapons_degradation]` | `report_every_shots` | 20 | 25 | `zone_weapons_degradation.script:18` |

**100% consumed.** The file is 20 lines, of which 16 are comment. The header claims it is the home of "the ballistics/degradation tables … authored from zone_weapons shadow-capture data" — **there are no ballistics or degradation tables in this file.** The claim is aspirational; the file body is a feature flag and a logging interval. This is a documentation/reality divergence, not a functional bug (the comment at `:12-15` does elsewhere concede the sub-modules are "observe-only"), but the first paragraph reads as a statement of fact about content that does not exist.

### 2.4 `zone_ui.ltx` (domain `ui`) — 3 sections, 6 keys

| Section | Key | Line | Value | Consumer | Status |
|---|---|---|---|---|---|
| `[hud]` | `enabled` | 10 | `true` | `zone_mcm.script:27` (MCM default seed only) | **effectively dead — see F-01** |
| | `update_period` | 11 | 0.25 | `zone_hud.script:148` | ok |
| `[pda]` | `strip_tabs` | 19 | `eptRanking` | `modxml_zone_pda_tabs.script:17-21` via **direct `ini_file()`** | **contract bypass — see F-04** |
| `[inventory]` | `enabled` | 29 | `true` | `zone_inventory.script:334, :349` | ok |
| | `dev_key` | 30 | `DIK_NUMPAD7` | `zone_inventory.script:336` (only `get_string` call in the codebase) | ok |
| | `refresh_period` | 31 | 1.0 | `zone_inventory.script:335` | ok |

`zone_ui.ltx` is the only one of the four that fails the contract, and it fails it in three separate ways (a non-functional key, a bypassed reader, and eleven missing keys — §4).

---

## 3. Accessor-discipline audit

Grep of `ini_file(` across `gamedata\scripts\` returns 7 call sites. Classified:

| Call site | Target | Verdict |
|---|---|---|
| `zone_config.script:47` | the four `zone\*.ltx` | the accessor itself — correct |
| `modxml_zone_pda_tabs.script:17` | `zone\zone_ui.ltx` | **violation of `zone_config.script:4-6`** — a ZONE-owned file reading a ZONE-owned `.ltx` directly |
| `zone_alife_population.script:125-126` | `misc\simulation.ltx`, `misc\simulation_survival_mode.ltx` | base-game config, not ZONE tuning — acceptable |
| `zone_economy_registry.script:32` | `items\settings\craft.ltx` | base-game config — acceptable |
| `ui_inventory_loot.script:209` | per-NPC `custom_data` | adopted base script — out of scope |
| `ui_workshop.script:894` | `items\weapons\upgrades_properties.ltx` | adopted base script — out of scope |

So there is exactly **one** genuine ZONE-on-ZONE bypass. `modxml_zone_pda_tabs.script` is a DXML file and §5.3 grants DXML an exemption from the *callback* rule — but §5.4's config rule is separate and carries no such exemption. The bypass also has a functional consequence: because it does not route through `zone_config`, `strip_tabs` **cannot be MCM-overridden**, and `zone_ui.ltx:18` acknowledges this (*"Load-time choice (DXML), so this is .ltx not MCM"*). The comment justifies the outcome but not the direct `ini_file()` — `zone_config.get_string("ui", "pda", "strip_tabs", "")` would have produced identical behaviour while honouring the contract.

---

## 4. Config-coverage gaps

### 4.1 Keys a script reads that do **not** exist in the `.ltx` (silent defaults)

All eleven are in `zone_hud.script`, all targeting `zone_ui.ltx [hud]`, which defines only `enabled` and `update_period`.

| Domain/Section/Key | Reader | Fallback used at runtime |
|---|---|---|
| `ui` / `hud` / `fracture_hp` | `zone_hud.script:149` | 1 |
| `ui` / `hud` / `bleed_min` | `:150` | 0.0005 |
| `ui` / `hud` / `bleed_bad` | `:151` | 0.4 |
| `ui` / `hud` / `rad_min` | `:152` | 0.08 |
| `ui` / `hud` / `rad_bad` | `:153` | 0.35 |
| `ui` / `hud` / `hunger_sat` | `:154` | 0.35 |
| `ui` / `hud` / `starve_sat` | `:155` | 0.12 |
| `ui` / `hud` / `thirst_warn` | `:156` | 4000 |
| `ui` / `hud` / `thirst_bad` | `:157` | 7000 |
| `ui` / `hud` / `sleep_warn` | `:158` | 4000 |
| `ui` / `hud` / `sleep_bad` | `:159` | 7000 |

Every one of these is a **gameplay-visible threshold** — they decide when the HUD says BLEEDING vs HEAVY BLEEDING (`zone_hud.script:84-86`), HUNGRY vs STARVING (`:100-101`), THIRSTY vs DEHYDRATED (`:106-107`), TIRED vs EXHAUSTED (`:108-109`), and what counts as a fracture (`:73`). None is tunable without editing Lua, which is the exact condition §5.4 exists to prevent. The failure is silent by construction: `zone_config`'s miss path returns the default without logging.

Cross-check against the survival module these thresholds shadow: `thirst_warn = 4000` / `sleep_warn = 4000` are hardcoded duplicates of `zone_balance.ltx:28 penalty_threshold = 4000`. The same number is now authored in two places, one of which is a Lua literal. If `penalty_threshold` is ever retuned in the `.ltx`, the HUD will keep warning at the old boundary.

### 4.2 Keys defined in the `.ltx` that no script consumes (dead keys)

| File:Line | Section/Key | Assessment |
|---|---|---|
| `zone_ui.ltx:10` | `[hud] enabled` | **Not dead by grep, dead by effect.** Its only reader is `zone_mcm.script:27`, which uses it solely to seed the MCM checkbox default (`ltx_default`, `:32-38`) and then writes the player's choice back as an override (`:71`). `zone_hud.script` never reads it — full-file grep for `enabled` in that file returns nothing. `zone_hud.on_update` (`:122-145`) gates only on `db.actor` and the update period. The key therefore controls nothing. |

No other dead keys. 40 of 41 keys have a real consumer.

### 4.3 The `hud_enabled` round trip (worked through)

This is worth tracing because it is the one place where three files agree with each other and disagree with the code:

- `zone_ui.ltx:5-10` documents the indicator as ON and gated by `enabled`.
- `zone_mcm.script:27` exposes it as an MCM checkbox `zone/hud_enabled`.
- `zone_mcm_strings.xml:20-21` labels it *"Dev status line … off by default. Live toggle."*
- `zone_hud.script` never reads the key.

Three independent consequences: the MCM toggle is inert; the documented default disagrees with the file (`strings` says "off by default", `zone_ui.ltx:10` says `enabled = true`); and the documented position disagrees three ways — `zone_ui.ltx:6` says *bottom-left*, `zone_hud.xml:3` says *TOP-LEFT*, `zone_mcm_strings.xml:21` says *(top-left)*. The XML is authoritative (`x="22" y="22"`, i.e. top-left), so `zone_ui.ltx:6` is the stale one.

---

## 5. Trade configs — `items\trade\` (33 files + 1 preset)

### 5.1 The preset

`presets\zone_trade_stock.ltx` defines four stock sections and one composite:

| Section | Line | Entries |
|---|---|---|
| `[zone_trader_consumables]` | 14 | 25 |
| `[zone_trader_meds]` | 43 | 13 |
| `[zone_trader_ammo]` | 59 | 19 |
| `[zone_trader_parts]` | 81 | 12 |
| `[zone_trader_supplies]` | 96 | composite: `:zone_trader_consumables,zone_trader_meds,zone_trader_ammo,zone_trader_parts` |

### 5.2 Include and repoint consistency

**33 / 33 files include `presets\zone_trade_stock.ltx` and repoint `buy_supplies = zone_trader_supplies`. Exactly one `buy_supplies` line per file — no duplicate assignment anywhere.** This is a clean, complete, mechanical sweep and is the strongest single piece of work in the config layer.

Include-line placement is consistent (line 3, or line 2 in the four files noted below), always after the base preset includes so the ZONE sections are additive.

Four files carry only two includes rather than three — they omit `presets\trade_presets.ltx`:

| File | Includes present |
|---|---|
| `trade_mercenary_meeker.ltx` | `trade_discounts.ltx`, `zone_trade_stock.ltx` |
| `trade_stalker_flea_market.ltx` | `trade_discounts.ltx`, `zone_trade_stock.ltx` |
| `trade_main_base_mlr.ltx` | `trade_discounts.ltx`, `zone_trade_stock.ltx` |

(three files; `trade_stalker_butcher.ltx` retains all three). These same three are also the files whose `[trade_generic_buy]` / `[trade_generic_sell]` sections are declared *without* a base inheritance (`[trade_generic_sell]` bare, not `:merchant`), so the missing include is internally consistent with them being self-contained trader definitions. **Unconfirmed** whether this matches upstream Anomaly — verifying requires the base `trade_presets.ltx`, which is not in the ZONE tree (it resolves through the VFS to base Anomaly). No evidence of breakage either way.

### 5.3 Legacy inline stock — superseded but retained

**32 of 33 files still carry their full legacy `[supplies_N]` / `[supplies_generic]` tables, now unreferenced.**

| Shape | Files | Example |
|---|---|---|
| `[supplies_1]:common_stock` … `[supplies_5]:supplies_4` | 22 | `trade_freedom.ltx:21,225,290,338,370` |
| `[supplies_1]` … `[supplies_3]` | 6 | `trade_bandit_basic.ltx:20,187,213` |
| `[supplies_generic]` | 4 | `trade_stalker_flea_market.ltx:286`, `trade_main_base_mlr.ltx:59`, `trade_stalker_butcher.ltx:136`, `trade_stalker_flea_market_night.ltx:79` |
| none | 1 | `trade_generic.ltx` (never had one) |

These tables are the entire bulk of the files — `trade_isg_mission.ltx` is 14 KB of which the supplies blocks are the overwhelming majority, and `trade_mercenary_meeker.ltx` is 17 KB. Nothing reads them: the only `buy_supplies` consumer is `ui_inventory.script:1498`, which resolves the `[trader]` value, and that now always resolves to `zone_trader_supplies`. This is ~250 KB of dead config that the §7 goal ("a gamedata folder you can read and understand in an afternoon") specifically targets. It is inert, not dangerous — but it is exactly the accumulation-without-accountability pattern the project defines itself against, and it makes every trade file look like it still has authored stock when it does not.

### 5.4 A real functional consequence of the rename

`ui_inventory.script:1494-1511` (`supply_level`) derives a trader's displayed supply tier by splitting the `buy_supplies` section name on `_` and taking element **2** as a number:

```lua
local num = str_explode(str, "_")
return tonumber(num[2])
```

With the base naming (`supplies_1`) this yields `1`. With ZONE's `zone_trader_supplies` it yields `tonumber("trader")` → `nil`. The caller at `:1516` is guarded (`or 1`), so **every trader now permanently displays supply level 1** in the trade window rather than crashing. Cosmetic, contained, and arguably correct-by-accident for a stripped trader — but it is an unintended coupling that the rename broke, and it is the kind of thing that will read as a bug to a player.

Related: because every file's `buy_supplies` is now an unconditional single section rather than a condlist, **rank/story-gated stock progression is gone across all 33 traders**. That is consistent with the stated F1.4 design ("the stripped trader"), so it is noted as a consequence, not a defect. Whether any of the 33 originally carried a condlist is **unconfirmed** — the ZONE edit overwrote the line in place and the base files are not in the tree.

---

## 6. UI XML — `configs\ui\`

### 6.1 Binding cross-check

| XML file | Declared element | Script binding | Status |
|---|---|---|---|
| `zone_hud.xml:8` | `zone_hud` | `zone_hud.script:35` `InitStatic("zone_hud", self)` | bound |
| `zone_hud.xml:9` | `zone_hud:status_line` | `zone_hud.script:36` `InitTextWnd("zone_hud:status_line", ...)` | bound |
| `zone_inventory.xml:7` | `zone_inventory` | root, parsed at `zone_inventory.script:117` | bound |
| `zone_inventory.xml:9` | `:background` | `:119` `InitStatic` | bound |
| `zone_inventory.xml:11` | `:title` | `:123` | bound |
| `zone_inventory.xml:14` | `:hint` | `:124` | bound |
| `zone_inventory.xml:18` | `:status_caption` | `:126` | bound |
| `zone_inventory.xml:21` | `:status_body` | `:131` | bound |
| `zone_inventory.xml:25` | `:equip_caption` | `:127` | bound |
| `zone_inventory.xml:28` | `:equip` | `:144` via `utils_ui.UICellContainer("zone_equ", …, "zone_inventory:equip", …)` | bound |
| `zone_inventory.xml:30` | `:belt_caption` | `:130` | bound |
| `zone_inventory.xml:33` | `:belt` | `:145` via `UICellContainer("zone_belt", …)` | bound |
| `zone_inventory.xml:35` | `:bag_caption` | `:128` | bound |
| `zone_inventory.xml:38` | `:bag` | `:143` via `UICellContainer("zone_bag", …)` | bound |
| `zone_inventory.xml:40` | `:footer` | `:132` | bound |

**Every declared element in both ZONE-authored XML files is bound, and every binding resolves to a declared element. No orphans in either direction.** The cell-container ids (`zone_bag` / `zone_equ` / `zone_belt`) round-trip correctly through the drag-and-drop router at `zone_inventory.script:153, :217, :229, :239`.

`zone_map_16.xml` and `maingame_16.xml` are override files with no ZONE script binding — they are consumed by the engine directly.

### 6.2 Observations on the override XML

`zone_map_16.xml` zeroes every minimap element (kept present so the engine's reads still resolve, sized `0`, `a="0"`). That is the right technique — deleting the elements would risk an engine-side null.

`maingame_16.xml` is a GAMMA-derived file, and the blanking is **not uniform**:

- The indicator block (`:27-33`, `:36-59`) is pushed off-screen via negative `y` — the documented technique, per the file's own header comment `:3-5`.
- `<indicator_bleeding x="0" y="0" width="1024" height="768" stretch="1"/>` (`:34`) is **not** blanked — it sits at origin at full screen size while all its siblings are at negative `y`. Whether it renders depends on whether `actor_status.script` drives it; **unconfirmed** without a runtime check, but it is a clear inconsistency inside an otherwise systematic pass.
- `<main>` (`:8-12`) contains an `_auto_static` at `x="512" y="384"`, 115×115, `xform_anim_cyclic="1"`, textured `ui_icons_newPDA_Crclbig_h` — a rotating element at exact screen centre. Inherited from the source file rather than introduced by ZONE, but it contradicts the "blank HUD" claim in `zone_ui.ltx:8-9` if it draws. **Unconfirmed** — needs an in-game look.
- `weapon_jammed_static` (`:23`), `invincible_static` (`:90`), `artefact_static` (`:94`) all sit at `x=0 y=0`, 53×64 — the top-left corner, which is precisely where `zone_hud.xml` places its status line (`x="22" y="22"`, 300×140). These are conditional icons, so a collision is intermittent rather than constant, but the ZONE HUD's chosen position is the one screen region that the override file did *not* clear.

The quick-slot block (`:112-163`) is blanked by a different technique again — `y="1110"` (below the 768 canvas) rather than negative `y`, and the ammo statics by `x="3000"`. Three different blanking idioms in one file is a maintenance hazard: a future editor fixing one will not recognise the others.

---

## 7. String tables — `configs\text\eng\`

### 7.1 `zone_mcm_strings.xml`

15 string ids, all under the `ui_mcm_*` namespace. Cross-checked against `zone_mcm.script`'s `SPEC` (`:22-30`), which is the only consumer:

| MCM id (`SPEC`) | Requires `ui_mcm_<id>` | Requires `ui_mcm_<id>_desc` | Present |
|---|---|---|---|
| menu node `zone` | `ui_mcm_menu_zone` | — | ✅ `:6` |
| `survival_active` | ✅ | ✅ | `:8-9` |
| `economy_active` | ✅ | ✅ | `:11-12` |
| `alife_active` | ✅ | ✅ | `:14-15` |
| `weapons_active` | ✅ | ✅ | `:17-18` |
| `hud_enabled` | ✅ | ✅ | `:20-21` |
| `inv_enabled` | ✅ | ✅ | `:23-24` |
| `census_period` | ✅ | ✅ | `:26-27` |

**Complete, no missing labels, no orphan strings.** Namespace collision risk is negligible — `ui_mcm_survival_active` etc. are ZONE-specific compounds. `ui_mcm_menu_zone` is the only id that could plausibly clash with another mod's menu node, and only if that mod also named its menu `zone`. **Unconfirmed** against the base Anomaly / GAMMA string tables (not present in this tree), but the naming shape makes collision improbable.

Content note: `zone_mcm_strings.xml:21` describes the HUD toggle as *"off by default"* while `zone_ui.ltx:10` sets `enabled = true`. See F-01.

### 7.2 `zzz_zone_branding.xml`

Two strings, both **deliberate overrides of base-game ids**:

| Id | Line | Base-game meaning |
|---|---|---|
| `ui_st_game_version` | 9 | main-menu version string |
| `ui_mm_disclaimer` | 12 | main-menu disclaimer text |

These are intentional collisions — that is the mechanism, stated in the file header (`:3-6`): the `zzz_` filename prefix plus mod priority is expected to make ZONE's definition win. **This is the one place in the config layer that relies on load-order luck rather than an explicit contract**, which is precisely the GAMMA failure mode §1 defines the project against. The engine's duplicate-string-id resolution (first-wins vs last-wins across `text\<lang>\*.xml`) is **unconfirmed** — it cannot be verified from this tree, and the `zzz_` prefix convention is an empirical workaround, not a documented guarantee. If the engine is first-wins rather than last-wins, the override silently does nothing and the main menu still says GAMMA.

Exhaustive collision checking against the base Anomaly string tables is **not possible from this tree** — the base tables are not present. Only these two ids are known collisions because they are intentional.

---

## 8. Findings ledger

| # | Severity | Finding | Location |
|---|---|---|---|
| **F-01** | **High** | `[hud] enabled` controls nothing. `zone_mcm.script:27` exposes it as a checkbox and `zone_mcm_strings.xml:21` advertises it as a *"Live toggle"*, but `zone_hud.script` never reads the key — `on_update` gates only on `db.actor` and the period. The player-facing toggle is inert. Compounded by the strings file claiming *"off by default"* against `enabled = true` in the `.ltx`. | `zone_ui.ltx:10`, `zone_hud.script:122-162`, `zone_mcm.script:27`, `zone_mcm_strings.xml:20-21` |
| **F-02** | **High** | Eleven gameplay-visible HUD thresholds exist only as Lua literals. `zone_hud.script:149-159` reads `fracture_hp`, `bleed_min`, `bleed_bad`, `rad_min`, `rad_bad`, `hunger_sat`, `starve_sat`, `thirst_warn`, `thirst_bad`, `sleep_warn`, `sleep_bad` from `ui`/`hud`; `zone_ui.ltx [hud]` defines none of them. Every one silently falls back. This is the §5.4 violation the section exists to prevent, and it is invisible at runtime because `zone_config`'s miss path does not log. | §4.1 table |
| **F-03** | **Medium** | Duplicated threshold constant. `thirst_warn`/`sleep_warn` default to `4000` in `zone_hud.script:156,158`, the same boundary as `penalty_threshold = 4000` in `zone_balance.ltx:28`. Retuning the `.ltx` desynchronises the HUD from the mechanic it reports. | `zone_balance.ltx:28`, `zone_hud.script:156,158` |
| **F-04** | **Medium** | `zone_config` accessor bypassed for a ZONE-owned file. `modxml_zone_pda_tabs.script:17-21` calls `ini_file("zone\\zone_ui.ltx")` directly, contradicting `zone_config.script:4-6`. Consequence: `strip_tabs` cannot be MCM-overridden. `get_string("ui","pda","strip_tabs","")` would be behaviourally identical and contract-compliant. §5.3's DXML exemption covers callbacks, not config reads. | `modxml_zone_pda_tabs.script:17` |
| **F-05** | **Medium** | ~250 KB of superseded inline stock retained. 32/33 trade files keep their full `[supplies_1..5]` / `[supplies_generic]` tables after `buy_supplies` was repointed to `zone_trader_supplies`. Nothing reads them. They are the bulk of every file and make each one appear to still author stock. | all `items\trade\trade_*.ltx` except `trade_generic.ltx` |
| **F-06** | **Medium** | Section rename broke an unrelated consumer. `ui_inventory.script:1494-1511` derives trader supply tier via `tonumber(str_explode(buy_supplies,"_")[2])`; `zone_trader_supplies` yields `nil`, so all traders permanently display level 1. Guarded at `:1516` (`or 1`) so cosmetic only. | `ui_inventory.script:1494-1520` |
| **F-07** | **Low** | `maingame_16.xml` blanking is non-uniform: negative `y` (`:27-33`), `y="1110"` (`:112-163`), `x="3000"` (`:196-240`), and `<indicator_bleeding>` (`:34`) left at full-screen origin entirely. Three idioms plus one omission in one file. Rendering impact **unconfirmed** without a runtime check. | `maingame_16.xml:27-34, 112-163, 196-240` |
| **F-08** | **Low** | ZONE HUD occupies the one corner the override didn't clear. `zone_hud.xml:8` places the status line at `(22,22)`; `weapon_jammed_static`, `invincible_static`, `artefact_static` all sit at `(0,0)` 53×64 in `maingame_16.xml:23,90,94`. Intermittent overlap. | `zone_hud.xml:8`, `maingame_16.xml:23,90,94` |
| **F-09** | **Low** | Branding override depends on load-order luck. `zzz_zone_branding.xml` overrides base ids `ui_st_game_version` / `ui_mm_disclaimer` via a `zzz_` filename prefix. Engine duplicate-id resolution **unconfirmed**; if first-wins, the override is silently inert. The one config-layer mechanism not backed by an explicit contract. | `zzz_zone_branding.xml:9,12` |
| **F-10** | **Low** | `zone_weapons.ltx:2-5` header claims to contain "the ballistics/degradation tables … authored from shadow-capture data". The file contains a boolean and a log interval. The body comment at `:12-15` contradicts the header. | `zone_weapons.ltx:1-20` |
| **F-11** | **Low** | Stale position comment. `zone_ui.ltx:6` says the limb indicator is *bottom-left*; `zone_hud.xml:3` and the actual coords (`x=22 y=22`) say top-left. | `zone_ui.ltx:6` |
| **F-12** | **Info** | `zone_hud` declares `deps = { "zone_survival" }` in `zone_manifest.script:27` but `zone_hud.script:148-159` calls `zone_config`. The manifest matches `ZONE_architecture.md §5.2` verbatim, so the doc carries the same gap. Harmless in practice (`zone_config` is core and initialises first) but it means the dependency graph does not describe actual coupling. | `zone_manifest.script:27` |
| **F-13** | **Info** | Three trade files omit `presets\trade_presets.ltx` (`trade_mercenary_meeker.ltx`, `trade_stalker_flea_market.ltx`, `trade_main_base_mlr.ltx`). Internally consistent with their self-contained `[trade_generic_buy/sell]` sections. Match against upstream **unconfirmed** — base file not in tree. | as listed |

---

## 9. Assessment

The `zone\` tuning layer is, in three of four files, exactly what §5.4 specifies: **38 of 41 keys have a single home and a single reader, there are no duplicate keys in any section, and no key is defined twice across files.** `zone_balance.ltx` in particular is a model of the contract — 27 keys, 27 consumers, every `.ltx` value matching its Lua fallback literal. The trade sweep is similarly clean: 33/33 files correctly included and repointed with no duplicate assignments, which is a genuinely difficult mechanical result to achieve by hand.

The failures cluster in one place — **`zone_ui.ltx` and the UI layer around it** — and they share one root cause: the UI modules were written before the config file caught up, and `zone_config`'s deliberate crash-safety (mandatory `default`, silent miss) means nothing ever complained. F-01 and F-02 together mean the HUD is currently un-tunable and its one player-facing switch does nothing, while three separate files confidently document behaviour that isn't implemented.

The single highest-leverage change is not any individual fix: it is adding an **optional debug-mode log on `zone_config`'s miss path**. Every gap in §4.1 would have announced itself on first boot. Without it, the contract in §5.4 is enforced by discipline alone, and F-02 is the evidence that discipline alone did not hold.

---

*Prepared from a full read of all 44 in-scope files plus targeted cross-reference against `gamedata\scripts\`. Items marked **unconfirmed** require either a runtime check or base-game Anomaly files not present in this tree.*
