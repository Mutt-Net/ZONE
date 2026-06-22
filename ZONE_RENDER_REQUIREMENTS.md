# Z.O.N.E Render Requirements — Vulkan Backend Audit & Target Spec

**Status:** 2026-06-22. Updated from source-audit of `engine/` (xray-monolith commit
882847ad). This is the bounded render surface the threaded Vulkan backend must support,
derived from the standalone (`B:\STALKER-ZONE`). It turns "port xray to Vulkan"
(unbounded) into "make *these* features run on threaded Vulkan" (finite).

The spine is `ZONE_ENGINE_ROADMAP.md` E0; this doc is the acceptance surface + gap-list
+ source-audited architecture.

Principle: **support what Z.O.N.E actually uses, skip what it doesn't, fill gaps as they
surface** — the fork-assembly discipline applied to the engine.

---

## Milestone — native VK boots + plays (2026-06-22)

The R5VK Vulkan backend now **boots, runs full-screen borderless, loads levels, and plays**
on the standalone (`AnomalyVulkanAVX2.exe`) — built + tested entirely locally, banked on
engine branch `zone-vk-e0`. What it took beyond E0.0:

- **First native VK render path** — `xrRenderVK/vkBlitPipeline.{cpp,h}`: a fullscreen pipeline
  (renderpass / pipeline / descriptors / framebuffers, shaders via `vk_compile_hlsl_to_spirv`)
  replacing `vkCmdBlitImage` in `VKPresent`. The scaffolding all future native phases reuse.
- **Boot chain** (pre-existing VK-path null bugs, never hit before because the VK exe had
  never rendered a frame): `xr_effgamma.cpp` null-swapchain gamma guard; `r4_rendertarget.cpp`
  VK fallback screenshot format; `r4_rendertarget_phase_ssao.cpp` null `rt_ssao_temp` guard.
- **Window/swapchain**: `VKPresent` polls surface caps each present and recreates to track the
  live window (was stuck at the 640×480 create-time size); borderless = full-monitor `WS_POPUP`
  (`g_screenmode==0` is the only true-windowed mode in `updateWindowProps`).
- **The "ghost" (50/50 double-image)**: the temporal AA (`r2_aa`) reading a broken previous-frame
  buffer on the D3D11→VK interop. **`r2_aa off` is the current workaround** (clean, but no AA).
  Proper fix (open): a dedicated VK history buffer so the temporal AA works without feedback.

**Open follow-ups:** restore AA (the VK history buffer), the live `R5VK::shader_compile` hook +
the rest of E0.2 phase migration toward native rendering, and a separate DX12-standalone
lighting-depth bug ("lighting sits in front of everything", unrelated to VK).

---

## Renderer target

- **Target: renderer_r5 / Vulkan only.** The fork runs r5 (DX12 today). The Vulkan
  backend (`AnomalyVulkanAVX2.exe`) is the real-threaded r5 equivalent. Both R5 (DX12)
  and R5VK compile the **identical** set of phase/blender/backend source files from
  `xrRenderPC_R4/`, `xrRender/`, and `xrRenderDX10/`. The only difference is the HW
  backend (`dx12HW.cpp` vs `vkHW.cpp` + VK support files).
- **Dead paths — DO NOT port:** R1 (DX8, static lighting), R2/R2.5 (DX9), and the legacy
  R3/R4 *as shipping targets*.
- **Both R5 and R5VK define `USE_DX11`** — the D3D11 device+context (`HW.pDevice` /
  `HW.pContext`) is always present for the interop fallback layer. This is how all 69
  render phases currently execute: D3D11 renders to an offline RT, then Vulkan blits
  the result to the swapchain.

---

## Shaders

- **Target set: `shaders/r3` (100 files, DX10/11-class HLSL).** `shaders/r5` is empty —
  r5 reuses r3. These are the shaders the Vulkan backend must run.
- **Requirement: HLSL → SPIR-V.** The threaded Vulkan backend needs an HLSL→SPIR-V path
  (DXC) + the xray blender/shader system feeding it. *This is the single biggest E0
  engine task* — the pipeline-state + shader-compile layer.
