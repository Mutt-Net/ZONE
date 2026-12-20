# Z.O.N.E Codebase Assessment — 08 · Doc Drift, Conflicts & Repo Hygiene

Assessment date: 2026-08-04. Scope: cross-doc drift (docs vs docs, docs vs code), the fork-
coupling risks, and git-state hygiene. Supersedes nothing; feeds the master index's conflict
ledger (ASSESSMENT/00 §3).

---

## 1. Doc-vs-code drift

| # | Drift | Real state | Impact |
|---|---|---|---|
| 1 | Architecture §5 lists `npc_on_before_death` | Real callback is `npc_on_death_callback` (base + `zone_alife_death.script`) | Naming drift only; no code breaks |
| 2 | `itms_manager` described as a ZONE dependency | It's a GAMMA mod-provided global, only shimmed (ui_inventory:33–36); **absent from the repo** | Confirms the runtime-substrate list (ASSESSMENT/03 §10) |
| 3 | SURVEY_01/02 describe GAMMA's 1,075-line `death_manager` | Repo adopts the **base Anomaly 918-line** version | Lineage caveat for F1.2 hand-off (see ASSESSMENT/03 §8) |
| 4 | `FORK_DEFERRED_POLISH.md` deferred list | Black sky, graininess, overexposure — none fixed in code yet | Correctly parked; do not read RESULTS.md as implying them fixed |
| 5 | MCM / `surge_manager` fork-coupling | `zone_mcm` boot-seed is a no-op at game start (`ui_mcm` nil); `surge_manager` is a GAMMA mod the fork must ship | Runtime coupling debt (ASSESSMENT/02) |
| 6 | CLAUDE.md "36 scripts" | Verified: exactly 36 files in `gamedata/scripts` | Consistent |

---

## 2. Fork-coupling ledger (what the standalone fork must still ship)

The repo's 36 scripts are **not** self-sufficient at runtime; the merged GAMMA profile
satisfies ~15 dependency scripts and runtime XML that the fork-assembly must either ship or
re-resolve (full list in ASSESSMENT/03 §10): `axr_task_manager`, `task_manager`, `dialogs`,
`xr_logic`, `itms_manager`, `utils_ui`, `utils_xml`, `utils_item`, `utils_obj`, `item_parts`,
`ui_pda_encyclopedia_tab`, `blacklist_helper`, `z_taskboard_overrides`, `a_taskboard_utils`,
`pda_taskboard_mcm` + XML `ui_inventory.xml`, `ui_haruka_trade_stats.xml`, `pda_taskboard.xml`.
The profile_check gate classifies each coupling as guarded (non-fatal) vs unguarded (error) —
all 45 current couplings are guarded.

---

## 3. Git-state hygiene

- HEAD `179df5c` on `master`; **untracked** (`git status ??`): `CXX_HOTSPOTS.md`,
  `CXX_MODERNIZATION_PLAN.md`, `CXX_MODERNIZATION_RUNBOOK.md`, `CXX_PATTERN_CATALOG.md`,
  `ZONE_FSR2_PLAN.md`, `tools/.shellcheckrc`, `tools/pyproject.toml`.
- The 4 CXX docs and ZONE_FSR2_PLAN are engine-planning material referenced by ASSESSMENT/06 —
  they exist on disk but are **not committed**, so the engine-doc audit §4 relied on uncommitted
  files. Risk: they never land in the repo and the delta-claims lose their source-of-truth.
- No saves/engine-submodule-content in the tree (git policy respected).
- `engine/` correctly stays a submodule pointer (no content committed).

---

## 4. Conflicts between docs

- **F1.2 death_manager lineage** (doc #3 above): FORK_FLIP_PLAN lists the GAMMA overrides
  stack being collapsed, but the adopted file is the base version. The flip plan should cite
  the adopted base copy, not the GAMMA one, or the F1.2 hand-off description misleads.
- **RESULTS.md FPS bands vs measurement metadata** — consistent (ASSESSMENT/07 §2), no conflict.
- **CLAUDE.md vs `zone_hud` staleness** — CLAUDE.md implies the taskboard stutter was Phase-7
  fixed; the residual PDA render-target stutter is engine-side and documented in the taskboard
  header as *not* fixed. Minor doc-vs-doc tension; the file header is authoritative.

---

## 5. Hygiene / process findings

- **No CI wiring:** gates run manually per the CLAUDE.md deploy protocol (linter + script_check
  before every deploy; profile_check before profile changes). Nothing enforces this in-repo.
- **`-UpdateBaseline` convention** is manual; a pre-commit hook would catch baseline bloat.
- Untracked `tools/.shellcheckrc` + `tools/pyproject.toml` mean the shell/Python tooling's
  intended config is not versioned — silent drift risk in the asset pipelines.
- Survey doc house format is honored (SURVEY_00 index up to SURVEY_21; ASSESSMENT/09 audits
  all 22).

**Overall:** one real doc-vs-code divergence (`death_manager` lineage) and one material
hygiene risk (5 engine-planning docs uncommitted); everything else is accurate and current.
