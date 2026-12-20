# Z.O.N.E Codebase Assessment (Claude, independent pass) — 00 · Master Index & Executive Summary

Assessment date: 2026-08-04. This is a second, fully independent read-only assessment of the
same repository the `ASSESSMENT/` folder already covers. It was produced by five parallel
fresh-context reviewers (one per Lua/config/tools area, each explicitly instructed not to read
`ASSESSMENT/`) plus one engine doc written directly by me using first-hand implementation
history, re-verified against live source this session. Every area doc cites file:line and marks
anything it could not verify as **unconfirmed** rather than asserting it.

**This pass had one material capability advantage over the original**: several reviewers had
live access to a base Anomaly unpacked-scripts tree (`C:\S.T.A.L.K.E.R Anomaly\tools\_unpacked\`)
and a GAMMA install (`C:\S.T.A.L.K.E.R Gamma\`) on this machine, and used them to cross-verify
claims — constant-for-constant against GAMMA source, dead-code claims against base Anomaly's own
scripts, provenance-header claims against the actual upstream files. Where this surfaced findings
the original assessment didn't have the evidence to make, it's called out in §5 below.

---

## 1. Doc map

| Doc | Scope | Key content |
|---|---|---|
| `00` this index | All | Executive summary, reconciliation against `ASSESSMENT/`, risk matrix |
| `01_lua_zone_core.md` | 16 core `zone_*` scripts | Full function inventories; 15 numbered bugs incl. two that corrupt the shadow-validation model itself (thirst-on-sleep 2× GAMMA's rate, frame-accumulated vs game-time clock drift) and a `craft.ltx` field misread that would duplicate items and drop toolkit-tier gating |
| `02_lua_zone_alife_weapons_hud.md` | 12 alife/weapons/hud/inventory/mcm scripts | 21 severity-ranked findings; proves 5 of 7 MCM options are dead controls system-wide (not just at boot); a non-atomic new-game population fallback that can double-spawn squads |
| `03_lua_adopted_legacy.md` | 8 adopted/legacy scripts (~5,400 lines, ~70% of the Lua) | 32 findings incl. 4 crash-class inherited bugs, 1 unguarded ZONE seam (`ui_workshop`'s craft delegation, unlike `death_manager`'s guarded one), 2 concurrency hazards introduced by ZONE's own taskboard performance fix, and confirmation that the linter's R1/R3 rules structurally do not apply to ~70% of the Lua surface |
| `04_configs.md` | 44 config files | Bidirectional key audit (41 authoritative keys: 40 consumed, 1 dead; 11 HUD thresholds read but absent); trade-repoint sweep confirmed clean at 33/33; one rename (`buy_supplies`) silently broke an unrelated display feature |
| `05_tools.md` | Tooling | All 3 gates actually built/run this session, all green; gate-design findings (R3 fails open, `script_check.ps1` misses subdirectories, `profile_check.py` has a dead, self-contradicting docstring for an unimplemented check) |
| `06_engine.md` | `engine/` submodule | Corrects the prior pass's central framing: the native-VK layer is not a branch marker, it already draws real per-material, per-object (static and skinned) geometry into a real G-buffer with real cross-API resource sharing, wired into the actual draw call sites |
| `07_measurements_modlists.md` | Measurements + modlists | Independently recomputed FPS stats reproduce to the decimal (measurement quality is real); found the fork profile silently reversed direction — 356 mods re-enabled between F0 and F6 against every planning doc's stated ~10–12 target, with no document acknowledging it |
| `08_doc_drift_conflicts.md` | Doc drift, git hygiene | Found the working branch has been off `master` for six weeks against the repo's own explicit no-feature-branches policy; four corrections logged downstream that never propagated to the upstream docs readers are pointed at first |
| `09_coverage_audit.md` | Every file in repo | 36 scripts / 44 configs / tools / 16 measurement JSONs + 4 modlists / 43 top-level docs / engine — accounted for, with an honest list of what this pass did *not* re-verify |

---

## 2. What the repo is (unchanged from the prior pass — for orientation only)

Z.O.N.E is a distillation fork of S.T.A.L.K.E.R. Anomaly + the GAMMA modpack: 36 Lua scripts,
44 config files, a three-gate static toolchain, and an engine submodule carrying DX12 plus an
actively-developed native-VK renderer. This pass does not dispute that framing; it re-derives the
detail underneath it independently and finds both agreement and new material.

---

## 3. Conflict ledger — internal to this pass

| # | A-side | B-side | Resolution |
|---|---|---|---|
| 1 | `zone_manifest.script:31`'s comment: `zone_mcm` boots last "so its boot config seed reaches every subscriber" | Doc 02 F-01: only one file (`zone_inventory`) subscribes to `config_changed` at all; 5 of 7 MCM options are permanently inert regardless of boot order | Doc 02's evidence (whole-tree grep + trace) is authoritative; the manifest comment describes an intent the code doesn't implement |
| 2 | `ui_workshop.script`'s header claims "mechanically identical to base, shadow-safe" | Doc 03 F-WS-1: the seam call itself is unguarded, unlike the sibling `death_manager` seam — a load failure in `zone_economy_crafting` takes down every craft in the game rather than degrading | Both true simultaneously: the *consume/spawn logic* is faithfully identical (verified statement-by-statement against base); the *safety net* around it is missing. The header conflates the two. |
| 3 | `zone_config.script:20-24`'s documented live-reconfiguration contract | Doc 01 H1 / doc 02 F-01: no domain module actually re-reads on `config_changed` | Doc language describes an aspiration, not current behavior — both docs independently converge on the same root cause from different files |
| 4 | Planning docs (`ZONE_architecture.md`, `FORK_ASSEMBLY_RUNBOOK.md`, `FORK_KEEPOMIT.md`) all target a ~10–12-module, lean standalone fork | The actual `zone_profile_f6_modlist.txt` enables 427 of 556 GAMMA-baseline mods (doc 07 M-7) | The artifact is the ground truth; the documents describe a target the artifact has moved away from without anyone writing that decision down |

---

## 4. Risk matrix (this pass)

| Risk | Sev | Doc |
|---|---|---|
| Fork profile has silently reversed direction: 356 mods re-enabled F0→F6 against a documented ~10–12 target, no written decision | **High** | 07 §3 |
| Working branch has been off `master` for 6 weeks against the repo's own explicit no-feature-branch policy | **High** | 08 §1 |
| `craft.ltx` recipe field is misread as a result count instead of a toolkit tier — would duplicate items and drop toolkit gating the moment this dead code path becomes live (it's explicitly slated to) | **High** | 01 §12 |
| 5 of 7 MCM options (`survival_active`, `economy_active`, `alife_active`, `weapons_active`, `census_period`) are permanently inert, contradicting their own UI descriptions | **High** | 02 F-01 |
| Thirst-on-sleep accrues at 2× GAMMA's real rate; needs advance on frame-accumulated time instead of game time — both corrupt the shadow-validation dataset the whole domain exists to produce | **High** | 01 §5–6 |
| New-game population fill (`zone_alife_population`) is non-atomic; a mid-pass error causes double-population instead of the documented "base populates" fallback, on the live new-game path | **High** | 02 F-02 |
| `ui_workshop`'s craft seam has no fallback if `zone_economy_crafting` fails to load — every craft in the game raises | **High** | 03 F-WS-1 |
| 4 inherited crash-class bugs in adopted UI (`GetCell_ID` nil-deref, non-atomic trade money transfer, two `death_manager` unguarded-rank/nil-float paths) | **High** | 03 §9 |
| ~7,000 lines of adopted/legacy Lua (70% of the Lua surface) are structurally invisible to the linter's R1/R3 rules | Med | 03 §10.5 |
| Two ZONE-introduced concurrency hazards in the taskboard's own performance fix (stale re-render, torn cross-module task-list visibility) | Med | 03 F-TB-1/2 |
| 11 HUD severity thresholds + 1 dead `[hud] enabled` key — HUD is un-tunable from its authoritative file and its one MCM toggle does nothing | Med | 04 F-01/F-02 |
| `ui_haruka_trade_stats.xml` + `pda_taskboard.xml` + GAMMA-layer `ui_inventory.xml` nodes are hard dependencies that fail at *construction/load* time, not gracefully, in a standalone fork | Med | 03 §11.3 |
| Native-VK G-buffer path draws real geometry but has zero shadow/lighting/particle/sky/UI coverage yet — not a regression, but a scoping trap for future readers of doc 06 alone | Med | 06 §4 |
| Engine build artifact in-tree is real but 8 days stale at assessment time | Low | 06 §6 |

---

## 5. Where this pass materially extends or corrects the original `ASSESSMENT/`

I did not have the original pass's reviewers re-read it before writing (deliberate, to keep
independence), but I read the original in full in this same conversation before commissioning
this one, so I can compare them directly now.

**Areas of strong agreement** (independent convergence, which is itself useful signal): the
`[hud] enabled` dead key and the 11 missing HUD threshold keys (original 04 §3 / this pass's 04
F-01/F-02); the `zone-vk-e0`/DX12 submodule state and the FSR2/LuaJIT pins; the 33/33 trade-file
repoint sweep being clean; all three gates running green; the `death_manager` seam being the
correctly-guarded model and `ui_workshop`'s seam lacking the same nil-fallback (original 01 §16
bug #8 vs this pass's doc 03 F-WS-1 — same finding, independently reached); the taskboard's four
unguarded runtime-substrate script dependencies.

**Findings this pass has that the original didn't surface:**

1. **The `craft.ltx` field-1 misread (doc 01, bug #1).** The original's zone_economy_registry
   coverage (`ASSESSMENT/01` §14) flagged looseness in the parser but did not catch that field 1
   is bound to a result *count* when the real schema (confirmed against `ui_workshop.script`'s own
   reader and the real GAMMA `craft.ltx`) is a toolkit *tier*. This is a correctness bug in code
   explicitly slated to become authoritative at fork assembly, not a paper cut.
2. **The MCM inertness finding is stronger and better-evidenced.** The original (`ASSESSMENT/02`
   §12) flagged the boot-seed as "H — no-op in practice... impact low." This pass's doc 02 F-01
   traces the actual consumer side and shows the impact is not low: 5 of 7 exposed options never
   take effect at any point in the session, not just at boot, because the consuming modules never
   subscribe to `config_changed` at all.
3. **The two shadow-model-corrupting survival bugs** (thirst-on-sleep rate, frame-vs-game-time
   clock) required a real GAMMA install to find — the original assessment's method section doesn't
   describe having one, and its `01` doc does not flag either. These are arguably the most
   consequential Lua findings in either pass, because they undermine the specific mechanism
   (shadow-mode value-for-value comparison) the project uses to validate every other domain before
   flipping it live.
4. **The fork-profile reversal (doc 07 M-7) is the single largest miss in the original pass.**
   The original's `07_measurements_modlists.md` covered the modlists only as measurement metadata
   (mod counts, hygiene) and did not diff F0 against F6 by mod name. This pass's diff — 356
   re-enabled, 1 disabled, against a documented ~10–12-module target — is a strategic-direction
   finding of a different order than anything else in either assessment, and it was reachable with
   a plain `diff` the original didn't run.
5. **The git-branch-policy violation (doc 08 D-1).** The original's `08_doc_drift_conflicts.md`
   covered untracked files but did not check what branch the repo was on or compare it against
   `CLAUDE.md`'s stated policy. Six weeks on a non-master branch under an explicit
   no-feature-branches rule is a hygiene finding the original had the tooling to make and didn't.
6. **The engine correction (doc 06)**, already detailed in that doc: the original's "VK layer
   present on branch — VERIFIED (structural)" undersells an actively-developed native G-buffer
   path that already draws real geometry into real draw call sites.
7. **Linter coverage gap on adopted files quantified precisely** (doc 03 §10.5): the original
   noted the `ADOPTED` exemption list exists; this pass traces exactly what that means in
   practice — R1's bare-global check never runs on ~70% of the Lua by line count, and demonstrates
   real global leaks in that untested surface (`rounded`, `result`, `pst` as a permanently-nil
   read-only global) that the project's own gates cannot detect today.

**Where the original had a finding this pass's docs corroborate but didn't add much to:** the
`death_manager` GAMMA-vs-base lineage caveat, the uncommitted engine-planning docs, the F3
A-Life-flip risk framing in general terms (this pass's doc 02 makes it concrete: F-02, the
non-atomic fill).

**Net assessment of the original pass, from this vantage point:** it was accurate wherever it
looked, thorough in its file-by-file coverage claim, and its config/tooling sections in particular
hold up well under independent re-derivation. Its two real gaps were method, not diligence: it
didn't have (or didn't use) a base-Anomaly/GAMMA reference tree for constant-level
cross-verification, and it read the modlists as measurement provenance rather than diffing them
against the fork's own stated goals — both of which this pass's tooling happened to make cheap.

---

## 6. Top findings a senior reviewer would flag (this pass, ranked)

1. **The fork profile has quietly reversed course** (07 M-7) — this needs a written decision before
   anything else in this list, because it changes what "the fork" even means.
2. **Two of the survival domain's own constants corrupt its shadow-validation purpose** (01 §5–6) —
   fix before trusting any more shadow-mode comparisons in that domain.
3. **`craft.ltx`'s field misread** (01 §12) and **the unguarded `ui_workshop` seam** (03 F-WS-1) are
   both cheap fixes sitting on paths that are either already live or explicitly scheduled to become
   authoritative — fix both before the next flip that touches crafting.
4. **5 of 7 MCM options are dead controls** (02 F-01) — undermines player trust in every other MCM
   surface even if those work correctly.
5. **The population-fill fallback can double-spawn instead of degrading to base** (02 F-02) — this
   is the flip the architecture doc itself already flags as highest-risk; this pass shows the
   documented safety net doesn't hold.
6. **Git hygiene and doc-propagation discipline** (08) — lower severity individually, but both are
   process gaps that will keep generating findings like the above if unaddressed.

---

## 7. Process notes

- Five reviewers ran in parallel as fresh general-purpose agents, explicitly instructed not to
  read `ASSESSMENT/` or each other's output, to preserve independence. The engine doc (06) was
  written directly by me, using persistent cross-session memory of hands-on work on this exact
  submodule, with every specific claim re-verified against live source in this session rather than
  asserted from memory.
- Several reviewers had access to reference installs on this machine
  (`C:\S.T.A.L.K.E.R Anomaly\tools\_unpacked\`, `C:\S.T.A.L.K.E.R Gamma\`) not confirmed as used by
  the original pass's method sections, and used them for constant-level and dead-code
  cross-verification. This is flagged wherever it materially changed a finding (§5).
- All three project gates were re-run fresh this session (not assumed from the prior pass) and
  confirmed green: linter 0/36 violations, `script_check.ps1` clean, `profile_check.py` 0
  error-level findings on the real 427-mod merged profile.
- Read-only throughout — no code or config edits were made; the only repo mutation is this
  `ASSESSMENT_CLAUDE/` folder.