- **SKIP: the ssfx/SSS shader set** — 0 ship in the standalone; not a requirement.

---

## Source-Audited Architecture

### Where the renderer lives in the engine

```
engine/src/Layers/
├── xrRender/              # Shared render logic (R1–R5)
│   ├── rendertarget_phase_blur.cpp     (ssfx blur + 9 ssfx phases)
│   ├── rendertarget_phase_*.cpp        (shared phases)
│   ├── ResourceManager.cpp            (shader/tex manager)
│   └── R_Backend.cpp                  (render state backend)
├── xrRenderDX10/          # DX10/11 shared layer (R3–R5)
│   ├── dx10ResourceManager_Resources.cpp
│   ├── dx10Texture.cpp, dx10State*.cpp
│   └── StateManager/     (sampler/rasterizer/blend state caches)
├── xrRenderPC_R4/         # R4 deferred renderer (shared by R5 + R5VK)
│   ├── r4.cpp             (2166 lines: CRender, shader_compile, create_shader)
│   ├── r4_rendertarget.cpp + 28 phase files
│   ├── r4_R_render.cpp, r4_R_sun*.cpp, r4_R_rain.cpp
│   └── blender_*.cpp      (25 shader-template blenders)
├── xrRenderPC_R5/         # R5 / DX12 renderer variant
│   ├── xrRender_R5.cpp    (entry point)
│   ├── r5.h               (#include "../xrRenderPC_R4/r4.h")
│   ├── r2_test_hw.cpp     (DX12 hardware probe)
│   └── dx12HW.cpp         (774 lines: DX12 + D3D11On12)
├── xrRenderPC_R5VK/       # R5VK / Vulkan renderer variant
│   ├── xrRender_R5VK.cpp  (46 lines: entry point + XR_INIT())
│   ├── r5vk.h             (6 lines: #include "../xrRenderPC_R4/r4.h")
│   ├── r2_test_hw_vk.cpp  (37 lines: Vulkan 1.1 probe)
│   └── CMake/XRay.Render.R5VK.cmake  (827 lines: module definition)
└── xrRenderVK/            # Vulkan backend (shared between R5VK and any future VK variant)
    ├── vkHW.cpp           (903 lines: CHW impl — instance, device, swapchain, interop, present)
    ├── vkShaderCompile.cpp (185 lines: DXC HLSL→SPIR-V wrapper)
    ├── vkShaderCompile.h   (36 lines)
    ├── vkSwapchain.cpp     (153 lines)
    ├── vkSwapchain.h       (28 lines)
    ├── vkFrame.cpp         (48 lines)
    ├── vkFrame.h           (19 lines)
    ├── vkAllocator.cpp     (66 lines: VMA wrapper)
    └── vkAllocator.h       (27 lines)
```

Total VK backend: **~1,445 lines** across 8 source files + 4 headers.

### Build system (CMake module tree)

```
engine/CMakeLists.txt
  └── src/CMakeLists.txt
      └── Layers/CMakeLists.txt
          ├── xrRenderVK/       → XRay.Render.VK      (INTERFACE, 14-line .cmake)
          ├── xrRenderPC_R5VK/  → XRay.Render.R5VK    (STATIC, 827-line .cmake)
          └── xrRenderPC_R5/    → XRay.Render.R5      (STATIC, 805-line .cmake)
```

Vulkan is conditional: `if(Vulkan_FOUND)` in `Layers/CMakeLists.txt` gates both
`xrRenderVK/` and `xrRenderPC_R5VK/`.

XRay.Render.R5VK.cmake defines 47 submodules, among them:
- **R5VK.Refactored.HW** — compiles all VK backend files (`vkHW.cpp`, `vkAllocator`,
  `vkFrame`, `vkSwapchain`, `vkShaderCompile`) + generic `HW.cpp`/`HWCaps.cpp`
- **R5VK.Core.Target** — all `r4_rendertarget_*.cpp` (27 phase files)
- **R5VK.ShadingTemplates** — all `blender_*.cpp` (25 shader blenders)
- **R5VK.Refactored.Backend** — `R_Backend.cpp` + variants
- **R5VK.Refactored.Execution3D.Shaders.Manager** — `ResourceManager.cpp`,
  `dx10ResourceManager_Resources.cpp`, `TextureDescrManager.cpp`

