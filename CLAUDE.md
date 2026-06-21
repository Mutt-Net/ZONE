# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Z.O.N.E (Zone Optimised Native Engine) — a planned fork of S.T.A.L.K.E.R. Anomaly / xray-monolith that distills the GAMMA modpack (746 MO2 entries) down to ~10–12 owned modules. `ZONE_architecture.md` is the design source of truth — read the relevant section before architectural work; the phase table is §11. Phases 1–8 closed (1–6 on 2026-06-10: cull & measure; triad + linter; `zone_survival`; `zone_economy`; `zone_alife`; `zone_weapons`; Phase 7 UI on 2026-06-12: owned inventory adopt-and-trim, MCM aggregator, taskboard stutter fix, PDA tab strip; Phase 8 assets on 2026-06-18: 8,220-texture BC7 upscale → `ZONE Textures`, weapon-model 10-cull, weapon-sound normalisation → `ZONE Weapon Sounds` — all shadow/parallel-validated in GAMMA) — see `measurements/RESULTS.md`. Next per §11/the runbook is **fork assembly** (shadow→standalone, `FORK_ASSEMBLY_RUNBOOK.md`), then Phase 9 (installer). Deferred to fork assembly: all ownership flips (zone_inventory replacing ui_inventory, domain `active` flags), the map cull and main-menu visual identity, and the ZONE render defaults (`r__tf_mipbias 0` + AA, which the sharp upscaled texture set needs vs GAMMA's −0.5). ZONE scripts deploy to GAMMA via the `ZONE Core` mod in the MO2 profile — keep `B:\Z.O.N.E\gamedata` and that mod folder in sync when scripts change. Before every deploy run both gates: `script_linter.exe` + `tools\script_check.ps1`.

## Commands

- **Lint scripts**: `tools\script_linter\target\release\script_linter.exe gamedata\scripts` (build it with `cargo build --release --manifest-path tools\script_linter\Cargo.toml`; std-only, no crate deps by design). Run it after touching anything under `gamedata/scripts/`. Exit 0 clean, 1 violations.
- **Check scripts**: `tools\script_check.ps1` — syntax (parse via `tools\luajit.exe`, built from the engine's LuaJIT) + global-read regression against `tools\globals_baseline.txt`. Run it together with the linter before every deploy; legitimate new globals are accepted with `-UpdateBaseline` in the same commit. Catches refactor-orphaned upvalues (the `snd_open` class of bug).
- **Validate the active profile**: `python tools\profile_check.py` — the pre-launch static pass over the *merged* MO2 profile (base Anomaly + ~400 enabled GAMMA mods), the layer the linter/script_check don't see. Run it before applying a `zone_profile_*` change. Catches: dangling specific `#include`s, cross-mod global coupling (unguarded refs to a global only a *disabled* mod provides — the `lam2`/`stealth_mcm` class), and domain-ownership conflicts (an enabled mod re-shipping a ZONE-owned script *above* ZONE Core). Exit 0 clean, 1 on error-level findings; "info" tiers (guarded coupling, glob no-match, ZONE-Core-overridden re-ships) are non-fatal. Needs the base config tree unpacked at `…Anomaly\tools\_unpacked_configs`. NOT caught (runtime/order-dependent): DLTX-generated missing fields, init timing, reload hangs — those still need a boot + the log.
- `engine/` is a git submodule → `http://192.168.0.12:30008/JCM/xray-update.git` (branch `dev`, the local working copy lives at `\\ARDOUGNE\...\xray-monolith`). `git submodule update --init` after clone. There is no wired engine build command from this repo yet — the deployed exes are built from the ARDOUGNE working copy.
- No game/test harness exists yet beyond the measurement protocol in `TEST_SCENARIO.md`.

## External reference dirs (read-only)

Consult these freely for research; **never write to them**:

- `C:\S.T.A.L.K.E.R Gamma\` — GAMMA install: mods at `mods\`, GAMMA's own script patches at `mods\G.A.M.M.A. modpack_patches\gamedata\scripts\`, MO2 profile at `profiles\G.A.M.M.A.\modlist.txt`
- `C:\S.T.A.L.K.E.R Anomaly\` — base Anomaly: unpacked scripts at `tools\_unpacked\scripts\` (285 files)
- `\\ARDOUGNE\Data\H\Coding\MuttCode\CPP\xray-monolith\` — engine source (becomes the `engine/` submodule)

Full path map: `SURVEY_00_index.md` § Quick Reference. Culling (Phase 1) means *disabling mods in the MO2 profile and recording it* — never deleting files (`ZONE_architecture.md` §10.2). The user toggles mods in MO2; Claude only records snapshots via `/cull`.

## Git

Commit directly to `master` and push to `origin` — the internal Gitea at `http://192.168.0.12:30008/Hol/ZONE` (private); no feature branches or PRs. Commit messages use the existing lowercase `type: summary` style (`docs:`, `phase-0:`, `cull:`). Never commit saves (`.sav`/`.scoc`), `engine/`, or anything from the game installs; binary asset types are LFS-tracked per `.gitattributes`.

## Survey docs

GAMMA research lives in `SURVEY_NN_<topic>.md` (00 = index). House format: title `# SURVEY NN: <Title>`, sections numbered `NN.X` starting with an Architecture Overview, a Core Files table (`| File | Path | Lines | Role |` — Path is the mod directory name), concrete mechanics with function names and config values, closing with a `ZONE Implications` section. Every new survey gets a row in the `SURVEY_00_index.md` table. Use `/survey <topic>`.

## Code rules (Phase 2+, when Lua lands)

From `ZONE_architecture.md` §5 — the future `script_linter` enforces these; write to them from the start:

- Every script is one `zone_*` namespace; no bare globals.
- Only `zone_events.script` calls `RegisterScriptCallback`; everything else subscribes via `zone_events.subscribe` with an explicit priority. (DXML `on_xml_read` registrations are the one exemption.)
- New modules register in `zone_manifest.script` with explicit deps; a module's sub-files are loaded by the module itself, not listed in the manifest.
- `.ltx` tuning lives in authoritative files under `gamedata/configs/zone/` — no DLTX override stacking.
