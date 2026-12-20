# 05 — Tooling Review (`B:\Z.O.N.E\tools\`)

**Reviewer:** independent pass, read-only. **Date:** 2026-08-04.
**Scope:** the three pre-deploy/pre-launch gates in depth (`script_linter`, `script_check.ps1`, `profile_check.py`), plus a summary-level pass over the nine auxiliary scripts.

---

## 0. Headline

**All three gates were actually built and executed in this environment, and all three pass.** This is unusual and worth saying plainly: the repo's documented gate protocol (`CLAUDE.md:11-13`) is not aspirational — it runs, end to end, on a clean checkout, with no fabricated results.

| Gate | Ran? | Result | Notes |
|---|---|---|---|
| `script_linter.exe gamedata\scripts` | ✅ | `36 script(s) checked, 0 violations` (exit 0) | `cargo build --release` succeeded in 1.68 s, std-only, no network |
| `tools\script_check.ps1` | ✅ | `36 scripts, syntax OK, no new globals` (exit 0) | via bundled `tools\luajit.exe` |
| `python tools\profile_check.py` | ✅ | `CLEAN: 0 error-level finding(s)` (exit 0) | 427 enabled / 286 disabled mods scanned |

The `profile_check.py` prerequisite the task brief flagged as possibly missing — `…Anomaly\tools\_unpacked_configs` — **is present** on this machine, along with `_unpacked\scripts` and the GAMMA `mods\` tree, so the merged-profile pass ran for real against ~427 mods rather than being skipped.

Design quality across the three is high: each gate is aimed at a *specific class of bug that actually bit the project*, and each names the incident in its own header comment (`script_check.ps1:9-11` cites the `snd_open` upvalue crash of 2026-06-11; `profile_check.py:10-17` cites four F6 assembly crashes). That is the right way to justify a gate's existence, and it is rare.

---

## 1. `script_linter` (Rust, `tools/script_linter/src/main.rs`, 222 lines)

### What it enforces

Three rules, mapped to `ZONE_architecture.md` §5 (verified: the doc does have §5.1 Namespace / §5.2 Load Order Contract / §5.3 Callback Registry at lines 173/194/231, so the rule↔section mapping in the header comment is correct):

- **R1** (`main.rs:178-204`) — every `zone_*.script` must contain the literal line `<stem> = <stem> or {}`, and must not define bare global functions. `function foo.bar()` / `function foo:bar()` are exempt (dotted/colon names); `on_game_start` is whitelisted as the engine entry point.
- **R2** (`main.rs:163-173`) — `RegisterScriptCallback` may only appear in `zone_events.script`. Two exemptions: any line also containing `on_xml_read` (DXML dispatch), and any file whose stem is in the hardcoded `ADOPTED` list.
- **R3** (`main.rs:207-220`) — every `zone_*` script except `zone_manifest` must be either an `id` in `zone_manifest.script`'s `ZONE_MODULES` table, or a sub-file named `<registered_id>_*`.

### Hardcoded exemption list

```rust
const ADOPTED: &[&str] = &["ui_inventory", "ui_pda_taskboard_tab", "ui_workshop", "death_manager"];
```
`main.rs:29`. Four entries, each documented as adopt-and-trim legacy carrying a provenance header, exempt from R2 only.

**Cross-check:** `gamedata/scripts/` currently holds 8 non-`zone_*` files. Four are in `ADOPTED`; the other four (`modxml_zone_pda_tabs`, `ui_inventory_loot`, `ui_inventory_repair`, `ui_inventory_trade`) are **not** exempt and would be caught by R2 if they registered callbacks. They don't, so the gate is currently green — but the sub-files of an adopted module are not automatically exempted with their parent, which is a latent trip-wire rather than a bug.

`profile_check.py` computes ZONE's "owned" set independently, from disk (`profile_check.py:228-229`: every non-`zone_*` script). The two tools therefore disagree by construction — the linter's list is 4 hand-maintained names, `profile_check`'s is 8 derived names. That is defensible (they answer different questions) but the linter's list has no mechanism to notice when an entry stops being needed.

### Findings

**T-1 (medium) — R1 only catches one of the two ways to declare a bare global.**
`main.rs:179` matches on `trimmed.strip_prefix("function ")`. This catches `function foo()` but not the equally common Lua forms `foo = function() ... end` or a bare global *variable* `some_table = {}`. `CLAUDE.md:40` states the rule as "no bare globals", broader than what R1 actually enforces. The gate is narrower than its own charter. Not currently violated, but the rule as written can be bypassed without the linter noticing.

**T-2 (medium) — R3 fails open.**
`main.rs:207`: the whole R3 block is guarded on `!manifest_ids.is_empty()`. If `zone_manifest.script` is renamed, moved, or its table syntax drifts from the exact `id = "` substring the parser expects (`main.rs:109`), `manifest_module_ids` returns an empty vector and **R3 silently stops enforcing for every file** while the linter still reports "0 violations". A gate that can quietly disable itself should say so. Suggest: if `zone_manifest.script` exists but yields zero ids, emit a violation rather than skipping.