XRay.Render.VK.cmake (14 lines) provides the Vulkan SDK include + link for
all modules that need `<vulkan/vulkan.h>` and `Vulkan::Vulkan`.

### Compile defines

R5VK: `RENDER=5 STATIC_RENDERER_R5VK USE_DX11 USE_VK XRRENDER_R5VK_EXPORTS`
R5:   `RENDER=5 STATIC_RENDERER_R5   USE_DX11 USE_DX12 XRRENDER_R5_EXPORTS`

---

## The 69-Phase Catalog

Exhaustively grepped across all three source trees:

### xrRender — shared phases (22)

| File | Phases | Notes |
|------|--------|-------|
| `rendertarget_phase_blur.cpp` | 9 ssfx: `ssfx_ssr`, `ssfx_volumetric`, `ssfx_water`, `ssfx_sss`, `ssfx_fog`, `ssfx_blur`, `ssfx_hud_rain`, `ssfx_hud_rain_drop`, `ssfx_mblur` + `blur` | SKIP: ssfx phases omitted in Z.O.N.E; `blur` is kept |
| `rendertarget_phase_dof.cpp` | `dof` | Depth-of-field |
| `rendertarget_phase_lut.cpp` | `lut` | Colour LUT |
| `rendertarget_phase_nightvision.cpp` | `nightvision` | Nightvision shader |
| `rendertarget_phase_gasmask_drops.cpp` | `gasmask_drops` | Rain-on-visor |
| `rendertarget_phase_gasmask_dudv.cpp` | `gasmask_dudv` | Gasmask distortion |
| `rendertarget_phase_pp_bloom.cpp` | `pp_bloom` | Post-process bloom |
| `rendertarget_phase_smaa.cpp` | `smaa` + TAA calc edge/neighbour/blend | Anti-aliasing |
| `rendertarget_phase_sunshafts.cpp` | `sunshafts` | God rays |

### R4 — deferred pipeline phases (27)

| File | Phases | Notes |
|------|--------|-------|
| `r4_rendertarget_phase_accumulator.cpp` | `accum_direct`, `accum_point`, `accum_spot`, `accum_reflected`, `vol_accumulator` + 4 geom (omnipart/point/spot/reflected) | Main lighting pass |
| `r4_rendertarget_phase_scene.cpp` | `scene_prepare`, `scene_begin`, `scene_end` | G-buffer fill |
| `r4_rendertarget_phase_combine.cpp` | `combine` | Final composition |
| `r4_rendertarget_phase_bloom.cpp` | `bloom` | Bloom |
| `r4_rendertarget_phase_hdao.cpp` | `hdao` | HDAO (SSAO variant) |
| `r4_rendertarget_phase_ssao.cpp` | `ssao` | SSAO |
| `r4_rendertarget_phase_smap_D.cpp` | `smap_D` | Directional sun shadow |
| `r4_rendertarget_phase_smap_S.cpp` | `smap_S` | Spot shadow |
| `r4_rendertarget_phase_occq.cpp` | `occq` | Occlusion query |
| `r4_rendertarget_phase_luminance.cpp` | `luminance` | Tonemap adaptation |
| `r4_rendertarget_phase_rain.cpp` | `rain` | Rain render |
| `r4_rendertarget_phase_PP.cpp` | `phase_PP` | Post-process |
| `r4_rendertarget_phase_hdr10_bloom.cpp` | `hdr10_bloom` | HDR10 bloom |
| `r4_rendertarget_phase_hdr10_lens_flare.cpp` | `hdr10_lens_flare` | HDR10 lens flare |
| `r4_rendertarget_accum_direct.cpp` | accum_direct | Direct light accumulation |
| `r4_rendertarget_accum_omnipart_geom.cpp` | accum_omnipart | Omni-part geometry |
| `r4_rendertarget_accum_point.cpp` | accum_point | Point light accumulation |
| `r4_rendertarget_accum_point_geom.cpp` | accum_point geom | Point light geometry |
| `r4_rendertarget_accum_reflected.cpp` | accum_reflected | Reflected light |
| `r4_rendertarget_accum_spot.cpp` | accum_spot | Spot light accumulation |
| `r4_rendertarget_accum_spot_geom.cpp` | accum_spot geom | Spot light geometry |
| `r4_rendertarget_create_minmaxSM.cpp` | create_minmaxSM | Min/max shadow map |
| `r4_rendertarget_draw_rain.cpp` | draw_rain | Rain volume |
| `r4_rendertarget_draw_volume.cpp` | draw_volume | Volumetric effects |
| `r4_rendertarget_enable_scissor.cpp` | enable_scissor | Scissor rect |
| `r4_rendertarget_mark_msaa_edges.cpp` | mark_msaa_edges | MSAA edge detection |

