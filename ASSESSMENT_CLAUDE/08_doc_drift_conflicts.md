# 08 — Doc Drift, Conflicts & Git Hygiene

**Reviewer:** independent pass, read-only. **Date:** 2026-08-04.
**Scope:** git state, the architecture doc, the four FORK docs, the 22 SURVEY files (index-level), and targeted cross-checks of specific documented claims against live code and config.

---

## 0. Headline

The documentation set is large (43 top-level `.md`, 13,287 lines) and unusually substantive — most of it is grounded in verified code references rather than intent. The drift that exists is of a specific and diagnosable type: **corrections are recorded where they were discovered, and not propagated back to the document that carries the wrong claim.** Four instances are documented below, one of which contradicts the file it lives in.

Git hygiene has one real issue: **six weeks of work sit on a feature branch that the repo's own stated convention forbids**, plus ~1,829 lines of untracked documentation.

---

## 1. Git state

```
repo:      B:\Z.O.N.E (git, 207 commits)
branch:    zone-vk-e0  (* current)  → origin/zone-vk-e0, last commit 2026-08-02
           master                   → origin/master,     last commit 2026-06-22
divergence: zone-vk-e0 is 1 commit ahead of master, 0 behind
```

### D-1 (medium) — the working branch violates the repo's documented git policy

`CLAUDE.md:29` states, unambiguously: *"Commit directly to `master` and push to `origin` … **no feature branches or PRs**."*

The repo is currently on `zone-vk-e0`. This is not a scratch branch — it carries `179df5c Update engine submodule + add native-VK planning/roadmap docs`, and it has been the working branch since master's last commit on **2026-06-22**, i.e. roughly six weeks. Master has not advanced in that time.

Two readings, and I can't distinguish them from the repo alone:
- The policy changed (a long-running engine-rewrite track reasonably wants isolation from `master`), and `CLAUDE.md` was not updated — in which case update `CLAUDE.md:29`.
- The branch was created ad hoc and the divergence is unintentional — in which case master is six weeks stale and should be caught up.

Either way, the instruction file that governs future work currently describes a workflow the repo is not following. Flagging as **unconfirmed which** — this needs an owner decision, not a fix I can infer.

### D-2 (medium) — 1,829 lines of untracked documentation

`git status --porcelain` returns 9 untracked paths and no modified/staged files (the tracked tree is clean — that part is good):

| Path | Lines | Note |
|---|---|---|
| `CXX_PATTERN_CATALOG.md` | 629 | substantial engine-modernisation doc |
| `CXX_MODERNIZATION_RUNBOOK.md` | 357 | " |
| `CXX_MODERNIZATION_PLAN.md` | 316 | " |
| `CXX_HOTSPOTS.md` | 83 | " |
| `ZONE_FSR2_PLAN.md` | 367 | referenced by project memory as an active workstream |
| `.editorconfig` | 52 | repo-wide editor config |
| `tools/.shellcheckrc` | 14 | lint config for **tracked** shell tools |
| `tools/pyproject.toml` | 11 | ruff config for **tracked** Python tools |
| `ASSESSMENT/` | (dir) | prior assessment pass — not read, per brief |

The four `CXX_*` docs plus `ZONE_FSR2_PLAN.md` are 1,752 lines of planning material with no backup and no history. `tools/.shellcheckrc` and `tools/pyproject.toml` are particularly worth committing: they define the lint contract for tools that *are* tracked, so the tools are versioned and the standard they're held to is not.

None of these are covered by `.gitignore` (which correctly scopes to build artifacts, IDE dirs, `tools/*/target/`, and `overwrite/`). They are simply uncommitted.

### D-3 (informational) — LFS and binary policy are correctly applied

`.gitattributes` tracks `*.dds/*.ogf/*.omf/*.ogg/*.dll/*.exe/*.spawn/*.db0/*.zip` through LFS. Exactly one file is in LFS: `tools/luajit.exe` — correctly force-added despite `.gitignore`'s `*.exe`, since `script_check.ps1` depends on it. The measurement JSONs (~100 KB each) are plain-tracked, which is the right call at that size. `CLAUDE.md:29`'s prohibition on committing saves, `engine/`, or game-install content appears to be holding — no such files are tracked or untracked in the working tree.

---

## 2. Verified claim cross-checks

