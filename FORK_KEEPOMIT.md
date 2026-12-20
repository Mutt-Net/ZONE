# Z.O.N.E Fork Keep/Omit Manifest

Status: 2026-06-18 draft, **approved and executed through F6** (see the
2026-08-04 finding below — the weapon-block decision this manifest called for
is exactly what `zone_profile_f6_modlist.txt` now contains). Companion to
`FORK_ASSEMBLY_RUNBOOK.md` §3 (assembly model) and the per-asset manifests
(`WEAPON_MODEL_KEEPCULL.md`, texture/sound winners).

## The classification principle

The fork is **base Anomaly + an engine-stable SUBSTRATE that ZONE builds on +
ZONE's owned modules/assets**, with the **domain systems ZONE replaced** omitted.
ZONE's 10 modules own *logic* for survival / economy / alife / weapons / UI; they
do **not** own the UI-layout/icon/font/DLTX/render infrastructure, the weapon
*models/anims*, world models, or base audio — those are substrate the owned
scripts render and operate against.

The MO2 section separators do **not** map to this (verified: "Combat and Balance"
holds the UI/icon mods, "HUD" holds economy/loadout mods). Classify by mod
**purpose**, per the rules below.

---

## OMIT — ZONE-replaced domain systems

These are the GAMMA *script systems* ZONE's modules reimplement. The fork omits
them (their behaviour comes from ZONE, active-flipped per the runbook F1–F5).

- **Economy / craft / loot / trade / stash** → `zone_economy`:
  `G.A.M.M.A. Economy*`, `*Dynamic Loot/Tasks/Despawner Balance`, `Craft and Repair
  Overhaul` (139), `Weapon Parts Overhaul` (140), `Ammo Maker` (145/146),
  `Streamlined/Upgrades pricing` (147/149), `Stash Overhaul` (60–63), `Rare Stashes
  Balance`, `Cooking Overhaul`, `Arti Recipes`, `Medications Balance`, `Lottery`,
  `itms_manager` family. (Keystone flip — runbook F1.)
- **Survival / needs / medical / radiation** → `zone_survival`:
  `184- Body Health System (GBOOBS)`, `Radiation Effects/Dynamic Areas`, `Psy
  rework`/`Psy Fields`, `Sleep Balance`, `Immersive Sleep`, `Campfire regens`,
  `zzz_player_injuries`.
- **A-Life / spawns / AI / factions** → `zone_alife`:
  `G.A.M.M.A. AI Rework`, `NPC Spawns`, `Mutants Overhaul`, `NPC Loadouts/Loot
  Claim`, `xcvb's Guards Spawner`, `Sin and Mutants Allies`, ZCP, Warfare (already
  off), `Killing Friends Goodwill`, `No trade with random stalkers`.
- **Weapon balance / ballistics / upgrades config** → `zone_weapons`:
  `181–183 GBOOBS Ballistics Overhaul`, `Enhanced Recoil`, `Guns Have No
  Condition`, `Guns easier cleaning`, `Momopate's Detailed Weapon Stats`, the
  138→1 upgrade-config collapse. **NB:** weapon *models/anims* are KEEP (assets,
  below) — only the ballistics/upgrade *config* is owned.
- **HUD** → `zone_hud`: `G.A.M.M.A. Minimalist HUD`, `Better Stats Bar`, the
  status-bar mods (status lives on the inventory screen per Phase 7).
- **Inventory/taskboard UI *logic*** → adopted into `ZONE Core`: the 4-mod
  inventory script stack (166/167 sorting-tab *scripts*, GAMMA UI *script* parts,
  Accurate Defense Values), `293 PDA Taskboard` *script*, `Serious Tasks QoL` —
  **but their XML layouts are KEEP substrate** (see boot-critical below).

## OMIT — now ZONE-authored (§3.3 render, Mutt 2026-06-18)