### R3 — subset of R4 (20)

R3 duplicates the same files, defining `#if RENDER==3` blocks with simpler GPU
requirements. Its phases are a subset that excludes HDR10, rain accum, and some
compute-shader paths.

**Total: 69 unique phase definitions** (9 ssfx skipped, 60 must-support).

---

## VK Backend — File-by-File Audit

### vkHW.cpp (903 lines) — COMPLETE (hybrid mode)

Implements `CHW` (the global hardware abstraction). Bootstrap path:

1. **CreateD3D()** (line 118) — DXGI adapter enumeration only, no swapchain
2. **CreateDevice()** (line 231) — the master init sequence:
   - `vk_create_instance()` (line 143) — VkInstance with surface + win32 extensions
   - `vkCreateWin32SurfaceKHR()` — surface from HWND
   - `vk_select_adapter()` (line 173) — picks discrete GPU, falls back to first
   - `vk_find_graphics_queue()` (line 96) — graphics + present on same family
   - `vk_create_device()` (line 194) — VkDevice with swapchain + external-memory-win32 + keyed-mutex extensions
   - VMA create (line 274)
   - Swapchain create (line 282) — mailbox mode preferred, FIFO fallback
   - Per-frame resources (line 287) — 2 frames in flight
   - D3D11 device creation (line 299) — no swapchain, BGRA + optional debug
   - `UpdateViews()` (line 340) — creates offline RT + VK interop
   - Shader compile selftest (line 347) — E0.0 validation
3. **VKPresent()** (line 615) — the frame-end path:
   - Acquire swapchain image
   - D3D11 flush + keyed-mutex release to Vulkan
   - Layout transitions: swapchain UNDEFINED→TRANSFER_DST
   - If interop active: interop image→TRANSFER_SRC, `vkCmdBlitImage` → swapchain
   - If interop failed: `vkCmdClearColorImage` to teal fallback
   - Transition to PRESENT_SRC_KHR
   - Submit with keyed-mutex acquire/release chain in pNext
   - vkQueuePresentKHR
   - Reclaim D3D11 mutex for next frame
4. **VKSetupInterop()** (line 489) — NT handle export + VkExternalMemory import + keyed mutex
5. **UpdateViews()** (line 416) — offline RT shared (NT handle + keyed mutex), depth D24S8
6. **Reset()** (line 464) — swapchain recreate + UpdateViews

**What's missing from vkHW.cpp:**
- No native VkRenderPass, VkPipeline, VkPipelineLayout, VkDescriptorPool management
- No VkFramebuffer objects (swapchain images have image views but no framebuffers)
- No vkCmdBegin/EndRenderPass — only barriers, blit, clear

### vkShaderCompile.cpp (185 lines) — COMPLETE (toolchain, unhooked)

- `vk_compile_hlsl_to_spirv()` (line 75) — full DXC compile wrapper
  - Creates DxcCompiler + DxcUtils singletons
  - Builds engine-FS include handler (`VkDxcIncludeHandler`, line 36) mirroring D3D's FS resolution
  - Maps D3D_SHADER_MACRO → DXC -D args
  - Maps engine target (ps_5_0/vs_5_0) → SM6.0 SPIR-V profile
  - Emits SPIR-V byte blob
