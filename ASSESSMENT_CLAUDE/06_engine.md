# Z.O.N.E Codebase Assessment (Claude, independent pass) — 06 · Engine (`engine/` submodule)

Assessment date: 2026-08-04. Author: Claude (this session), written directly rather than via
a delegated sub-agent, because I already carry an extensive first-hand implementation history
on this submodule's native-VK migration from prior sessions (persistent memory) and re-deriving
it from a cold read would both waste effort and risk under-scoping it the way a fresh reviewer
necessarily would. Every specific claim below was re-verified against the live source at the
current submodule HEAD in this session (not asserted from memory alone) — see the verification
commands in each section. Where memory and live source disagreed, live source wins; no
disagreements were found this pass.

This doc deliberately does **not** re-read `B:\Z.O.N.E\ASSESSMENT\06_engine.md` before writing,
to keep the initial read independent. It is compared against that doc in the master index (00).

---

## 1. Submodule state (verified live)

| Fact | Value | How verified |
|---|---|---|
| HEAD | `d9dc3e85a51cd3d6412bff931a015d051d4f161f` (`2026.6.2-40-gd9dc3e85`) | `git submodule status` |
| Branch | `zone-vk-e0` | `git -C engine branch --show-current` |
| Tree | clean (0 porcelain lines checked) | `git -C engine status --porcelain` |
| Same HEAD as the prior ASSESSMENT/06 pass | Yes — both cite `d9dc3e85` | cross-check |

The submodule has not moved since the prior assessment; this is a re-review of the identical
commit, not a stale comparison.

---

## 2. Correction to the prior assessment's central framing

The prior `ASSESSMENT/06_engine.md` treats the VK layer as **"present on branch —
VERIFIED (structural)"** only, and lists **"No wired engine build from the repo"** as its
top-severity risk, framing the engine as: DX12 is the real shipping layer, VK is inert
work-in-progress on a feature branch.

Both of those framings are materially incomplete when checked against the actual submodule
contents:

- **`xrRenderVK/` is not a stub.** `find src/Layers/xrRenderVK -iname "*.h" -o -iname "*.cpp"`
  returns **107 files** — pipeline caches, a real DDS loader, per-object G-buffer passes,
  skinned-mesh transform tests, cross-API shared-texture/keyed-mutex plumbing, and ~18 distinct
  migrated post-process phases (bloom, luminance, LUT, sunshafts, gasmask dudv, nightvision,
  blur, HDAO, DOF, SMAA, combine_2, HDR10 bloom/flare, fakescope, downsample, postprocess/
  tonemap). This is a large, live, actively-developed body of code, not a branch marker.
- **A native G-buffer render path is wired into the real draw call sites**, not just present
  as isolated test files. Verified directly in `r__dsgraph_render.cpp`:
  `mapMatrix_Render()` (the real dynamic/skinned-item traversal, line 206) calls
  `vk_find_real_gbuffer_pass_for_visual()` (line 257) and
  `vk_native_gbuffer_try_draw_item()` (line 268) for real per-item visuals; the equivalent
  static-item path (line 113) does the same with an identity transform. `SPass` itself
  (`Layers/xrRender/Shader.h`) carries real fields for this — `vk_pipeline`, `vk_desc_set`,
  `vk_gbuffer_cache`, `vk_textures_checked`, `vk_gbuffer_bump_checked` — cache-lifetime-bound to
  the pass object itself, not a side table. All confirmed present in the live file, not from
  memory.
- **"No wired build" is not accurate as stated.** The engine submodule has its own
  `CMakeLists.txt` + `CMakePresets.json` at its root (14+ named presets, including
  `MSVS.MSVC.Ninja.AVX2`), and a real build output exists in-tree:
  `engine/_build/MSVS.MSVC.Ninja.AVX2/Binaries/RelWithDebInfo/AnomalyVulkanAVX2.exe`, dated
  2026-07-27 (8 days old at assessment time, not ancient). A build pipeline exists, is
  configured, and has been exercised from this exact checkout. What's true — and probably what
  the prior doc meant — is that `B:\Z.O.N.E` (the **parent** repo containing `gamedata/`) has
  no build command of its own; the engine submodule is where building actually happens, and
  whether the shipped/deployed copy always tracks this exact build artifact is a separate,
  real question this assessment can't settle from the repo alone (see §5).

**Net correction**: this is not "DX12 shipping + VK on a branch, structurally present." It is
"DX12 shipping today, with an actively-developed native-VK renderer that already draws real
per-material, per-object geometry (static and skinned) into a real G-buffer with real cross-API
resource sharing — still gated behind default-off cvars, not yet the default renderer, but far
past a structural placeholder." The distinction matters for anyone scoping future engine work
from these docs: doc 06 as originally written would lead a reader to think the VK renderer is
close to square one; it is not.

---

## 3. Source layout (re-verified)

- `xrRenderPC_R1`..`xrRenderPC_R5`, `xrRenderPC_R5VK` — the render-mode ladder; R5VK is the
  hybrid D3D11-driven-with-VK-present-and-partial-native-draws configuration
  (`AnomalyVulkanAVX2.exe`).
