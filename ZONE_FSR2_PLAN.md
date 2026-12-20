# Z.O.N.E — FSR2 Integration Plan

**Status:** 2026-06-27 — Greenfield plan for a pure Vulkan FSR2 implementation on R5VK.
**Target:** `AnomalyVulkanAVX2.exe` (R5VK backend).

---

## 0. Architecture Summary

The Vulkan backend today is a **hybrid** — D3D11 renders all 69 engine phases into an
offline RT, a keyed-mutex NT handle shares it to VK, and `vkCmdBlitImage` blits it to
the VK swapchain. There is no `vkCmdDraw`, `vkCmdDispatch`, `VkRenderPass`, or
`VkPipeline` anywhere in the backend.

FSR2 (FidelityFX Super Resolution 2) is a temporal upscaling algorithm that requires:
- Low-resolution colour buffer (the internal render)
- Depth buffer as a shader resource (not just a depth-stencil target)
- Motion vectors (screen-space velocity per pixel)
- Halton-sequence jitter on the projection matrix each frame
- Previous-frame output for temporal feedback
- Compute shader dispatch

---

## 1. Phase 0 — VK Compute Pipeline

**Prerequisite for every other phase. The VK backend needs the ability to compile
and dispatch compute shaders before any FSR2 work can begin.**

### Step 0.1 — Hook shader_compile for R5VK
`r4.cpp:1282-2097` calls `D3DCompile` for every shader. R5VK must override or ifdef
this to call `vk_compile_hlsl_to_spirv` (`vkShaderCompile.cpp:75`) instead.
**Deliverable:** every shader (VS, PS, CS) compiles through DXC to SPIR-V.
**Files:** `xrRenderPC_R4/r4.cpp`, `xrRenderVK/vkShaderCompile.cpp`
**Estimate:** 2-3w

### Step 0.2 — VkShaderModule creation
`r4.cpp create_shader` (~line 1005) calls `CreatePixelShader`/`CreateVertexShader`/
`CreateComputeShader` via template specialisation (`ShaderTypeTraits`). R5VK needs
a variant that calls `vkCreateShaderModule` instead. Store the `VkShaderModule`
handle in `SPS`/`SVS`/`SCS` structs.
**Files:** `xrRenderPC_R4/r4.cpp`, `xrRenderVK/vkShaderModule.cpp` (new)
**Estimate:** 1w

### Step 0.3 — SPIR-V reflection
`D3DReflect` parses DXBC to extract constant buffer layouts and input signatures.
Replace with SPIR-V reflection (spirv-cross or DXC reflection API) for the R5VK path.
**Files:** `xrRenderVK/vkReflection.cpp` (new)
**Estimate:** 2w