- `vk_shadercompile_selftest()` — trivial compile, validated (336 SPIR-V bytes)
- `vk_shadercompile_test_r3()` — compiles real r3 shaders, validated (`editor.vs` → 1932 bytes, `effects_sun.ps` → 3924 bytes)
- Key flag: `-HV 2016` — FXC-era HLSL compat (r3 uses vector `?:` etc.)

**CRITICAL: Not yet hooked.** The function exists and is validated, but `CRender::shader_compile`
(r4.cpp:1282) still calls `D3DCompile` (line 2061), not `vk_compile_hlsl_to_spirv`.
See **The Shader Compile Chain** below.

### vkSwapchain.cpp (153 lines) — COMPLETE

- `ChooseSurfaceFormat` — prefers B8G8R8A8_UNORM + SRGB_NONLINEAR
- `ChoosePresentMode` — prefers MAILBOX, falls back to FIFO
- `CreateDepth` — D24_UNORM_S8_UINT preferred, D32_SFLOAT_S8_UINT, D32_SFLOAT fallbacks
- `Create` — full swapchain + image views + depth
- `Destroy` / `Recreate` — clean teardown + rebuild

### vkFrame.cpp (48 lines) — COMPLETE

- 2 frames in flight (`VK_FRAMES_IN_FLIGHT = 2`)
- Per-frame: command pool (RESET_COMMAND_BUFFER), primary command buffer, imageAvailable + renderFinished semaphores, inFlight fence (pre-signaled)
- `Begin()` / `End()` wraps `vkResetCommandBuffer` + `vkBegin/EndCommandBuffer`

### vkAllocator.cpp (66 lines) — COMPLETE

- Global `VmaAllocator` singleton
- `vkAllocator_Create/Destroy` — init/teardown
- `vmaCreateBuffer`, `vmaDestroyBuffer`, `vmaCreateImage`, `vmaDestroyImage` — thin wrappers
- API version 1.1

---

## The Shader Compile Chain (The E0 Gateway)

This is the single largest gap. The full compile flow in r4.cpp:

### CRender::shader_compile (r4.cpp:1282–2097)

1. Builds `D3D_SHADER_MACRO defines[128]` from `m_ShaderOptions` (line 1291–1317):
   - SMAP_size, FP16_FILTER, sun_shafts quality, SSAO type, sun_quality, SMAA quality
   - ssfx params: SSS_dir_quality, SSS_omni_quality, terrain_pom, pom, il, ao, water, SSR
   - rain_quality, inter_grass
   - ~20 defines total, constructed from render options + console vars

2. **Cache lookup** (lines ~1880–2053): checks if compiled shader exists on disk by
   hashing the shader name + m_ShaderOptions into a filename, then CRC-verifies.

3. **D3DCompile** (line 2061): if cache miss:
   ```cpp
   D3DCompile(pSrcData, SrcDataLen, "", defines, &Includer,
              pFunctionName, pTarget, Flags, 0, &pShaderBuf, &pErrorBuf);
   ```
   Produces DXBC bytecode. On success, writes to disk and calls `create_shader`.

### create_shader (r4.cpp:1005–1204)

A template function with specialisations by shader type:

| pTarget prefix | Shader type | D3D11 create call |
|---------------|-------------|-------------------|
| `'p'` (ps) | Pixel shader | `HW.pDevice->CreatePixelShader(buffer, size, 0, &sps_result->ps)` |
| `'v'` (vs) | Vertex shader | `HW.pDevice->CreateVertexShader(buffer, size, 0, &svs_result->vs)` |
| `'g'` (gs) | Geometry shader | `HW.pDevice->CreateGeometryShader(buffer, size, 0, &sgs_result->gs)` |
| `'c'` (cs) | Compute shader | Commented out (unused in R4/R5) |

Then calls `D3DReflect(buffer, size, IID_PPV_ARGS(&pReflection))` to parse:
- Constant table bindings (cbuffer → `constants.parse()`)
- Input signature (VS only: `D3DGetInputSignatureBlob` → `_CreateInputSignature()`)

### What must change for VK

