# MT Integration — Plan and Status

*Written 2026-10-09. Engine branch: `feature/mt-integration` (pushed to origin). This is
the first written plan for this track; before it, status lived only in commit messages
and session memory. Companion docs: `ZONE_ENGINE_ROADMAP.md` (why: reclaim CPU for
co-op netcode), `E_NATIVE_VK_ROADMAP.md` (the native-Vulkan track, which shares the
render-graph hook sites — see §5).*

## 1. Goal

Port the multithreaded engine work from `themrdemonized/xray-monolith`, branch
`all-in-one-vs2022-wpo-mt` ("upstream" below), onto this fork: run the scheduler's
deferred update, particle/rain processing and bone calculation concurrently with the
main thread's render pass, and replace the global `CPortalTraverser` +
`R_dsgraph_structure` render graph with per-view `CDSGraphManager` instances.

The point is CPU headroom (ZONE roadmap ledger: CPU funds the netcode). Measured
2026-10-09 in a real level with the bridged VK passes off, the main thread still does
~14 ms of CPU work per frame (`E_NATIVE_VK_ROADMAP.md` §7.10.1) — that's the budget this
track has to win back.

## 2. Done (all on `feature/mt-integration`)

| Milestone | Commits | Notes |
|---|---|---|
| Threading core | bb506d00, cdf5ef1a, be343821, b3bd8a4b, ca990583 (2026-10-01) | `EngineThreading.{h,cpp}` ported; `CRenderDevice` members (`secondary_tasks` = PPL `task_group`); `xrSRWLock`/`xrSpinWait`; `CSheduler` split into UpdateInit/RT/Deferred/Finalize with `Items` under an SRW lock; legacy single `mt_Thread` removed from `on_idle()` and replaced with PreRenderThread / PreRenderPostTransformsThread / CalculateBonesThread / GameThread dispatch + `secondary_tasks.wait()`. Verified via a Debug build. |
| Resource-manager locking ("Stage A") | 69b9f975 | `creationGuard` critical section on every `_Create*`/`_Delete*` and the Lua shader-create entry points. Deliberately narrower than upstream: async texture load (`xr_task_group`) and atomic `dwReference` refcounting NOT ported (touch base `xr_resource`/`xrsharedmem`/`xrstring`). |
| ISpatial ownership + `intrusive_ptr` (Stage D prerequisite) | adb559e2 | `ISpatial` became a refcounted component (`ISpatialShared`) behind `ISpatialOwner`; `intrusive_ptr.h` replaced with upstream's branch-tip policy-based design (an intermediate upstream commit used `std::shared_ptr` — superseded; port against the branch tip). ~140 call-site fixes across ~50 files, found by `ninja -k 0` builds, not grep (grep misses unqualified `spatial.X`). |
| CDSGraphManager types + class (additive) | 767a209d, 93efec32, ce4942d7, 5022d01b, 3dc45026 | `IDSGraphManager`, RenderPacket/RenderQueue types, the manager class, capture and render-graph methods, `g_gpud` native-VK bucket bridging mirrored in. Adaptations: this fork's CalcSSA (`R/distSQ`), no hash soft-discard, lights handled inline in dynamic capture, `renderable_Render()` takes no traverser argument. Fixed two latent `FixedSet.h` bugs (`allocator:` parsed as a label). |
| Main view + rain on CDSGraphManager ("Stage D", first part) | 69cd220e, 5ed4dbbb | `GMBase` (main view, PHASE_NORMAL) and `GMRainWet` (rain) replace `PortalTraverser` there. PHASE_SMAP (shadow/Z prefill) deliberately still on the old system. R1-R3 untouched. |
| Fix: main-view dynamic visuals | ac5b1bd8 (2026-10-09) | 69cd220e routed every main-view dynamic object (via global `::Render->add_Visual()`) into the legacy buckets that nothing rendered or cleared → stale entries → crash in the sun-cascade translucent-shadow pass on real levels. `CDSGraphManager::capture_target()` now routes them to the capturing manager. |

Supporting work on the same branch: per-frame timing recorder (303467ca), sync-wait
attribution (c6369d5d), Vulkan HDR10 swapchain (3ae19360).

## 3. Remaining work, in order

