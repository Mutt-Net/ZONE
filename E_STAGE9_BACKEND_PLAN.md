# Stage 8/9: Vulkan back end for RCache (option a, decided 2026-10-12)

Goal: the engine's render code (R4 phases, dsgraph, particles, UI) keeps calling RCache /
ResourceManager / StateManager, but those create and record Vulkan objects directly. D3D11 goes
away. Threaded recording (Stage 8) follows from per-thread command buffers once RCache records VK.

## Starting point (engine 1694a5d6)

- Every frame stage except sunshafts / bloom build / luminance / lens flares / the 3D-scope
  reticle draws natively, as a **replay**: D3D11 still creates every resource, FXC compiles every
  shader (DXC recompiles from the HLSL for VK), D3D11 state objects describe pipeline state, and
  each native draw is triggered by an RCache.Render whose D3D11 draw is then skipped.
- The replay machinery (vkNativeGbufferPass.cpp) already maps D3D11 pass state to VK
  pipelines, mirrors constants member-wise, translates samplers, imports/copies textures, and
  handles the per-stage SPIR-V linking. That is the seed of the new back end.

## Survey (where D3D11 lives)

| Area | Size | Notes |
|---|---|---|
| Back-end layer (R_Backend*, dx10R_Backend_Runtime.h, StateManager, ResourceManager*, SH_*) | ~10.5k lines | thin; most state is D3D11 objects + cache keys |
| Direct `HW.pDevice` / `HW.pContext` uses | xrRender 239 / xrRenderDX10 187 / xrRenderPC_R4 204 / xrEngine 29 / xrGame 9 | heaviest: dxRenderDeviceRender (57), phase_combine (29), r4.cpp (27), dx10SH_Texture (26), phase_blur (20) |
| Direct GPU ops in render code (Clear*/Copy*/Map/UpdateSubresource/GenerateMips/Resolve/Dispatch) | 134 sites | need a back-end op API |
| D3D types in core structs | ID3DTexture2D 88, ID3DBaseTexture 45, VB/IB 76, SRV 29, RTV 21, DSV 18, Query 22 | CTexture, CRT, SGeometry, queries |
| Shaders | FXC via `shader_compile` + `D3DReflect` constant tables (r4.cpp 1050-1190, dx10ResourceManager_Resources) | constant binding (R_constant_table) is reflection-driven |
| States | dx10StateCache / SamplerStateCache create D3D11 state objects from descs | descs are plain structs: keep them, drop the objects |
| Other D3D11 users | ImGui D3D11 backend, screenshots, 3DFluid + HDAO/SMAA compute, occlusion queries, FSR2 inputs | each needs a VK path |

## Milestones (each one leaves the game working and defaults on)

**M1: whole-frame native recording.** One native recording context spans the frame; every
RCache.Render records natively, D3D11 issues no draws. Close the remaining gaps (sunshafts
second-capture bug, bloom build, luminance, flares, scope reticle). D3D11 GPU work per frame =
clears / copies / maps / queries / compute only, issued between native batches. Metric: D3D11
draws per frame = 0 (counter in the guard).

**M2: GPU ops through the back end.** A small op API on RCache (clear RT/DS, copy, resolve,
mips, buffer update, dispatch, query begin/end) with a VK implementation recorded into the frame
context; the 134 direct sites move to it. After M2, D3D11 does no per-frame GPU work; the
session open/close round trips (~0.3 ms each) disappear.

**M3: resources Vulkan-first.** RTs (dx10SH_RT) are VK images; textures load DDS straight to VK
(vk_load_dds_* exists); static VB/IB are VK buffers; R_DStreams is a host-visible VK ring; constant
buffers live VK-side. CTexture / CRT / SGeometry carry VK handles; a D3D11 twin is created only on
demand for a path not yet converted, and logged, so the remaining users are visible.

**M4: shaders and states without D3D11.** DXC to SPIR-V at load, constant tables from SPIR-V
reflection instead of D3DReflect, pipeline state from the StateManager descs, input layouts from
the vertex declarations. FXC and the D3D11 state objects go.

**M5: remove the D3D11 device.** ImGui to its Vulkan backend, screenshots from VK, queries as VK
occlusion queries, compute (3DFluid, HDAO, SMAA) as VK compute, FSR2 inputs already VK. Delete
HW.pDevice / pContext; R5VK no longer links d3d11.

**Stage 8: threaded recording.** RCache instances per worker recording secondary command
buffers (the mt-integration branch's CDSGraphManager already splits the graph); after M3.

## Verification

Until M3, every milestone is A/B'd against D3D11 in the same session (exact or explained).
Before M3 removes the D3D11 baseline, record **golden captures** at the harness spots (bunker,
bunker with weapon, Yantar, plus the user's real save from startup) with the current
renderer; later milestones diff against them. Every default-on change is also smoke-tested from
startup on the user's own save with a liveness check (see memory: vk-shared-timeline-sync-rules).