I picked claims that were falsifiable against code or config and checked each.

### D-4 (medium) — `ZONE_architecture.md` still shows a callback name the project proved does not exist

`ZONE_architecture.md:271`, inside the §5.3 single-registrar example:

```lua
RegisterScriptCallback("npc_on_before_death",  function(...) zone_events.dispatch("npc_death", ...) end)
```

`measurements/RESULTS.md:155` records the correction, explicitly and by name: *"all six bridged event names verified against base Anomaly senders — **the architecture doc's `npc_on_before_death` doesn't exist**; real name is `npc_on_death_callback`."*

The code is right. `gamedata/scripts/zone_events.script:31` bridges `npc_on_death_callback`, and six SURVEY files independently corroborate that name (`SURVEY_02:226`, `SURVEY_05:47`, `SURVEY_06:41`, `SURVEY_08:132`, `SURVEY_15:103`, `SURVEY_17:279`). Only the architecture document — described in `CLAUDE.md:7` as **"the design source of truth"** — still carries the nonexistent name, in the very section a developer would copy the pattern from. The correction was found and logged in June and never made it back upstream. This is the cleanest example of the propagation problem and a one-line fix.

### D-5 (medium) — `FORK_FLIP_PLAN.md` contradicts itself about the domain active-flags

Within a single file, 15 lines apart in reading order:

- `FORK_FLIP_PLAN.md:339` (§ Cross-cutting, "Active-flag flips"): *"All `false` today (MCM-exposed)."*
- `FORK_FLIP_PLAN.md:383-386` (Status board): F1.5 `✅ economy active=true`, F2 `✅ … F2.3 active=true`, F3 `✅ active=true`, F4 `✅ active=true`.

Config is the arbiter, and it sides with the status board — all four flags are **true**:

```
gamedata/configs/zone/zone_balance.ltx:13   active = true    (survival)
gamedata/configs/zone/zone_balance.ltx:69   active = true    (economy)
gamedata/configs/zone/zone_alife.ltx:13     active = true
gamedata/configs/zone/zone_weapons.ltx:17   active = true
```

The status board was maintained as the flips landed; the prose section was written once and never revisited. Since §Cross-cutting is where someone would go to answer "what state are the flags in?", the stale line is in the more load-bearing position.

### D-6 (medium) — the `itms_manager` "~50k lines" figure was corrected in one doc and left standing in two

`FORK_ASSEMBLY_RUNBOOK.md:32` calls `itms_manager` "the **~50k-line** item router in mod 184", and §1 builds the entire flip *ordering* on that premise — it is the stated reason economy must be the keystone flip.

`FORK_FLIP_PLAN.md:99-100` corrects it directly and names the mistake: *"Base `itms_manager` is **1533 lines** (the runbook's '~50k' was GAMMA's BHS extension, not base)."* This correction caused a genuine rescope — F1.3 dropped from "neuter base itms_manager" to "settle + verify, no build" (`FORK_FLIP_PLAN.md:96-126`).

**Verified:** `C:\S.T.A.L.K.E.R Anomaly\tools\_unpacked\scripts\itms_manager.script` is **1,533 lines**. `FORK_FLIP_PLAN` is right.

But the wrong figure still stands in two places that a reader would reasonably trust: `FORK_ASSEMBLY_RUNBOOK.md:32` (the doc `CLAUDE.md:7` names as the next-step guide) and `measurements/RESULTS.md:332`. Because the runbook's §1 keystone argument rests on the number, leaving it uncorrected preserves a rationale that its own successor document has retired.

### D-7 (low) — bridged-event count is off by one in `FORK_FLIP_PLAN`

`FORK_FLIP_PLAN.md:28` states `zone_events.script` bridges **15** base engine callbacks. `gamedata/scripts/zone_events.script:21-36` defines **16** entries in `ENGINE_EVENTS`. The 16th (`on_option_change`, `:36`) was added during the Phase-7 MCM work and `RESULTS.md:291` records it as "the 16th engine event". Trivial, but it's a countable fact stated wrongly in a planning doc.

### D-8 (low) — MO2 profile path is wrong in two docs

`CLAUDE.md:21` and `SURVEY_00_index.md:50` both give the profile path as `profiles\G.A.M.M.A.\modlist.txt` — with a trailing dot on the directory name. The actual directories are:

