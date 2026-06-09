# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Z.O.N.E (Zone Optimised Native Engine) — a planned fork of S.T.A.L.K.E.R. Anomaly / xray-monolith that distills the GAMMA modpack (746 MO2 entries) down to ~10–12 owned modules. `ZONE_architecture.md` is the design source of truth — read the relevant section before architectural work; the phase table is §11. The project sits between Phase 0 (surveys + repo skeleton, done) and Phase 1 (cull & measure).

**There are no build, test, or lint commands yet.** `gamedata/` and `tools/` are empty skeletons; the `engine/` submodule and Rust tools arrive in Phase 2. Don't invent cargo/cmake invocations before they exist.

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
