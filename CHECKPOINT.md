# Checkpoint -- 2026-10-28 (options menu regrouped, in-game benchmark, vid_restart crash + VRAM leak)

Native VK post-process host (7.11, increments 1-8b), then MT plan steps 1, 2, 6, 7 (see
MT_INTEGRATION_PLAN.md).

| Repo | Branch | Commit (checkpoint) | Last pushed to origin |
|---|---|---|---|
| engine (`B:\Z.O.N.E\engine`) | `feature/mt-integration` | `6670aaae` (pushed to `a195a102`) | `ad750955e9713e7f5b6fe40c3d2f0d34d2973e2a` |
| Z.O.N.E (docs, harness) | `master` | `c651f8d` (parent of the commit updating this file) | `9ae05b9` |

Deployed exe at this checkpoint: `B:\STALKER-ZONE\bin\AnomalyVulkanAVX2.exe` built from the engine commit above.

## State
- 2026-10-29 playtest release ZONE-playtest-2026-10-29 (engine 26930608, Z.O.N.E 703394d; local, not pushed):
  tools/release/make_playtest.py stages B:\ZONE_release\<name> (db/gamedata hardlinked, fork Vulkan + DX11 exes
  + pdbs, clean user.ltx without vid_mode / HDR, warm shader caches, README + launch / report .bat); 7z volumes in
  D:\ZONE_release. Fresh-install tests found and fixed: R5VK ran borderless at 0x0 without vid_mode (hung the first
  load; 26930608) and the hang watchdog killing long shader-compile loads (01625cfe). Verified from the staged folder:
  boot 16-19 s, new game 60 s (cold cache), Yantar save renders, DX11 fallback boots, clean quits, no dumps.
  Torrent package: D:\ZONE_torrent\ZONE-playtest-2026-10-29 = RAR5 SFX volumes (.part01.exe + .part02-12.rar,
  45 GB; Rar.exe from the official winget package, not installed, tools/_downloads untracked; `rar a -ma5 -m5 -md1g
  -v3900m -sfxDefault.SFX -z<sfx_comment>` - SFX volumes must stay under 4 GB; `rar t` passed) + README.txt +
  SHA256SUMS.txt; tools/release/make_torrent.py writes the trackerless (DHT) .torrent next to the folder.
- 2026-10-28 options + benchmark (local, not pushed; engine 202c02cb, 3f616593, d81836eb, fbeb5b1a, 2aa95035;
  Z.O.N.E cbad5ad, b04a5f2, 85374aa):
  - Video-option applies from the in-game menu crashed R5VK intermittently (vid_restart Reset ran inside FrameMove):
    now RequestReset -> top of on_idle, merged with MainMenu's second reset / the FSR2 switch.
  - Every vid_restart leaked the previous render-target set (~200 MB VRAM): CopyResource/ResolveSubresource args
    used CTexture::surface_get() (AddRefs) - per frame. surface_peek() at those sites. After ~25 changes R5VK ran
    out of VRAM and drew the world black. DX11 had the same leak. vk_owned_rts stats warn on duplicate names.
  - Video tab: Display / Quality / Lighting & Shadows / Effects / HDR / Benchmark (modxml_zone_video_options.script,
    zone_video_options.xml - labels + descriptions for all). Added: auto exposure + speed, lens flares, water
    reflections, volumetric quality; ls_squality full range.
  - Benchmark: Options > Video > Benchmark (zone_benchmark.script / xrGame zone_benchmark.cpp): orbit or recorded
    routes, warm-up lap, frozen or live world, CPU + GPU-zone timing, appdataenchmarks results + history.csv,
    4 shots (HDR10 shots converted to SDR), results window, per-setting cost sweep with a noise baseline.
  - Option sweep tool: scratchpad opt_func.ps1 (each option applied as the menu does, captured paused, restored;
    -PausedReset = vid_restart with the world paused, no drift). Found: soft particles / water, DOF, sun + shaft
    quality, shaft mode, steep parallax, detail bump, mblur, water reflections never apply on vid_restart (shader
    defines / CRender::o read at device creation, shaders cached by name) -> now restart options in the menu.
  - r__hdr10_output (read): HDR page warns when HDR10 is on but the display presents SDR (Windows HDR off).
  - A benchmark run puts back HUD / pause / its setting override when the menu opens or the level goes (quit-safe).
  - Open: Setting Costs measured rs_vis_distance 0.4 as 1.0 ms faster in one run and 2.5 ms slower in the next
    (Yantar, frozen world) - not investigated. HDR10 -> SDR screenshot conversion untested on a live HDR display.
- 2026-10-26 engine be9104a6 (local, not pushed): choppy NPC / mutant / door animation since the CDSGraphManager
  swap - it never called CalculateBones(TRUE) for visible skeletons (CalculateBonesThread is an empty stub), so they
  only got the 100 ms far-object update. Restored as in r__dsgraph_build.cpp; dog head pose changes 334/335 frames
  (was 89/339).
- 2026-10-28 engine 543514ff (local, not pushed): doorway lighting flicker at the Yantar bunker exit
  (both renderers) - CSector::traverse misread upstream's `VQ_FADE | VQ_SSA && rsDrawPortals` debug branch as
  `VQ_FADE`, so the main view skipped SSA culling and faded every portal; the next room rendered dark until the
  camera crossed. Repro: scratchpad door_walk.ps1 (open doors with F held, W walk at time_factor 0.05).
- 2026-10-26 engine 9f4f77d4 (local, not pushed): R5VK never told the native caches a pass was deleted (the DX10
  resource manager lacked the hook); a reset (each pause-menu trip under FSR2) recreated passes at freed addresses
  that reused stale replay pipelines / constant plans -> phase_ssfx_sss "no texture" + replay_bind crash. Basic
  Light Settings (r__gamma / saturation / exposure) verified working from the pause menu.
- 2026-10-25 engine 4eaf60c1 (pushed): main menu video frozen since f90d4ed8 (replay view cache
  skipped dynamic-texture re-uploads) fixed, plus the staging leak that exposed (vk_virtual_textures_frame now
  every frame at present). Pause menu under FSR2 switches to native resolution while open (Device.Reset at the
  top of on_idle; MainMenu skips its vid_restart for that reset). vk_post_host tries an unrewritable game shader
  (SSS pp_blur / depth_of_field) once, not per frame.
- SSS / Enhanced Shaders port, stage 1 (2026-10-21, engine fab672a2): 
__vk_gb_game_shaders 1 draws every
  G-buffer item with its own deffer shaders (main-pass replay; 
__vk_gb_replay replays uncovered draws by
  default). Replay ring 16 MB with read-window allocation. VkNativePostScope runs post phases natively that
  had no session (all SSS phases; the standard chain under ssfx_taa). ES + SSS 23 + Atmospherics: surfaces
  correct, but the frame is far too dark vs DX11 - next: per-pass DX11 comparison (luminance / AO / SSS
  shadows), ssfx_ssr pipeline decline, DOF target decline, shadow_direct_terrain casters, spot volumetric.
  Test install: B:\STALKER-ZONE\_mod_backups\20261021-1159-es-sss23-atmos-shaders (restored; game folder = stable).
- Fixes 2026-10-21: Dead City spawn crash (df85e7a5, stale ISpatial casts), view-dependent lighting / shafts /
  torch (65b6d00d: smap-incomplete decline, lmapE casters, per-shader constant buffers).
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
