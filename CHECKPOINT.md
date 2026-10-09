# Checkpoint -- 2026-10-10

Native VK post-process host (E_NATIVE_VK_ROADMAP.md 7.11), increments 1-8b.

| Repo | Branch | Commit (checkpoint) | Last pushed to origin |
|---|---|---|---|
| engine (`B:\Z.O.N.E\engine`) | `feature/mt-integration` | `dea2ea7f360f4020f3a97e9d6c8fe50535930889` | `d91ae6233fc21fce1ebcbefcdee705122df75a17` |
| Z.O.N.E (docs, harness) | `master` | `a4f24d0cda0f8340f227e994409736597a6cafac` (parent of the commit adding this file) | `e7f966ed48dfd3f02bbc431749f07f798a598652` |

Deployed exe at this checkpoint: `B:\STALKER-ZONE\bin\AnomalyVulkanAVX2.exe` built from the engine commit above.

## State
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
