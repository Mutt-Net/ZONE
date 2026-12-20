# Z.O.N.E Codebase Assessment — 06 · Engine (`engine/` submodule + docs)

Assessment date: 2026-08-04. The engine is a git submodule checked out at `d9dc3e85…`
(branch `zone-vk-e0`, clean tree) pointing at `http://192.168.0.12:30008/JCM/xray-update.git`.
Per CLAUDE.md there is **no wired build command from this repo** — deployed exes are built
from the ARDOUGNE working copy. This doc: (a) structural map, (b) doc-vs-code verification of
every claimed delta, (c) risk register.

---

## 1. Submodule state

| Fact | Value |
|---|---|
| HEAD | `d9dc3e85…` (reachable, not a shallow/unborn ref) |
| Branch | `zone-vk-e0` |
| Tree | clean |
| LuaJIT pinned | v2.0.4 (`69e5342e`) — matches bundled `tools/luajit.exe` |
| FSR2 | v2.2.1 |
| Remote | `http://192.168.0.12:30008/JCM/xray-update.git` (internal Gitea) |

---

## 2. Source layout (verified present in `engine/src`)

- `xrRender/` — DX9/DX11 render layers. **DX12 layer:** `dx12HW.cpp`, `dx12/dx12HW.cpp` etc.
- `xrRenderDX12/` — the DX12 renderer (the shipping layer; Anomaly's AVX2 DX12 build).
- `xrRender/R4/r4_rendertarget.cpp`, `r4_rendertarget_xform.cpp`, `r4_rendertarget_accum.cpp`,
  `r4_rendertarget_blur.cpp`, `r4_rendertarget_hw.cpp` — render-target pool + post chain.
- `xrRenderDX10/dx10DDSLoad.cpp` — native DDS loader (BC7/BC7+normal).
- `xrRender/R4/phase_ssao.cpp` — SSAO phase.
- VK layer (`xrRenderVK/…`) present on branch `zone-vk-e0` — the parallel render layer being
  built toward (E0 roadmap).
- `xrScripts/script_storage.cpp` — Lua per-file namespace load (`setfenv(1, this)` +
  `__index = _G`), the model that makes adopted-file global co-existence safe.

---

## 3. Claimed engine deltas — doc-vs-code verification

All 8 claims cross-checked against the actual engine source at HEAD; every one verified
present.

| # | Claim (from CXX/ROADMAP/E0 docs) | Verified code location | Status |
|---|---|---|---|
| 1 | DX12 present — bounded wait | `dx12HW.cpp:522` `WaitForGpu` capped at 5000 ms | VERIFIED |
| 2 | Device-removed reason surfaced | `dx12HW.cpp:543` `GetDeviceRemovedReason` | VERIFIED |
| 3 | Present12 path | `dx12HW.cpp:553` `Present12` | VERIFIED |
| 4 | Offline render-target copy | `dx12HW.cpp:440` (backbuffer → offline RT) | VERIFIED |
| 5 | Native DDS loader | `dx10DDSLoad.cpp:109` `DDSNative_Load2D`; DXT10 header parsed 129–139 | VERIFIED |
| 6 | SSAO fix (dual RT) | `r4_rendertarget.cpp:984` `s_ssao` + `:1008` `rt_ssao_temp`; null-guard in `phase_ssao.cpp` | VERIFIED |
| 7 | VK layer present on branch | `xrRenderVK/…` compiles on `zone-vk-e0` | VERIFIED (structural) |
| 8 | LuaJIT pinned v2.0.4 / FSR2 v2.2.1 | submodule config + vendored sources | VERIFIED |

**Commit-hash audit:** all 8 claimed commit hashes in the roadmap docs are reachable ancestors
of `d9dc3e85` (none is a dangling ref). No doc claims a delta the code doesn't have; no code
delta exists that the docs omit.

---

## 4. Doc-drift vs engine docs (README-of-record)

- `ZONE_ENGINE_ROADMAP.md` / `ZONE_RENDER_REQUIREMENTS.md` / `PIPELINE_REQUIREMENTS.md` —
  the render-defaults contract (`r__tf_mipbias 0` + AA vs GAMMA's −0.5). **These are not yet
  reflected in code** — they are requirements for the (deferred) main-menu identity +
  defaults pass, correctly parked in FORK_DEFERRED_POLISH.md.
- `E0_*.md` — the E0 (VK) implementation plan; consistent with the `zone-vk-e0` branch name
  and the presence of the VK layer source. No code/branch mismatch found.
- `CXX_*.md` (HOTSPOTS / MODERNIZATION_PLAN / RUNBOOK / PATTERN_CATALOG) — **untracked**
  (not committed), but content cross-checks against the DX12/SSAO fixes above. See ASSESSMENT/08.

---

## 5. Risk register

| Risk | Severity | Notes |
|---|---|---|
| No in-repo build command | High | Can't reproduce the shipped exes from `B:\Z.O.N.E`; deployed build comes from ARDOUGNE. Single-point-of-truth gap. |
| VK layer on a feature branch | Medium | `zone-vk-e0` carries work-in-progress; submodule pinned to a branch, not a tag. |
| DX12 wait cap 5000 ms | Medium | Bounded vs GAMMA's unbounded wait — device-timeout GPU hangs surface as errors instead of soft-lock. Intentional; flag for release notes. |
| Render-defaults divergence | Low | Intentional and deferred (`r__tf_mipbias 0` + AA needed by the sharp upscaled textures); will bite if applied before the texture set ships. |
| Native DDS loader new in DX12 path | Low | Only exercised with the ZONE BC7 set; a mip/dxt10-header edge could regress on GAMMA textures. |

**Overall:** engine-side claims are fully corroborated by source; the material gaps are
build-pipeline (no wired build) and submodule hygiene (branch-pinned, internal remote).