Render/lighting/tonemapping/weather is now a **fork deliverable** — ZONE authors
its own (this is the "overexposed colours" F0 finding; Phase 1 logged the intent).
Omit and replace with ZONE's render config:
- `G.A.M.M.A. Postprocess Effects`, `Roadside's Lens Flares`, `Mask Reflections
  shader fix`, `Shader Driven Scopes` (185/186), `Wet Surfaces Fix`, `Nicer
  Flashlights`, `Skies Redux`, `Smooth Campfire Illumination`, `LVutner's Shader
  Corner Shadow Fix`, the already-culled Atmospherics/Enhanced Shaders/Weathers
  stack. (Scope/laser shader bits may need REVIEW if a weapon depends on them.)

## OMIT — superseded by curated ZONE assets

- **Weapon sounds** → `ZONE Weapon Sounds`: `Oleh's *` (Weapons/Bolt/Movement/
  Bullet-Grenade Impact), `274 Dark Signal Audio Pack`/`Lite`, `67 JSRS` (+ its
  patches 75/78/104), `105 Re-sound`. (KEEP non-weapon ambient audio — below.)
- **Textures** → `ZONE Textures`: the texture/retexture mods whose winners were
  upscaled (`Saiga12 Textures`, `HD mutant models and textures`, retextures, grass
  tweaks textures). The 191 enabled texture-mods resolved to the 9,318 winners now
  in `ZONE Textures` — their texture content is omitted in favour of the upscaled set.
- **Weapon model bases (10)** already `/cull`-recorded (0-winner superseded).

---

## KEEP — substrate the fork is built on

- **UI layouts** (boot-critical): `G.A.M.M.A. UI` (every UI window's XML +
  resolution variants — the `#include`d `*_16.xml` chains the F0 crash exposed),
  `293 PDA Taskboard` (XML), sorting-tab/identification/SortingPlus/tooltip XML,
  `201 SquareDOV` minimap.
- **Icons / fonts**: `G.A.M.M.A. Icons` (+ Cr3pis Ammo), `168 Alternative icons`,
  `170 mutant icons parts`, `192 Cr3pis Iconpack`, tactical fonts.
- **MCM + DLTX framework** (boot-critical): `109 MCM`, `G.A.M.M.A. MCM Groups/
  values`, `196 DLTX Minimodpack`, `197 New Storylines (DLTX)` framework. `utils_ui`
  cell classes come from base Anomaly.
- **Weapon models / animations** (the curated set, `WEAPON_MODEL_KEEPCULL` KEEP-37):
  `410 3DSS for GAMMA` (spine), `431 ISG AK`, `76 BaS` + patch, `429 Covenant`,
  `312 Gunslinger`, `375 THAP Re-work`, `421 AK Family`, `40/371/378/447 FDDA*`,
  the per-weapon reanimation/replacer packs. ZONE owns their *config*, keeps their
  *assets*.
- **World / character / item models**: `33 HD mutant models`, `31/32 FVM`,
  `29 Dux's Characters Kit`, `Hideout Furniture` models, `Particles Cinematic VFX`.
- **Animations** (non-render): `40 FDDA`, `42 Camera Reanimation`, `41 LowerSprint`,
  `95 weapon inspection`, `Cocaine/Guitar/Bandage` anims.
- **Non-weapon / ambient audio**: `3 Soundscape Overhaul`, `G.A.M.M.A. Footsteps/
  Soundtrack/guitar`, `Anomaly/PDA Radio Extended`, `Voiced Actor`, `Better Merc
  voicelines`, `EFT Jump/Land/Aim Rattle`, `Casings Falling Sounds`.
- **Maps / level**: `442 Expanded & Fixed Maps`, `358 Global Map Rework`, `400 Bar
  Map Edits`, `159 Extra level transitions`, `341 Rostok/Garbage facing fix`.
