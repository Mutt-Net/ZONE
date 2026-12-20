# Z.O.N.E Codebase Assessment — 00 · Master Index & Executive Summary

Assessment date: 2026-08-04. Read-only senior-developer review of the entire repo. **100%
coverage** (see 09 for the file-by-file ledger). All three gates were run and are green.

---

## 1. Doc map

| Doc | Scope | Key content |
|---|---|---|
| `00` this index | All | Executive summary, conflict ledger, tech-debt rollup, risk matrix |
| `01_lua_zone_core.md` | 16 `zone_*` core scripts (manifest/events/utils/config/survival/economy) | Full function inventories, conformance to §5 rules, consolidated dead code, 6 review-priority bugs |
| `02_lua_zone_alife_weapons_hud.md` | 12 scripts (alife ×6, weapons ×3, hud, inventory, mcm) | Resolved the double-`on_game_start` question; 1 H + 4 M cross-cutting findings |
| `03_lua_adopted_legacy.md` | 8 adopted/DXML files (`ui_inventory*`, `ui_workshop`, `ui_pda_taskboard_tab`, `death_manager`, `modxml_zone_pda_tabs`) | Three ZONE seams (craft / corpse-loot / taskboard stutter), 15-script runtime substrate, probable-bug table |
| `04_configs.md` | 44 config files | Corrected 4-file authoritative map, 48-key conformance, 11-key `[hud]` gap, trade repoint audit |
| `05_tools.md` | Rust linter, PowerShell gates, Python checker, shell pipelines | All 3 gates verified clean; gap analysis |
| `06_engine.md` | `engine/` submodule + planning docs | All 8 claimed deltas verified in source; risk register |
| `07_measurements_modlists.md` | 16 CFX captures + RESULTS.md + 5 modlists | Metadata audit, blind spots (resolution, present-time metric) |
| `08_doc_drift_conflicts.md` | Docs vs docs/code, git hygiene | `death_manager` lineage drift, 5 uncommitted engine docs |
| `09_coverage_audit.md` | Every file in repo | 36 scripts / 44 configs / tools / 16+1 measurements / 51 top-level docs / engine — all accounted |

---

## 2. What the repo is (one paragraph)

Z.O.N.E is a distillation fork of S.T.A.L.K.E.R. Anomaly + the GAMMA modpack: 36 Lua scripts
(25 owned `zone_*` modules + 8 adopted/legacy UI + 1 owned DXML), 44 config files, a
complementary three-gate static toolchain, an engine submodule carrying a DX12 layer + native
DDS loader + SSAO fix + a VK layer on a feature branch, and a Phase 1–8 measurement trail
(cull log + 16 CapFrameX captures, modlist ledger). Phases 1–8 are closed; next is fork
assembly (shadow→standalone), then the installer. The codebase is small, coherent, unusually
well-documented (provenance headers on every adopted file), and the architecture rules (§5)
are actually enforced by the linter.

---

## 3. Conflict ledger (cross-references)