```
C:\S.T.A.L.K.E.R Gamma\profiles\G.A.M.M.A\     (no trailing dot)
C:\S.T.A.L.K.E.R Gamma\profiles\ZONE\
```

The shell tools use the correct path (`tools/zone_texture_manifest.sh`, `tools/zone_asset_manifest.sh`), so nothing is broken — but a literal copy-paste from either doc fails. Also note `SURVEY_00_index.md:50` predates the `ZONE` profile's existence and doesn't mention it.

### D-9 — claims that checked out clean

Recording these too, since a drift review that only lists failures is misleading:

- **`FORK_FLIP_PLAN.md:70-73` (F1.1 craft takeover) — TRUE.** `ui_workshop.script:2056` calls `zone_economy_crafting.execute_resolved(...)`; the function is defined at `zone_economy_crafting.script:91`; the provenance header is at `ui_workshop.script:6`; `ui_workshop` is in the linter's `ADOPTED` list (`main.rs:29`) exactly as the adopt-and-trim pattern at `FORK_FLIP_PLAN.md:34-38` describes.
- **`FORK_FLIP_PLAN.md:141-143` (F1.4 trader config) — TRUE.** `gamedata/configs/items/trade/` holds 33 `.ltx` files plus a `presets/` directory, matching the claimed "33 files".
- **`RESULTS.md:254` "Manifest: 10/10 modules" — TRUE.** `zone_manifest.script` registers exactly 10 ids (`:16-32`): `zone_utils`, `zone_config`, `zone_events`, `zone_survival`, `zone_economy`, `zone_alife`, `zone_weapons`, `zone_hud`, `zone_inventory`, `zone_mcm`.
- **`RESULTS.md:254` "33 scripts both-gates-clean"** — now 36, both gates re-run clean today (see `05_tools.md` §0). Count moved with the code; not drift.
- **The linter's rule↔section mapping — TRUE.** `main.rs:1-18` maps R1→§5.1, R2→§5.3, R3→§5.2; `ZONE_architecture.md` has §5.1 Namespace Convention (`:173`), §5.2 Load Order Contract (`:194`), §5.3 Callback Registry (`:231`).
- **`ZONE_architecture.md` §11 exists** (`:480`, "Development Sequence"), as `CLAUDE.md:7` claims.

---

## 3. `SURVEY_00_index.md` — index-level pass

The index catalogues **21** survey files (`SURVEY_01`–`SURVEY_21`) in a table at `:13-33`, with 22 files on disk counting the index itself. Coverage claimed at `:5` is "100% — every script system, engine layer, and configuration system fully surveyed".

Topics span: codebase overview, script registry, engine C++, GOAP scheme system, event callbacks, perk artefacts, economy/loot, ZCP, DLTX/DXML, save system, spawns, workspace assets, survival needs, weapons, crafting/repair, `xr_effects`, combat AI, PDA/UI, weather/environment, dynamic anomalies (DAO), and GPU-driven rendering. Each row carries a one-line content summary and a source-size estimate. The house format described in `CLAUDE.md:33` (numbered `NN.X` sections, Architecture Overview, Core Files table, ZONE Implications closer) appears to be followed — spot-checked at header level only, per brief.

### D-10 (low) — the index header and Quick Reference are stale

`SURVEY_00_index.md` is dated `2026-06-09` (`:3`) and its Quick Reference table has not moved since:

| Line | Claim | Actual |
|---|---|---|
| `:41` | ZONE workspace "(git repo, **2 commits**, **20** survey files)" | **207** commits, **21** surveys |
| `:42` | `ZONE_architecture.md` "(**473** lines)" | **498** lines |
| `:44` | GAMMA mods "(**746** directories)" | **749** directories |
| `:50` | profile path with trailing dot | see D-8 |

The survey *table* was maintained (SURVEY_21, an E1.2-era render survey, has a row) while the surrounding metadata was not — so the index is internally inconsistent about its own date and contents. "2 commits" in particular is a striking artifact of a file written on day one and never revisited.

`SURVEY_00_index.md:59` also states `ui_inventory.script` is 3,933 lines. That describes GAMMA's stack, which is correct in context (the surveys document GAMMA, not ZONE), but a reader may confuse it with ZONE's adopted copy — trimmed to 3,234 core plus three sub-files per `RESULTS.md:285`. Worth a clarifying note given ZONE now ships a file of that name.

