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

## VK backend — current state (reconstructed from source 2026-06-21, not from recall)

Where the Vulkan work actually stands in `xrRenderVK` / `xrRenderPC_R5VK` (~1,326 lines):

**✅ Built — the foundation (Vulkan alive + a swapchain; the hardest part to start):**
- `vkHW.cpp` (896 L) — VK instance + device init
- `vkSwapchain.cpp` (153 L) — swapchain
- `vkFrame.cpp` (66 L) — frame management + basic command buffer
- `vkAllocator.cpp` (66 L) — memory allocator
- `xrRender_R5VK.cpp` / `r5vk.h` — renderer-variant scaffold

**❌ Owed — the render implementation (the bulk of E0), in build order:**
1. **HLSL → SPIR-V** shader-compile path — *FOUNDATION PROVEN (2026-06-21).* The DXC
   wrapper `xrRenderVK/vkShaderCompile.{h,cpp}` (`vk_compile_hlsl_to_spirv` via DXC
   `-spirv`, register→binding shifts t:0/s:128/b:256/u:384, define passthrough, engine-FS
   `$game_shaders$` include handler) **built and ran locally**: `AnomalyVulkan.exe` logged
   `VK shader selftest OK: 336 SPIR-V bytes` on the standalone (RTX 3060 Ti, VK API 1.4.329).
   The whole chain — DXC links, `dxcompiler.dll` loads, HLSL→SPIR-V emits — is validated.
   Build deltas needed: `vkShaderCompile.cpp`+`.h` added to `R5VK.Refactored.HW` sources;
   **`xrRenderDX10/dx10DDSLoad.cpp`+`.h` added to `R5VK.Core` sources** (the native-BC7
   loader `DDSNative_Load2D` was in the R5/DX12 target but missing from R5VK — a real gap).
   **Real shaders proven (2026-06-21):** `editor.vs` → 1932 SPIR-V bytes, `effects_sun.ps`
   → 3924 — both compiled through the path, with the include handler resolving the nested
   `.db` chain (`common.h`→`common_functions.h`→`hdr10.h`). **Key flag: `-HV 2016`** — the
   r3 set is FXC-era HLSL (vector `?:` etc.); DXC defaults to HLSL 2021 which rejects it.
   `-HV 2016` clears that whole class. Owed-item #1's *compile path* is DONE.
   **Remaining (now owed-item #2 territory, coupled):** the real `R5VK::shader_compile`
   hook drives per-shader entry/target/defines + a full 100-shader sweep — but it only
   pays off once the VK pipeline consumes the SPIR-V (`VkShaderModule`→`VkPipeline`,
   descriptor layout mirroring the t:0/s:128/b:256/u:384 shifts). The D3D11-interop stays
   until that lands.
2. **Graphics pipelines + descriptors** (bindless/descriptor-indexing — doubles as the
   E1.2 GPU-driven foundation) — *not there*.
3. **The MUST-support deferred phases** bound to the VK backend — the checklist above,
   each a parity item against the DX12 reference.
4. **Threaded command submission** (secondary command buffers / per-thread pools) — *not
   scaffolded*. The CPU-reclaim point — the whole reason for Vulkan. Architected toward,
   parked before landing.

**Read:** the unglamorous bootstrap is done; the long haul (shaders→pipelines→phases→
threading) is ahead. Parked in a good place — the foundation is the part that stalls people.

## Gaps / open (fill iteratively)

- Confirm the HLSL→SPIR-V approach (DXC compile + the blender system feeding it, vs a
  translation layer) — this is owed-item #1 and gates everything visual.
- Per-phase parity is the test list — each MUST phase is a checklist item against the DX12 reference.