- **Curated ZONE assets**: `ZONE Core`, `ZONE Textures`, `ZONE Weapon Sounds`.
- **Engine-stable fixes** ZONE doesn't replace: `DNPCAV Crash Fix`, `Afterglow
  Ending Crash Fix`, `Stealth Crash Fix`, `Anomaly 1.5.2/1.5.3 fixes`, save-fix mods.

## REVIEW — per-item, default-KEEP

Independent QoL/content with no ZONE overlap; keep unless a conflict shows:
- **QoL**: `Free Zoom`/`Kute's Free Zoom`, `Toggle Scope`, `Fire Mode Switcher`,
  `tooltips` (171–173), `Identification UI`, `Adjustable Scope View`, `Fluid Aim`,
  `Quick Action Wheel`, `Auto-Stacking`, `Item UI Improvements`.
- **Content / quests**: `New Storylines`, `403/451 New Tasks/quests`, `448 New
  Player Experience`, `338 Soulslike`, `Useful Idiots` — content taste, not
  distillation; pick the ZONE storyline baseline.
- **Scopes / optics**: `BAS Scopes Extravaganza` (99–101), `Authentic Reticle`,
  `Parallax/2D scopes` — depend on whether the shader-scope path is kept (ties to
  the §3.3 render decision).
- **Furniture / hideout, misc visual**: `Hideout Furniture*`, `Horror Overhaul`,
  `Better blood decals`, `Hit Effects` — KEEP as assets, revisit for leanness.

---

## Boot-critical KEEP set (the corrected F0 profile)

The minimum substrate to get the skeleton to **boot** (the F0 crash was a missing
UI-layout XML). Enable on top of base Anomaly + `ZONE Core` + curated assets:

1. `G.A.M.M.A. UI`  (UI window layouts incl. `pda_taskboard_16` / `ui_inventory_16`
   / `ui_haruka_trade_stats_16` `#include` targets)
2. `293- PDA Taskboard - iTheon`  (taskboard XML)
3. `109- MCM Mod Configuration Menu` + `G.A.M.M.A. MCM Groups` + `MCM values`
4. `196- DLTX Minimodpack` + `197- New Storylines (DLTX)`  (DLTX framework)
5. `G.A.M.M.A. Icons` (+ Cr3pis Ammo), `168 Alternative icons`, `170 mutant icons`
6. `166/167 New sorting tabs` + `163 Identification UI` + `110 SortingPlus`
   (the inventory layout the adopted `ui_inventory` renders against)

Boot, read the log, resolve the next substrate dep if any, then layer the rest of
KEEP (models/anims/audio/maps) and start the F1 economy flip.

---

## Tally (approx, enabled set ≈ 528 at draft time — see 2026-08-04 finding for the actual executed count)

| Verdict | Scope |
|---|---|
| OMIT | ZONE-replaced domains (economy/survival/alife/weapons/HUD/inventory-logic), §3.3 render, sound packs, texture mods, 10 model bases |
| KEEP | UI/icon/font/DLTX/MCM substrate, weapon model/anim KEEP-37, world models, animations, ambient audio, maps, curated ZONE assets, crash fixes |
| REVIEW | independent QoL, content/quests, scopes, furniture — default-keep |

Exact per-mod assignment is derived by applying the rules; this manifest is the
policy + the boot-critical set. Approve / adjust, then it generates the `ZONE`
profile modlist (the F0-correct version superseding `zone_profile_f0_modlist.txt`).

---

## Finding (2026-06-19): `itms_manager` = pure base (F1.3 decision)

Base Anomaly `itms_manager.script` (1533 lines) is **KEEP as base substrate** —
it does essential base item plumbing (chocolate/bolts/syringes/combination/
multi-use discharge) that ZONE does not reimplement, and its `actor_on_item_*`
registrations **coexist** with `zone_events` (additive callbacks; base does
plumbing, ZONE gets the bridged event). ZONE does **not** adopt or neuter it.

**OMIT all 3 GAMMA `itms_manager` overrides:**
- `184- Body Health System (BHS)` — the medical/survival extension (zone_survival
  domain; this was the keystone double-processing entanglement, resolved by
  omission).
- `G.A.M.M.A. Starter items are not broken` — minor QoL tweak (−6 lines); revisit
  in polish.