The hook point is in `CRender::shader_compile`. The VK variant must:

1. Call `vk_compile_hlsl_to_spirv()` instead of `D3DCompile`
2. Store SPIR-V bytecode on disk (different cache key or extension)
3. Create `VkShaderModule` via `vkCreateShaderModule(device, &ci, nullptr, &module)` instead of
   `ID3D11Device::Create*Shader`
4. Replace `D3DReflect` with SPIR-V reflection (spirv-cross, or DXC reflection API)
   to extract constant buffer layouts and input signatures
5. Store the VkShaderModule + reflection data in the shader object

The `create_shader` template specialisation (line 1005) takes `void*& result` which is cast to
`SPS*`/`SVS*`/`SGS*`. These struct members (`ps`, `vs`, `gs`) are currently `ID3D11*Shader*`
pointers. For VK they must hold `VkShaderModule` handles, or a union/tag that dispatches
between D3D11 and VK path at pipeline bind time.

**Until this hook is wired, ALL 69 phases go through D3D11.** The VK backend only does
the final blit to swapchain.

---

## D3D11–Vulkan Interop (How It Works Today)

The hybrid architecture enables incremental VK adoption:

```
┌─────────────────────────────────────────────────┐
│  CHW::VKPresent()                                │
│                                                   │
│  D3D11 renders to m_vkOfflineTex                  │
│       ↓                                           │
│  m_vkOfflineMutex->ReleaseSync(1)  (D3D11 done)   │
│  pContext->Flush()                                 │
│       ↓                                           │
│  VK command buffer:                               │
│    1. Barrier: swapchain UNDEFINED→TRANSFER_DST   │
│    2. Barrier: interop image UNDEFINED→SRC         │
│    3. vkCmdBlitImage (interop → swapchain)        │
│       OR vkCmdClearColorImage (teal fallback)     │
│    4. Barrier: swapchain TRANSFER_DST→PRESENT_SRC │
│       ↓                                           │
│  Submit with VkWin32KeyedMutexAcquireReleaseInfo   │
│       ↓                                           │
│  vkQueuePresentKHR                                 │
│       ↓                                           │
│  m_vkOfflineMutex->AcquireSync(0) (VK done, D3D11 next frame) │
└─────────────────────────────────────────────────┘
```

The interop setup (VKSetupInterop, line 489):
1. `IDXGIKeyedMutex` on the shared texture
2. `IDXGIResource1::CreateSharedHandle` → NT handle
3. `vkCreateImage` with `VK_EXTERNAL_MEMORY_HANDLE_TYPE_D3D11_TEXTURE_BIT`
4. `vkGetMemoryWin32HandlePropertiesKHR` to find compatible memory type
5. `vkAllocateMemory` with `VkImportMemoryWin32HandleInfoKHR`
6. `vkBindImageMemory`
7. Initial `AcquireSync(0, 5000)` to hand to D3D11

On failure at any step, `m_vkInteropReady = false` and VKPresent falls back to teal.

---

## What's Needed for Each Native VK Phase

When `vk_compile_hlsl_to_spirv` is wired and `VkShaderModule` creation works, each phase
additionally needs:

1. **VkRenderPass** — compatible with the current RT bindings (format, load/op, layout)
2. **VkPipeline** — compiled from VkShaderModule(s) + vertex input + rasterization +
   blend + depth-stencil + multisample states
3. **VkPipelineLayout** — descriptor set layouts matching the shader's binding model
   (t:0/s:128/b:256/u:384 as set up by DXC `-spirv` flag)
4. **VkFramebuffer** — from current RT views + depth
5. **VkDescriptorPool + VkDescriptorSet** — binding textures/samplers/UBOs (currently
   managed by `RCache` / `R_Backend`)
6. **VkBuffer** for vertex/index geometry (currently `ID3D11Buffer`)
7. **VkCommandBuffer recording** — draw calls, barriers, clear, etc. (currently
   `pContext->Draw*`)
8. **Pipeline barrier management** — layout transitions between phases

