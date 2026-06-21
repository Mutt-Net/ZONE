# Z.O.N.E Render Requirements — the Vulkan engine's target spec (E0.0)

**Status:** 2026-06-21. The bounded render surface the threaded Vulkan backend must
support, derived from the standalone (`B:\STALKER-ZONE`). This is what turns "port xray
to Vulkan" (unbounded) into "make *these* features run on threaded Vulkan" (finite). The
spine is `ZONE_ENGINE_ROADMAP.md` E0; this is its acceptance surface + gap-list.

Principle: **support what Z.O.N.E actually uses, skip what it doesn't, fill gaps as they
surface** — the fork-assembly discipline applied to the engine.

## Renderer target

- **Target: renderer_r5 / Vulkan only.** The fork runs r5 (DX12 today). The Vulkan
  backend is the real-threaded r5 equivalent.
- **Dead paths — DO NOT port:** R1 (DX8, static lighting), R2/R2.5 (DX9), and the legacy
  R3/R4 *as shipping targets*. Their shaders (`shaders/r1` 25, `shaders/r2` 30 = 55 files)
  are dead weight. NB the *code* in `xrRenderPC_R4`/`xrRenderDX10` is the shared
  implementation r5 compiles — that stays; what's dropped is shipping R1/R2 as renderers.

## Shaders

- **Target set: `shaders/r3` (100 files, DX10/11-class HLSL).** `shaders/r5` is empty —
  r5 reuses r3. These are the shaders the Vulkan backend must run.
- **Requirement: HLSL → SPIR-V.** The threaded Vulkan backend needs an HLSL→SPIR-V path
  (DXC, or a cross-compiler) + the xray blender/shader system feeding it. *This is the
  single biggest E0 engine task* — the pipeline-state + shader-compile layer.
- **SKIP: the ssfx/SSS shader set** — 0 ship in the standalone; not a requirement.

## Render phases — MUST support (the core deferred pipeline)

From `r4_rendertarget`, the phases the fork's path actually runs:
- **Geometry/lighting:** `scene_prepare/begin/end`, `accumulator` (+ accum_direct / point /
  spot / reflected / omnipart), shadow maps (`smap_spot_clear`, minmaxSM), `occq`.
- **AO:** `ssao`, `hdao` (the SSAO-fix path, already engine-hardened — carry it).
- **Composition:** `combine`, `luminance` (tonemap/adaptation), `lut`, `bloom`/`pp_bloom`/
  `hdr10_bloom`, `blur`, `dof`, `sunshafts`, `pp`, `downsamp`.
- **AA:** `smaa` (ssfx-independent — the proven AA; carry it).
- **World effects:** `wallmarks`, `rain` (+ draw_rain), volumetrics (`vol_accumulator`,
  `combine_volumetric`, `draw_volume`).
- **Device modes:** `nightvision`, `heatvision`, `gasmask_drops`/`dudv`, `fakescope`
  (3DSS scopes — Z.O.N.E ships these, see ZONE Textures/3DSS).

## Render phases — SKIP (omitted in Z.O.N.E)

The **entire `phase_ssfx_*` family** — Screen Space Shaders (Ascii1457), cut from the
fork for the perf win: `ssfx_ao`, `ssfx_il`, `ssfx_ssr`, `ssfx_sss`, `ssfx_taa`,
`ssfx_water_blur`/`water_waves`, `ssfx_rain`, `ssfx_motion_blur`, `ssfx_bloom`,
`ssfx_fog_scattering`, `ssfx_volumetric_blur`. ~13 of the heaviest modern-effects phases,
**none ported.** (E2's TAA is built fresh on E1's motion vectors, *not* revived from
`ssfx_taa`.) This is the bulk of the scoping win.

## Asset formats — MUST support

- **Textures: DDS incl. BC7 (DX10 header)** — the ZONE Textures set. The DX12 path's
  native-BC7 loader must have a Vulkan equivalent (Vulkan supports BC7 natively;
  `VK_FORMAT_BC7_*`). NB the menu/pre-level path must also read BC7 or keep non-BC7
  fallbacks (see the standalone logo fix).
- **Models:** `.ogf` / `.omf` (xray skinned/static meshes) — unchanged, geometry-format,
  backend-agnostic.
- **Shaders:** the r3 HLSL set above.

## HW-abstraction surface (the threaded backend — deeper survey owed)

What the Vulkan backend provides under the shared render code (to be specified against
`xrRenderDX10`'s HW layer / `dx12HW` so the shared phases bind to it):
- Device + swapchain (borderless; the DX12 device-reset/alt-enter class must not recur).
- **Threaded command-buffer recording** (the CPU-reclaim point — the whole reason for VK).
- Descriptor management (bindless/descriptor-indexing — also the E1.2 GPU-driven foundation).
- Pipeline-state objects fed by the HLSL→SPIR-V path.
- Render targets matching the MUST phases above.

## Acceptance (E0 done)

1. Fork boots + plays + visually correct on `AnomalyVulkanAVX2.exe`, parity with the DX12
   standalone across the MUST phases (SSAO, SMAA, shadows, volumetrics, BC7, 3DSS scopes).
2. Threaded submission real + measured: CPU-profile the Rostok run DX12 vs VK; VK reclaims CPU.
3. The DX12 path becomes legacy/fallback; E1+ targets Vulkan.

## Gaps / open (fill iteratively)

- The HW-abstraction surface above needs a code-level survey of the current VK backend
  (`xrRenderVK`/`R5VK`) vs DX12 to see how much exists vs is owed.
- Confirm the HLSL→SPIR-V approach (DXC reflect + the blender system, or a translation layer).
- Per-phase parity is the test list — each MUST phase is a checklist item against the DX12 reference.