---

## 4. Structural observations

### D-11 (low) — the FORK doc set has no stated precedence order

Four documents describe the fork assembly, each with a `Status: <date>` line:

| Doc | Status date | Role |
|---|---|---|
| `FORK_ASSEMBLY_RUNBOOK.md` | 2026-06-14 | sequence + acceptance spec |
| `FORK_KEEPOMIT.md` | 2026-06-18 (*"draft for Mutt's approval"*) | per-domain OMIT lists |
| `FORK_FLIP_PLAN.md` | 2026-06-19 | build-level breakdown + live status board |
| `FORK_DEFERRED_POLISH.md` | 2026-06-19 (content through 06-21) | parked items |

`FORK_FLIP_PLAN.md:3-7` does state it is the build-level companion to the runbook, which is helpful. But when they disagree — as at D-6, where the flip plan explicitly overturns the runbook's keystone premise — nothing marks the runbook as superseded on that point, and a reader arriving via `CLAUDE.md:7` (which points at the runbook, not the flip plan) gets the retired version. Since `FORK_FLIP_PLAN.md` carries the live status board and the most recent corrections, it is de facto the current document; saying so at the top of the runbook would cost one line.

`FORK_KEEPOMIT.md:3` still reads *"draft for Mutt's approval … nothing executed until approved"*, yet the status board at `FORK_FLIP_PLAN.md:383-387` records F1–F5 as executed with omit sets applied. Whether the draft was approved is **unconfirmed** from the repo.

### D-12 (informational) — corrections propagate downward, not upward

D-4, D-5 and D-6 share one shape: a discovery is logged in the document *where it was made* (`RESULTS.md`, `FORK_FLIP_PLAN.md`) and the upstream document keeps the superseded claim. In each case the code is correct and the newer doc is correct — only the older, more authoritative-sounding doc is wrong. Given that `CLAUDE.md:7` directs readers to `ZONE_architecture.md` as "the design source of truth" and to `FORK_ASSEMBLY_RUNBOOK.md` as the next step, the two documents most likely to be read first are the two carrying stale claims (D-4, D-6).

This is a process gap, not a discipline one — the corrections were all *found* and *written down*. A single habit would close it: when a session discovers that a doc is wrong, fix the doc in the same commit that records the discovery.

---

## 5. Recommendations, ranked

1. **D-4** — fix `ZONE_architecture.md:271` to `npc_on_death_callback`. One line, in the document explicitly designated the source of truth, currently teaching a callback name that does not exist.
2. **D-6** — correct `~50k` → `1,533` at `FORK_ASSEMBLY_RUNBOOK.md:32` and `RESULTS.md:332`, and note in runbook §1 that the keystone rationale was rescoped by `FORK_FLIP_PLAN.md` F1.3.
3. **D-1** — reconcile branch reality with `CLAUDE.md:29`: either update the policy or merge `zone-vk-e0` to `master`.
4. **D-5** — delete or correct `FORK_FLIP_PLAN.md:339` ("All `false` today"); all four flags are true in config.
5. **D-2** — commit the five untracked planning docs and the two `tools/` lint configs.
6. **D-11** — add a precedence line to `FORK_ASSEMBLY_RUNBOOK.md` pointing at `FORK_FLIP_PLAN.md` as the live document; resolve `FORK_KEEPOMIT.md`'s "draft, pending approval" status.
7. **D-10 / D-8 / D-7** — refresh `SURVEY_00_index.md`'s header and Quick Reference; fix the `G.A.M.M.A.` path in two docs; correct 15→16 bridged events.

## 6. Verdict

This is a well-documented project by any standard — the surveys are thorough, the FORK docs reason explicitly about risk ordering and dependency, and the majority of specific claims I chose to test held up against code (D-9). The drift is narrow and shares a single cause: corrections land where they're discovered and don't travel back upstream. Four instances, all one-line fixes, but three of them sit in the documents a new reader is pointed at first.

The git hygiene issue is more consequential than the doc drift: six weeks of divergence from `master` under a policy that explicitly forbids feature branches, and 1,752 lines of unbacked planning documentation. Neither is hard to resolve; both are worth resolving before the next milestone.
