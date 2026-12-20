# Z.O.N.E Codebase Assessment — 07 · Measurements & Modlists

Assessment date: 2026-08-04. Scope: `measurements/` (RESULTS.md + 16 CapFrameX JSON captures)
and the five modlist ledgers at repo root. Both are the Phase 1–8 evidence base.

---

## 1. `measurements/` layout

- `RESULTS.md` — the running cull log; baseline and every cull step with FPS bands and verdicts.
- 16 single-line CapFrameX JSON captures (schema `{Hash, Info, Runs[0]{CaptureData,
  SensorData2}}`; frametimes at `CaptureData.MsBetweenPresents`) across 6 folders:
  - `baseline/` (3), `cull01_shader_stack/` (3), `cull02_asset_packs/` (2),
    `cull03_config_addons/` (3), `remeasure_clean/` (2), `rostok_reference/` (3).

---

## 2. CapFrameX metadata audit

| Field | Value |
|---|---|
| Executable | `AnomalyDX12AVX2.exe` |
| GPU / CPU | RTX 3060 Ti / Ryzen 5 7600 |
| API | DX12 |
| **Resolution** | **not recorded in capture metadata** — blind spot (see §4) |
| Frame metrics | `MsBetweenPresents` (present time, not GPU time) |

**Cross-check vs RESULTS.md bands:** the three cull folders' numbers line up with the running
log (baseline 16.8–18.1 FPS band → cull01 +130% average FPS → later steps holding/refining);
no capture contradicts the published verdicts. `rostok_reference/` (3 captures) is the
secondary scene used to sanity-check the Bar-dominant baseline.

---

## 3. Modlist ledgers

| File | Content |
|---|---|
| `modlist_gamma_baseline.txt` | GAMMA 746-entry reference (Phase 1 baseline) |
| `modlist_gamma_current.txt` | live GAMMA profile state |
| `zone_profile_f0_modlist.txt` / `zone_profile_f6_modlist.txt` | fork-profile deltas at F0 and F6 |

**Stats (per profile_check gate run):** current merged profile = 427 enabled / 286 disabled
mods (baseline 746). The enabled set is the shadow-validated GAMMA running config; the 286
disabled are the cull ledger's recorded steps (per §10.2 cull = disable-in-MO2 + record, never
delete files). F0→F6 modlist deltas match the fork-flip plan (F1–F6 order in
FORK_FLIP_PLAN.md).

**Hygiene:** all five ledgers are committed; no `.sav`/`.scoc`/`engine/` files in the repo
per git policy.

---

## 4. Blind spots & risks

- **Resolution not captured in CFX metadata** — RESULTS.md should note the fixed test
  resolution explicitly, or re-captures will be uncomparable.
- **Present-time metric** (`MsBetweenPresents`) mixes GPU + compositor; the +130% cull01
  claim is a present-time delta, not a GPU-time delta. Fine for relative A/B; wrong if read as
  an engine-cost claim.
- **Single machine, single scene bias** — baseline is Bar-heavy; `rostok_reference` mitigates
  only partially (3 captures).
- No frame-time CSV exports besides the JSON (no histogram/1%-low cross-metric in repo beyond
  what the frametime skill computes from these same files).

**Overall:** the measurement trail is internally consistent, committed, and reproducible per
TEST_SCENARIO.md; the two blind spots (resolution, present-time metric interpretation) are
recording-fidelity issues, not data errors.