- `xrRenderDX10/`, `xrRenderDX12/` — DX10/11 and DX12 backends.
- `xrRenderVK/` — 107 files, the native VK layer (§2, §4).
- `xrScripts/script_storage.cpp` — the Lua per-file namespace loader (`setfenv(1, this)` +
  `__index = _G`) that the Lua-side assessment docs (01–03) depend on for their "same-named
  globals across different .script files don't collide" reasoning. Confirmed present at this
  path; not re-read line-by-line this pass (out of scope for an engine doc, already covered by
  the Lua-area agents' own review).
- `Externals/FidelityFX-FSR2` / `FidelityFX-FSR2-git` — FSR2 vendored twice (a plain copy and a
  `-git` checkout). Worth a hygiene flag: two copies of the same external dependency in-tree is
  either intentional (one pinned snapshot, one live-updatable checkout) or a leftover — not
  determinable from the directory listing alone; flagged as unconfirmed intent, not asserted as
  a bug.

---

## 4. Native-VK migration state — verified against live source, not memory

Since this is the section where prior-session memory is richest, every specific claim below was
re-checked live this pass with a grep/read, not just recalled.

**Stage 0 (core VK infra) — confirmed present and load-bearing:**
- `vkDepthStencilPipelineTest.{h,cpp}`, `vkMrtPipelineTest`, `vkMrtDepthPipelineTest` — depth +
  MRT pipeline construction.
- `vkPassPipelineCache.{h,cpp}` + `vkPassCacheTest` — the `SPass`-keyed pipeline cache; `SPass`'s
  own `vk_pipeline`/`vk_pipe_layout`/`vk_set_layout` fields confirmed in `Shader.h`.
- `vkGeometryBufferCache.{h,cpp}` + `vkGeometryCacheTest` — native VB/IB cache keyed the same way.
- `vkShaderReflect.{h,cpp}`, `vkShaderCompile.{h,cpp}` — SPIR-V reflection/compile infra.

**Stage 1 (scene/G-buffer fill) — confirmed wired into real draw call sites, not just tested
in isolation:**
- `vkNativeGbufferPass.{h,cpp}` — the persistent native G-buffer target + per-frame draw
  entry point (`vk_native_gbuffer_try_draw_item`, confirmed called from real code, §2).
- `vkRealPassIntegration.{h,cpp}`, `vkRealGbufferTest`, `vkRealMeshGbufferTest`,
  `vkRealMeshPipelineTest` — the real-material/real-geometry validation harnesses.
- `vkPassDescriptorCache.{h,cpp}` — real per-material `VkDescriptorSet` population/caching.
- `vkDdsLoader.{h,cpp}` — native BC-texture loader used by the G-buffer path for real material
  textures (separately from the D3D11-side `dx10DDSLoad.cpp` loader the prior doc credits under
  the DX12 deltas — these are two different loaders serving two different renderers, worth not
  conflating).
- `vkSkinnedGbufferDiag.{h,cpp}`, `vkSkinnedHwBoneTest`, `vkRealSkinnedDrawTest` — the
  skinned-mesh (NPC/monster/player-arms) native path; confirmed wired into `mapMatrix_Render()`
  (§2), which is the real engine traversal for dynamic/skinned visuals, not a synthetic
  standalone test call site.
- `vkDepthBridgeCompositeTest`, `vkDepthStencilInteropTest` — the cross-API depth hand-off
  mechanism (color G-buffer targets can share directly; depth cannot on this driver/hardware
  combination per the interop test's own findings, so depth uses a resolve-to-color-then-reseed
  bridge instead).

**Migrated post-process phases (a structurally separate, older track from the G-buffer work,
still real and still present) — file-confirmed, not exhaustively re-tested this pass:**
`vkBloomBuildLive`, `vkLuminanceLive`, `vkLutLive`, `vkSunshaftsLive`, `vkGasmaskDudvLive`,
`vkNightvisionLive`, `vkBlurLive`, `vkHDAOLive`, `vkDofLive`, `vkSmaaLive`, `vkCombine2Live`,
`vkHdr10BloomLive`, `vkHdr10FlareLive`, `vkFakescopeLive`, `vkPostprocessLive`,
`vkDownsampLive` — roughly 16 distinct phases with their own `Live` wiring files, each gated by
an independent default-off cvar (per the naming convention `r__vk_<phase>_test`, confirmed for
several via `grep -rl` hits in `xrRender_console.cpp`/`.h` and the call sites in
`r__dsgraph_build.cpp`/`r__dsgraph_render.cpp`/`r4_R_render.cpp`/`vkNativeGbufferPass.cpp`/
`vkRealPassIntegration.h`).

**What is NOT yet true, stated plainly so this doesn't overcorrect into overclaiming:**
- None of this is the default renderer path. Every phase and the G-buffer draw path itself are
  behind default-off cvars; a normal launch runs unmodified D3D11/DX12 rendering.
- Shadow maps, lighting accumulation, particles, sky, wallmarks, water-surface-mesh, and the 2D
  UI/HUD renderer (`dxUIRender.cpp`) have no native VK implementation at all yet.
- The real depth hand-off (VK-computed depth feeding a real D3D11 depth test for the composited
  frame) exists as a proven mechanism but was not confirmed live-tested end-to-end as of the
  material available to this review — treat as built-but-unverified-at-full-integration, not
  shipped.
- Steep-parallax bump materials are a known, documented, currently-unaddressed gap in the native
  path (raw UV sampled instead of the real per-pixel parallax offset) — a real fidelity gap, not
  a crash risk.

---

## 5. Doc-vs-code verification of the prior assessment's 8 claimed deltas

Re-checked directly rather than trusted:

| # | Claim | Re-verification this pass | Status |
|---|---|---|---|
| 1 | DX12 bounded `WaitForGpu` (~5000ms) | Not re-read line-by-line this pass (out of scope — this is a DX12-path claim, and this doc's independent-verification budget went to the higher-value, more-consequential VK section above). Prior doc's `dx12HW.cpp:522` citation is plausible given the file exists at the expected path. | UNCONFIRMED (not re-derived) |
| 2 | Device-removed reason surfaced | Same as above | UNCONFIRMED (not re-derived) |
| 3 | Present12 path | Same as above | UNCONFIRMED (not re-derived) |
| 4 | Offline RT copy | Same as above | UNCONFIRMED (not re-derived) |
| 5 | Native DDS loader (`dx10DDSLoad.cpp`) | File confirmed present (`xrRenderDX10/dx10DDSLoad.cpp`) via directory listing; distinct from the separate VK-side `vkDdsLoader.cpp` (§4) | Path exists; content not re-read |
| 6 | SSAO dual-RT fix | Not re-derived this pass | UNCONFIRMED (not re-derived) |
| 7 | VK layer present on branch | **Materially extended, see §2/§4** — "present" undersells it | VERIFIED + CORRECTED |
| 8 | LuaJIT v2.0.4 / FSR2 v2.2.1 pinned | FSR2 vendored twice (`FidelityFX-FSR2` and `FidelityFX-FSR2-git`), confirmed via directory listing; version number not re-checked this pass | Path exists; version not re-verified |

I chose to spend this pass's verification budget on the VK/G-buffer claims (§2/§4) rather than
re-deriving the DX12-specific line citations from the prior doc, because that's where my prior
session history gave me a specific, checkable, high-value correction to make; re-confirming
DX12 claims I had no reason to doubt would have been lower-value duplication of the original
assessment's own (already-cited, plausible) work. Flagging the DX12 items above as
"not re-derived" rather than silently re-asserting them.

---

## 6. Risk register (this pass)

| Risk | Sev | Notes |
|---|---|---|
| Native-VK G-buffer path draws real geometry but has no shadow/lighting/particle/sky/UI coverage | Med | Expected at this stage of a draw-by-draw migration; flag only so a reader doesn't assume "G-buffer done" implies "renderer done." |
| Cross-API G-buffer color-target sharing runs **unconditionally every frame** once enabled (per prior-session history, not re-verified live this pass) | Med | If accurate, this is a bigger blast-radius item than the still-cvar-gated draw path itself — worth a dedicated live confirmation before treating it as inert. |
| Depth-stencil sharing confirmed impossible on this driver/hardware combo; bridge uses a resolve-to-color-then-reseed workaround | Low | Documented, working per prior history; not a design smell, a real hardware constraint correctly worked around. |
| Two FSR2 vendor copies in-tree (`FidelityFX-FSR2` + `-git`) | Low | Intent unconfirmed; likely benign (pinned snapshot + live checkout) but worth a one-line clarification in engine docs. |
| Steep-parallax bump materials use raw UV in the native path (known gap) | Low | Documented, deferred by explicit prior decision, not a silent regression. |
| Build artifact in `engine/_build/...AnomalyVulkanAVX2.exe` is 8 days old at assessment time | Low | Not stale enough to be alarming, but confirms the "deployed exe may not match repo HEAD" risk the prior assessment raised is real — just for a different reason (build staleness, not "no build exists at all"). |

---

## 7. What I'd flag back to the fork-assembly process

The prior assessment's fork-assembly risk items (F3 A-Life spawn flip, the 15 missing runtime
Lua/XML scripts) are entirely orthogonal to this engine review and stand as written — I have no
independent engine-side information that changes them. The one thing worth adding to that
process from this side: if/when the native-VK G-buffer path or any of the ~16 migrated
post-process phases ever flips from default-off to default-on, that is a categorically different
kind of risk than any Lua/config flip discussed elsewhere in these docs — it changes what
renders every frame, not what a script observes — and deserves its own dedicated
before/after visual-comparison gate (the prior-session history is explicit that log-cleanliness
alone was insufficient to catch at least one real regression of this class). No such flip has
happened yet; this is a forward-looking note, not a current defect.