| # | A-side | B-side | Resolution |
|---|---|---|---|
| 1 | SURVEY_01/02 describe GAMMA's 1,075-line `death_manager` | Repo adopts the **base Anomaly 918-line** version | Real drift (08 §1#3); FORK_FLIP_PLAN's F1.2 description must cite the adopted base copy |
| 2 | Architecture §5 `npc_on_before_death` | Code has `npc_on_death_callback` | Naming drift only (08 §1#1) |
| 3 | RESULTS.md Phase-7 taskboard fix | Taskboard header: PDA render-target stutter **not** fixed (engine-side) | File header authoritative (08 §1#5) |
| 4 | FORK_DEFERRED_POLISH deferred list (black sky, graininess, overexposure) | No code fixes present | Correctly parked; don't read RESULTS.md as implying them fixed (08 §1#4) |
| 5 | `zone_core.ltx`/`loglevel` (earlier review pass) | No such file; no loglevel anywhere | **Corrected in 04 §1/§3** after direct audit |

---

## 4. Tech-debt / legacy rollup (top items, detail in per-area docs)

- **~7,000 lines of adopted legacy Lua** carrying base/GAMMA bugs by design: undefined global
  `pst` (ui_workshop:655), taskboard load-order nil-index (`pda_taskboard_mcm.op`, :711/720),
  nil-`stalker` render crash (:535), `ui_inventory:1762` wrong-local log, two global leaks
  (`InvRoundStats` rounded, `death_manager` result).
- **Three integration seams are surgical and correct** (craft → `execute_resolved`; corpse-loot
  → `spawn_corpse_loot(npc, zone_do_spawn)` with nil-fallback; taskboard time-sliced
  generation coroutine) — all shadow-safe.
- **15 runtime-substrate scripts + 3 XML are not in the repo** — satisfied only by the GAMMA
  profile merge today; must ship in the fork (03 §10).
- **Dead code:** ~15 functions / 1 field across `zone_*` (full list in 01; zero call sites).
- **11 `[hud]` thresholds + 1 dead `enabled` key** in the config layer (04 §3).
- **5 engine-planning docs uncommitted** (08 §3) — doc source-of-truth at risk.
- **No CI**: gates run manually; `-UpdateBaseline` convention unenforced (05 §8, 08 §5).
- **No wired engine build** from the repo (06 §5).

---

## 5. Risk matrix

| Risk | Sev | Likelihood | Doc |
|---|---|---|---|
| F3 dynamic population/anomaly-field flip unvalidated (highest-risk flip, replaces new-game spawns) | High | — | 02, 04 (zone_alife.ltx header) |
| Runtime substrate (15 scripts) missing from standalone fork | High | At fork assembly | 03 §10 |
| `zone_manifest._initialised` process-cache → stale MCM/`active` state on replay | Med | On restart-to-menu | 01 |
| `zone_hud` window across level changes | Med | Needs runtime test | 02 |
| Present-time FPS metric + no recorded resolution in captures | Med | Already true | 07 §4 |
| Engine submodule branch-pinned (`zone-vk-e0`) | Med | On engine drift | 06 §5 |
| `itms_manager`/MCM/`surge_manager` GAMMA-only globals unguarded in fork | Med | At fork | 03/08 |
| `elevation`/taskboard global `config` collision | Low | Load-order | 03 §10 |
| Adopted-file global leaks + 5 UI inheritance bugs | Low | — | 03 §10 |

---

## 6. Top findings a senior reviewer would flag

1. **F3 (A-Life) is the one flip that can break new-game spawns and it is unvalidated** —
   everything else is shadow-safe or observe-only.
2. **The fork is not self-contained** — 15 dependency scripts/XML must be resolved or the
   standalone build fails at runtime (the single most important assembly task).
3. **Adopted UI carries real (if low-probability) bugs** — the taskboard `pda_taskboard_mcm`
   load-order and nil-`stalker` crash paths are the two worth fixing before they bite.
4. **Config layer has one genuine defect** — the 11 `[hud]` severity thresholds are
   unreachable from the authoritative file.
5. **Documentation quality is exceptional** and mostly accurate; the `death_manager` lineage
   and the 5 uncommitted engine docs are the two integrity items to repair.

---

## 7. Process notes

- All clarifying questions were settled up front: scope = everything incl. measurements;
  output = `ASSESSMENT/` per-area docs + this index; **run the gates** (all three green);
  build on existing SURVEY/architecture docs; tools at summary depth only (function depth for
  Lua). Read-only — **no code or config edits were made**; the only repo mutation is this
  `ASSESSMENT/` folder.
- Skills reviewed as part of coverage: `cull` (Phase-1 cull recording), `frametime`
  (CFX comparison), `survey` (house survey format) — consistent with the workflows they wrap.
- `_acctest\` verified empty; `.claude/settings.local.json` noted for audit completeness.