**T-3 (low) — `strip_comment` is not string-aware.**
`main.rs:126-131` truncates each line at the first `--`. A Lua string literal containing `--` (e.g. a separator constant, a URL, a printf format) silently truncates the rest of the line from analysis, which could hide a `RegisterScriptCallback` on the same line. Low likelihood, trivially fixable, worth a comment at minimum.

**T-4 (low) — the R2 DXML exemption is line-scoped and over-broad in both directions.**
`main.rs:164`: `line.contains("on_xml_read")`. A multi-line `RegisterScriptCallback(\n  "on_xml_read", ...)` would *not* be exempt (false positive); conversely any line that mentions `on_xml_read` anywhere gets a free pass for a callback registration of a completely different event (false negative). Both are unlikely in the current 36-file corpus.

**T-5 (low) — manifest id parsing sees comments.**
`main.rs:109` scans raw lines for `id = "` with no comment stripping, so a commented-out module row would still register as a valid manifest id and satisfy R3 for a file that is not actually loaded.

**Positives worth recording:** std-only with a stated rationale (`Cargo.toml:9` — "must build offline on any machine that has rustc"), which I can confirm held here; clean exit-code contract (0/1/2); violations printed in `file:line: [rule] msg` form, which is IDE-navigable.

---

## 2. `script_check.ps1` (61 lines)

