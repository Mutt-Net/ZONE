# Checkpoint -- 2026-10-10 (updated after the MT session)

Native VK post-process host (7.11, increments 1-8b), then MT plan steps 1, 2, 6, 7 (see
MT_INTEGRATION_PLAN.md).

| Repo | Branch | Commit (checkpoint) | Last pushed to origin |
|---|---|---|---|
| engine (`B:\Z.O.N.E\engine`) | `feature/mt-integration` | `0b3fa1fdfdf6c491d968cd499f9135906e5cf88e` | `d91ae6233fc21fce1ebcbefcdee705122df75a17` |
| Z.O.N.E (docs, harness) | `master` | `b73c0adb1511a91973a6e1349b9eb46581c52048` (parent of the commit updating this file) | `e7f966ed48dfd3f02bbc431749f07f798a598652` |

Deployed exe at this checkpoint: `B:\STALKER-ZONE\bin\AnomalyVulkanAVX2.exe` built from the engine commit above.

## State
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
git -C B:\Z.O.N.E\engine checkout dea2ea7f360f4020f3a97e9d6c8fe50535930889
git -C B:\Z.O.N.E checkout a4f24d0cda0f8340f227e994409736597a6cafac
B:\Z.O.N.E\tools\harness\Build-Zone.ps1
```