**None of this infrastructure exists yet.** The VK command buffer is currently only used
for barriers + blit + clear inside VKPresent. There is no `vkCmdBeginRenderPass`,
`vkCmdBindPipeline`, `vkCmdBindDescriptorSets`, `vkCmdDraw` anywhere in `xrRenderVK/`.

---

## DX12 (R5) vs VK (R5VK) Comparison

| Aspect | R5 (DX12) | R5VK (Vulkan) |
|--------|-----------|---------------|
| Entry point | `xrRender_R5.cpp` (33 lines) | `xrRender_R5VK.cpp` (46 lines) |
| HW backend | `dx12HW.cpp` (774 lines) | `vkHW.cpp` (903 lines) |
| Shader compile | D3DCompile (unchanged) | DXC wrapper exists, unhooked |
| Swapchain | DX12 native | VK_KHR_swapchain |
| Interop | D3D11On12CreateDevice | NT handle + keyed mutex |
| Backend variant | R5.Refactored.HW | R5VK.Refactored.HW |
| Compile defines | USE_DX11 USE_DX12 | USE_DX11 USE_VK |
| Delay-load | N/A | vulkan-1.dll DELAYLOADED |
| LuaJIT fix | N/A | XR_INIT() before VkInstance |
| CMake lines | 805 | 827 |
| Shader selftest | N/A | E0.0 test at init |
| Phases rendering | All D3D11 | All D3D11 (hybrid blit) |
| State | Shipping in GAMMA | Shipping in GAMMA |

Both compile identical `r4_rendertarget_*.cpp`, `blender_*.cpp`, `R_Backend.cpp`, and
`dx10ResourceManager_Resources.cpp` files. The `USE_DX11` define allows the same
CRender code to use `HW.pDevice->CreatePixelShader()` regardless of whether the
swapchain is DX12 or VK.

---

## E0 Work Breakdown

### E0.0 — DONE (2026-06-21)

- Bootstrap: VK swapchain + D3D11 offline rendering hybrid
- VMA, swapchain, frame resources — all complete
- DXC compile chain validated (selftest + r3 test at init)
- D3D11 device correctly created without swapchain
- Keyed-mutex interop working (NT handle → VkExternalMemory → blit → present)
- 2 frames in flight with proper sync
- Delay-load + XR_INIT() LuaJIT fix

### E0.1 — THE SHADER SYSTEM (single hardest item)

Items in build order:

1. **Hook `CRender::shader_compile` in R5VK** — override or ifdef to call
   `vk_compile_hlsl_to_spirv` instead of `D3DCompile`. Store SPIR-V bytecode cache
   alongside DXBC cache.

2. **VkShaderModule `create_shader` variant** — replace `CreatePixelShader` /
   `CreateVertexShader` calls with `vkCreateShaderModule`. Store `VkShaderModule`
   handles in the SPS/SVS/SGS structs.

3. **SPIR-V reflection** — replace `D3DReflect` with SPIR-V reflection for constant
   buffer layout. Options: spirv-cross for full parsing, or DXC's reflection API
   (`DxcCreateInstance(CLSID_DxcValidator)` has reflection interfaces — but this
   couples to DXC).

4. **Pipeline infrastructure** — the scaffolding VkRenderPass, VkPipeline, VkPipelineLayout,
   VkDescriptorSetLayout creation code that maps from the engine's current render
   state to VK equivalents. This is the bridge between the existing `R_Backend`
   state and VK pipeline objects.

5. **First native VK phase** — implement the simplest fullscreen-quad phase
   (combine or blit) using native VK pipelines + command buffer recording, entirely
   bypassing D3D11 for that phase. Validates the full path from shader → pipeline →
   draw → present.

### E0.2 — PHASE MIGRATION (progressive)

Each must-support phase migrated one at a time, starting with the simplest
(post-process: combine, luminance, lut) and working toward the heavy deferred
phases (accumulator, shadow maps, scene).

Priority order (by complexity):
1. Post-process: combine, luminance, lut, bloom, blur, dof, sunshafts
2. AA: smaa
3. AO: hdao, ssao
4. World effects: rain, draw_rain, draw_volume, volumetrics
5. Device modes: nightvision, gasmask_drops, gasmask_dudv
6. Shadow maps: smap_D, smap_S, minmaxSM
7. Lighting: accum_direct, accum_point, accum_spot, accum_reflected, vol_accumulator
8. Scene: scene_prepare, scene_begin, scene_end

