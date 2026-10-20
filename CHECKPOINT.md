# Checkpoint -- 2026-10-12 (native shadows + lighting islands)

Native VK post-process host (7.11, increments 1-8b), then MT plan steps 1, 2, 6, 7 (see
MT_INTEGRATION_PLAN.md).

| Repo | Branch | Commit (checkpoint) | Last pushed to origin |
|---|---|---|---|
| engine (`B:\Z.O.N.E\engine`) | `feature/mt-integration` | `d6841540df3ddc0281afb22f83c16eafb9897760` | `ad750955e9713e7f5b6fe40c3d2f0d34d2973e2a` |
| Z.O.N.E (docs, harness) | `master` | `c651f8d` (parent of the commit updating this file) | `9ae05b9` |

Deployed exe at this checkpoint: `B:\STALKER-ZONE\bin\AnomalyVulkanAVX2.exe` built from the engine commit above.

## State
- Perf pass (2026-10-20, engine 7c5c2028..d6841540): -gpuprofile on R5VK (Vulkan timestamps, Seq/ and Combine/ zones),
  double-buffered native frame resources (no 7 ms frame-start wait), post host reads owned inputs in place
  (r__vk_host_inplace), bullet tracers drawn natively, native G-buffer straight into the engine's targets
  (r__vk_gb_direct; no seed). Bunker 1440p q1: 64 -> 70.5 fps (DX11 ~76). Options menu: R4 options shown on r5vk,
  Vulkan page (FSR2), volumetric quality slider (Z.O.N.E 62fe5c7).
- Stage 9 M5 step 8 (2026-10-20, engine a5e454c2, ad0f594d, eab9440b, 0ac4a886, ad750955): R5VK has no
  D3D11 device or D3D11 objects at all and imports neither d3d11.dll nor d3dx11_43.dll. HW.Dev / HW.Ctx
  (renamed from pDevice / pContext) are VkRenderDevice / VkRenderContext - non-COM, D3D11 signatures, native
  behind. The interop mode (--vk-d3d11) and all D3D11 interop code are deleted: A/B against D3D11 = the
  DX11 exe. Declined (logged): volumetric smoke, MSAA, min/max shadow maps, -tsh, tessellation; the
  r__vk_* stage switches are held on. FSR2 runs on Vulkan-owned inputs. Full census under --vk-dbg: 0 errors.
- Native shadows + lighting (2026-10-12, roadmap 7.12-7.14): sun and local shadow casters drawn
  natively (`r__vk_shadow_test` 1/2), lighting passes replayed from the game's own shaders
  (`r__vk_light_test` 1/2/4/8), and lighting islands (bits 16 sun, 32 local lights). All 0.00 vs
  D3D11 with --vk-dbg; island Lights zone ~= D3D11 cost. All opt-in (default 0).
- MT (2026-10-10): GMBase emissive/distortion/wallmark/water now rendered (were dropped and
  leaking), particle MT races fixed, native-VK skinned hook re-attached, old-sun receivers
  and terrain prepass fed. Perf harness strips `--vk-dbg` (it halved R5VK perf).
  Open decisions: PARKED_FOR_REVIEW.md.
- Hosted natively in VK: blur, DOF, LUT, gasmask dudv/drops, night vision 1-3, heat vision,
  fakescope, SMAA, bloom filter, combine_2, HDR10 bloom/flare, lens-flare layer composite,
  phase_pp (incl. colour-map variant). pp_bloom not run (no consumer).
- All E0.1 post-process bridges removed. Remaining D3D11 passes border geometry (Stage 6):
  sunshafts, 3DSSReticle, bloom build, luminance, RenderFlares geometry, distortion mask.
- Verification method: `Invoke-SameSessionAB -Pause` (host vs D3D11 bit-identical), soaks
  with `--vk-dbg`.

## Restore
```
git -C B:\Z.O.N.E\engine checkout 05baad0f772ddd244023516e3c49f88457f04047
git -C B:\Z.O.N.E checkout 2f2cd4d5efed482217a34f274613c449a18a09e8
B:\Z.O.N.E\tools\harness\Build-Zone.ps1
```