### Step 0.4 — Compute pipeline infrastructure
Create `VkPipelineLayout`, `VkDescriptorSetLayout`, `VkDescriptorPool`,
`VkComputePipeline` creation wrappers. Needs to support the engine's resource
binding model (t# = SRV, s# = sampler, b# = constant buffer, u# = UAV).
**Note:** `-spirv` shifts these to descriptor sets: t# → set 0, s# → set 1,
b# → set 2, u# → set 3.
**Files:** `xrRenderVK/vkComputePipeline.cpp` (new)
**Estimate:** 2-3w

### Step 0.5 — vkCmdDispatch wrapper
The `R_Backend` and `ComputeShader` classes call `HW.pContext->Dispatch()`.
Add a VK equivalent that records `vkCmdDispatch` into the active command buffer,
binds the compute pipeline, descriptor sets, and pushes constants.
**Files:** `xrRender/R_Backend.h`, `xrRenderVK/vkR_Backend.cpp` (new)
**Estimate:** 1w

### Step 0.6 — Milestone: first native VK compute dispatch
Port the HDAO compute pass (`r4_rendertarget_phase_hdao.cpp`) to pure VK compute,
bypassing D3D11 for that single phase. Validates the entire chain:
`shader_compile → VkShaderModule → reflection → compute pipeline → dispatch → output`.
**Files:** `xrRenderPC_R4/r4_rendertarget_phase_hdao.cpp`, new VK compute files
**Estimate:** 1w

**Phase 0 total: ~10-12w**

---

## 2. Phase 1 — Internal Resolution Reduction

The engine currently creates all render targets at `Device.dwWidth` × `Device.dwHeight`
(full display resolution). For FSR2, internal RTs must be at a lower resolution while
`HW.pBaseRT` stays at display resolution for final output.

### Step 1.1 — Resolution-scale cvar
Add `rs_v_upscale_quality` as a token cvar:

| Token | Scale | Input Res (at 1920×1080) |
|---|---|---|
| `performance` | 0.50 | 960×540 |
| `balanced` | 0.67 | 1286×723 |
| `quality` | 0.77 | 1478×831 |
| `ultra_quality` | 1.00 | 1920×1080 (passthrough) |

Register in `xrRender_console.cpp` alongside other render cvars.
**Files:** `xrRender/xrRender_console.cpp`, `xrRender/xrRender_console.h`
**Estimate:** 1d

### Step 1.2 — Compute render dimensions
In `dxRenderDeviceRender::Reset()`, after reading `m_ChainDesc.Width/Height`, compute
`render_w`/`render_h` from the scale factor. Store as globals or on the renderer class.
**Files:** `xrRender/dxRenderDeviceRender.cpp`
**Estimate:** 1d

### Step 1.3 — Create RTs at lower resolution
`r4_rendertarget.cpp:488-538` creates all ~50 render targets. Switch to `render_w` ×
`render_h` for internal RTs. Add one full-res `rt_final` RT for FSR2 output and final
post-processing to render into.
**Files:** `xrRenderPC_R4/r4_rendertarget.cpp`
**Estimate:** 3d

### Step 1.4 — Handle CRT recreation on scale change
`CRT::reset_end()` recreates RTs at their **stored** creation dimensions. When the
scale cvar changes mid-game, the stored dimensions must be updated before recreation.
Override stored `dwWidth`/`dwHeight` on the `CRT` objects during `reset_begin()`,
or add a dedicated resize method that rebinds to the current `render_w`/`render_h`.
**Files:** `xrRender/SH_RT.cpp`, `xrRender/ResourceManager_Reset.cpp`
**Estimate:** 1w

### Step 1.5 — Milestone: render at lower resolution
Engine boots and renders everything at `render_w` × `render_h`. `HW.pBaseRT` is
still full-res. No upscale yet — the lower-res image is blitted to the full-res
target (bilinear stretch, visibly soft). Validates the RT sizing changes before
FSR2 plumbing begins.
**Estimate:** 1d

**Phase 1 total: ~2.5w**

---

## 3. Phase 2 — Data Plumbing

FSR2 needs four inputs per frame reachable from VK compute: colour (low-res), depth,
motion vectors, and jitter offset.

### Step 2.1 — Depth as shader resource
`pBaseZB` is currently `ID3D11DepthStencilView*` only. The underlying texture is
created with `D3D_BIND_DEPTH_STENCIL` alone. Change to
`D3D_BIND_DEPTH_STENCIL | D3D_BIND_SHADER_RESOURCE`, keep the texture reference
alive, and create a depth-only `ID3D11ShaderResourceView*`.
**Files:** `xrRenderDX10/dx10HW.cpp:UpdateViews()`, `xrRenderDX10/dx10SH_RT.cpp`
**Estimate:** 1w

### Step 2.2 — Share depth through D3D11-VK interop
Export the depth texture as an NT handle + keyed mutex (same pattern as the colour
interop in `vkHW.cpp:VKSetupInterop()`). Import as VkImage with a `VK_IMAGE_ASPECT_DEPTH_BIT`
image view. 3 planes: depth-only SRV for D3D11 compute, depth VkImageView for VK compute,
DSV for rasterisation.
**Files:** `xrRenderVK/vkHW.cpp`
**Estimate:** 1w

### Step 2.3 — Share motion vectors through interop
`rt_ssfx_motion_vectors` is already a D3D11 RT (`A16B16G16R16F`, slot 3 in the
scene MRT). Share through interop to VK (same pattern as colour).
**Files:** `xrRenderVK/vkHW.cpp`
**Estimate:** 3d

### Step 2.4 — Halton jitter
Current TAA is full-res post-process with no projection jitter. FSR2 requires a
sub-pixel jitter applied to the projection matrix before the scene pass each frame:

```cpp
// Halton(2,3) sequence — 20 lines of math
float halton(int index, int base);
// Apply before scene render:
Fmatrix jittered_proj = Device.mProject;
jittered_proj._14 += halton_x / render_w;
jittered_proj._24 += halton_y / render_h;
// Store for FSR2 context:
fsr2_jitter.x = halton_x / render_w;
fsr2_jitter.y = halton_y / render_h;
```

Store the jitter offset for the FSR2 `JitterOffset` input parameter.
**Files:** `xrRenderPC_R4/jitter_halton.cpp` (new), `xrRenderPC_R4/r4_R_render.cpp`
**Estimate:** 1w

### Step 2.5 — Force motion vectors on
The SSFX motion vector pass is gated on `o.ssfx_motionvectors` (detects presence of
`shaders/r3/screenspace_mvectors.h`). When FSR2 is active, motion vectors must be
written regardless. Add a force-on flag.
**Files:** `xrRenderPC_R4/r4.cpp`, `xrRenderPC_R4/r4_R_render.cpp:355-369`
**Estimate:** 2d

### Step 2.6 — Milestone: all inputs reachable from VK compute
Write a diagnostic VK compute shader that reads colour (low-res) + depth (VK image)
+ motion vectors + jitter uniform, and writes a debug-visualisation UAV. Verify
each input returns correct data on screen.
**Files:** Test shader + dispatch code
**Estimate:** 1w

**Phase 2 total: ~4w**

---

## 4. Phase 3 — FSR2 Integration

### Step 3.1 — Integrate AMD FSR2 API
Add the `ffx-fsr2-api` source (from GPUOpen) to the build. Create a `ZoneFSR2`
C++ context class that manages:
- `FfxFsr2Context` creation / destruction
- FSR2 resource registration (colour, depth, motion vectors, output)
- Per-frame `FfxFsr2DispatchDescription` population
- Quality preset → render scale mapping
**Files:** `xrRenderPC_R4/zone_fsr2.cpp`, `xrRenderPC_R4/zone_fsr2.h` (new)
**Dependencies:** FSR2 API source integrated into the engine build tree
**Estimate:** 2w

### Step 3.2 — Port FSR2 compute shaders
FSR2 ships HLSL compute shaders. Port them to the engine's HLSL → SPIR-V pipeline:
- Compile through `vk_compile_hlsl_to_spirv` (step 0.1)
- Bind through the VK descriptor infrastructure (step 0.4)
- Handle the FSR2 resource binding model (multiple SRVs + UAVs per dispatch)
**Files:** `shaders/r5/ffx_fsr2/` (new directory), `xrRenderVK/vkShaderCompile.cpp`
**Estimate:** 2w

### Step 3.3 — Build FSR2 render phase
New `phase_fsr2` that:
1. Takes colour (low-res), depth, motion vectors, jitter from the engine
2. Creates/updates FSR2 `FfxFsr2DispatchDescription`
3. Dispatches FSR2 compute (generate reactive mask, compute luminance pyramid,
   reconstruct and dilate depth, temporal upscale, sharpen with RCAS)
4. Outputs full-res colour to `rt_final`
**Files:** `xrRenderPC_R4/r4_rendertarget_phase_fsr2.cpp` (new)
**Estimate:** 2w

### Step 3.4 — Hook into phase_combine
Insert `phase_fsr2` in the combine pipeline at `r4_rendertarget_phase_combine.cpp:574`,
after SMAA but before full-res post-processing:

```
SMAA → FSR2 upscale → rt_final → bloom → DOF → LUT → ... → phase_pp
```

Route remaining post-effects to read from `rt_final`.
**Files:** `xrRenderPC_R4/r4_rendertarget_phase_combine.cpp`
**Estimate:** 3d

### Step 3.5 — Gate TAA off
`phase_ssfx_taa()` at line 574 must skip when FSR2 is active (FSR2 replaces TAA).
**Files:** `xrRenderPC_R4/r4_rendertarget_phase_combine.cpp:574`
**Estimate:** 1d

### Step 3.6 — Milestone: FSR2 upscales in-game on VK
First visible FSR2 output. Expect temporal instability (ghosting, shimmer) — this is
the first integration pass, not the final quality.
**Estimate:** 1d

**Phase 3 total: ~7w**

---

## 5. Phase 4 — Polish & Validation

### Step 4.1 — Tune quality presets
Per-preset sharpness via RCAS, motion vector scale calibration, depth threshold
tuning. Compare output against native-resolution renders.
**Estimate:** 1w

### Step 4.2 — Fix temporal stability
Common FSR2 issues on first integration:
- **Ghosting:** motion vector scale wrong, depth thresholds too loose
- **Shimmer:** jitter pattern not frame-accurate, RCAS sharpness too high
- **Flicker:** reactive mask not generated correctly
- **Over-sharpening:** RCAS settings per quality preset
**Estimate:** 2w

### Step 4.3 — Performance measurement
Rostok protocol (3 runs per point, `TEST_SCENARIO.md`):
- Native 1080p baseline
- FSR2 Quality (77% scale)
- FSR2 Balanced (67% scale)
- FSR2 Performance (50% scale)
- Track: avg FPS, 1% low, 0.1% low, frametime σ
**Estimate:** 1w

### Step 4.4 — Edge cases
- Resolution change mid-game (vid_mode switch)
- Windowed ↔ fullscreen transition
- HDR with FSR2 (swapchain format R10G10B10A2)
- Menu rendering (FSR2 should not run on menus)
- PDA/telescope/scope overlay rendering
- Multiple monitors, DPI scaling
**Estimate:** 1w

**Phase 4 total: ~5w**

---

## 6. Effort Summary

| Phase | Description | Estimate | Cumulative |
|---|---|---|---|
| 0 | VK Compute Pipeline | 10-12w | ~12w |
| 1 | Internal Resolution Reduction | 2.5w | ~14.5w |
| 2 | Data Plumbing | 4w | ~18.5w |
| 3 | FSR2 Integration | 7w | ~25.5w |
| 4 | Polish & Validation | 5w | ~30.5w |
| **Total** | | **~30w** | |

**Critical path:** Phase 0 blocks everything. No FSR2 compute shader can run on VK
until the shader compile hook, VkShaderModule, SPIR-V reflection, and compute
pipeline infrastructure exist.

**Derisk option:** Phases 1-2 can be implemented and validated on the DX12 (R5)
backend first (using D3D11 compute + the existing D3DCompile path) while Phase 0
proceeds in parallel. This means FSR2 produces frames on the DX12 build early,
and the VK port is just the compute dispatch path once Phase 0 is complete.

---

## 7. Key Files Reference

| File | Role | Phase |
|---|---|---|
| `xrRenderPC_R4/r4.cpp` | shader_compile hook point | 0.1 |
| `xrRenderVK/vkShaderCompile.cpp` | DXC → SPIR-V wrapper (exists) | 0.1 |
| `xrRenderVK/vkHW.cpp` | VKPresent, interop, UpdateViews | 0, 2 |
| `xrRenderPC_R4/r4_rendertarget.cpp` | Render target creation at w/h | 1.3 |
| `xrRenderPC_R4/r4_rendertarget_phase_combine.cpp` | FSR2 hook point | 3.4 |
| `xrRender/xrRender_console.cpp` | rs_v_upscale_quality cvar | 1.1 |
| `xrRender/SH_RT.cpp` | CRT lifecycle, stored dims | 1.4 |
| `xrRenderDX10/dx10HW.cpp` | Depth SRV creation | 2.1 |
| `xrRenderPC_R4/r4_R_render.cpp` | Main render loop, jitter injection | 2.4 |
| `xrRenderVK/vkComputePipeline.cpp` (new) | VK compute pipeline infra | 0.4 |
| `xrRenderPC_R4/zone_fsr2.cpp` (new) | FSR2 context wrapper | 3.1 |
| `xrRenderPC_R4/r4_rendertarget_phase_fsr2.cpp` (new) | FSR2 render phase | 3.3 |
| `shaders/r5/ffx_fsr2/` (new) | FSR2 compute shaders | 3.2 |

---

## 8. Phase Dependency Graph

```
Phase 0 (VK Compute Pipeline)
  ├── 0.1 shader_compile hook ─┬── 0.2 VkShaderModule
  │                             └── 0.3 SPIR-V reflection
  ├── 0.4 Compute pipeline infra
  ├── 0.5 vkCmdDispatch wrapper
  └── 0.6 Milestone: HDAO on VK compute
        │
        ▼
Phase 1 (Internal Resolution) ── parallel ── Phase 2 (Data Plumbing)
  ├── 1.1 rs_v_upscale cvar              ├── 2.1 Depth SRV
  ├── 1.2 render_w/render_h              ├── 2.2 Depth interop
  ├── 1.3 RTs at lower res               ├── 2.3 MV interop
  ├── 1.4 CRT recreation                 ├── 2.4 Halton jitter
  └── 1.5 Milestone: low-res render      └── 2.5 Force MV on
        │                                      │
        ▼                                      ▼
        └──────────── Both done ───────────────┘
                          │
                          ▼
              Phase 3 (FSR2 Integration)
                ├── 3.1 FSR2 API context
                ├── 3.2 FSR2 shaders
                ├── 3.3 FSR2 render phase
                ├── 3.4 Hook into phase_combine
                ├── 3.5 Gate TAA off
                └── 3.6 Milestone: FSR2 in-game
                          │
                          ▼
              Phase 4 (Polish & Validation)
                ├── 4.1 Tune presets
                ├── 4.2 Temporal stability
                ├── 4.3 Performance measurement
                └── 4.4 Edge cases
```
