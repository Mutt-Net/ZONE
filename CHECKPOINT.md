# Checkpoint -- 2026-10-12 (native shadows + lighting islands)

Native VK post-process host (7.11, increments 1-8b), then MT plan steps 1, 2, 6, 7 (see
MT_INTEGRATION_PLAN.md).

| Repo | Branch | Commit (checkpoint) | Last pushed to origin |
|---|---|---|---|
| engine (`B:\Z.O.N.E\engine`) | `feature/mt-integration` | `ad0f594dbcf88fb7d36ca6f1210c6ef2b49dcfc3` | `5e2a45da545eb2db381f132804ac2e868182624e` |
| Z.O.N.E (docs, harness) | `master` | `4b2abebb271db75e26db9dedbe4a83d10edf05ad` (parent of the commit updating this file) | `2f50be3a581ab41ed3aa4be455d3f97b5ccb2fe5` |

Deployed exe at this checkpoint: `B:\STALKER-ZONE\bin\AnomalyVulkanAVX2.exe` built from the engine commit above.

## State
- Stage 9 M5 step 8 (2026-10-20, engine a5e454c2 + ad0f594d): R5VK runs with NO D3D11 device by
  default and no longer imports d3d11.dll / d3dx11_43.dll. `--vk-d3d11` loads D3D11 at run time for
  the interop paths (A/B against r__vk_* switches - without it those switches are held on).
  Declined with no device: volumetric smoke (3D fluid), MSAA, min/max shadow maps, -tsh,
  tessellation. FSR2 ported onto Vulkan-owned inputs. Full census under --vk-dbg: 0 errors.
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
