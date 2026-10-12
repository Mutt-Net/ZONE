# Checkpoint -- 2026-10-12 (native shadows + lighting islands)

Native VK post-process host (7.11, increments 1-8b), then MT plan steps 1, 2, 6, 7 (see
MT_INTEGRATION_PLAN.md).

| Repo | Branch | Commit (checkpoint) | Last pushed to origin |
|---|---|---|---|
| engine (`B:\Z.O.N.E\engine`) | `feature/mt-integration` | `fcdc2cf319df94dd3debdbc8c283281e4f520097` | `0b3fa1fd78edcc7935a6b8075e7dc6a141dba46f` |
| Z.O.N.E (docs, harness) | `master` | `d87f3f20da49de7a29900f5e66102c7bf18dd4b8` (parent of the commit updating this file) | `880d8fcd2136467a80c702a91605043c672fd971` |

Deployed exe at this checkpoint: `B:\STALKER-ZONE\bin\AnomalyVulkanAVX2.exe` built from the engine commit above.

## State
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
git -C B:\Z.O.N.E\engine checkout fcdc2cf319df94dd3debdbc8c283281e4f520097
git -C B:\Z.O.N.E checkout d87f3f20da49de7a29900f5e66102c7bf18dd4b8
B:\Z.O.N.E\tools\harness\Build-Zone.ps1
```