Two checks per `.script`, both driven by `tools\luajit.exe -bl` (the engine's own LuaJIT, per the header comment):

1. **Syntax** — a non-zero exit from `luajit -bl` is a parse failure (`script_check.ps1:36-41`).
2. **Global-read regression** — every `GGET` opcode in the bytecode listing is extracted (`:42`), the per-file set is diffed against `tools\globals_baseline.txt`, and **new** globals fail (`:44-51`). `-UpdateBaseline` rewrites the baseline instead of comparing (`:54-56`).

`globals_baseline.txt` is one `basename: space-separated globals` line per script (8,206 bytes, 36 lines matching the current script count). Skimmed only.

This is a genuinely clever gate. Reading the *bytecode's* global-access opcodes rather than parsing the source means it catches the exact failure mode that motivated it: a refactor that relocates a function and leaves behind an upvalue that now resolves to a nonexistent global. A source-level linter would not see that.

### Findings

**T-6 (medium) — `script_check` and `script_linter` disagree on what "the scripts directory" means.**
The linter walks recursively (`main.rs:79-98`, explicit directory stack). `script_check.ps1:31` uses `Get-ChildItem $scriptsDir -Filter *.script` with **no `-Recurse`**. Today all 36 scripts are flat, so both see 36 files and the divergence is invisible. The moment anyone adds a subdirectory under `gamedata/scripts/`, the linter will check it and `script_check` will silently skip it — while both still report success. Adding `-Recurse` costs nothing and removes a future silent gap.

**T-7 (low) — the baseline-update convention is documented but unenforced.**
`CLAUDE.md:12` says legitimate new globals are accepted with `-UpdateBaseline` "in the same commit". Nothing in the tool checks or encourages this; `-UpdateBaseline` unconditionally overwrites the baseline with the current state, including any accidental regression it was meant to catch. This is an acceptable escape hatch, but it is the gate's single point of defeat and depends entirely on discipline.

**T-8 (informational) — the check is one-directional by design.**
Only *new* globals fail. A global that disappears (dead code, a removed dependency) never trips the gate, and the baseline then carries a stale entry indefinitely. That is the correct trade-off for a regression gate; noted so it isn't mistaken for full coverage.

**T-9 (informational) — `2>&1` on a native exe under Windows PowerShell 5.1.**
`script_check.ps1:36` redirects `luajit.exe`'s stderr into the pipeline. In PS 5.1 this can wrap native stderr lines in `NativeCommandError` records and perturb `$?`. The script reads `$LASTEXITCODE` rather than `$?`, which is the right choice and sidesteps the problem — it ran cleanly here. Flagged only so a future edit doesn't switch to `$?`.

---

## 3. `profile_check.py` (268 lines)

The most substantial of the three, and the only one that sees the *merged* MO2 profile — base Anomaly + ~427 enabled GAMMA mods — which is the layer where mod-integration crashes actually live.

### What it runs

Three checks, all executed and all clean on `zone_profile_f6_modlist.txt`:

- **[1] Dangling `#include`** (`check_includes`, `:100-120`) — resolves every `#include "…"` in every enabled mod's `.ltx` against an index of all config paths from base + enabled mods, trying both include-relative and configs-root-relative candidates, collapsing `a/../`. Globs that match nothing are downgraded to non-fatal info. **Result: 0 fatal, 3 glob no-match.**
- **[2] Cross-mod coupling** (`check_coupling`, `:146-170`) — finds identifiers that are indexed (`X.` or `X[`) in an enabled mod's script but are provided only by a *disabled* mod. Locals, function parameters, and assigned names are excluded; a reference is "guarded" if the global is tested standalone (`if X`, `X and`, `if not X`, `X == / ~=`) — critically, `if X.field` is explicitly **not** a guard, since that indexing *is* the crash (`_guarded`, `:134-144`, with a well-written docstring). Guards cluster by provider mod, so `if magazines` covers `magazine_binder`. **Result: 0 unguarded, 45 guarded.**
- **[3] Domain-ownership conflict** (`check_domain`, `:189-204`) — an enabled mod re-shipping a ZONE-owned script is only an error if it sits *above* `ZONE Core` in the modlist (higher MO2 priority ⇒ it wins). Below is expected substrate. **Result: 0 winning, 6 overridden.**

The severity model is the strongest thing here: it separates fatal from informational on a real mechanism (specific vs glob include; unguarded vs guarded ref; above vs below ZONE Core in priority) rather than on a hand-tuned allowlist. That is why the output is 0 errors and 54 infos rather than a wall of noise nobody reads.

### Findings

**T-10 (medium) — dead code plus a self-contradicting docstring.**
`check_dltx_dupes` is fully implemented at `:174-187` and **is never called**. The module docstring at `:16-17` lists DLTX duplicate detection as check 3, one of four things the tool "Catches", complete with the incident it was written for ("the `wpn_val_snd_shoot` crash"). The runtime output at `:260-262` correctly says the opposite: `[deferred] DLTX duplicate sections + UI texture refs: not implemented`. So a reader of the docstring believes duplicate-section crashes are gated; they are not. `CLAUDE.md:13` describes only the three implemented checks and is correct. Fix is a two-line docstring edit — move item 3 into the "can't catch" paragraph — plus either delete `check_dltx_dupes` or wire it in behind a flag.

**T-11 (low) — `check_coupling`'s local-name suppression is over-broad.**
`:158` folds every `ASSIGN` match (`X =`) in the file into the `locals_` set. A file that assigns to a name *anywhere* — including in an unrelated branch, or an intentional global write — will thereafter never report a coupling risk for that name, even where it is genuinely indexing a disabled mod's global. This is a deliberate false-positive/false-negative trade (the docstring at `:148-149` says it "kills generic name collisions like 'stack'/'dialog'"), and given the 0-unguarded result is what makes the tool usable, it is probably the right call — but it means "0 unguarded" is a weaker statement than it looks.

**T-12 (low) — `ENGINE_GLOBALS` is a hand-maintained 44-name list.**
`:37-43`. Anything the engine exposes that isn't listed and isn't backed by a same-named `.script` could show up as a false coupling hit. The guard-detection layer absorbs most of this in practice. Worth a comment noting it needs extending when engine bindings change.

**T-13 (low) — hardcoded absolute defaults.**
`:30-34` hardcode `B:/Z.O.N.E/…` and `C:/S.T.A.L.K.E.R …`. All five are overridable via CLI flags, so this is convenience rather than a defect, but it does mean the tool cannot run on any other machine without four flags. Consider deriving `D_ZONESCR` from `__file__`.

**T-14 (informational) — display truncation, not count truncation.**
Findings are printed with `[:40]` / `[:15]` / `[:30]` slices (`:235-257`) but `errors` accumulates over the full lists (`:239, :248, :258`), so the exit code is always correct even if the console output is elided. Correct, and easy to misread as a cap — noting it for whoever next reads the output.

---

## 4. Auxiliary tools — summary pass

All present and consistent with what the docs claim. One paragraph each.

**`dds_check.ps1`** (81 lines) — a loader-compatibility validator that deliberately mirrors `engine/src/Layers/xrRenderDX10/dx10DDSLoad.cpp`'s parse logic byte for byte, in order to answer a question `nvddsinfo` cannot: would the *engine's* native DDS loader accept this file, or silently reject it and fall back to D3DX11 (⇒ magenta)? It re-walks the full mip chain computing block-aligned pitch per level (`:53-60`) and compares the required byte count against the actual file size, calling out DX10-header cases the loader declines (cube/array/non-TEXTURE2D, `:41-46`) and warning on `_SRGB` and non-multiple-of-4 dimensions. `measurements/RESULTS.md:189` records this catching a real acceptance question during the BC7 bulk-run pre-flight. This is the highest-value auxiliary tool in the folder — it encodes engine behaviour that would otherwise only be discoverable by rendering a magenta texture.

**`zone_standalone.py`** (98 lines) — bakes the active MO2 overlay into a single real `gamedata`. `--manifest` is a dry run reporting merged file count, total size, conflict count, and a by-mod contribution breakdown; `--build TARGET` robocopies each enabled mod in *reverse* priority order so higher-priority mods overwrite. Correctly implements MO2's "modlist top = highest priority" semantics in both directions (`:25-32` reads high→low for resolution, `:82` reverses for copying). Does not copy the base install — explicitly out of scope, documented at `:16-17`. Not executed in this review (it writes tens of GB).

**`zone_texture_manifest.sh`** — resolves the texture set against MO2 load order, emitting `zone_texture_winners.txt` (relpath → winning mod) and a conflicts file. Motivation stated up front: upscaling load-order *losers* wastes GPU time and recreates the same conflict at high resolution.

**`zone_asset_manifest.sh`** — the generalised form of the above, parameterised as `<label> <gamedata-subdir> <ext-list>` so the same winner/loser resolution works for meshes and sounds as well as textures. Good factoring; the texture-specific script arguably should have been retired into it.

**`zone_run_sources.sh`** — intersects the texture winners with the three role buckets (diffuse/seamless/normals) to emit the exact input list per upscale run, so the GPU grind only processes files that will actually be served in game.

**`zone_package_textures.sh`** — assembles upscaled output into the deployable `ZONE Textures` MO2 mod by stripping the `<modname>/` prefix (the engine resolves by relpath alone). `RESULTS.md:225-227` records that this grew empty/truncated-upscale detection with passthrough-to-original, atomic copy-to-temp-then-rename, and idempotent skip, after a zero-byte `.dds` FATAL'd the engine at the main menu.

**`zone_model_keepcull.sh`** — derives a keep/cull recommendation for weapon model/anim mods from the winners files: a mod serving zero winners is fully overridden, so culling it is a provably no-op change in game; few winners ⇒ REVIEW. A clean, evidence-based culling criterion rather than a judgement call.

**`zone_stage_sounds.sh`** — flattens the winning weapon `.ogg` files out of scattered mod folders into one staging tree, eliminating 5,160 random small-file reads across the mod stack during the measure pass.

**`zone_sound_measure.sh` / `_plan.sh` / `_apply.sh`** — the three-pass weapon-sound normalisation pipeline. *Measure* runs one `ffmpeg` per file (EBU R128 LUFS, true-peak, duration parsed from the same invocation's stderr — no separate `ffprobe`), fanned across cores with cgroup-aware job counts that deliberately leave a core free for the concurrently running GPU upscaler. *Plan* is pure awk with no ffmpeg dependency, so gain tables can be re-derived at different `--tolerance`/`--ceiling` without re-measuring — a genuinely good separation, and the reason the four bugs in `RESULTS.md:211-215` were cheap to fix. *Apply* re-encodes only the files the plan targets and copies everything else through unchanged, so the resulting overlay is self-complete without quality loss on untouched audio.

**Housekeeping:** `tools/.shellcheckrc` (`enable=all`, two documented suppressions) and `tools/pyproject.toml` (ruff, line-length 100) exist and are sensible — but **both are untracked in git** (see `08_doc_drift_conflicts.md` §4). Lint configuration for tracked tools should itself be tracked.

---

## 5. Recommendations, ranked

1. **T-10** — correct `profile_check.py`'s docstring; it currently advertises a crash class it does not check. Highest value/effort ratio in this document.
2. **T-2** — make `script_linter` R3 fail loudly rather than silently no-op when the manifest yields no ids.
3. **T-6** — add `-Recurse` to `script_check.ps1:31` so the two ZONE-scoped gates cover the same file set.
4. **T-1** — extend R1 to the `foo = function()` and bare-global-assignment forms, or narrow the documented rule in `CLAUDE.md:40` to match what is enforced.
5. Track `tools/.shellcheckrc` and `tools/pyproject.toml`.
6. **T-3/T-4/T-5** — low-severity parser sharpening in the linter; worth a single cleanup pass, not urgent.

## 6. Verdict

The gate layer is the strongest-engineered part of what I reviewed. Three independent tools, three genuinely different scopes (ZONE syntax/architecture → ZONE runtime globals → merged 427-mod profile), each traceable to a specific production incident, all runnable and all green. The defects found are narrowness and documentation drift, not incorrectness: no gate reports a false pass on anything it claims to check, with the single exception of `profile_check.py`'s docstring claiming a check that was never wired up.