- `Wildkins's Ammo Parts on Hover` — tooltip tweak (+1 line); revisit in polish.

Result: the fork runs **pure base `itms_manager`**; the `item_use` event spine to
ZONE survival/economy is functional (proven since F0). See `FORK_FLIP_PLAN.md`
§F1.3.

## Finding (2026-06-19): the weapon-model web is all-or-nothing

The batch crashed on a DLTX duplicate (`wpn_mk47_tcwp_snd_shoot` — template-
generated, not literal in any file). The weapon model/anim mods are a **tightly
coupled DLTX override web**: a cherry-picked *subset* breaks the override/template
chains (two TCWP templates collide), while the full GAMMA set or none both work.
Name- and content-filters both leak (DLTX delta filenames don't match `wpn_*`).

**Decision:** the asset KEEP batch is **non-weapon only** (creatures/world models/
audio/particles/maps/fonts/item-anims — safe, independent). The weapon set is
deferred to a **dedicated coherent-set pass**: enable the *full* GAMMA weapon-mod
set minus the 10 culled bases (`WEAPON_MODEL_KEEPCULL`), preserving the chains —
not a classifier subset.

## Finding (2026-08-04): reconciling the F6 modlist's real size against this manifest

An independent codebase assessment (`ASSESSMENT_CLAUDE/07_measurements_modlists.md`
§3, M-7) flagged that `zone_profile_f6_modlist.txt` enables 427 of the 556
GAMMA-baseline mods — 356 more than `zone_profile_f0_modlist.txt` — and noted that
no document explicitly reconciled that number against `ZONE_architecture.md`'s
stated **~10–12 owned-module** target. Auditing the actual commit history
(`git log -- zone_profile_f6_modlist.txt`) resolves this: it is not drift, it is
exactly this manifest's own weapon-web decision (the Finding directly above),
carried out and iterated on three times before landing:

| Batch | Commit | Count |
|---|---|---|
| First attempt (content-classifier subset) | `c5130e9` | 340 |
| Narrowed (classifier still leaking template chains) | `27fa9d9` | 179 (107 weapon mods) |
| **Final: full coherent GAMMA weapon block, no subset** | `2891594` | **336**, per this manifest's "all-or-nothing" finding |
| Individually-named post-block enables (crash/conflict fixes, e.g. `447- FDDA Redone` fixing an Anim Checker crash, `45- Stealth Overhaul` cleared of a false-positive conflict flag, `G.A.M.M.A. Actor Damage Balancer` — a confirmed real runtime dependency of the adopted `ui_inventory.script`) | several, e.g. `bafce9d`, `bf6af05`, `86feb5a` | ~20 |
| Net disabled vs F0 | `d4bbdde` | 1 (`236- 1st Person Visible Body` — reload hang) |

**336 of the 356 re-enables (94%) is this manifest's own weapon-web KEEP decision,
already documented above** — the content-classifier subset was tried twice and
rejected both times because it broke DLTX override chains (the same
`wpn_mk47_tcwp_snd_shoot` class of collision as the Finding above). The
remaining ~20 are individually justified in their own commit messages.

**The apparent conflict with `ZONE_architecture.md`'s ~10–12 target is a
category mismatch, not a contradiction**, and is worth stating explicitly since
nothing did until now: that target counts **modules ZONE owns and reimplements**
(the 10 `zone_*` domain modules — survival/economy/alife/weapons/HUD/inventory
logic). It was never a target for **the size of the KEEP substrate** — the
weapon models/anims/DLTX web, UI layouts, MCM/DLTX framework, world models,
maps, and ambient audio this manifest's own KEEP section already lists as
substrate the owned modules render and operate against. A ~10-module fork
sitting on a several-hundred-mod substrate is exactly what this manifest's
"classification principle" (top of this document) describes; a reader
comparing the architecture doc's module count against the modlist's mod count
without this framing will reasonably conclude something drifted. It didn't —
but say so here so the next reader doesn't have to re-derive it from git log.
