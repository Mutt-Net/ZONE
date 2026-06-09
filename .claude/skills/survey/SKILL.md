---
name: survey
description: Research a GAMMA/Anomaly game subsystem in the external source installs and write a new SURVEY_NN doc in the house format, updating the index. Use when asked to survey, document, or map a game system (e.g. "survey the artefact system", "/survey reputation").
---

Write a new survey document for the topic in $ARGUMENTS (ask if empty).

## Steps

1. **Number it**: glob `SURVEY_*.md` in the repo root; the new doc is max(NN)+1, filename `SURVEY_NN_<topic_in_snake_case>.md`.

2. **Research the read-only sources** (never write to them):
   - `C:\S.T.A.L.K.E.R Gamma\mods\` — per-mod gamedata; grep for the relevant `.script`/`.ltx`/`.xml` files across mod dirs
   - `C:\S.T.A.L.K.E.R Gamma\mods\G.A.M.M.A. modpack_patches\gamedata\scripts\` — GAMMA's own patch layer (58 files, often the final override)
   - `C:\S.T.A.L.K.E.R Anomaly\tools\_unpacked\scripts\` — base Anomaly scripts (285 files)
   - `\\ARDOUGNE\Data\H\Coding\MuttCode\CPP\xray-monolith\src\` — engine side, only if the system crosses into C++
   Identify every mod touching the system, who overrides whom (same filename in multiple mod dirs = MO2 override chain), which engine callbacks get registered, and real line counts.

3. **Check overlap**: skim `SURVEY_00_index.md` and related surveys; cross-reference (e.g. "see SURVEY_05 §5.2") instead of re-documenting.

4. **Write in house format** (SURVEY_13 is a good model):
   - Title `# SURVEY NN: <Title>`, then `---`
   - Sections numbered `NN.1`, `NN.2`, …; `NN.1` is an **Architecture Overview** with an ASCII tree of the involved scripts
   - A **Core Files** table: `| File | Path | Lines | Role |` — Path is the mod directory name (e.g. `184- Body Health System - Grokitach`), not a full path
   - Concrete mechanics: function names, config values, callback names — not prose summaries
   - Close with a `## NN.X ZONE Implications` section: what gets cut/kept/rewritten, mapped to `ZONE_architecture.md` sections

5. **Update the index**: add a row to the Survey Files table in `SURVEY_00_index.md` (number, filename, one-line content summary, approx source size read).

6. Do **not** commit — the user batches survey commits.
