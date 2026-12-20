# Z.O.N.E Codebase Assessment — 05 · Tooling (`tools/`)

Assessment date: 2026-08-04. Summary-level per instructions (function depth reserved for Lua).
All three gates ran clean during this assessment (see §1–§3 for exact outputs).

---

## 1. `script_linter/` — Rust, std-only, no crate deps (by design)

- **Build:** `cargo build --release --manifest-path tools/script_linter/Cargo.toml`
- **Source:** `src/main.rs` (221 lines). Line-based single-pass; flags by error category;
  exits 0 clean / 1 on violations.
- **Enforces the §5 code rules:**
  - R1 — one `zone_*` namespace per script; bare globals flagged (except inside ADOPTED files).
  - R2 — only `zone_events.script` may call `RegisterScriptCallback` (DXML `on_xml_read`
    exemption via `modxml_zone_pda_tabs`).
  - R3 — manifest registration in `zone_manifest.script`; sub-files loaded by the module.
  - `ADOPTED` list (const in `main.rs`): `["ui_inventory","ui_pda_taskboard_tab","ui_workshop",
    "death_manager"]` — these skip R1; R2/R3 still apply.
- **Gate run (this assessment):** `36 script(s) checked, 0 violations`, exit 0.

**Findings:** R1's namespace check is line/prefix-based — a `zone_*` script *using* a bare
global from an adopted file would still be flagged (correct); an adopted file *containing* a
zone-owned function is skipped entirely (by design, documented). The `zone_events`-only rule is
enforced textually, so a shadowed local named `RegisterScriptCallback` is not a false positive.
No config file to tune; rules live in source.

---

## 2. `script_check.ps1` + `globals_baseline.txt` + `luajit.exe`

- **`script_check.ps1`** — two-stage gate:
  1. Syntax: parse every script via the bundled `tools/luajit.exe` (LuaJIT 2.0.4 x64, built
     from the xray-monolith engine submodule — `69e5342e`).
  2. Global-read regression: extract global reads per script, diff against
     `globals_baseline.txt`. New globals fail the gate; legitimately new globals are accepted
     with `-UpdateBaseline` **in the same commit** (forces intentionality).
  - Catches the refactor-orphaned-upvalue class of bug (the `snd_open` bug family).
- **Gate run (this assessment):** `36 scripts, syntax OK, no new globals`, exit 0.
- **`globals_baseline.txt`** — the accepted-globals whitelist (maintained).

**Findings:** the baseline-commit rule is enforced only by convention (a pre-commit hook would
automate it). `luajit.exe` version (2.0.4) matches the engine's pinned LuaJIT — correct gate
fidelity (Lua 5.1 semantics, `goto` unsupported, etc.).

---

## 3. `profile_check.py` — pre-launch static pass over the *merged* MO2 profile

- **Run:** `python tools/profile_check.py`; needs base config tree at
  `…Anomaly\tools\_unpacked_configs`.
- **Catches the layer the linter/script_check can't see:**
  - dangling specific `#include`s,
  - cross-mod global coupling (unguarded refs to a global only a *disabled* mod provides —
    the `lam2`/`stealth_mcm` class),
  - domain-ownership conflicts (an enabled mod re-shipping a ZONE-owned script *above* ZONE
    Core).
- Tiers: `error` (exit 1) vs `info` (non-fatal: guarded coupling, glob no-match, ZONE-Core-
  overridden re-ships).
- **Gate run (this assessment):** 427 enabled / 286 disabled mods; **0 error-level findings**;
  3 non-fatal glob no-match infos (Ithaca M37, Tommy Gun, Hideout Furniture); 45 guarded
  cross-mod couplings.
- **Known blind spots (documented in CLAUDE.md):** DLTX-generated missing fields, init timing,
  reload hangs — those still need a boot + log.

---

## 4. `dds_check.ps1`

- Validates the texture set (BC7/BC7+normal pairing, mip chains) against the sharp upscaled
  texture set that the ZONE render defaults (`r__tf_mipbias 0` + AA) require.

---

## 5. `zone_standalone.py`

- Fork-assembly helper: builds/validates the standalone ZONE payload (folder/zip) from the
  gamedata tree — the Phase "fork assembly" packaging path.

---

## 6. Asset pipeline (5 shell scripts)

`measure/`, `plan/`, `apply/`, `stage/` sound scripts + texture manifests:
- `sound_*.sh` — normalise/cull weapon sounds (Phase 8: `ZONE Weapon Sounds`).
- `texture_manifest.sh`, `package_textures.sh`, `asset_manifest.sh`, `model_keepcull.sh`,
  `run_sources.sh` — BC7 upscale packaging (`ZONE Textures`, 8,220 textures) + weapon-model
  10-cull + source tracking.

**Findings:** shell scripts are the only tooling without a gate (no shellcheck hook wired;
`.shellcheckrc` exists but is untracked, see ASSESSMENT/08). PowerShell gates are gated;
shell asset pipelines are run manually and validated by `dds_check.ps1` downstream.

---

## 7. Misc config

- `tools/pyproject.toml` — Python project metadata (untracked; linter/format defaults only).
- `tools/luajit.exe` — bundled interpreter (2.0.4 x64), also used for syntax checks.

---

## 8. Overall

**Health:** the three gates (linter / script_check / profile_check) form a strong,
complementary CI layer — static rules, parse+global regression, and merged-profile coupling —
each catching a distinct failure class. Gaps: configs have no schema gate; shell pipelines
aren't shellcheck-gated; the `-UpdateBaseline` convention isn't hook-enforced; no CI wiring
(repo commits run gates manually per CLAUDE.md deploy protocol). All three gates verified
clean on the current tree.