**The ssfx phases (9) are SKIPPED entirely** — they are omitted from Z.O.N.E.

### E0.3 — THREADING

- Secondary command buffers or per-thread command pools
- Multi-threaded recording of phases that can run in parallel
- CPU measurement against DX12 baseline (Rostok protocol)

---

## Critical Build Notes

### LuaJIT low-2GB heap (xrRender_R5VK.cpp:41–43)

```cpp
XR_INIT();  // Must be called BEFORE vkCreateInstance
Msg("* R5VK: LuaJIT low-2GB heap reserved before Vulkan probe (%Iu MB)",
    g_xr_heap_reserved / (1024 * 1024));
```

The Vulkan loader + ICD claim low address space when loaded. LuaJIT's GC32 allocator
(`lj_alloc_create`) needs low-2GB for its heap. `XR_INIT()` reserves it first.

### vulkan-1.dll delay-load (XRay.Render.R5VK.cmake:819–826)

```cmake
if(MSVC)
  target_link_options(XRay.Render.R5VK INTERFACE "/DELAYLOAD:vulkan-1.dll")
  target_link_libraries(XRay.Render.R5VK INTERFACE delayimp.lib)
endif()
```

As a normal startup import, `vulkan-1.dll` and its ICD would load before `DllMain`
runs, defeating the `XR_INIT()` call. DELAYLOAD defers the DLL load until the first
Vulkan call during render-device init — after `XR_INIT()` in `SupportsVulkanRendering()`
has run.

### Build command

```powershell
# From vcvars64 x64 environment:
cmake --build _build\MSVS.MSVC.Ninja --config RelWithDebInfo --target Anomaly.Vulkan -- -k 0
```

Use `--target Anomaly.Vulkan` exclusively — legacy renderer targets (R1/R2/R3) don't
compile on Windows SDK 10.0.26100 (d3dcommon.h redefinitions), but Anomaly.Vulkan
(R5VK only) is unaffected. Copy `AnomalyVulkan.exe` + `dxcompiler.dll` + `dxil.dll`
to the game `bin/` directory.

### D3DCompile vs DXC includes

The D3D includer resolves against `$game_shaders$/<shader_dir><name>`, then bare
`<name>`. The VK `VkDxcIncludeHandler` mirrors this exactly (vkShaderCompile.cpp:53–54).
No shader source changes needed.

---

## Acceptance (E0 exit criteria)

1. Fork boots + plays + visually correct on `AnomalyVulkanAVX2.exe`, parity with the
   DX12 standalone across all must-support phases (SSAO, SMAA, shadows, volumetrics,
   BC7, 3DSS scopes). The teal fallback must never appear in normal gameplay.
2. Threaded submission real + measured: CPU-profile the Rostok run DX12 vs VK;
   VK reclaims CPU (the whole reason for this effort).
3. The DX12 path becomes legacy/fallback; all E1+ work targets Vulkan.

---

## Gaps / Open

- **Shader cache format** — DXBC cache uses CRC32 filename lookup. SPIR-V cache
  needs a parallel or extended format. Must not invalidate existing DXBC caches
  (D3D11 path still functions as fallback during migration).
- **Bindless model** — `-spirv` shifts register space: t# → set 0, s# → set 1,
  b# → set 2, u# → set 3. The VK descriptor model must map these to descriptor
  sets and support the same texture/sampler/buffer counts the D3D11 path provides.
- **Input layouts** — VS input signature parsing via `D3DGetInputSignatureBlob`
  must be replaced with VkVertexInputBindingDescription + VkVertexInputAttributeDescription
  from the SPIR-V reflection, or from the existing blender data.
- **Compute shaders** — Currently commented out in `create_shader` (r4.cpp:1173–1201).
  If compute path is needed (minmaxSM or HDAO compute variant), the VK path must
  implement `vkCmdDispatch` + compute pipeline support.