1. **Measure before building more.** `tools/harness/Invoke-FrametimeTest.ps1` on `dev`
   (f0bedecc) vs this branch, both with the bridged `r__vk_*_test` passes off, on the
   pinned real save. The recorder isn't on `dev`: cherry-pick 303467ca + c6369d5d into a
   throwaway worktree build. There's no runtime switch for the MT dispatch
   (`mt_Scheduler`/`mt_calc_bones` aren't console commands), so a build A/B is the only
   comparison. If MT shows no gain on a CPU-bound real level, find out why before
   porting more of it.
2. **Finish moving traversals off `R_dsgraph_structure`.** Still on the legacy class:
   HUD, wallmarks, distortion, water, emissive, scope-sorted and strict-sorted
   rendering (upstream's versions depend on `CHudInitializer`, which this fork doesn't
   have — port or adapt it), and the whole PHASE_SMAP pass.
3. **Per-light managers for shadows.** Upstream gives each shadow-casting light its own
   `CDSGraphManager` (`GMLight` in `light.h`, `GMCascade` in `r_sun_cascades.h`); `GMBase`
   is masked for the main view only (`fl_shmap=false`). Port those so PHASE_SMAP leaves
   `PortalTraverser`. Check upstream for whether per-light captures run in parallel —
   that is likely where much of the MT render gain is, but it hasn't been verified here.
4. **Remove `CPortalTraverser` and the legacy graph** for R4/R5VK once nothing uses them
   (767a209d counted 52 `PortalTraverser` call sites across 11 files at the start).
5. **Re-hook the native-VK dynamic/skinned draw.** Its only call site is the legacy
   `mapMatrix_Render`; `CDSGraphManager`'s dynamic render loop has no equivalent, so
   the native skinned path isn't reached in the main view any more
   (`E_NATIVE_VK_ROADMAP.md` §7.10.4). Re-derive it against the RenderQueue loop rather
   than relocating the old code.
6. **Then the rest of upstream's MT:** the narrower resource-manager items deferred in
   "Stage A" (async texture loads, atomic refcounts), and anything else on the upstream
   branch not yet assessed — diff upstream against this fork's merge base and list it
   here before starting.
7. **Merge to `dev`** (see §6).

## 4. Known issues on this branch

- **Intermittent crash on quit** from in-game: `MainMenu.cpp:256`
  (`m_startDialog->IsShown()`) inside `CGamePersistent::OnAppEnd`. Seen once on
  2026-10-09; about ten later quits on the same build (including every harness run)
  were clean, and `dev` was clean in one try. Unclassified.
- **One-frame lag in the experimental `r__gpu_driven` path** (pre-existing, only when
  that cvar is on): `render_forward()`'s second capture re-populates priority-0 `g_gpud`
  buckets that aren't flushed until the next frame.
- ~~DX11/DX12 AVX2 targets don't build~~ **FIXED 2026-10-10** (engine 9598aae5, c52ab73f):
  XRay.Render.R4.cmake lacked the CDSGraphManager sources added for R5VK only (13 link
  errors), plus USE_VK-only unused variables (/WX). `Build-Zone.ps1 -CheckDX11` now checks it.
  DX12 (R5) target not rechecked.
- ~~Particle action-list race~~ **FIXED 2026-10-10** (engine 5681a6fc): `R_ASSERT(!m_bLocked)`
  in `ParticleActions::lock` from `CParticlesObject::shedule_Update` on the game thread (~1 in
  3 bunker soaks). Ported upstream's scheme: bool lock removed, SRW-locked effect/action
  vectors, in-flight Play/Stop counter gating action-list create/destroy. 5/5 soaks clean.
  Not ported: upstream's refcounted effects and `ParticleEffect::mParticleRemoveCS` (a
  non-deferred StopEffect zeroing `p_count` while Update runs is still unguarded).
- `r_dsgraph_capture_lights()` was never implemented; light handling is inline in the
  dynamic capture (matches this fork's existing R4 behaviour).

## 5. Interaction with the native-VK track

`R5VK` compiles R4's own `r4.h`/`r4.cpp`/`r4_R_render.cpp`/`r4_R_rain.cpp` (relative paths in
`XRay.Render.R5VK.cmake`), so every change here is live in `AnomalyVulkanAVX2.exe`.
Native-VK scene-fill work hooks into `g_gpud().insert()`/`flush()` and `mapMatrix_Render`,
which this track rewrites; native scene-fill work (VK roadmap Stage 1/2) should wait for
step 2-5 above. Native post-process ownership doesn't touch the render graph and can
proceed independently. Which goes first is an open decision (`E_NATIVE_VK_ROADMAP.md`
§7.10.6).

## 6. Verification and merge criteria

Every step: `tools/harness/Test-Zone.ps1 -Gameplay` (smoke + soak of the pinned real save
`zone-harness-bunker` + the test-level new game). The test level alone is not enough —
it has no dynamic objects and hid ac5b1bd8's crash. For anything that touches the render
graph, also look at a captured frame of a real level with NPCs in view.

Merge `feature/mt-integration` into `dev` when: steps 1-5 are done; soak passes on
the real save across several runs; the frametime band shows no regression vs `dev`
(and ideally the gain this track exists for); the DX11/DX12 build break is fixed; the
quit crash is understood. Squash or tidy the `wip(...)` commits first.
